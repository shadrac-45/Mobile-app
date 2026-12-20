import uuid

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.core.errors import AppError
from app.core.logging import mask_account_number
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.modules.identity.service import IdentityService
from app.modules.recipients.repository import RecipientsRepository
from app.modules.recipients.schemas import (
    BankDTO,
    BankResponse,
    CreateRecipientRequest,
    DirectoryLookupDTO,
    RecipientLookupRequest,
    RecipientLookupResponse,
    RecipientResponse,
)

RATE_LIMIT_RECIPIENT_LOOKUP = (20, 60)


class RecipientsService:
    def __init__(
        self,
        *,
        settings: Settings | None = None,
        repo: RecipientsRepository | None = None,
    ) -> None:
        self._settings = settings
        self._repo = repo or RecipientsRepository()

    def get_bank(self, db: Session, bank_id: uuid.UUID) -> BankDTO | None:
        bank = self._repo.get_bank_by_id(db, bank_id)
        if bank is None:
            return None
        return BankDTO(
            id=bank.id,
            code=bank.code,
            name=bank.name,
            official_name=bank.official_name,
            search_terms=bank.search_terms,
        )

    def list_banks(self, db: Session, *, query: str | None = None) -> list[BankResponse]:
        return [
            BankResponse(
                id=b.id,
                code=b.code,
                name=b.name,
                official_name=b.official_name,
                search_terms=b.search_terms,
            )
            for b in self._repo.list_banks(db, query=query)
        ]

    def lookup_directory_account(
        self, db: Session, bank_id: uuid.UUID, account_number: str
    ) -> DirectoryLookupDTO:
        bank = self._repo.get_bank_by_id(db, bank_id)
        if bank is None:
            raise AppError(
                code="NOT_FOUND",
                title="Bank not found",
                detail="The selected bank was not found.",
                status_code=404,
            )
        cleaned = account_number.strip().replace(" ", "")
        match = self._repo.lookup_directory_account(db, bank.id, cleaned)
        return DirectoryLookupDTO(
            found=match is not None,
            bank_id=bank.id,
            bank_name=bank.name,
            account_number=cleaned,
            recipient_name=match.account_name if match is not None else None,
        )

    def lookup_recipient(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        payload: RecipientLookupRequest,
    ) -> RecipientLookupResponse:
        IdentityService(settings=self._settings).enforce_rate_limit(
            f"recipient_lookup:user:{user_id}", *RATE_LIMIT_RECIPIENT_LOOKUP
        )
        dto = self.lookup_directory_account(db, payload.bank_id, payload.account_number)
        return RecipientLookupResponse(
            found=dto.found,
            recipient_name=dto.recipient_name,
            account_masked=mask_account_number(dto.account_number),
            bank_name=dto.bank_name,
        )

    def list_recipients(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        query: str | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[RecipientResponse]:
        decoded = decode_cursor(cursor) if cursor else None
        rows = self._repo.list_recipients_paginated(
            db, user_id, query=query, cursor=decoded, limit=limit
        )
        has_more = len(rows) > limit
        page_rows = rows[:limit]
        items = [
            RecipientResponse(
                id=rec.id,
                bank_id=bank.id,
                bank_name=bank.name,
                account_masked=mask_account_number(rec.account_number),
                recipient_name=rec.recipient_name,
                created_at=rec.created_at,
            )
            for rec, bank in page_rows
        ]
        next_cursor = (
            encode_cursor(page_rows[-1][0].created_at, page_rows[-1][0].id)
            if has_more and page_rows
            else None
        )
        return CursorPage(items=items, next_cursor=next_cursor, has_more=has_more)

    def save_recipient(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        payload: CreateRecipientRequest,
    ) -> RecipientResponse:
        bank = self._repo.get_bank_by_id(db, payload.bank_id)
        if bank is None:
            raise AppError(
                code="NOT_FOUND",
                title="Bank not found",
                detail="The selected bank was not found.",
                status_code=404,
            )
        cleaned_acct = payload.account_number.strip().replace(" ", "")
        existing = self._repo.get_recipient_by_target(
            db, user_id, bank.id, cleaned_acct
        )
        if existing is not None:
            raise AppError(
                code="DUPLICATE_RECIPIENT",
                title="Recipient already saved",
                detail="This recipient is already in your saved list.",
                status_code=409,
            )
        try:
            rec = self._repo.create_recipient(
                db,
                user_id=user_id,
                bank_id=bank.id,
                account_number=cleaned_acct,
                recipient_name=payload.recipient_name.strip(),
            )
            db.commit()
        except IntegrityError as exc:
            db.rollback()
            raise AppError(
                code="DUPLICATE_RECIPIENT",
                title="Recipient already saved",
                detail="This recipient is already in your saved list.",
                status_code=409,
            ) from exc

        return RecipientResponse(
            id=rec.id,
            bank_id=bank.id,
            bank_name=bank.name,
            account_masked=mask_account_number(rec.account_number),
            recipient_name=rec.recipient_name,
            created_at=rec.created_at,
        )

    def delete_recipient(
        self, db: Session, *, user_id: uuid.UUID, recipient_id: uuid.UUID
    ) -> None:
        rec = self._repo.get_recipient_for_user(db, user_id, recipient_id)
        if rec is None:
            raise AppError(
                code="NOT_FOUND",
                title="Recipient not found",
                detail="Saved recipient was not found.",
                status_code=404,
            )
        self._repo.delete_recipient(db, rec)
        db.commit()
