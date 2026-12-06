from fastapi import APIRouter, HTTPException, Request, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

from app.api.deps import CurrentUser
from app.core.db import DbSession
from app.core.ratelimit import client_ip, limiter
from app.core.security import create_access_token, hash_password, verify_password
from app.models import User
from app.schemas.auth import LoginIn, RegisterIn, TokenOut, UserOut

router = APIRouter(tags=["kimlik"])

_EMAIL_TAKEN = "Bu e-posta ile kayıtlı bir hesap var"


def _token_response(user: User) -> TokenOut:
    return TokenOut(access_token=create_access_token(user.id), user=UserOut.model_validate(user))


@router.post("/auth/register", status_code=status.HTTP_201_CREATED)
def register(body: RegisterIn, db: DbSession, request: Request) -> TokenOut:
    limiter.hit("register-ip", client_ip(request))
    email = body.email.lower()
    if db.scalar(select(User.id).where(User.email == email)) is not None:
        raise HTTPException(status.HTTP_409_CONFLICT, _EMAIL_TAKEN)

    user = User(name=body.name, email=email, password_hash=hash_password(body.password))
    db.add(user)
    try:
        db.commit()
    except IntegrityError:  # eşzamanlı aynı e-posta ile kayıt
        db.rollback()
        raise HTTPException(status.HTTP_409_CONFLICT, _EMAIL_TAKEN) from None
    return _token_response(user)


@router.post("/auth/login")
def login(body: LoginIn, db: DbSession, request: Request) -> TokenOut:
    email = body.email.lower()
    limiter.hit("login-ip", client_ip(request))
    limiter.hit("login-email", email)
    user = db.scalar(select(User).where(User.email == email))
    if not verify_password(user.password_hash if user else None, body.password):
        # Hangi alanın yanlış olduğu söylenmez (kullanıcı sayımı engellenir)
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "E-posta veya şifre hatalı")
    return _token_response(user)


@router.get("/me")
def me(user: CurrentUser) -> UserOut:
    return UserOut.model_validate(user)
