with products as (
    select * from {{ ref('stg_products') }}
),

order_items as (
    select * from {{ ref('int_order_items_enriched') }}
),

product_sales as (
    select
        product_id,
        coalesce(sum(case when order_status != 'canceled' then quantity else 0 end), 0) as total_units_sold,
        coalesce(sum(case when order_status != 'canceled' then net_revenue else 0 end), 0)::numeric(12, 2) as total_net_revenue,
        coalesce(sum(case when order_status != 'canceled' then gross_profit else 0 end), 0)::numeric(12, 2) as total_gross_profit
    from order_items
    group by product_id
)

select
    {{ dbt_utils.generate_surrogate_key(['p.product_id']) }} as product_sk,
    p.product_id,
    p.product_name,
    p.category,
    p.unit_price,
    p.unit_cost,
    (p.unit_price - p.unit_cost)::numeric(10, 2) as unit_margin,
    round((((p.unit_price - p.unit_cost) / nullif(p.unit_price, 0)) * 100)::numeric, 2) as unit_margin_pct,
    coalesce(s.total_units_sold, 0) as total_units_sold,
    coalesce(s.total_net_revenue, 0)::numeric(12, 2) as total_net_revenue,
    coalesce(s.total_gross_profit, 0)::numeric(12, 2) as total_gross_profit
from products as p
left join product_sales as s
    on p.product_id = s.product_id