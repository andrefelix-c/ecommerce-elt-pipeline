with source as (
    select * from {{ source('raw_ecommerce', 'users') }}
),

renamed as (
    select
        user_id::int as user_id,
        trim(name)::varchar as user_name,
        lower(trim(email))::varchar as email,
        trim(city)::varchar as city,
        upper(trim(state))::varchar as state,
        created_at::timestamp as created_at,
        _airbyte_extracted_at::timestamp as extracted_at,
        row_number() over (
            partition by user_id
            order by _airbyte_extracted_at desc
        ) as rn
    from source
    where user_id is not null
)

select 
    user_id,
    user_name,
    email,
    city,
    state,
    created_at,
    extracted_at
from renamed 
where rn = 1