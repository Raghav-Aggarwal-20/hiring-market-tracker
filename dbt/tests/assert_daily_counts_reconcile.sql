-- Open postings must move by exactly new minus closed between successful days; a gap means a posting
-- was counted open without an opening or closing event.
select company_slug, snapshot_date, new_postings, closed_postings, net_change
from {{ ref('fct_company_daily') }}
where is_successful
    and not is_baseline_day
    and net_change != new_postings - closed_postings
