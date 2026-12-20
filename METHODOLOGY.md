# S&P 500 Financial Analytics Pipeline: Methodology

The full write-up behind the [README](README.md): framework, assumptions, outputs and screenshots.

## Project Structure

| File | Description |
|------|-------------|
| `01_schema.sql` | Table and schema creation — `stocks_raw` and `sectors` |
| `02_load_data.sql` | CSV data loading via `COPY` command |
| `03_data_cleaning.sql` | 5-step validation and cleaning pipeline |
| `04_analysis_queries.sql` | 10 analytical queries including window functions and JOINs |
| `05_view_and_procedure.sql` | Reporting VIEW and parameterized stored procedure |
| `06_data_quality_checks.sql` | 12 automated data quality checks, an audit log table and a publish gate |
| `07_powerbi_exports.sql` | Star schema views and CSV export for Power BI (skips export if the DQ gate fails) |
| `powerbi/measures.dax` | Date table and 25 DAX measures (returns, risk, ranking, data quality) |
| `powerbi/BUILD_GUIDE.md` | Data model, relationships and 3-page dashboard layout |

---

## Dataset

- **Source:** [S&P 500 Stock Data — Kaggle (Cam Nugent)](https://www.kaggle.com/datasets/camnugent/sandp500)
- **Price data:** 619,040 rows · 505 tickers · 1,259 trading days · 7 columns
- **Sector data:** 505 company classifications across 11 sectors and multiple industries

---

## What's Covered

### Schema Design
Normalized relational schema across two linked tables with primary key constraints, defined table relationships, and referential integrity between `stocks_clean` and `sectors`.

### Data Cleaning Pipeline (5 steps)
1. NULL check across all 7 columns
2. Duplicate detection by ticker and date
3. Price logic validation (high ≥ low, open and close inside the high-low range, prices > 0)
4. Ticker formatting standardization
5. Creation of `stocks_clean` with `daily_return` calculated via LAG window function

### Analytical Queries (10 queries)
- **Day-over-day returns** using `LAG` window function partitioned by ticker
- **30-day rolling average** close price using `ROWS BETWEEN 29 PRECEDING AND CURRENT ROW`
- **Sector ranking** using `RANK()` partitioned by sector — benchmarks each stock against 60+ peers
- **Monthly sector aggregations** — 619,040 rows collapsed into 61 monthly KPI summaries per sector
- **Volatility analysis** using `STDDEV` of daily returns across all 11 sectors
- **Cumulative return** using running `SUM` window function
- **Year-over-year comparison** using `LAG` on annual averages
- **Multi-table JOIN** — LEFT JOIN merging 619,040 price records with 505 sector classifications

### Data Quality Layer
`06_data_quality_checks.sql` turns the one-time cleaning checks into a control that runs on every load:

| Check | What it catches | Severity |
|---|---|---|
| DQ01 | Rows dropped between raw and clean tables | Warn |
| DQ02 | NULLs in required fields | Warn |
| DQ03 | Duplicate ticker-date keys | Block |
| DQ04 | Open or close outside the day's high-low range | Block |
| DQ05 | Zero or negative price or volume | Block |
| DQ06 | Daily moves above ±40% (splits, bad ticks) | Warn |
| DQ07 | Tickers with incomplete history | Warn |
| DQ08 | Stale prices (same close 5+ days running) | Warn |
| DQ09 | Tickers with no sector mapping | Block |
| DQ10 | Blank sector names | Block |
| DQ11 | Prices dated on a weekend | Block |
| DQ12 | Stored daily return doesn't match a fresh recalculation | Block |

- Every run is written to `dq_check_log`, so there's an audit trail.
- `dq_publish_gate` returns `ok_to_publish = false` if any **Block** check fails, and the Power BI export refuses to run.
- **Caught real bad data:** on the full Kaggle file, the first run failed DQ04 and the gate blocked the export. 11 rows had an open or close outside the day's high-low range, such as LNT on 2016-05-19 (close $17.87, low $35.09) and SPG on 2014-05-28 (close $165.42, low $174.50). Step 3 of the cleaning now removes these rows, and the second run passed every blocking check (619,017 clean rows). The Data Quality page shows both runs.
- **Tested** against a synthetic 20-ticker dataset with 6 planted defects (a duplicate, a NULL, an open above the high, a 79% spike, a 7-day stale price, an unmapped ticker). Each one was caught, and the gate blocked the export until the blocking defects were fixed.

### Power BI Dashboard
`powerbi/SP500 Dashboard.pbix` is the finished dashboard. The same report is also saved as a Power BI project (`.pbip`), so the model and every measure can be read as text and tracked in Git.
- **Star schema:** `fact_prices` (one row per ticker per day) → `dim_ticker` and a `Date` table.
- **26 DAX measures:** equal-weighted period return, annualized return and volatility, return-to-risk, sector and in-sector ranks, dollar volume, and data quality status.
- **3 pages:**
  1. **Market Overview:** sector returns and a risk/return scatter.
  2. **Sector Drill-Down:** ticker table and a monthly heatmap.
  3. **Data Quality:** publish status, check results and failure trend.

![Sector Drill-Down](powerbi/screenshots/2_sector_drilldown.png)

![Data Quality](powerbi/screenshots/3_data_quality.png)

### Reporting Layer
- **`sector_performance_report` VIEW** — consolidates all data into 11 sector × 61 month summaries, structured as a direct feed for Power BI or Tableau with real-time refresh capability
- **`generate_monthly_report` stored procedure** — parameterized plpgsql procedure accepting a date input, converting ad-hoc monthly queries into a schedulable, repeatable reporting process across all 60 monthly periods

---

## How to Run

1. Install PostgreSQL and create a database:
```sql
CREATE DATABASE financial_practice;
```

2. Download the dataset from Kaggle and update file paths in `02_load_data.sql`

3. Run scripts in order:
```bash
psql -d financial_practice -f 01_schema.sql
psql -d financial_practice -f 02_load_data.sql
psql -d financial_practice -f 03_data_cleaning.sql
psql -d financial_practice -f 04_analysis_queries.sql
psql -d financial_practice -f 05_view_and_procedure.sql
psql -d financial_practice -f 06_data_quality_checks.sql
psql -d financial_practice -f 07_powerbi_exports.sql
```

4. Build the Power BI dashboard from the exported CSVs: see [`powerbi/BUILD_GUIDE.md`](powerbi/BUILD_GUIDE.md)

5. Call the monthly report procedure:
```sql
CALL generate_monthly_report('2018-01-01');
```

---

## Skills Demonstrated
`PostgreSQL` · `Window Functions` · `Stored Procedures (plpgsql)` · `CTEs` · `Relational Schema Design` · `Data Cleaning` · `Multi-Table JOINs` · `Aggregations` · `Views` · `Performance Analytics` · `Data Quality Controls` · `Power BI` · `DAX` · `Star Schema Modeling`
