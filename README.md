# E-commerce ELT Pipeline

> Pipeline **ELT** completo e conteinerizado: extrai dados de uma API de ERP de e-commerce, carrega no **PostgreSQL** com **Airbyte** e transforma em um **modelo dimensional (Star Schema)** com **dbt**, com testes de qualidade de dados em todas as camadas.

![Python](https://img.shields.io/badge/Python-3.11-3776AB?logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-0.115-009688?logo=fastapi&logoColor=white)
![Airbyte](https://img.shields.io/badge/Airbyte-abctl-615EFF?logo=airbyte&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![dbt](https://img.shields.io/badge/dbt-1.8-FF694B?logo=dbt&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

---

## Visão geral

O projeto simula o cenário real de um time de dados que precisa disponibilizar métricas de vendas a partir de um sistema transacional (ERP). Em vez de transformar os dados antes de carregar (ETL), o pipeline segue a abordagem moderna **ELT**: os dados chegam crus ao Data Warehouse e toda a lógica de negócio fica versionada, testada e documentada em SQL com dbt.

**O que o pipeline entrega:**

- **Fonte**: API REST (FastAPI) que simula um ERP com 500 clientes, 150 produtos e 5.000 pedidos, com paginação e filtro incremental (`updated_since`).
- **Extract & Load**: Airbyte consome a API e carrega as tabelas brutas no schema `raw_ecommerce` do Postgres (pedidos com itens aninhados em **JSONB**).
- **Transform**: dbt organiza os dados em três camadas (*staging → intermediate → marts*), gerando duas tabelas fato e duas dimensões.
- **Qualidade**: 44 nós no `dbt build` (7 modelos e 37 testes de unicidade, nulos, integridade referencial, valores aceitos e regras de negócio).

---

## Arquitetura

```mermaid
flowchart LR
    A["FastAPI<br/>Mock ERP<br/>/users /products /orders"] -->|HTTP + paginação| B["Airbyte<br/>(abctl)"]
    B -->|Load| C[("PostgreSQL<br/>raw_ecommerce")]
    C --> D["dbt<br/>staging (tables)"]
    D --> E["dbt<br/>intermediate (ephemeral)"]
    E --> F[("analytics_marts<br/>Star Schema")]
    F --> G["BI / SQL<br/>Analytics"]
```

| Camada | Ferramenta | Schema no DW | Materialização | Responsabilidade |
|---|---|---|---|---|
| Fonte | FastAPI + Faker |: |: | Gerar dados determinísticos (seed 42) em PT-BR |
| Raw | Airbyte | `raw_ecommerce` | tabela | Cópia fiel da fonte + metadados `_airbyte_*` |
| Staging | dbt | `analytics_staging` | tabela | Tipagem, padronização, renomeação e deduplicação |
| Intermediate | dbt |: | ephemeral (CTE) | *Unnest* do JSONB de itens + cálculos financeiros |
| Marts | dbt | `analytics_marts` | tabela | Fatos e dimensões prontos para consumo |

---

## Linhagem dos modelos

```mermaid
flowchart LR
    subgraph raw [raw_ecommerce]
        r1[users]
        r2[products]
        r3[orders]
    end
    subgraph stg [staging]
        s1[stg_users]
        s2[stg_products]
        s3[stg_orders]
    end
    subgraph int [intermediate]
        i1[int_order_items_enriched]
    end
    subgraph marts [marts]
        m1[dim_users]
        m2[dim_products]
        m3[fct_orders]
        m4[fct_order_items]
    end
    r1 --> s1 --> m1
    r2 --> s2 --> m2
    r3 --> s3 --> i1
    s2 --> i1
    i1 --> m1
    i1 --> m2
    i1 --> m3
    i1 --> m4
```

### Modelo dimensional

| Modelo | Grão | Principais colunas |
|---|---|---|
| `fct_orders` | 1 linha por pedido | `gross_revenue`, `discount_amount`, `net_revenue`, `total_cost`, `gross_profit`, `total_units_quantity` |
| `fct_order_items` | 1 linha por item de pedido | `quantity`, `unit_price`, `discount_pct`, `net_revenue`, `gross_profit` |
| `dim_users` | 1 linha por cliente | `lifetime_net_revenue` (LTV), `avg_order_value`, `total_valid_orders`, `first_order_at`, `last_order_at` |
| `dim_products` | 1 linha por produto | `unit_margin`, `unit_margin_pct`, `total_units_sold`, `total_net_revenue` |

Todas as tabelas possuem **surrogate keys** geradas com `dbt_utils.generate_surrogate_key`.

---

## Decisões técnicas

- **ELT em vez de ETL**: os dados brutos ficam preservados no DW; qualquer regra pode ser reprocessada sem nova extração.
- **JSONB + `jsonb_array_elements ... with ordinality`**: os itens do pedido chegam aninhados e são "explodidos" no SQL, mantendo a posição de cada item para compor uma chave determinística (`order_id` + sequência).
- **Deduplicação na staging**: `row_number()` por chave de negócio (mantendo a versão mais recente por `updated_at` / `_airbyte_extracted_at`) torna os modelos resilientes a syncs incrementais em modo *append*.
- **Staging materializada como tabela**: em syncs *Full Refresh* o Airbyte apaga e recria as tabelas raw; views dependentes fariam o Postgres bloquear esse `DROP`. Com tabelas, a camada raw fica desacoplada do dbt.
- **Camada intermediate efêmera**: a lógica de negócio (receita bruta, desconto, receita líquida, custo e lucro) é escrita uma única vez e reutilizada por todos os marts, sem criar objetos extras no banco.
- **Pedidos cancelados**: mantidos nas fatos (com `order_status`) para análises de cancelamento, mas excluídos das métricas agregadas de LTV e vendas nas dimensões.
- **Tipos monetários em `numeric`**: evita erros de arredondamento de ponto flutuante em valores financeiros.
- **Configuração via variáveis de ambiente**: `profiles.yml` lê `DBT_HOST`, `DBT_USER`, `DBT_PASSWORD` etc., com defaults para o ambiente local.

---

## Qualidade de dados

| Tipo de teste | Exemplos |
|---|---|
| `unique` / `not_null` | Chaves de negócio e surrogate keys em todas as camadas |
| `relationships` | `fct_orders.user_id → dim_users`, `fct_order_items.product_id → dim_products`, `fct_order_items.order_id → fct_orders` |
| `accepted_values` | `order_status ∈ {paid, shipped, delivered, canceled}` |
| Regras de negócio (`dbt_utils.expression_is_true`) | `unit_price > 0`, `quantity >= 1`, `gross_revenue >= net_revenue`, `unit_margin >= 0` (warn) |

```text
Done. PASS=44 WARN=0 ERROR=0 SKIP=0 TOTAL=44
```

---

## Como executar

### Pré-requisitos

- [Docker](https://docs.docker.com/get-docker/) + Docker Compose
- [abctl](https://docs.airbyte.com/using-airbyte/getting-started/oss-quickstart) (CLI do Airbyte OSS)

### 1. Subir API, Data Warehouse e dbt

```bash
docker compose up -d --build
```

| Serviço | Endereço |
|---|---|
| API (Swagger) | http://localhost:8000/docs |
| PostgreSQL | `localhost:5432` · db `ecommerce_dw` · user `elt_user` · senha `elt_password` |

### 2. Configurar o Airbyte

```bash
abctl local install --port 8001   # a porta 8000 já é usada pela API
abctl local credentials           # usuário/senha da UI em http://localhost:8001
```

Na UI do Airbyte:

1. **Source**: conector *Custom (Connector Builder)* apontando para `http://host.docker.internal:8000`, com os streams `users`, `products` e `orders` (registros em `data`, paginação `skip`/`limit`, limite 500).
2. **Destination**: *Postgres* em `host.docker.internal:5432`, database `ecommerce_dw`, schema `raw_ecommerce`.
3. **Connection**: sync *Full Refresh | Overwrite* (ou *Incremental | Append + Dedup* para `orders` usando o cursor `updated_at`) e execute o sync.

### 3. Rodar as transformações e testes

```bash
docker exec -it ecommerce_dbt dbt deps
docker exec -it ecommerce_dbt dbt build
```

### 4. Documentação e linhagem do dbt (opcional)

```bash
docker exec -it ecommerce_dbt dbt docs generate
```

---

## Exemplos de análise

```sql
-- Receita líquida e ticket médio (pedidos não cancelados)
select
    count(*)                    as pedidos,
    sum(net_revenue)            as receita_liquida,
    round(avg(net_revenue), 2)  as ticket_medio
from analytics_marts.fct_orders
where order_status <> 'canceled';

-- Receita e lucro bruto por categoria
select
    p.category,
    sum(i.net_revenue)  as receita_liquida,
    sum(i.gross_profit) as lucro_bruto
from analytics_marts.fct_order_items i
join analytics_marts.dim_products p using (product_id)
where i.order_status <> 'canceled'
group by 1
order by 2 desc;

-- Top 10 clientes por LTV
select user_name, state, total_valid_orders, lifetime_net_revenue, avg_order_value
from analytics_marts.dim_users
order by lifetime_net_revenue desc
limit 10;
```

**Volume processado:** 5.000 pedidos → **15.033 itens** explodidos do JSONB, ~4.500 pedidos válidos.

---

## Estrutura do projeto

```text
ecommerce-elt-pipeline/
├── api/                          # Fonte de dados: mock de ERP
│   ├── main.py                   # Endpoints /users, /products, /orders (FastAPI + Faker)
│   ├── requirements.txt
│   └── Dockerfile
├── dbt_project/                  # Transformações
│   ├── models/
│   │   ├── staging/              # stg_users, stg_products, stg_orders + sources e testes
│   │   ├── intermediate/         # int_order_items_enriched (unnest JSONB + métricas)
│   │   └── marts/                # dim_users, dim_products, fct_orders, fct_order_items
│   ├── dbt_project.yml
│   ├── packages.yml              # dbt_utils
│   └── profiles.yml              # conexão via variáveis de ambiente
├── docker-compose.yml            # API + PostgreSQL + dbt
└── README.md
```

---

## Próximos passos

- [ ] Orquestração com **Airflow** ou **Dagster** (sync Airbyte → `dbt build` em sequência)
- [ ] Modelos **incrementais** em `fct_orders` / `fct_order_items`
- [ ] **Snapshots** (SCD Tipo 2) para histórico de preços e cadastro de clientes
- [ ] CI com **GitHub Actions** rodando `dbt build` a cada PR
- [ ] Dashboard no **Metabase** ou **Power BI** sobre os marts
- [ ] Versionar a configuração do Airbyte como código (Terraform provider / Octavia)

---

## Autor

Desenvolvido como projeto de portfólio em Engenharia de Dados.
<!-- Adicione aqui seus links: LinkedIn · GitHub · e-mail -->
