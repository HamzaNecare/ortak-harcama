from fastapi import APIRouter

from app.api import auth, balances, expenses, groups, health, payments

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(groups.router)
api_router.include_router(expenses.router)
api_router.include_router(balances.router)
api_router.include_router(payments.router)
# Sırada: receipts (sunucu tarafı OCR yedeği), bildirimler (FCM)
