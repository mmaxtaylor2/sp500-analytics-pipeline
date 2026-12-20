-- ============================================================
-- S&P 500 Financial Analytics Pipeline
-- 03_data_cleaning.sql — 5-step validation and cleaning pipeline
-- ============================================================
-- Step 1: Check for NULL values across all 7 columns
-- Step 2: Detect duplicate rows across ticker and date
-- Step 3: Validate price logic (high >= low, open/close inside the high-low range, prices > 0)
-- Step 4: Standardize ticker formatting
-- Step 5: Create stocks_clean with daily_return calculated
-- ============================================================

-- Step 1: NULL check across all columns
SELECT
    COUNT(*) FILTER (WHERE date IS NULL)   AS null_date,
    COUNT(*) FILTER (WHERE open IS NULL)   AS null_open,
    COUNT(*) FILTER (WHERE high IS NULL)   AS null_high,
    COUNT(*) FILTER (WHERE low IS NULL)    AS null_low,
    COUNT(*) FILTER (WHERE close IS NULL)  AS null_close,
    COUNT(*) FILTER (WHERE volume IS NULL) AS null_volume,
    COUNT(*) FILTER (WHERE name IS NULL)   AS null_name
FROM stocks_raw;

-- Step 2: Duplicate detection (same ticker and date)
SELECT name, date, COUNT(*) AS occurrences
FROM stocks_raw
GROUP BY name, date
HAVING COUNT(*) > 1
ORDER BY occurrences DESC
LIMIT 20;

-- Step 3: Price logic violations (high < low, open/close outside the
-- high-low range, or non-positive prices). On the Kaggle file this finds
-- 11 bad ticks, e.g. LNT 2016-05-19 closing at 17.87 with a 35.09 low
SELECT COUNT(*) AS price_violations
FROM stocks_raw
WHERE high < low
   OR open NOT BETWEEN low AND high
   OR close NOT BETWEEN low AND high
   OR close <= 0
   OR open <= 0;

-- Step 4: Ticker formatting check (should be uppercase, no whitespace)
SELECT COUNT(*) AS format_issues
FROM stocks_raw
WHERE name != UPPER(TRIM(name));

-- Step 5: Create cleaned table with daily_return
-- Removes NULLs, duplicates, and price violations (including bad ticks
-- where open or close sits outside the day's high-low range)
-- Adds daily_return as (close - prior close) / prior close
CREATE TABLE IF NOT EXISTS stocks_clean AS
WITH deduped AS (
    SELECT DISTINCT ON (name, date) *
    FROM stocks_raw
    WHERE close > 0
      AND high >= low
      AND open BETWEEN low AND high
      AND close BETWEEN low AND high
      AND open > 0
      AND date IS NOT NULL
      AND name IS NOT NULL
    ORDER BY name, date
),
with_return AS (
    SELECT
        date,
        open,
        high,
        low,
        close,
        volume,
        name,
        ROUND(
            (close - LAG(close) OVER (PARTITION BY name ORDER BY date))
            / NULLIF(LAG(close) OVER (PARTITION BY name ORDER BY date), 0),
        4) AS daily_return
    FROM deduped
)
SELECT * FROM with_return;

-- Confirm final row count
SELECT COUNT(*) AS cleaned_rows FROM stocks_clean;
