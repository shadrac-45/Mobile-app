from typing import Literal

from app.core.errors import AppError

InternalStatus = Literal["CREATED", "PROCESSING", "SUCCESSFUL", "FAILED"]
ReversalStatus = Literal["NONE", "IN_PROGRESS", "COMPLETED"]
ExternalStatus = Literal["PENDING", "SUCCESSFUL", "FAILED"]

ALLOWED_INTERNAL_TRANSITIONS: dict[InternalStatus, frozenset[InternalStatus]] = {
    "CREATED": frozenset({"PROCESSING"}),
    "PROCESSING": frozenset({"SUCCESSFUL", "FAILED"}),
    "SUCCESSFUL": frozenset(),
    "FAILED": frozenset(),
}

ALLOWED_REVERSAL_TRANSITIONS: dict[ReversalStatus, frozenset[ReversalStatus]] = {
    "NONE": frozenset({"IN_PROGRESS"}),
    "IN_PROGRESS": frozenset({"COMPLETED"}),
    "COMPLETED": frozenset(),
}


def to_external_status(internal_status: InternalStatus) -> ExternalStatus:
    """Map internal state to the canonical external API status."""
    if internal_status in ("CREATED", "PROCESSING"):
        return "PENDING"
    if internal_status == "SUCCESSFUL":
        return "SUCCESSFUL"
    return "FAILED"


def validate_internal_transition(
    current: InternalStatus, target: InternalStatus
) -> InternalStatus:
    """Enforce allowed internal transaction transitions from one central place."""
    if target not in ALLOWED_INTERNAL_TRANSITIONS[current]:
        raise AppError(
            code="INVALID_STATE_TRANSITION",
            title="Invalid transaction state transition",
            detail=f"Cannot transition transaction from {current} to {target}.",
            status_code=409,
        )
    return target


def validate_reversal_transition(
    current: ReversalStatus, target: ReversalStatus
) -> ReversalStatus:
    """Enforce allowed reversal state transitions from one central place."""
    if target not in ALLOWED_REVERSAL_TRANSITIONS[current]:
        raise AppError(
            code="INVALID_STATE_TRANSITION",
            title="Invalid reversal state transition",
            detail=f"Cannot transition reversal from {current} to {target}.",
            status_code=409,
        )
    return target
