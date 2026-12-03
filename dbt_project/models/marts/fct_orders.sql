with order_items as (
    select * from {{ ref('int_order_items_enriched') }}
)

select
    {{ dbt_utils.generate_surrogate_key(['order_id']) }} as order_sk,
    order_id,
    user_id,
    order_status,
    order_created_at,
    order_updated_at,
    count(order_item_id) as distinct_items_count,
    sum(quantity) as total_units_quantity,
    sum(gross_revenue)::numeric(12, 2) as gross_revenue,
    sum(discount_amount)::numeric(12, 2) as discount_amount,
    sum(net_revenue)::numeric(12, 2) as net_revenue,
    sum(total_cost)::numeric(12, 2) as total_cost,
    sum(gross_profit)::numeric(12, 2) as gross_profit
from order_items
group by
    order_id,
    user_id,
    order_status,
    order_created_at,
    order_updated_at