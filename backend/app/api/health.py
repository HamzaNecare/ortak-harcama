from fastapi import APIRouter
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app.core.db import DbSession

router = APIRouter(tags=["sistem"])


@router.get("/health")
def health(db: DbSession) -> dict:
    """Uygulamanın sunucuya ve veritabanına ulaşılabildiğini doğrular."""
    try:
        db.execute(text("SELECT 1"))
        database = "ok"
    except SQLAlchemyError:
        database = "unreachable"
    return {"status": "ok", "database": database}
