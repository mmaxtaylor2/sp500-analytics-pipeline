-- ============================================================
-- S&P 500 Financial Analytics Pipeline
-- 07_powerbi_exports.sql — Star schema views + CSV export for Power BI
-- ============================================================
-- Run with psql (the \copy lines are psql commands):
--   psql -d financial_practice -f 07_powerbi_exports.sql
-- Writes four CSVs to ./powerbi/data/ for Power BI Desktop.
-- Exports are skipped if the latest data quality run has a
-- blocking failure, so a bad load never reaches the dashboard.
-- ============================================================

-- Fact: one row per ticker per trading day
CREATE OR REPLACE VIEW bi_fact_prices AS
SELECT date, name AS ticker, open, high, low, close, volume, daily_return
FROM stocks_clean;

-- Dimension: ticker -> sector / industry
CREATE OR REPLACE VIEW bi_dim_ticker AS
SELECT ticker, sector, industry
FROM sectors;

-- Aggregate: sector x month (already built in 05)
CREATE OR REPLACE VIEW bi_sector_monthly AS
SELECT sector, month::date AS month, num_stocks, avg_close,
       avg_daily_return, worst_day, best_day, volatility
FROM sector_performance_report;

-- Data quality history (every run, for the DQ page)
CREATE OR REPLACE VIEW bi_dq_checks AS
SELECT run_id, run_at, check_id, check_name, table_checked,
       severity, failed_rows, threshold, status, detail
FROM dq_check_log;

-- Publish gate: stop here if the latest DQ run has a blocking failure
SELECT CASE WHEN ok_to_publish THEN 'DQ gate passed: exporting'
            ELSE 'DQ gate FAILED: fix blocking checks before exporting' END AS gate
FROM dq_publish_gate \gset
\echo :gate
SELECT NOT ok_to_publish AS blocked FROM dq_publish_gate \gset
\if :blocked
    \quit
\endif

\! mkdir -p powerbi/data
\copy (SELECT * FROM bi_fact_prices ORDER BY ticker, date) TO 'powerbi/data/fact_prices.csv' CSV HEADER
\copy (SELECT * FROM bi_dim_ticker ORDER BY ticker)        TO 'powerbi/data/dim_ticker.csv'  CSV HEADER
\copy (SELECT * FROM bi_sector_monthly)                    TO 'powerbi/data/sector_monthly.csv' CSV HEADER
\copy (SELECT * FROM bi_dq_checks ORDER BY run_id, check_id) TO 'powerbi/data/dq_checks.csv' CSV HEADER
\echo Exported 4 files to powerbi/data/
