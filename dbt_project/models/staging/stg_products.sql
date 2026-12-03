with source as (
    select * from {{ source('raw_ecommerce', 'products') }}
),

renamed as (
    select
        product_id::int as product_id,
        trim(title)::varchar as product_name,
        trim(category)::varchar as category,
        price::numeric(10, 2) as unit_price,
        cost::numeric(10, 2) as unit_cost,
        _airbyte_extracted_at::timestamp as extracted_at,
        row_number() over (
            partition by product_id
            order by _airbyte_extracted_at desc
        ) as rn
    from source
    where product_id is not null
)

select
    product_id,
    product_name,
    category,
    unit_price,
    unit_cost,
    extracted_at
from renamed
where rn = 1
