from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.dependencies import get_current_session, get_current_user
from app.core.security import create_access_token, hash_password, verify_password
from app.database.session import get_db
from app.models import User, UserSession
from app.schemas.auth import LoginRequest, RegisterRequest, TokenResponse, UserRead

router = APIRouter(prefix="/auth", tags=["Авторизация"])


def _create_session_for_user(user: User, db: Session) -> TokenResponse:
    token, token_id, expires_at = create_access_token(user.id)
    db.add(
        UserSession(
            id=token_id,
            user_id=user.id,
            expires_at=expires_at,
        )
    )
    db.commit()
    return TokenResponse(
        access_token=token,
        expires_in=max(0, int((expires_at - datetime.now(timezone.utc).replace(tzinfo=None)).total_seconds())),
    )


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def register(payload: RegisterRequest, db: Session = Depends(get_db)) -> TokenResponse:
    """Создаёт личный аккаунт и сразу открывает для него сессию."""
    user = User(
        login=payload.login,
        password_hash=hash_password(payload.password),
    )
    db.add(user)
    try:
        db.flush()
        return _create_session_for_user(user, db)
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Пользователь с таким логином уже существует",
        )


@router.post("/login", response_model=TokenResponse)
def login(payload: LoginRequest, db: Session = Depends(get_db)) -> TokenResponse:
    user = db.scalar(select(User).where(User.login == payload.login))
    if user is None or not verify_password(payload.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Неверный логин или пароль",
            headers={"WWW-Authenticate": "Bearer"},
        )

    return _create_session_for_user(user, db)


@router.get("/me", response_model=UserRead)
def me(current_user: User = Depends(get_current_user)) -> User:
    return current_user


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(
    token_session: UserSession = Depends(get_current_session),
    db: Session = Depends(get_db),
) -> Response:
    token_session.revoked_at = datetime.now(timezone.utc).replace(tzinfo=None)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
