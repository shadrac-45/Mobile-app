import base64
import json
import uuid
from datetime import datetime

from pydantic import BaseModel

from app.core.errors import AppError


class CursorPage[T](BaseModel):
    items: list[T]
    next_cursor: str | None = None
    has_more: bool = False


def encode_cursor(created_at: datetime, item_id: uuid.UUID) -> str:
    payload = {"created_at": created_at.isoformat(), "id": str(item_id)}
    raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
    return base64.urlsafe_b64encode(raw).decode("ascii")


def decode_cursor(cursor: str) -> tuple[datetime, uuid.UUID]:
    try:
        raw = base64.urlsafe_b64decode(cursor.encode("ascii"))
        data = json.loads(raw.decode("utf-8"))
        if not isinstance(data, dict):
            raise ValueError("cursor payload must be an object")
        created_at = datetime.fromisoformat(str(data["created_at"]))
        item_id = uuid.UUID(str(data["id"]))
        return created_at, item_id
    except Exception as exc:
        raise AppError(
            code="VALIDATION_ERROR",
            title="Invalid cursor",
            detail="The pagination cursor is invalid.",
            status_code=422,
        ) from exc
