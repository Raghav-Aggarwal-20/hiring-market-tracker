-- One row per company per snapshot day: open, new and closed postings.
-- Failed extract days stay in the table with NULL counts, so a gap is visible instead of looking like zero.

with company_days as (

    select * from {{ ref('int_company_extract_days') }}

),

postings as (

    select * from {{ ref('int_postings__classified') }}

),

lifecycle as (

    select * from {{ ref('int_posting_lifecycle') }}

),

latest_attributes as (

    select posting_key, is_data_role, workplace_type
    from postings
    qualify row_number() over (partition by posting_key order by snapshot_date desc) = 1

),

-- Open from first sighting until the closing day, including days a board's listing briefly dropped the posting,
-- so open counts move by exactly new minus closed. A gap day borrows the posting's latest attributes.
open_counts as (

    select
        d.company_slug,
        d.snapshot_date,
        count(*) as open_postings,
        countif(coalesce(p.is_data_role, a.is_data_role)) as open_data_roles,
        countif(coalesce(p.workplace_type, a.workplace_type) = 'remote') as open_remote_postings
    from company_days as d
    inner join lifecycle as l
        on l.company_slug = d.company_slug
        and d.snapshot_date >= l.first_seen_date
        and (l.closed_date is null or d.snapshot_date < l.closed_date)
    inner join latest_attributes as a on a.posting_key = l.posting_key
    left join postings as p on p.posting_key = l.posting_key and p.snapshot_date = d.snapshot_date
    where d.is_successful
    group by d.company_slug, d.snapshot_date

),

new_counts as (

    select company_slug, first_seen_date as snapshot_date, count(*) as new_postings
    from lifecycle
    group by company_slug, first_seen_date

),

closed_counts as (

    select company_slug, closed_date as snapshot_date, count(*) as closed_postings
    from lifecycle
    where closed_date is not null
    group by company_slug, closed_date

),

first_days as (

    select company_slug, min(snapshot_date) as first_tracked_date
    from company_days
    where is_successful
    group by company_slug

),

companies as (

    select company_slug, is_active from {{ ref('companies') }}

),

joined as (

    select
        d.snapshot_date,
        d.company_slug,
        coalesce(co.is_active, false) as is_active,
        d.is_successful,
        d.snapshot_date = f.first_tracked_date as is_baseline_day,
        if(d.is_successful, coalesce(o.open_postings, 0), null) as open_postings,
        if(d.is_successful, coalesce(o.open_data_roles, 0), null) as open_data_roles,
        if(d.is_successful, coalesce(o.open_remote_postings, 0), null) as open_remote_postings,
        -- On the first tracked day every posting is "first seen", so new is undefined rather than inflated.
        case
            when not d.is_successful or d.snapshot_date = f.first_tracked_date then null
            else coalesce(n.new_postings, 0)
        end as new_postings,
        if(d.is_successful, coalesce(c.closed_postings, 0), null) as closed_postings
    from company_days as d
    left join companies as co using (company_slug)
    left join first_days as f using (company_slug)
    left join open_counts as o using (company_slug, snapshot_date)
    left join new_counts as n using (company_slug, snapshot_date)
    left join closed_counts as c using (company_slug, snapshot_date)

)

select
    *,
    -- Change since the previous successful day; NULL on the baseline day and on failed days.
    open_postings - lag(open_postings) over (
        partition by company_slug, is_successful order by snapshot_date
    ) as net_change
from joined
