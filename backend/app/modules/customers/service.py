import uuid
from datetime import UTC, datetime
from typing import Any, cast

from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.modules.audit.service import AuditService
from app.modules.customers.models import CustomerOnboardingProfile, User
from app.modules.customers.repository import CustomerRepository
from app.modules.customers.schemas import (
    CustomerDTO,
    CustomerPreferencesResponse,
    CustomerProfileResponse,
    OnboardingProfileResponse,
    OnboardingStatus,
    SimulatedKycStatus,
    UpdateSettingsRequest,
    UpsertOnboardingProfileRequest,
)


def _to_dto(user: User) -> CustomerDTO:
    return CustomerDTO(
        id=user.id,
        full_name=user.full_name,
        mobile_number=user.mobile_number,
        email=user.email,
        region=user.region,
        consent_accepted=user.consent_accepted,
        consent_accepted_at=user.consent_accepted_at,
        preferences=dict(user.preferences or {}),
        created_at=user.created_at,
    )


def _to_profile_response(user: User) -> CustomerProfileResponse:
    prefs_raw = dict(user.preferences or {})
    return CustomerProfileResponse(
        id=user.id,
        full_name=user.full_name,
        mobile_number=user.mobile_number,
        email=user.email,
        region=user.region,
        consent_accepted=user.consent_accepted,
        consent_accepted_at=user.consent_accepted_at,
        preferences=CustomerPreferencesResponse(
            theme=str(prefs_raw.get("theme", "light")),
            text_scale=str(prefs_raw.get("text_scale", "1")),
            reduce_transparency=bool(prefs_raw.get("reduce_transparency", False)),
            reduce_motion=bool(prefs_raw.get("reduce_motion", False)),
            hide_balance_on_signin=bool(prefs_raw.get("hide_balance_on_signin", False)),
            alerts_enabled=bool(prefs_raw.get("alerts_enabled", True)),
        ),
        created_at=user.created_at,
    )


class CustomerService:
    def __init__(
        self,
        repo: CustomerRepository | None = None,
        audit_service: AuditService | None = None,
    ) -> None:
        self._repo = repo or CustomerRepository()
        self._audit = audit_service or AuditService()

    def get_by_id(self, db: Session, user_id: uuid.UUID) -> CustomerDTO | None:
        user = self._repo.get_by_id(db, user_id)
        return _to_dto(user) if user is not None else None

    def get_by_mobile(self, db: Session, mobile_number: str) -> CustomerDTO | None:
        user = self._repo.get_by_mobile(db, mobile_number)
        return _to_dto(user) if user is not None else None

    def search_customers(
        self,
        db: Session,
        *,
        query: str | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[CustomerDTO]:
        decoded = decode_cursor(cursor) if cursor else None
        rows = self._repo.search_paginated(db, query=query, cursor=decoded, limit=limit)
        has_more = len(rows) > limit
        page_rows = rows[:limit]
        items = [_to_dto(u) for u in page_rows]
        next_cursor = (
            encode_cursor(page_rows[-1].created_at, page_rows[-1].id)
            if has_more and page_rows
            else None
        )
        return CursorPage(items=items, next_cursor=next_cursor, has_more=has_more)

    def create_customer(
        self,
        db: Session,
        *,
        full_name: str,
        mobile_number: str,
        region: str,
        consent_accepted: bool,
        consent_accepted_at: datetime,
        email: str | None = None,
        preferences: dict[str, Any] | None = None,
    ) -> CustomerDTO:
        user = self._repo.create(
            db,
            full_name=full_name,
            mobile_number=mobile_number,
            email=email or f"{mobile_number}@emberbank.demo",
            region=region,
            consent_accepted=consent_accepted,
            consent_accepted_at=consent_accepted_at,
            preferences=preferences,
        )
        return _to_dto(user)

    def get_profile(self, db: Session, user_id: uuid.UUID) -> CustomerProfileResponse:
        user = self._repo.get_by_id(db, user_id)
        if user is None:
            raise AppError(
                code="NOT_FOUND",
                title="Customer not found",
                detail="Customer profile was not found.",
                status_code=404,
            )
        return _to_profile_response(user)

    def update_settings(
        self, db: Session, user_id: uuid.UUID, payload: UpdateSettingsRequest
    ) -> CustomerProfileResponse:
        user = self._repo.get_by_id(db, user_id)
        if user is None:
            raise AppError(
                code="NOT_FOUND",
                title="Customer not found",
                detail="Customer profile was not found.",
                status_code=404,
            )
        updates = payload.model_dump(exclude_none=True)
        if updates:
            self._repo.update_preferences(db, user, updates)
            self._audit.record(
                db,
                actor_type="CUSTOMER",
                actor_id=user.id,
                action="CUSTOMER_SETTINGS_UPDATED",
                resource_type="user",
                resource_id=str(user.id),
                details={"updated_keys": sorted(updates.keys())},
            )
            db.commit()
            db.refresh(user)
        return _to_profile_response(user)

    def get_onboarding_profile(
        self, db: Session, user_id: uuid.UUID
    ) -> OnboardingProfileResponse:
        user = self._repo.get_by_id(db, user_id)
        if user is None:
            raise AppError(
                code="NOT_FOUND",
                title="Customer not found",
                detail="Customer profile was not found.",
                status_code=404,
            )
        row = self._repo.get_onboarding_profile(db, user_id)
        if row is None:
            return OnboardingProfileResponse(
                user_id=user.id,
                onboarding_status="BASIC",
                phone_verified_simulated=True,
                updated_at=user.created_at,
            )
        return _to_onboarding_response(row)

    def upsert_onboarding_profile(
        self,
        db: Session,
        user_id: uuid.UUID,
        payload: UpsertOnboardingProfileRequest,
    ) -> OnboardingProfileResponse:
        user = self._repo.get_by_id(db, user_id)
        if user is None:
            raise AppError(
                code="NOT_FOUND",
                title="Customer not found",
                detail="Customer profile was not found.",
                status_code=404,
            )
        now = datetime.now(UTC)
        values = payload.model_dump()
        row = self._repo.upsert_onboarding_profile(
            db, user_id=user_id, values=values, now=now
        )
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=user.id,
            action="CUSTOMER_ONBOARDING_UPDATED",
            resource_type="customer_onboarding_profile",
            resource_id=str(user.id),
            details={
                "onboarding_status": row.onboarding_status,
                "kyc_status_simulated": row.kyc_status_simulated,
            },
        )
        db.commit()
        return _to_onboarding_response(row)


def _to_onboarding_response(
    row: CustomerOnboardingProfile,
) -> OnboardingProfileResponse:
    return OnboardingProfileResponse(
        user_id=row.user_id,
        onboarding_status=cast(OnboardingStatus, row.onboarding_status),
        email_verified_simulated=row.email_verified_simulated,
        phone_verified_simulated=row.phone_verified_simulated,
        kyc_status_simulated=cast(SimulatedKycStatus, row.kyc_status_simulated),
        id_document_type_simulated=row.id_document_type_simulated,
        employment_status=row.employment_status,
        monthly_income_band=row.monthly_income_band,
        source_of_funds=row.source_of_funds,
        account_purpose=row.account_purpose,
        preferred_account_label=row.preferred_account_label,
        communication_channel=row.communication_channel,
        security_questions_configured=row.security_questions_configured,
        terms_version=row.terms_version,
        updated_at=row.updated_at,
    )
