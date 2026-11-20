"""Authentication / authorisation for the API endpoints that were open.

The API talks to Supabase with the service-role key, so it must decide for
itself who may call what:

  require_user(auth)               any signed-in user
  require_admin(auth)              profiles.role == 'admin'
  require_child_access(auth, id)   the child's parent, a teacher with an
                                   accepted link, or an admin

Failures raise HTTPException (401 not signed in / expired, 403 not allowed).
"""
from __future__ import annotations

import time

from fastapi import HTTPException

import assignments
from recommendation import get_supabase

# token -> (user_id, expires_at). Avoids one /auth/v1/user round trip per
# request on the free single-worker instance. 60 s keeps revocation tight.
_TOKEN_TTL = 60.0
_token_cache: dict[str, tuple[str, float]] = {}


def _bearer(authorization: str | None) -> str | None:
    if authorization and authorization.lower().startswith("bearer "):
        return authorization[7:].strip() or None
    return None


def require_user(authorization: str | None) -> str:
    token = _bearer(authorization)
    if not token:
        raise HTTPException(status_code=401, detail="Sign in required.")
    now = time.time()
    hit = _token_cache.get(token)
    if hit and hit[1] > now:
        return hit[0]
    try:
        user_id = assignments._user_id_from_token(token)
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))
    if not user_id:
        raise HTTPException(status_code=401, detail="Sign in required.")
    if len(_token_cache) > 2000:
        _token_cache.clear()
    _token_cache[token] = (user_id, now + _TOKEN_TTL)
    return user_id


def _role(user_id: str) -> str | None:
    rows = get_supabase().select("profiles", {"select": "role", "id": f"eq.{user_id}"})
    return rows[0].get("role") if rows else None


def require_admin(authorization: str | None) -> str:
    user_id = require_user(authorization)
    if _role(user_id) != "admin":
        raise HTTPException(status_code=403, detail="Admins only.")
    return user_id


def require_child_access(authorization: str | None, child_id: str) -> str:
    user_id = require_user(authorization)
    rows = get_supabase().select("children", {"select": "id,parent_id", "id": f"eq.{child_id}"})
    if rows and rows[0].get("parent_id") == user_id:
        return user_id
    role = _role(user_id)
    if role == "admin":
        return user_id
    if role == "teacher" and child_id in assignments.linked_child_ids(user_id):
        return user_id
    raise HTTPException(status_code=403, detail="Not allowed to view this child.")


def child_id_for_recommendation(recommendation_id: str) -> str | None:
    rows = get_supabase().select(
        "child_recommendations", {"select": "child_id", "id": f"eq.{recommendation_id}", "limit": "1"}
    )
    return rows[0]["child_id"] if rows else None
