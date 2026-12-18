# S&P 500 Financial Analytics Pipeline

PostgreSQL pipeline on 619,040 rows of S&P 500 daily prices (505 companies, 11 sectors, 2013–2018). It loads, cleans and analyzes the data, runs 12 automated data quality checks, and exports a star schema to Power BI.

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

## Highlights

- **Cleaning and analysis:** window functions (`LAG`, `RANK`, rolling averages), sector volatility, cumulative and year-over-year returns, multi-table joins
- **Data quality gate:** 12 checks (duplicates, broken OHLC prices, stale feeds, unmapped tickers, return recalculation) logged on every run. A failed blocking check stops the export
- **Tested:** a synthetic dataset with 6 planted errors. All 6 were caught
- **Reporting layer:** a sector-by-month VIEW and a parameterized stored procedure for monthly reports
- **Power BI kit:** star schema, 25 DAX measures and a 3-page layout, including a data quality page

## How to Run

1. Create a database: `CREATE DATABASE financial_practice;`
2. Download the [Kaggle dataset](https://www.kaggle.com/datasets/camnugent/sandp500) and set the file paths in `02_load_data.sql`
3. Run the scripts in order:

```bash
for f in 0*.sql; do psql -d financial_practice -f "$f"; done
```

4. Build the dashboard with [`powerbi/BUILD_GUIDE.md`](powerbi/BUILD_GUIDE.md)

## Files

| File | What it does |
|---|---|
| `01`–`02` | Schema and data load |
| `03_data_cleaning.sql` | 5-step cleaning, creates `stocks_clean` with daily returns |
| `04_analysis_queries.sql` | 10 analytical queries |
| `05_view_and_procedure.sql` | Reporting VIEW and monthly report procedure |
| `06_data_quality_checks.sql` | 12 checks, audit log and publish gate |
| `07_powerbi_exports.sql` | Star schema views and CSV export |
| `powerbi/` | DAX measures and build guide |

Full detail on every query and check: [METHODOLOGY.md](METHODOLOGY.md)

**Skills:** PostgreSQL · window functions · plpgsql · data quality controls · star schema modeling · Power BI · DAX
