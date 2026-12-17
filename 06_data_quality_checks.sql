-- ============================================================
-- S&P 500 Financial Analytics Pipeline
-- 06_data_quality_checks.sql — Automated data quality layer
-- ============================================================
-- Turns the one-off checks in 03_data_cleaning.sql into a
-- repeatable control that runs on every load:
--   dq_check_log              : one row per check per run (audit trail)
--   run_data_quality_checks() : runs 12 checks, logs results, returns them
--   dq_latest_run             : VIEW of the most recent run (feeds Power BI)
--
-- Each check has a severity:
--   BLOCK : the load should not be published (bad keys, broken prices)
--   WARN  : publish, but someone should look (gaps, outliers)
-- ============================================================

CREATE TABLE IF NOT EXISTS dq_check_log (
    run_id         INTEGER      NOT NULL,
    run_at         TIMESTAMP    NOT NULL DEFAULT NOW(),
    check_id       VARCHAR(10)  NOT NULL,
    check_name     VARCHAR(80)  NOT NULL,
    table_checked  VARCHAR(30)  NOT NULL,
    severity       VARCHAR(5)   NOT NULL,      -- BLOCK or WARN
    failed_rows    BIGINT       NOT NULL,
    threshold      BIGINT       NOT NULL,      -- max failures allowed
    status         VARCHAR(4)   NOT NULL,      -- PASS or FAIL
    detail         TEXT,
    PRIMARY KEY (run_id, check_id)
);

CREATE OR REPLACE FUNCTION run_data_quality_checks()
RETURNS TABLE (check_id VARCHAR, check_name VARCHAR, severity VARCHAR,
               failed_rows BIGINT, status VARCHAR, detail TEXT)
LANGUAGE plpgsql
AS $$
DECLARE
    v_run   INTEGER := COALESCE((SELECT MAX(l.run_id) FROM dq_check_log l), 0) + 1;
    v_n     BIGINT;
    v_txt   TEXT;
    v_max_days INTEGER;
BEGIN
    -- DQ01: row count reconciliation (raw vs. clean)
    SELECT (SELECT COUNT(*) FROM stocks_raw) - (SELECT COUNT(*) FROM stocks_clean) INTO v_n;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ01', 'Rows dropped between raw and clean',
        'stocks_clean', 'WARN', v_n, 100, CASE WHEN v_n <= 100 THEN 'PASS' ELSE 'FAIL' END,
        (SELECT COUNT(*) FROM stocks_raw) || ' raw rows, ' || (SELECT COUNT(*) FROM stocks_clean) || ' clean rows');

    -- DQ02: NULLs in required fields of the raw feed
    SELECT COUNT(*) INTO v_n FROM stocks_raw
    WHERE date IS NULL OR name IS NULL OR open IS NULL OR high IS NULL
       OR low IS NULL OR close IS NULL OR volume IS NULL;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ02', 'NULLs in required raw fields',
        'stocks_raw', 'WARN', v_n, 50, CASE WHEN v_n <= 50 THEN 'PASS' ELSE 'FAIL' END,
        'Rows with any NULL in date, name, open, high, low, close, volume');

    -- DQ03: duplicate keys left in the clean table (must be zero)
    SELECT COUNT(*) INTO v_n FROM (
        SELECT name, date FROM stocks_clean GROUP BY name, date HAVING COUNT(*) > 1) d;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ03', 'Duplicate ticker-date keys in clean table',
        'stocks_clean', 'BLOCK', v_n, 0, CASE WHEN v_n = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Each ticker should have one row per trading day');

    -- DQ04: OHLC consistency (open and close must sit inside the day''s high-low range)
    SELECT COUNT(*) INTO v_n FROM stocks_clean
    WHERE high < low OR open > high OR open < low OR close > high OR close < low;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ04', 'Open/close outside the high-low range',
        'stocks_clean', 'BLOCK', v_n, 0, CASE WHEN v_n = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Catches swapped columns or bad ticks that slip past high >= low');

    -- DQ05: non-positive prices or volume
    SELECT COUNT(*) INTO v_n FROM stocks_clean WHERE close <= 0 OR open <= 0 OR volume <= 0;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ05', 'Zero or negative price / volume',
        'stocks_clean', 'BLOCK', v_n, 0, CASE WHEN v_n = 0 THEN 'PASS' ELSE 'FAIL' END, NULL);

    -- DQ06: outlier daily returns (> 40% move in a day): often a split or a bad tick
    SELECT COUNT(*), STRING_AGG(name || ' ' || date || ' (' || ROUND(daily_return * 100, 1) || '%)', ', ')
      INTO v_n, v_txt
    FROM (SELECT name, date, daily_return FROM stocks_clean
          WHERE ABS(daily_return) > 0.40 ORDER BY ABS(daily_return) DESC LIMIT 25) o;
    SELECT COUNT(*) INTO v_n FROM stocks_clean WHERE ABS(daily_return) > 0.40;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ06', 'Daily returns above +/-40%',
        'stocks_clean', 'WARN', v_n, 10, CASE WHEN v_n <= 10 THEN 'PASS' ELSE 'FAIL' END,
        'Check for stock splits or bad ticks: ' || COALESCE(v_txt, 'none'));

    -- DQ07: tickers with missing trading days (fewer days than the full calendar)
    SELECT COUNT(DISTINCT date) INTO v_max_days FROM stocks_clean;
    SELECT COUNT(*), STRING_AGG(name || ' (' || n || ' days)', ', ')
      INTO v_n, v_txt
    FROM (SELECT name, COUNT(*) AS n FROM stocks_clean GROUP BY name
          HAVING COUNT(*) < v_max_days ORDER BY COUNT(*) LIMIT 25) g;
    SELECT COUNT(*) INTO v_n FROM (SELECT name FROM stocks_clean GROUP BY name
                                   HAVING COUNT(*) < v_max_days) g;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ07', 'Tickers with incomplete history',
        'stocks_clean', 'WARN', v_n, 30, CASE WHEN v_n <= 30 THEN 'PASS' ELSE 'FAIL' END,
        'Full calendar = ' || v_max_days || ' days. Usually IPOs or index adds: ' || COALESCE(v_txt, 'none'));

    -- DQ08: stale prices (same close 5+ days in a row): a feed that stopped updating
    SELECT COUNT(DISTINCT name) INTO v_n FROM (
        SELECT name, date, close,
               COUNT(*) OVER (PARTITION BY name, grp) AS run_len
        FROM (SELECT name, date, close,
                     ROW_NUMBER() OVER (PARTITION BY name ORDER BY date)
                   - ROW_NUMBER() OVER (PARTITION BY name, close ORDER BY date) AS grp
              FROM stocks_clean) s) r
    WHERE run_len >= 5;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ08', 'Tickers with 5+ days of unchanged close',
        'stocks_clean', 'WARN', v_n, 0, CASE WHEN v_n = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Possible stale feed or halted stock');

    -- DQ09: price tickers with no sector mapping (would fall into a blank sector in BI)
    SELECT COUNT(*), STRING_AGG(name, ', ') INTO v_n, v_txt
    FROM (SELECT DISTINCT s.name FROM stocks_clean s
          LEFT JOIN sectors sec ON s.name = sec.ticker
          WHERE sec.ticker IS NULL) m;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ09', 'Tickers missing a sector mapping',
        'sectors', 'BLOCK', v_n, 0, CASE WHEN v_n = 0 THEN 'PASS' ELSE 'FAIL' END,
        COALESCE('Unmapped: ' || v_txt, 'All tickers mapped'));

    -- DQ10: sector rows with a blank sector name
    SELECT COUNT(*) INTO v_n FROM sectors WHERE sector IS NULL OR TRIM(sector) = '';
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ10', 'Blank sector names',
        'sectors', 'BLOCK', v_n, 0, CASE WHEN v_n = 0 THEN 'PASS' ELSE 'FAIL' END, NULL);

    -- DQ11: trading dates on weekends
    SELECT COUNT(*) INTO v_n FROM stocks_clean WHERE EXTRACT(ISODOW FROM date) IN (6, 7);
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ11', 'Prices dated on a weekend',
        'stocks_clean', 'BLOCK', v_n, 0, CASE WHEN v_n = 0 THEN 'PASS' ELSE 'FAIL' END, NULL);

    -- DQ12: stored daily_return matches a fresh recalculation from close prices
    SELECT COUNT(*) INTO v_n FROM (
        SELECT daily_return,
               (close - LAG(close) OVER w) / NULLIF(LAG(close) OVER w, 0) AS recalc
        FROM stocks_clean
        WINDOW w AS (PARTITION BY name ORDER BY date)) r
    WHERE ABS(COALESCE(daily_return, 0) - COALESCE(recalc, 0)) > 0.0001;
    INSERT INTO dq_check_log VALUES (v_run, NOW(), 'DQ12', 'Stored daily_return matches recalculation',
        'stocks_clean', 'BLOCK', v_n, 0, CASE WHEN v_n = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Guards the return series every query and the VIEW depend on');

    RETURN QUERY
        SELECT l.check_id, l.check_name, l.severity, l.failed_rows, l.status, l.detail
        FROM dq_check_log l WHERE l.run_id = v_run ORDER BY l.check_id;
END;
$$;

-- Latest run, for dashboards and the publish gate
CREATE OR REPLACE VIEW dq_latest_run AS
SELECT *
FROM dq_check_log
WHERE run_id = (SELECT MAX(run_id) FROM dq_check_log);

-- Publish gate: TRUE only if every BLOCK check passed in the latest run
CREATE OR REPLACE VIEW dq_publish_gate AS
SELECT run_id,
       MAX(run_at)                                                        AS run_at,
       COUNT(*) FILTER (WHERE status = 'FAIL' AND severity = 'BLOCK')     AS blocking_failures,
       COUNT(*) FILTER (WHERE status = 'FAIL' AND severity = 'WARN')      AS warnings,
       COUNT(*) FILTER (WHERE status = 'FAIL' AND severity = 'BLOCK') = 0 AS ok_to_publish
FROM dq_latest_run
GROUP BY run_id;

-- Run it
SELECT * FROM run_data_quality_checks();
SELECT * FROM dq_publish_gate;
