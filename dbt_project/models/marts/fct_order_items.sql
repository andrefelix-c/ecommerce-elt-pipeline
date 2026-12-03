with order_items as (
    select * from {{ ref('int_order_items_enriched') }}
)

select
    order_item_id,
    order_id,
    user_id,
    product_id,
    item_sequence,
    order_status,
    order_created_at,
    order_updated_at,
    quantity,
    unit_price,
    unit_cost,
    discount_pct,
    gross_revenue,
    discount_amount,
    net_revenue,
    total_cost,
    gross_profit
from order_items