-- ============================================================
-- S&P 500 Financial Analytics Pipeline
-- 05_view_and_procedure.sql — Reporting layer
-- ============================================================
-- Creates:
--   sector_performance_report VIEW  : direct BI data feed
--   generate_monthly_report PROCEDURE : parameterized reporting
-- ============================================================

-- Sector performance report VIEW
-- Consolidates 619,040 rows into 11 sector summaries per month
-- Structured as a direct data feed for Power BI or Tableau
CREATE OR REPLACE VIEW sector_performance_report AS
SELECT
    sec.sector,
    DATE_TRUNC('month', s.date::timestamp with time zone) AS month,
    COUNT(DISTINCT s.name)           AS num_stocks,
    ROUND(AVG(s.close), 2)           AS avg_close,
    ROUND(AVG(s.daily_return), 4)    AS avg_daily_return,
    ROUND(MIN(s.daily_return), 4)    AS worst_day,
    ROUND(MAX(s.daily_return), 4)    AS best_day,
    ROUND(STDDEV(s.daily_return), 4) AS volatility
FROM stocks_clean s
LEFT JOIN sectors sec ON s.name::text = sec.ticker::text
GROUP BY
    sec.sector,
    DATE_TRUNC('month', s.date::timestamp with time zone)
ORDER BY
    sec.sector,
    DATE_TRUNC('month', s.date::timestamp with time zone);

-- Verify VIEW output
SELECT * FROM sector_performance_report LIMIT 20;

-- ============================================================
-- Parameterized stored procedure
-- Accepts a date parameter and generates monthly sector report
-- Converts ad-hoc query execution into a schedulable,
-- repeatable reporting process covering 60 monthly periods
-- ============================================================

CREATE OR REPLACE PROCEDURE generate_monthly_report(IN report_month DATE)
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE NOTICE 'Monthly Sector Performance Report — %', DATE_TRUNC('month', report_month);
    RAISE NOTICE '%-30s %-12s %-12s %-12s %-12s',
        'Sector', 'Avg Return', 'Best Day', 'Worst Day', 'Volatility';
    RAISE NOTICE '%', REPEAT('-', 80);

    -- Output each sector's metrics for the given month
    DECLARE
        r RECORD;
    BEGIN
        FOR r IN
            SELECT
                sec.sector,
                ROUND(AVG(s.daily_return), 4)    AS avg_return,
                ROUND(MAX(s.daily_return), 4)    AS best_day,
                ROUND(MIN(s.daily_return), 4)    AS worst_day,
                ROUND(STDDEV(s.daily_return), 4) AS volatility
            FROM stocks_clean s
            LEFT JOIN sectors sec ON s.name = sec.ticker
            WHERE DATE_TRUNC('month', s.date) = DATE_TRUNC('month', report_month)
            GROUP BY sec.sector
            ORDER BY avg_return DESC
        LOOP
            RAISE NOTICE '%-30s %-12s %-12s %-12s %-12s',
                r.sector,
                r.avg_return,
                r.best_day,
                r.worst_day,
                r.volatility;
        END LOOP;
    END;

    RAISE NOTICE '%', REPEAT('-', 80);
    RAISE NOTICE 'Report complete.';
END;
$$;

-- Example usage: run the report for January 2018
CALL generate_monthly_report('2018-01-01');
