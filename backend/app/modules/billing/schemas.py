import uuid
from dataclasses import dataclass
from typing import Any

from pydantic import BaseModel, ConfigDict, Field


@dataclass(frozen=True, slots=True)
class BillerDTO:
    id: uuid.UUID
    code: str
    category: str
    name: str
    description: str
    options: dict[str, Any]


@dataclass(frozen=True, slots=True)
class NetworkDTO:
    id: uuid.UUID
    code: str
    name: str
    helper_text: str | None = None
    sort_order: int = 0


class BillerResponse(BaseModel):
    id: uuid.UUID
    code: str
    category: str
    name: str
    description: str
    options: dict[str, Any]


class BillerLookupRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    customer_ref: str = Field(min_length=4, max_length=32)


class BillerLookupResponse(BaseModel):
    found: bool
    customer_name: str | None = None
    ref_masked: str


class NetworkResponse(BaseModel):
    id: uuid.UUID
    code: str
    name: str
    helper_text: str | None = None
    sort_order: int = 0
