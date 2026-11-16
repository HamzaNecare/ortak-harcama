from fastapi import APIRouter

from app.api import health

api_router = APIRouter()
api_router.include_router(health.router)
# Hafta 2+: auth, groups, expenses, balances, receipts, payments
