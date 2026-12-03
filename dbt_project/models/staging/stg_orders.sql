with source as (
    select * from {{ source('raw_ecommerce', 'orders') }}
),

renamed as (
    select
        order_id::int as order_id,
        user_id::int as user_id,
        lower(trim(status))::varchar as order_status,
        items::jsonb as items_json,
        created_at::timestamp as created_at,
        updated_at::timestamp as updated_at,
        _airbyte_extracted_at::timestamp as extracted_at,
        -- Mantém apenas a versão mais recente de cada pedido (protege contra syncs incrementais em modo append)
        row_number() over (
            partition by order_id
            order by updated_at::timestamp desc, _airbyte_extracted_at desc
        ) as rn
    from source
    where order_id is not null
)

select
    order_id,
    user_id,
    order_status,
    items_json,
    created_at,
    updated_at,
    extracted_at
from renamed
where rn = 1
