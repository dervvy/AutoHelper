from __future__ import annotations

from datetime import datetime, timezone

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.database.session import get_db
from app.models import User, UserSession
from app.core.security import decode_access_token

bearer_scheme = HTTPBearer(auto_error=False)


def get_current_session(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
) -> UserSession:
    credentials_error = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Сессия отсутствует или недействительна",
        headers={"WWW-Authenticate": "Bearer"},
    )
    if credentials is None:
        raise credentials_error

    try:
        payload = decode_access_token(credentials.credentials)
        user_id = int(payload["sub"])
        token_id = str(payload["jti"])
    except (jwt.InvalidTokenError, KeyError, TypeError, ValueError):
        raise credentials_error

    token_session = db.scalar(
        select(UserSession).where(
            UserSession.id == token_id,
            UserSession.user_id == user_id,
        )
    )
    if (
        token_session is None
        or token_session.revoked_at is not None
        or token_session.expires_at <= datetime.now(timezone.utc).replace(tzinfo=None)
    ):
        raise credentials_error
    return token_session


def get_current_user(
    token_session: UserSession = Depends(get_current_session),
    db: Session = Depends(get_db),
) -> User:
    user = db.get(User, token_session.user_id)
    if user is None:
        raise HTTPException(status_code=401, detail="Пользователь не найден")
    return user
