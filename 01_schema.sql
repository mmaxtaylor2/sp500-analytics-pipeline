-- ============================================================
-- S&P 500 Financial Analytics Pipeline
-- 01_schema.sql — Table and schema creation
-- ============================================================
-- Creates the two core tables:
--   stocks_raw     : raw imported price data (619,040 rows)
--   sectors        : company sector and industry classifications (505 tickers)
-- ============================================================

-- Raw stock price data
CREATE TABLE IF NOT EXISTS stocks_raw (
    date    DATE,
    open    NUMERIC(10, 2),
    high    NUMERIC(10, 2),
    low     NUMERIC(10, 2),
    close   NUMERIC(10, 2),
    volume  BIGINT,
    name    VARCHAR(10)
);

-- Company sector and industry classifications
CREATE TABLE IF NOT EXISTS sectors (
    ticker    VARCHAR(10) PRIMARY KEY,
    sector    VARCHAR(50),
    industry  VARCHAR(100)
);
