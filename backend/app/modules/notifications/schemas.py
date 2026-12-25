import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel

AlertCategory = Literal["transaction", "security", "login", "account", "announcement"]
AlertSeverity = Literal["info", "warning", "critical"]


class AlertResponse(BaseModel):
    id: uuid.UUID
    transaction_id: uuid.UUID | None
    kind: str
    category: AlertCategory = "transaction"
    severity: AlertSeverity = "info"
    title: str
    subtitle: str
    unread: bool
    resolved: bool
    created_at: datetime


class MarkAlertsReadResponse(BaseModel):
    updated_count: int
