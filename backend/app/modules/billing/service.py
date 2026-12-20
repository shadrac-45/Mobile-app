import uuid

from sqlalchemy.orm import Session

from app.core.config import Settings
from app.core.errors import AppError
from app.core.logging import mask_account_number
from app.modules.billing.repository import BillingRepository
from app.modules.billing.schemas import (
    BillerDTO,
    BillerLookupRequest,
    BillerLookupResponse,
    BillerResponse,
    NetworkDTO,
    NetworkResponse,
)
from app.modules.identity.service import IdentityService

RATE_LIMIT_BILLER_LOOKUP = (20, 60)


class BillingService:
    def __init__(
        self,
        *,
        settings: Settings | None = None,
        repo: BillingRepository | None = None,
    ) -> None:
        self._settings = settings
        self._repo = repo or BillingRepository()

    def get_biller(self, db: Session, biller_id: uuid.UUID) -> BillerDTO | None:
        biller = self._repo.get_biller_by_id(db, biller_id)
        if biller is None:
            return None
        return BillerDTO(
            id=biller.id,
            code=biller.code,
            category=biller.category,
            name=biller.name,
            description=biller.description,
            options=dict(biller.options or {}),
        )

    def get_network(self, db: Session, network_id: uuid.UUID) -> NetworkDTO | None:
        network = self._repo.get_network_by_id(db, network_id)
        if network is None:
            return None
        return NetworkDTO(
            id=network.id,
            code=network.code,
            name=network.name,
            helper_text=network.helper_text,
            sort_order=network.sort_order,
        )

    def list_billers(
        self,
        db: Session,
        *,
        category: str | None = None,
        query: str | None = None,
    ) -> list[BillerResponse]:
        rows = self._repo.list_billers(db, category=category, query=query)
        return [
            BillerResponse(
                id=b.id,
                code=b.code,
                category=b.category,
                name=b.name,
                description=b.description,
                options=dict(b.options or {}),
            )
            for b in rows
        ]

    def lookup_biller_customer(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        biller_id: uuid.UUID,
        payload: BillerLookupRequest,
    ) -> BillerLookupResponse:
        IdentityService(settings=self._settings).enforce_rate_limit(
            f"biller_lookup:user:{user_id}", *RATE_LIMIT_BILLER_LOOKUP
        )
        biller = self._repo.get_biller_by_id(db, biller_id)
        if biller is None:
            raise AppError(
                code="NOT_FOUND",
                title="Biller not found",
                detail="The selected biller was not found.",
                status_code=404,
            )
        cleaned = payload.customer_ref.strip().replace(" ", "")
        match = self._repo.lookup_bill_customer(db, biller.id, cleaned)
        return BillerLookupResponse(
            found=match is not None,
            customer_name=match.customer_name if match is not None else None,
            ref_masked=mask_account_number(cleaned),
        )

    def lookup_customer_name(
        self, db: Session, biller_id: uuid.UUID, customer_ref: str
    ) -> str | None:
        cleaned = customer_ref.strip().replace(" ", "")
        match = self._repo.lookup_bill_customer(db, biller_id, cleaned)
        return match.customer_name if match is not None else None

    def list_networks(self, db: Session) -> list[NetworkResponse]:
        return [
            NetworkResponse(
                id=n.id,
                code=n.code,
                name=n.name,
                helper_text=n.helper_text,
                sort_order=n.sort_order,
            )
            for n in self._repo.list_networks(db)
        ]
