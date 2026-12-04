-- One row per Greenhouse posting per snapshot day: JSON fields pulled out, renamed and typed. No business logic.

with source as (

    select * from {{ source('raw', 'job_postings') }}
    where ats = 'greenhouse'

),

renamed as (

    select
        concat(ats, '|', company_slug, '|', posting_id) as posting_key,
        snapshot_date,
        extracted_at,
        ats,
        company_slug,
        posting_id,

        -- Harvest's jobs.id: the join key to internal applications (see docs/harvest_extension.md).
        json_value(payload, '$.internal_job_id') as internal_job_id,
        json_value(payload, '$.requisition_id') as requisition_id,
        json_value(payload, '$.title') as title,
        -- Every posting has exactly one department (profiled 2026-11-03).
        json_value(payload, '$.departments[0].name') as department_name,
        json_value(payload, '$.location.name') as location_name,

        -- Workplace type is a per-company custom field; these are the names in use, values interpreted downstream.
        (
            select coalesce(json_value(m, '$.value'), json_value(m, '$.value[0]'))
            from unnest(json_query_array(payload, '$.metadata')) as m
            where json_value(m, '$.name') in ('Workplace Type', 'Location Type', 'Working Model Eligibility')
            limit 1
        ) as workplace_type_raw,

        -- Elastic-only custom field: when the requisition opened, which can predate the posting.
        (
            select safe_cast(json_value(m, '$.value') as date)
            from unnest(json_query_array(payload, '$.metadata')) as m
            where json_value(m, '$.name') = 'Requisition open date'
            limit 1
        ) as req_open_date,

        -- Pay: first range only (89% of postings with pay have exactly one). The label says whether it's base,
        -- OTE or hourly; that interpretation happens downstream. Greenhouse sends cents.
        safe_cast(json_value(payload, '$.pay_input_ranges[0].min_cents') as numeric) / 100 as salary_min,
        safe_cast(json_value(payload, '$.pay_input_ranges[0].max_cents') as numeric) / 100 as salary_max,
        json_value(payload, '$.pay_input_ranges[0].currency_type') as salary_currency,
        json_value(payload, '$.pay_input_ranges[0].title') as salary_label,
        array_length(json_query_array(payload, '$.pay_input_ranges')) as pay_range_count,

        timestamp(json_value(payload, '$.first_published')) as published_at,
        timestamp(json_value(payload, '$.updated_at')) as updated_at,
        json_value(payload, '$.absolute_url') as job_url

    from source

),

-- Some boards fill requisition_id with a placeholder shared by unrelated jobs (Airbnb "ONE", "MULTI"; Grafana
-- "99999"). A value used by 3+ distinct jobs at one company is not a requisition, so it becomes NULL.
placeholder_requisitions as (

    select company_slug, requisition_id
    from renamed
    where requisition_id is not null
    group by company_slug, requisition_id
    having count(distinct internal_job_id) >= 3

)

select
    r.* replace (if(p.requisition_id is null, r.requisition_id, null) as requisition_id)
from renamed as r
left join placeholder_requisitions as p
    on p.company_slug = r.company_slug and p.requisition_id = r.requisition_id
