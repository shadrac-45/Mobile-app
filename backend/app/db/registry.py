"""Metadata registry for Alembic migrations.

Imported strictly by alembic/env.py so all 13 modules' SQLAlchemy models are
registered on Base.metadata without violating runtime module boundaries.
"""

from app.modules.accounts import models as accounts_models
from app.modules.audit import models as audit_models
from app.modules.backoffice import models as backoffice_models
from app.modules.billing import models as billing_models
from app.modules.customers import models as customers_models
from app.modules.disputes import models as disputes_models
from app.modules.identity import models as identity_models
from app.modules.ledger import models as ledger_models
from app.modules.limits import models as limits_models
from app.modules.notifications import models as notifications_models
from app.modules.payments import models as payments_models
from app.modules.providers import models as providers_models
from app.modules.recipients import models as recipients_models

__all__ = [
    "accounts_models",
    "audit_models",
    "backoffice_models",
    "billing_models",
    "customers_models",
    "disputes_models",
    "identity_models",
    "ledger_models",
    "limits_models",
    "notifications_models",
    "payments_models",
    "providers_models",
    "recipients_models",
]
