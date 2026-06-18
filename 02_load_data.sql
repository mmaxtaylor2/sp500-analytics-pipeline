-- ============================================================
-- S&P 500 Financial Analytics Pipeline
-- 02_load_data.sql — Load CSV data into raw tables
-- ============================================================
-- Loads all_stocks_5yr.csv and Sector_Summary.csv into
-- the stocks_raw and sectors tables respectively.
--
-- Update the file paths below to match your local directory.
-- ============================================================

-- Load raw stock price data (619,040 rows)
COPY stocks_raw (date, open, high, low, close, volume, name)
FROM '/Users/max/Downloads/archive/all_stocks_5yr.csv'
DELIMITER ','
CSV HEADER;

-- Load sector and industry classifications (505 tickers)
COPY sectors (ticker, sector, industry)
FROM '/Users/max/Downloads/archive/Sector_Summary.csv'
DELIMITER ','
CSV HEADER;

-- Verify row counts
SELECT 'stocks_raw' AS table_name, COUNT(*) AS row_count FROM stocks_raw
UNION ALL
SELECT 'sectors', COUNT(*) FROM sectors;
