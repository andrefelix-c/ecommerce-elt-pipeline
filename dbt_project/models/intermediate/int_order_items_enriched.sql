with orders as (
    select * from {{ ref('stg_orders') }}
),

products as (
    select * from {{ ref('stg_products') }}
),

exploded_items as (
    select
        {{ dbt_utils.generate_surrogate_key(['o.order_id', 'item.item_seq']) }} as order_item_id,
        o.order_id,
        o.user_id,
        o.order_status,
        o.created_at as order_created_at,
        o.updated_at as order_updated_at,
        item.item_seq::int as item_sequence,
        (item.value ->> 'product_id')::int as product_id,
        (item.value ->> 'quantity')::int as quantity,
        (item.value ->> 'unit_price')::numeric(10, 2) as unit_price,
        (item.value ->> 'discount_pct')::numeric(5, 4) as discount_pct
    from orders as o
    cross join lateral jsonb_array_elements(o.items_json) with ordinality as item(value, item_seq)
),

enriched as (
    select
        ei.order_item_id,
        ei.order_id,
        ei.user_id,
        ei.product_id,
        ei.item_sequence,
        ei.order_status,
        ei.order_created_at,
        ei.order_updated_at,
        ei.quantity,
        ei.unit_price,
        coalesce(p.unit_cost, 0)::numeric(10, 2) as unit_cost,
        ei.discount_pct,
        round((ei.quantity * ei.unit_price)::numeric, 2) as gross_revenue,
        round((ei.quantity * ei.unit_price * ei.discount_pct)::numeric, 2) as discount_amount,
        round((ei.quantity * ei.unit_price * (1 - ei.discount_pct))::numeric, 2) as net_revenue,
        round((ei.quantity * coalesce(p.unit_cost, 0))::numeric, 2) as total_cost,
        round(
            ((ei.quantity * ei.unit_price * (1 - ei.discount_pct)) - (ei.quantity * coalesce(p.unit_cost, 0)))::numeric,
            2
        ) as gross_profit
    from exploded_items as ei
    left join products as p
        on ei.product_id = p.product_id
)

select * from enriched