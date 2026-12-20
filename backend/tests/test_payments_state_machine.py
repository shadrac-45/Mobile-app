import pytest

from app.core.errors import AppError
from app.modules.payments.state_machine import (
    InternalStatus,
    ReversalStatus,
    to_external_status,
    validate_internal_transition,
    validate_reversal_transition,
)


@pytest.mark.parametrize(
    ("internal", "expected"),
    [
        ("CREATED", "PENDING"),
        ("PROCESSING", "PENDING"),
        ("SUCCESSFUL", "SUCCESSFUL"),
        ("FAILED", "FAILED"),
    ],
)
def test_to_external_status_mapping(
    internal: InternalStatus, expected: str
) -> None:
    assert to_external_status(internal) == expected


@pytest.mark.parametrize(
    ("current", "target"),
    [
        ("CREATED", "PROCESSING"),
        ("PROCESSING", "SUCCESSFUL"),
        ("PROCESSING", "FAILED"),
    ],
)
def test_allowed_internal_transitions(
    current: InternalStatus, target: InternalStatus
) -> None:
    assert validate_internal_transition(current, target) == target


@pytest.mark.parametrize(
    ("current", "target"),
    [
        ("CREATED", "SUCCESSFUL"),
        ("CREATED", "FAILED"),
        ("CREATED", "CREATED"),
        ("PROCESSING", "CREATED"),
        ("PROCESSING", "PROCESSING"),
        ("SUCCESSFUL", "FAILED"),
        ("SUCCESSFUL", "PROCESSING"),
        ("FAILED", "SUCCESSFUL"),
        ("FAILED", "PROCESSING"),
    ],
)
def test_illegal_internal_transitions_rejected(
    current: InternalStatus, target: InternalStatus
) -> None:
    with pytest.raises(AppError) as exc_info:
        validate_internal_transition(current, target)
    assert exc_info.value.code == "INVALID_STATE_TRANSITION"
    assert exc_info.value.status_code == 409


@pytest.mark.parametrize(
    ("current", "target"),
    [
        ("NONE", "IN_PROGRESS"),
        ("IN_PROGRESS", "COMPLETED"),
    ],
)
def test_allowed_reversal_transitions(
    current: ReversalStatus, target: ReversalStatus
) -> None:
    assert validate_reversal_transition(current, target) == target


@pytest.mark.parametrize(
    ("current", "target"),
    [
        ("NONE", "COMPLETED"),
        ("NONE", "NONE"),
        ("IN_PROGRESS", "NONE"),
        ("IN_PROGRESS", "IN_PROGRESS"),
        ("COMPLETED", "NONE"),
        ("COMPLETED", "IN_PROGRESS"),
    ],
)
def test_illegal_reversal_transitions_rejected(
    current: ReversalStatus, target: ReversalStatus
) -> None:
    with pytest.raises(AppError) as exc_info:
        validate_reversal_transition(current, target)
    assert exc_info.value.code == "INVALID_STATE_TRANSITION"
    assert exc_info.value.status_code == 409
