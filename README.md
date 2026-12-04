# Hiring Market Tracker

A hiring benchmark for talent acquisition and workforce planning teams. It answers three questions about a set of competing companies: where they are hiring, which functions are growing, and how long their roles stay open.

Companies publish every open role on public ATS job boards, but a board only shows what is open today. This project takes a full snapshot of 34 companies' Greenhouse, Ashby and Workday career sites every day, loads the raw JSON into BigQuery, and uses dbt to track each posting from the day it appears to the day it closes. A scheduled job on my Mac pulls the boards daily and hands off to GitHub Actions, which builds, tests and republishes the dashboard. There, any company can be compared with its industry group, and a "What changed this week" section explains the latest week in plain sentences.

**Dashboard:** https://raghav-aggarwal-20.github.io/hiring-market-tracker/ (rebuilt after each daily run)

![Dashboard](docs/img/dashboard.png)

## Skills used

| Area | What this project uses |
|---|---|
| SQL | BigQuery Standard SQL: CTEs, window functions, JSON parsing, partition pruning |
| Data modeling | dbt Core: staging, intermediate and mart layers; fact and dimension tables; seeds; Jinja macros |
| Data quality | 96 dbt tests (generic, custom, one unit test), source freshness, extraction-completeness, anomaly and reconciliation checks |
| Cloud (GCP) | BigQuery (partitioning, clustering, load jobs), least-privilege service account, Workload Identity Federation (no stored keys), query cost caps |
| Python | REST API extraction with retries and run logging, BigQuery client, unittest with mocked API responses |
| Orchestration and CI/CD | macOS launchd for the daily extract, GitHub Actions for tests, dbt and the GitHub Pages deploy |
| BI and visualization | Looker Studio (Google Data Studio), Plotly dashboard built from tested report tables |
| Recruiting data | Greenhouse, Ashby and Workday career-site APIs, requisition IDs, posting lifecycle, a Harvest-schema recruiting funnel (stage conversion, time to fill, source) |

## What it shows (snapshot of 2026-12-04)

- 7,148 open postings across 34 companies in four industry groups: data and AI, dev tools and observability, HR tech and analytics, fintech and consumer. 177 are data and analytics roles (analyst, analytics engineer, data scientist, data engineer, BI).
- Median posting age is 38 days. Sigma Computing's median is 177 days.
- Of the 4,262 postings that state a workplace, 40% are remote. 40% of postings don't state one at all; PayPal, Elastic, Culture Amp and Greenhouse never do.

## First month (2026-11-03 to 2026-12-04)

31 daily snapshots. 10,626 distinct postings seen, 3,478 of them closed.

- **Steady totals, uneven groups.** The 30 companies tracked since day one went from 5,409 to 5,491 open postings (+1.5%). HR tech and analytics fell 9% (381 to 347) while data and AI grew 6% (1,977 to 2,089).
- **Mastercard pulled 386 postings in three weeks.** It went from 858 on 2026-11-13 to 472 on 2026-12-04 (−45%), with more closures than openings on most days, including 126 on 2026-11-30. The other Workday companies moved the other way: PayPal 330 to 413, CrowdStrike 376 to 424.
- **Biggest movers since day one:** Cloudflare (467 to 537) and MongoDB (360 to 428) grew most; Elastic (413 to 362) and Anthropic (679 to 654) shrank most.
- **New postings that close, close fast.** 3,292 postings opened after each company's first tracked day. 611 have closed so far, with a median of 7 days listed. Postings still open are left out, so this skews short and will lengthen as the history grows.

## What changed this week (2026-11-27 to 2026-12-04)

The dashboard writes this section from the data every day. Each company is compared with its own latest snapshot a week earlier, so a company whose extract failed on the base day still counts.

- **The net change hides the churn.** Open postings fell 202 (−2.7%), from 7,350 to 7,148. Underneath, 864 postings went up and 1,066 came down: 15% of last week's postings were replaced or removed in seven days.
- **One company drove most of the drop.** Mastercard fell 210 (682 to 472), more than the whole net decline. CrowdStrike (+48) and PayPal (+32) grew the most.
- **More companies shrank than grew:** 11 grew, 22 shrank, 1 held steady.
- **By function, engineering moved most:** 2,462 to 2,413 (−49).
- Dec 2 had no extract. Postings that closed that day are counted on Dec 3, so the weekly totals still hold.

One week is a noisy window (this one starts the day after Thanksgiving), so these are signals to check, not trends.

## Workday companies (added 2026-11-13)

Workday, CrowdStrike, PayPal and Mastercard post through Workday career sites. Their first snapshot added 1,925 open postings.

- Mastercard joined with the largest board of all 34 companies (858 postings) and has cut it to 472 since. PayPal now has the most data and analytics roles (40, 10% of its postings).
- Their median posting age is 21 days, against 50 for the original 30. Workday's `startDate` can reset when a role is reposted, so read it as days since last posted.
- PayPal never states remote, hybrid or onsite; Workday does on every posting.
- They are left out of the day-by-day trend until they have their own history, so their arrival doesn't read as hiring growth.

## Recruiting funnel (Harvest schema, synthetic data)

Applications, interview stages and offers live in Greenhouse's Harvest API, which needs the company's own API key. To build and test those models anyway, `extract/harvest_synthetic.py` generates Harvest v1 objects for Fivetran's real requisitions and loads them to `raw.harvest_*` the way a real extractor would. **The requisitions and their open and close dates are real; every application, stage move and offer is invented.** Swapping the generator for a Harvest client would leave the dbt models unchanged.

- `dim_requisition`: one row per requisition, keyed on the job board's `internal_job_id`, which is Harvest's `jobs.id`.
- `fct_applications` and `fct_requisition_funnel`: how far each application got, and the pass-through rate at each stage. Harvest stores only the current stage, and a rejected application stays on the stage where it was rejected, so the current stage doubles as the furthest stage reached.
- `fct_time_to_fill`: real publish date to synthetic accepted offer. 17 of the 25 closed requisitions are filled in the synthetic data, with a median of 36 days.
- Tests check that no requisition has two hires, every hire has an accepted offer, and every application joins to a real requisition.

The rates behind the synthetic data are mine (for example, referrals pass the first screen at about twice the base rate), so these tables show that the models work, not anything about Fivetran's hiring.

## Notes from building it

- **A posting coming down is not a hire.** "Closed" means it disappeared from the board. It could have been filled, paused or cancelled, and nothing here measures hires.
- **A failed load must never look like closures.** A posting closes only on a later day when its company's extract succeeded. Otherwise one bad API call would look like a hiring freeze.
- **Day one is a baseline.** Every posting is "new" in the first snapshot, so new-posting counts start on day two.
- **Missing data is a finding.** 40% of postings don't say whether they are remote, hybrid or onsite (2026-12-04). Remote share is calculated only on postings that state it, and the gap is reported as its own metric.
- **The source systems contradict themselves.** Ashby's `isRemote` and `workplaceType` can disagree (Notion lists roles as remote and hybrid at once), so `workplaceType` wins. Ashby also returns unlisted postings (41 on 2026-11-09), which are excluded.
- **A posting is not a requisition.** Fivetran's 227 postings since 2026-11-03 belong to 142 requisitions; 35 requisitions are posted 2 to 8 times, usually once per location. Counting postings overstates openings, so the funnel is keyed on the requisition. The free-text `requisition_id` can't be trusted on its own either: Airbnb fills it with placeholders ("ONE" is shared by 249 unrelated jobs, "MULTI" by 34) and Grafana Labs uses "99999", so a value shared by three or more distinct jobs is treated as missing.
- **Departments don't line up across companies.** Function comes from a classification seed on department and title, tested against hand-labeled cases.
- **Workday hides the useful fields.** Its search list has titles and location text only. Posting date, requisition ID, country and remote type come from a per-posting detail call, so the extractor makes that call once, on a posting's first sighting, and dbt carries the fields forward. Only the first search page reports the real total (later pages say 0), and a listing that comes back short fails the company for the day rather than closing postings that were just missed.
- **Make the numbers reconcile, then test it.** Open postings should move by exactly new minus closed. They didn't on 202 of 830 company-days, for two reasons. Workday's detail call returned its own internal ID, which overwrote the posting's URL path whenever that call succeeded, so one posting showed up under two IDs and was counted as both closed and reopened (68 CrowdStrike postings on 2026-11-27). And a posting that dropped off a listing for a day lowered the open count without any close. Postings are now keyed on the URL path in every row, a briefly missing posting counts as open until it really closes, and a dbt test fails the build if the identity breaks again.
- **Same-day numbers drift.** The scheduled run starts hours late, and each run overwrites that day's data, so a re-run changes the day's counts. README numbers always name their snapshot date.

## Architecture

```
Greenhouse Job Board API ─┐
Ashby Posting API ────────┼─ extract/ (Python) ── raw.job_postings      (JSON payload, partitioned by snapshot_date)
Workday career sites ─────┘                    └─ raw.extract_runs      (one row per company per run: status, count, error)
harvest_synthetic.py (SYNTHETIC, run once) ───────── raw.harvest_applications, harvest_job_stages, harvest_offers
                                                          │
                                                   dbt (analytics dataset)
          staging (views)        stg_greenhouse__postings, stg_ashby__postings, stg_workday__postings, stg_extract_runs,
                                 stg_harvest__applications, stg_harvest__job_stages, stg_harvest__offers
          intermediate (views)   unioned, classified, posting lifecycle, company extract days
          marts (tables)         dim_company, dim_posting, fct_company_daily, fct_postings_current,
                                 dim_requisition, fct_applications, fct_requisition_funnel, fct_time_to_fill
          reporting (tables)     rpt_postings_current, rpt_company_summary, rpt_company_daily, rpt_pipeline_health
                                                          │
                              ┌───────────────────────────┴──────────────────────────┐
                    dashboard/build.py → GitHub Pages                     Google Data Studio report
```

| Layer | Tooling |
|---|---|
| Extract and load | Python 3.12, `requests` with retries, BigQuery load jobs. Each day's partition is overwritten, so re-running a day is safe. |
| Warehouse | BigQuery. Raw table partitioned by `snapshot_date`, clustered by `company_slug`, payload kept as `JSON`. |
| Transform and test | dbt Core 1.12 and dbt-bigquery: 23 models, 3 seeds, 96 tests including one unit test; 8 Python unit tests on the extractor |
| Orchestration | macOS launchd runs the extract at 11:00, with backups at 14:00 and 17:00 that only run if an earlier run missed a company, then triggers GitHub Actions for tests, dbt and deploy. A nightly Actions cron rebuilds as a watchdog, and source freshness fails the build if no extract lands for 48 hours. |
| Auth | Service account `hmt-pipeline` with BigQuery Job User on the project and Data Editor on the `raw` and `analytics` datasets only. GitHub Actions reaches it through Workload Identity Federation: no stored key, credentials expire after an hour, and only this repository can use it. |
| Dashboards | Static Plotly page built from the `rpt_` tables, plus a Google Data Studio (formerly Looker Studio) report |
| Cost guard | Every dbt and dashboard query is capped at 1 GB billed |

## How a posting is tracked

The job-board APIs only return what is open right now, so history comes from storing a full snapshot every day.

- **Key:** `ats | company_slug | posting_id`.
- **First seen / last seen:** the first and last snapshot that contained the posting.
- **Closed:** the first day the company was extracted successfully and the posting was missing. If a company's API call fails, its postings stay open, so an outage never looks like a hiring freeze.
- **Posting age:** days since the ATS publish date (`first_published` on Greenhouse, `publishedAt` on Ashby). This is available for every posting on day one, before any history exists.

Classification is rule-based and lives in seeds and macros, so it can be reviewed and tested:

- **Data role:** title phrases such as "data analyst" or "analytics engineer", split into six families. Business analyst titles are tagged but not counted. Full definitions: [`docs/metric_definitions.md`](docs/metric_definitions.md).
- **Function:** prioritized regex rules in `function_rules.csv`, applied to the title first and then to the department. 3.8% of postings end up as "other".
- **Workplace:** the ATS field if present, otherwise the location text, otherwise "not stated".
- **Usable pay:** USD, annual, between $20K and $2M, min ≤ max, and not a sales on-target-earnings range.

## Data quality

| Check | Severity | Catches |
|---|---|---|
| No active company failed its extract three days running | error | a board token that broke or an API that changed |
| Open postings change by exactly new minus closed | error | posting IDs that drift, or a lifecycle bug |
| Open postings fell by more than half since the last good day (boards with 10+ postings) | warn | a silent partial extract |
| More than 25% of postings classified "other" | warn | rules drifting as titles change |
| 24 hand-labeled tricky titles still classify correctly | error | regressions in the regex rules |
| Source freshness on `raw.job_postings` | warn at 30h, error at 48h | the daily run not happening |
| Unit test: a posting closes only after a successful extract | error | the lifecycle logic |

I tested these by breaking them on purpose. In throwaway datasets I broke one board token and inflated another company's history. The completeness test failed and named the company, its postings stayed open, and the drop test warned. That run also exposed a bug in my own setup: the completeness test read the `companies` seed, so when it failed, dbt skipped the downstream dashboard tables for every company. It now reads only `fct_company_daily`, which has nothing downstream of it.

## Limitations

- **Job-board API, not Harvest.** These public APIs cover postings only. Applications, candidates, stages, and offers need Greenhouse's authenticated Harvest API, which takes a company's own API key. The funnel models run on synthetic Harvest-shaped data for one company (see above); [`docs/harvest_extension.md`](docs/harvest_extension.md) covers what a real Harvest connection would add: auth, incremental loads and candidate-data governance. The synthetic data is generated once, so requisitions that close after 2026-11-13 show as closed without a hire.
- **Workday coverage is new and small.** Four Workday companies (Workday, CrowdStrike, PayPal, Mastercard) joined on 2026-11-13, so their lifecycle history starts then. The career-site endpoint is the one Workday's own job pages use, not a documented API, so it could change without notice. Since 2026-11-16 these boards answer GitHub's runners with 429 (too many requests) while answering a home connection normally, which is why the extract moved off GitHub Actions. Nov 16 and 17 are missing for these four companies. On 2026-11-28 the boards also started refusing the `requests` library's default TLS settings; the extractor now uses Python's standard ones, and Nov 28 is missing for these four companies too.
- **The extract runs on a personal Mac.** Workday refuses cloud runner IP addresses, so the extract runs from a home connection under launchd. If the Mac is asleep or offline at all three run times, the day is lost: 2026-12-02 is missing for every company. Failed and missing days never count as closures, a posting that closed during a gap is counted on the next successful day, and source freshness fails the GitHub build after 48 hours without data. An always-on machine at home would close this gap.
- **Reposted roles.** A posting that is taken down and republished under a new ID counts as a close plus a new open.
- **Reopened postings.** If the same ID disappears and comes back, it is treated as one continuous posting and counted as open on the missing days; `days_seen` shows the gap.
- **Inactive companies.** Setting `is_active = false` in the seed removes a company from current reporting without closing its postings.
- **Short history.** One month covers Thanksgiving and the start of year-end planning, with no earlier year to compare against, so changes can't be separated from seasonality yet. Time to close is only measurable for postings opened after tracking began, and posting age comes from the ATS publish date, which resets if a company reposts.

## Run it yourself

```bash
uv venv --python 3.12 && source .venv/bin/activate
pip install -r requirements.txt
gcloud auth application-default login          # or set GOOGLE_APPLICATION_CREDENTIALS
python -m extract                              # pull today's postings into raw
python -m extract.harvest_synthetic            # once, after a first dbt build: synthetic Harvest data
dbt deps --project-dir dbt --profiles-dir dbt
dbt build --project-dir dbt --profiles-dir dbt
python -m dashboard.build                      # writes dashboard/site/index.html
```

To schedule it on a Mac, clone the repo outside `~/Documents` (macOS blocks launchd jobs from reading it), create its `.venv`, and install the launchd job with the one-liner at the top of `scripts/com.hiringmarkettracker.daily.plist`; it runs `scripts/daily_local.sh` at 11:00 local time with 14:00 and 17:00 backups that only run if an earlier run missed a company. launchd catches up once on wake if the Mac was asleep, and the script waits up to 10 minutes for the network first.

Settings come from environment variables with defaults: `GCP_PROJECT_ID` (hiring-market-tracker), `RAW_DATASET` (raw), `DBT_DATASET` (analytics). Companies are listed in `dbt/seeds/companies.csv`.

## Repository layout

```
extract/            API clients, BigQuery loader, run log
dbt/                models, seeds, macros, singular tests
dashboard/          build.py + template.html (static Plotly page)
docs/               metric definitions, Harvest extension
.github/workflows/  daily.yml
```
