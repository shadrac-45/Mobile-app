import uuid
from datetime import datetime

from pydantic import BaseModel


class AlertResponse(BaseModel):
    id: uuid.UUID
    transaction_id: uuid.UUID | None
    kind: str
    title: str
    subtitle: str
    unread: bool
    resolved: bool
    created_at: datetime


class MarkAlertsReadResponse(BaseModel):
    updated_count: int
