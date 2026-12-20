# S&P 500 Financial Analytics Pipeline

**Skills:** PostgreSQL (SQL, window functions, plpgsql) · Power BI (DAX) · data quality checks · star schema

**Keywords:** ETL pipeline · Data quality · SQL · Data modeling · Business intelligence

I built a PostgreSQL pipeline on 619,040 rows of S&P 500 daily prices (505 companies, 11 sectors, 2013-2018). It loads and cleans the data, runs 12 data quality checks before anything gets published, and exports a star schema to Power BI.

![Power BI Market Overview: sector returns, risk vs. return, monthly trend](powerbi/screenshots/1_market_overview.png)

**What I found**
- Information Technology stocks gained 175% on average from 2013 to 2018. Energy fell 6% while carrying the most risk (35% annualized volatility).
- Across all 505 stocks: 14.6% annualized return and 25.4% annualized volatility.
- The data quality checks caught real bad data. The first run on the Kaggle file was blocked: 11 rows had an open or close outside the day's high-low range (for example, LNT closing at $17.87 on a day its low was $35.09). The cleaning step now removes them, and the second run passed every blocking check (2 warnings remain: late index adds and a few stale prices).

## What's in it

- **Cleaning and analysis:** window functions (`LAG`, `RANK`, rolling averages), sector volatility, cumulative and year-over-year returns, multi-table joins
- **Data quality gate:** 12 checks (duplicates, broken OHLC prices, stale feeds, unmapped tickers, return recalculation) logged on every run. A failed blocking check stops the export
- **Tested:** a synthetic dataset with 6 planted errors. All 6 were caught
- **Reporting layer:** a sector-by-month VIEW and a parameterized stored procedure for monthly reports
- **Power BI dashboard:** star schema, 26 DAX measures and 3 pages, including a data quality page. Ready-made `.pbix` and Power BI project files are in [`powerbi/`](powerbi/)

## How to Run

1. Create a database: `CREATE DATABASE financial_practice;`
2. Download the [Kaggle dataset](https://www.kaggle.com/datasets/camnugent/sandp500) and set the file paths in `02_load_data.sql`
3. Run the scripts in order:

```bash
for f in 0*.sql; do psql -d financial_practice -f "$f"; done
```

4. Open `powerbi/SP500 Dashboard.pbix` in Power BI Desktop, or rebuild it with [`powerbi/BUILD_GUIDE.md`](powerbi/BUILD_GUIDE.md)

## Files

| File | What it does |
|---|---|
| `01_schema.sql`, `02_load_data.sql` | Schema and data load |
| `03_data_cleaning.sql` | 5-step cleaning, creates `stocks_clean` with daily returns |
| `04_analysis_queries.sql` | 10 analytical queries |
| `05_view_and_procedure.sql` | Reporting VIEW and monthly report procedure |
| `06_data_quality_checks.sql` | 12 checks, audit log and publish gate |
| `07_powerbi_exports.sql` | Star schema views and CSV export |
| `powerbi/` | Dashboard (`.pbix` and Power BI project), DAX measures, screenshots and build guide |

Full detail on every query and check: [METHODOLOGY.md](METHODOLOGY.md)

## Pipeline

```mermaid
flowchart LR
    A["Kaggle CSVs"] -->|COPY| B["stocks_raw<br/>619K rows"]
    B --> D{"Cleaning"}
    D --> E["stocks_clean<br/>+ daily returns"]
    E --> F["10 analytical queries"]
    E --> Q{"12 data quality checks"}
    Q -->|pass| X["Star schema export"]
    Q -->|fail| S["Stop: fix data"]
    X --> I["Power BI dashboard"]
```
