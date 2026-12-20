import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Literal

ActorType = Literal["CUSTOMER", "STAFF", "SYSTEM", "PROVIDER"]


@dataclass(frozen=True, slots=True)
class AuditEntryDTO:
    id: uuid.UUID
    actor_type: ActorType
    actor_id: uuid.UUID | None
    action: str
    resource_type: str
    resource_id: str | None
    details: dict[str, Any]
    request_id: str | None
    created_at: datetime
