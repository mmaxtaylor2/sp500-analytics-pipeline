-- ============================================================
-- S&P 500 Financial Analytics Pipeline
-- 04_analysis_queries.sql — 10 analytical queries
-- ============================================================
-- Covers: aggregations, window functions (LAG, rolling AVG,
-- RANK), sector benchmarking, JOIN across tables, and
-- performance analysis across 619,040 rows and 505 tickers.
-- ============================================================

-- Query 1: Day-over-day return by ticker (LAG window function)
-- Shows each trading day's return vs. the prior trading day
SELECT
    name,
    date,
    close,
    LAG(close) OVER (PARTITION BY name ORDER BY date) AS prior_close,
    daily_return,
    CASE
        WHEN daily_return > 0 THEN 'Positive'
        WHEN daily_return < 0 THEN 'Negative'
        ELSE 'Flat'
    END AS direction
FROM stocks_clean
ORDER BY name, date
LIMIT 50;

-- Query 2: 30-day rolling average close price by ticker
-- Smooths out daily noise to surface momentum trends
SELECT
    name,
    date,
    close,
    ROUND(
        AVG(close) OVER (
            PARTITION BY name
            ORDER BY date
            ROWS BETWEEN 29 PRECEDING AND CURRENT ROW
        ), 2
    ) AS rolling_30d_avg
FROM stocks_clean
ORDER BY name, date
LIMIT 100;

-- Query 3: RANK each ticker by average close price within sector
-- Benchmarks each company against its 60+ sector peers
SELECT
    s.name,
    sec.sector,
    ROUND(AVG(s.close), 2) AS avg_close,
    RANK() OVER (
        PARTITION BY sec.sector
        ORDER BY AVG(s.close) DESC
    ) AS rank_in_sector
FROM stocks_clean s
LEFT JOIN sectors sec ON s.name = sec.ticker
GROUP BY s.name, sec.sector
ORDER BY sec.sector, rank_in_sector;

-- Query 4: Top 20 highest-priced stocks by average close
SELECT
    name,
    COUNT(*) AS trading_days,
    ROUND(AVG(close), 2) AS avg_close,
    ROUND(MIN(close), 2) AS min_close,
    ROUND(MAX(close), 2) AS max_close,
    ROUND(AVG(daily_return), 4) AS avg_daily_return
FROM stocks_clean
GROUP BY name
ORDER BY avg_close DESC
LIMIT 20;

-- Query 5: Sector-level performance summary (LEFT JOIN)
-- Merges 619,040 price records with 505 sector classifications
SELECT
    sec.sector,
    COUNT(DISTINCT s.name) AS num_stocks,
    ROUND(AVG(s.close), 2) AS avg_close,
    ROUND(AVG(s.daily_return), 4) AS avg_daily_return,
    ROUND(STDDEV(s.daily_return), 4) AS volatility,
    ROUND(MIN(s.daily_return), 4) AS worst_single_day,
    ROUND(MAX(s.daily_return), 4) AS best_single_day
FROM stocks_clean s
LEFT JOIN sectors sec ON s.name = sec.ticker
GROUP BY sec.sector
ORDER BY avg_daily_return DESC;

-- Query 6: Monthly sector performance over 5 years
-- Aggregates 619,040 rows into 61 monthly KPI summaries per sector
SELECT
    sec.sector,
    DATE_TRUNC('month', s.date) AS month,
    COUNT(DISTINCT s.name) AS num_stocks,
    ROUND(AVG(s.close), 2) AS avg_close,
    ROUND(AVG(s.daily_return), 4) AS avg_daily_return,
    ROUND(STDDEV(s.daily_return), 4) AS volatility
FROM stocks_clean s
LEFT JOIN sectors sec ON s.name = sec.ticker
GROUP BY sec.sector, DATE_TRUNC('month', s.date)
ORDER BY sec.sector, month;

-- Query 7: Best and worst single trading days across the full dataset
SELECT
    name,
    date,
    close,
    daily_return
FROM stocks_clean
WHERE daily_return IS NOT NULL
ORDER BY daily_return DESC
LIMIT 10;

SELECT
    name,
    date,
    close,
    daily_return
FROM stocks_clean
WHERE daily_return IS NOT NULL
ORDER BY daily_return ASC
LIMIT 10;

-- Query 8: Volatility ranking by sector (standard deviation of returns)
SELECT
    sec.sector,
    ROUND(STDDEV(s.daily_return), 4) AS volatility,
    RANK() OVER (ORDER BY STDDEV(s.daily_return) DESC) AS volatility_rank
FROM stocks_clean s
LEFT JOIN sectors sec ON s.name = sec.ticker
GROUP BY sec.sector
ORDER BY volatility_rank;

-- Query 9: Running cumulative return per ticker over the full period
SELECT
    name,
    date,
    close,
    ROUND(
        SUM(daily_return) OVER (
            PARTITION BY name
            ORDER BY date
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ), 4
    ) AS cumulative_return
FROM stocks_clean
WHERE daily_return IS NOT NULL
ORDER BY name, date
LIMIT 100;

-- Query 10: Year-over-year average close comparison using LAG
SELECT
    name,
    EXTRACT(YEAR FROM date) AS year,
    ROUND(AVG(close), 2) AS avg_close,
    ROUND(
        AVG(close) - LAG(ROUND(AVG(close), 2)) OVER (
            PARTITION BY name ORDER BY EXTRACT(YEAR FROM date)
        ), 2
    ) AS yoy_change
FROM stocks_clean
GROUP BY name, EXTRACT(YEAR FROM date)
ORDER BY name, year;
