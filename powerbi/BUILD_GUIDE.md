# Power BI Build Guide

This guide covers building the dashboard on top of the SQL pipeline. It runs Power BI Desktop in a Windows VM (Parallels on a Mac) and reads the CSVs that `07_powerbi_exports.sql` writes.

**Time:** about 1.5 to 2 hours the first time.

## Shortcut: open the finished dashboard

- **`SP500 Dashboard.pbix`** opens with the data already loaded.
- **`SP500 Dashboard.pbip`** is the same report as a Power BI project. To refresh it, run the export (Step 1), then in Power BI go to **Transform data > Edit parameters** and set `DataFolder` to the full path of your `powerbi/data/` folder, ending in a backslash.

The steps below rebuild it from scratch.

---

## Step 1: Export the data (Mac side)

Run the full pipeline, then the data quality checks, then the export:

```bash
psql -d financial_practice -f 03_data_cleaning.sql
psql -d financial_practice -f 05_view_and_procedure.sql
psql -d financial_practice -f 06_data_quality_checks.sql
psql -d financial_practice -f 07_powerbi_exports.sql
```

You should see `DQ gate passed: exporting`. If you see `DQ gate FAILED`, run `SELECT * FROM dq_latest_run WHERE status = 'FAIL';` and fix the blocking checks first.

This creates `powerbi/data/` with four files:

| File | Rows (full dataset) | Role in the model |
|---|---|---|
| `fact_prices.csv` | ~619K | Fact table: one row per ticker per day |
| `dim_ticker.csv` | 505 | Dimension: ticker to sector and industry |
| `sector_monthly.csv` | ~670 | Pre-aggregated sector by month |
| `dq_checks.csv` | 12 per run | Data quality log |

## Step 2: Load into Power BI (Windows side)

Parallels shares your Mac home folder, so you don't need to copy anything.

1. Open Power BI Desktop, then **Get data > Text/CSV**.
2. Browse to `\\Mac\Home\...\sp500-analytics-pipeline\powerbi\data\` and load each of the 4 files.
3. In Power Query (**Transform data**), check these types, then **Close & Apply**:
   - `fact_prices`: `date` = Date, `daily_return` = Decimal, `volume` = Whole number
   - `sector_monthly`: `month` = Date
   - `dq_checks`: `run_at` = Date/Time

**Tip:** if `\\Mac\Home` doesn't show up, go to Parallels **Settings > Options > Sharing** and turn on "Share Mac folders with Windows".

## Step 3: Build the model

1. Create the `Date` table and all 26 measures from [`measures.dax`](measures.dax). Put the measures in an empty `_Measures` table.
2. In **Model view**, set up these relationships (single direction, one to many):

```
dim_ticker[ticker]  1 ──< *  fact_prices[ticker]
Date[Date]          1 ──< *  fact_prices[date]
```

3. Leave `sector_monthly` and `dq_checks` unrelated. They feed their own visuals.
4. Hide the foreign key columns (`fact_prices[ticker]`, `fact_prices[date]`) so slicers use the dimension tables.

## Step 4: Build the pages

### Page 1: Market Overview
| Position | Visual | Fields |
|---|---|---|
| Top row | 4 cards | `Tickers`, `Trading Days`, `Annualized Return`, `Annualized Volatility` |
| Left slicers | Date range slider, Sector dropdown | `Date[Date]`, `dim_ticker[sector]` |
| Middle left | Clustered bar | Axis `dim_ticker[sector]`, value `Period Return (Equal Weight)`, sorted descending |
| Middle right | Scatter | Details `dim_ticker[sector]`, X `Annualized Volatility`, Y `Annualized Return` |
| Bottom | Line chart | X `Date[Year-Month]`, Y `Avg Daily Return`, legend `dim_ticker[sector]` (limit to 3–4 sectors with the slicer) |

### Page 2: Sector Drill-Down
| Position | Visual | Fields |
|---|---|---|
| Top | Sector slicer (single select) | `dim_ticker[sector]` |
| Left | Table | `dim_ticker[ticker]`, `Ticker Period Return`, `Annualized Volatility`, `Up Day %`, `Avg Dollar Volume`, `Ticker Rank in Sector` |
| Right | Line chart | X `fact_prices[date]`, Y `close`, filtered to one ticker by clicking a table row |
| Bottom | Matrix heatmap | Rows `sector_monthly[sector]`, columns `sector_monthly[month]` (by year), values `avg_daily_return` with background color scale |

### Page 3: Data Quality
| Position | Visual | Fields |
|---|---|---|
| Top row | 4 cards | `Publish Status` (color from `Publish Status Color`), `Blocking Failures`, `Warnings`, `Checks Passed %` |
| Middle | Table | `dq_checks` columns: check_id, check_name, severity, failed_rows, threshold, status, detail. Filter to the latest run (Top N 1 by `run_id`). Conditional-format `status`: FAIL red, PASS green |
| Bottom | Line chart | X `run_id`, Y count of `status` = FAIL, legend `severity` (trend across runs) |

**Why page 3 matters:** it answers the question "can I trust these numbers?" before anyone reads pages 1 and 2. Most junior dashboards skip this.

## Step 5: Finish

- **Theme:** View > Themes > pick a light theme, then keep sector colors fixed (Format > Data colors) so a sector keeps the same color on every page.
- **Titles:** write each title as the takeaway, e.g. "Tech led returns with mid-pack volatility", not "Return by Sector".
- **Save** as `powerbi/sp500_dashboard.pbix`.
- **Export** File > Export > PDF, and screenshot each page into `powerbi/screenshots/` so people can see it on GitHub without Power BI.

## Refresh workflow

To refresh after new data comes in:

1. Load the new rows.
2. Re-run 03 → 06 → 07 on the Mac.
3. Click **Refresh** in Power BI.

The DQ gate stops a bad load from ever reaching the dashboard, and the Data Quality page keeps a history of every run.
