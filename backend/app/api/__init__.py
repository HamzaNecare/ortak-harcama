from fastapi import APIRouter

from app.api import auth, groups, health

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(groups.router)
# Hafta 3+: expenses, balances, receipts, payments
