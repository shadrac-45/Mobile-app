from fastapi import APIRouter

from app.core.dependencies import DbSession
from app.modules.customers.schemas import (
    CustomerProfileResponse,
    OnboardingProfileResponse,
    UpdateSettingsRequest,
    UpsertOnboardingProfileRequest,
)
from app.modules.customers.service import CustomerService
from app.modules.identity.dependencies import CurrentPrincipal

router = APIRouter(tags=["customers"])


@router.get("/me", response_model=CustomerProfileResponse)
def get_me(principal: CurrentPrincipal, db: DbSession) -> CustomerProfileResponse:
    return CustomerService().get_profile(db, principal.user_id)


@router.patch("/me/settings", response_model=CustomerProfileResponse)
def update_settings(
    payload: UpdateSettingsRequest,
    principal: CurrentPrincipal,
    db: DbSession,
) -> CustomerProfileResponse:
    return CustomerService().update_settings(db, principal.user_id, payload)


@router.get("/me/onboarding", response_model=OnboardingProfileResponse)
def get_my_onboarding(
    principal: CurrentPrincipal, db: DbSession
) -> OnboardingProfileResponse:
    return CustomerService().get_onboarding_profile(db, principal.user_id)


@router.put("/me/onboarding", response_model=OnboardingProfileResponse)
def upsert_my_onboarding(
    payload: UpsertOnboardingProfileRequest,
    principal: CurrentPrincipal,
    db: DbSession,
) -> OnboardingProfileResponse:
    return CustomerService().upsert_onboarding_profile(db, principal.user_id, payload)
