import uuid

from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app.modules.billing.models import BillCustomer, Biller, Network


class BillingRepository:
    def list_billers(
        self,
        db: Session,
        *,
        category: str | None = None,
        query: str | None = None,
    ) -> list[Biller]:
        stmt = select(Biller)
        if category:
            stmt = stmt.where(Biller.category == category.strip().lower())
        if query:
            pattern = f"%{query.strip()}%"
            stmt = stmt.where(
                or_(Biller.name.ilike(pattern), Biller.description.ilike(pattern))
            )
        stmt = stmt.order_by(Biller.category.asc(), Biller.name.asc())
        return list(db.execute(stmt).scalars().all())

    def get_biller_by_id(self, db: Session, biller_id: uuid.UUID) -> Biller | None:
        return db.get(Biller, biller_id)

    def lookup_bill_customer(
        self, db: Session, biller_id: uuid.UUID, customer_ref: str
    ) -> BillCustomer | None:
        stmt = (
            select(BillCustomer)
            .where(
                BillCustomer.customer_ref == customer_ref,
                or_(
                    BillCustomer.biller_id == biller_id,
                    BillCustomer.biller_id.is_(None),
                ),
            )
            .order_by(BillCustomer.biller_id.desc().nulls_last())
            .limit(1)
        )
        return db.execute(stmt).scalar_one_or_none()

    def list_networks(self, db: Session) -> list[Network]:
        return list(
            db.execute(
                select(Network).order_by(Network.sort_order.asc(), Network.name.asc())
            )
            .scalars()
            .all()
        )

    def get_network_by_id(self, db: Session, network_id: uuid.UUID) -> Network | None:
        return db.get(Network, network_id)
