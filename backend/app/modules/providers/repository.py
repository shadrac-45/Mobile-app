from sqlalchemy.orm import Session

from app.modules.providers.models import DevState


class ProvidersRepository:
    def get_state(self, db: Session, key: str) -> DevState | None:
        return db.get(DevState, key)

    def upsert_state(self, db: Session, key: str, value: str) -> DevState:
        row = db.get(DevState, key)
        if row is None:
            row = DevState(key=key, value=value)
            db.add(row)
        else:
            row.value = value
        db.flush()
        return row
