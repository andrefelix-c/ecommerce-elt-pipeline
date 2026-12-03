from fastapi import FastAPI, Query
from faker import Faker
from datetime import datetime, timedelta
from typing import Optional
import random

app = FastAPI(title="Mock E-Commerce ERP API")

Faker.seed(42)
random.seed(42)
fake = Faker("pt_BR")

USERS = [
    {
        "user_id": i,
        "name": fake.name(),
        "email": fake.email(),
        "city": fake.city(),
        "state": fake.estado_sigla(),
        "created_at": (datetime(2025, 1, 1) + timedelta(days=random.randint(0, 300))).isoformat()
    }
    for i in range(1, 501)
]

CATEGORIES = ["Eletrônicos", "Moda", "Casa e Cozinha", "Esportes", "Livros"]

PRODUCTS = [
    {
        "product_id": i,
        "title": f"{fake.word().capitalize()} {fake.word().capitalize()}",
        "category": random.choice(CATEGORIES),
        "price": round(random.uniform(25.0, 1500.0), 2),
    }
    for i in range(1, 151)
]

# Custo entre 35% e 75% do preço, garantindo margem unitária positiva
for p in PRODUCTS:
    p["cost"] = round(p["price"] * random.uniform(0.35, 0.75), 2)

STATUSES = ["paid", "shipped", "delivered", "canceled"]
BASE_DATE = datetime(2026, 8, 1)
ORDERS = []

for order_id in range(1, 5001):
    created_at = BASE_DATE + timedelta(minutes=random.randint(0, 129600))  # ~90 dias
    updated_at = created_at + timedelta(hours=random.randint(1, 48))
    num_items = random.randint(1, 5)
    selected_products = random.sample(PRODUCTS, num_items)
    
    items = []
    for prod in selected_products:
        qty = random.randint(1, 4)
        discount = round(random.choice([0.0, 0.05, 0.10, 0.15]), 2)
        items.append({
            "product_id": prod["product_id"],
            "quantity": qty,
            "unit_price": prod["price"],
            "discount_pct": discount
        })

    ORDERS.append({
        "order_id": order_id,
        "user_id": random.randint(1, 500),
        "status": random.choices(STATUSES, weights=[0.2, 0.2, 0.5, 0.1])[0],
        "created_at": created_at.isoformat(),
        "updated_at": updated_at.isoformat(),
        "items": items
    })

ORDERS.sort(key=lambda x: x["updated_at"])

@app.get("/users")
def get_users(skip: int = 0, limit: int = Query(100, le=500)):
    return {"data": USERS[skip : skip + limit], "total": len(USERS), "skip": skip, "limit": limit}

@app.get("/products")
def get_products(skip: int = 0, limit: int = Query(100, le=500)):
    return {"data": PRODUCTS[skip : skip + limit], "total": len(PRODUCTS), "skip": skip, "limit": limit}

@app.get("/orders")
def get_orders(
    skip: int = 0,
    limit: int = Query(100, le=500),
    updated_since: Optional[str] = None
):
    filtered = ORDERS
    if updated_since:
        filtered = [o for o in ORDERS if o["updated_at"] >= updated_since]
    
    return {
        "data": filtered[skip : skip + limit],
        "total": len(filtered),
        "skip": skip,
        "limit": limit
    }