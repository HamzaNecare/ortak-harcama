from fastapi import APIRouter

from app.api import auth, balances, expenses, groups, health

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(groups.router)
api_router.include_router(expenses.router)
api_router.include_router(balances.router)
# Hafta 5+: receipts ; Hafta 9+: payments
