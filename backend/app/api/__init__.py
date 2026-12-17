from fastapi import APIRouter

from app.api import (
    auth,
    balances,
    expenses,
    forecast,
    groups,
    health,
    payments,
    receipts,
    recurring,
    summary,
)

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(groups.router)
api_router.include_router(expenses.router)
api_router.include_router(balances.router)
api_router.include_router(payments.router)
api_router.include_router(receipts.router)
api_router.include_router(summary.router)
api_router.include_router(forecast.router)
api_router.include_router(recurring.router)
# Sırada: bildirimler (FCM)
