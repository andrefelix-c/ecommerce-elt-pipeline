with users as (
    select * from {{ ref('stg_users') }}
),

order_items as (
    select * from {{ ref('int_order_items_enriched') }}
),

user_metrics as (
    select
        user_id,
        count(distinct case when order_status != 'canceled' then order_id end) as total_valid_orders,
        count(distinct case when order_status = 'canceled' then order_id end) as total_canceled_orders,
        coalesce(sum(case when order_status != 'canceled' then quantity else 0 end), 0) as total_units_purchased,
        coalesce(sum(case when order_status != 'canceled' then net_revenue else 0 end), 0)::numeric(12, 2) as lifetime_net_revenue,
        min(order_created_at) as first_order_at,
        max(order_created_at) as last_order_at
    from order_items
    group by user_id
)

select
    {{ dbt_utils.generate_surrogate_key(['u.user_id']) }} as user_sk,
    u.user_id,
    u.user_name,
    u.email,
    u.city,
    u.state,
    u.created_at as user_created_at,
    coalesce(m.total_valid_orders, 0) as total_valid_orders,
    coalesce(m.total_canceled_orders, 0) as total_canceled_orders,
    coalesce(m.total_units_purchased, 0) as total_units_purchased,
    coalesce(m.lifetime_net_revenue, 0)::numeric(12, 2) as lifetime_net_revenue,
    case
        when coalesce(m.total_valid_orders, 0) > 0
            then round((m.lifetime_net_revenue / m.total_valid_orders)::numeric, 2)
        else 0.00
    end as avg_order_value,
    m.first_order_at,
    m.last_order_at
from users as u
left join user_metrics as m
    on u.user_id = m.user_id