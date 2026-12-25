"""Architecture foundations: exact device-bind OTP linkage, per-device biometric flags,
Act-843-minimised onboarding profiles, virtual cards schema foundation, alert categories/severity,
and transaction analytics indexing.

Revision ID: 20261225_0003
Revises: 20261220_0002
Create Date: 2026-12-25 11:30:00+00:00
"""

from __future__ import annotations

import os
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "20261225_0003"
down_revision: str | Sequence[str] | None = "20261220_0002"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def _quote_ident(ident: str) -> str:
    return '"' + ident.replace('"', '""') + '"'


def _quote_literal(val: str) -> str:
    return "'" + val.replace("'", "''") + "'"


def upgrade() -> None:
    # 1. Biometric device preference & exact DEVICE_BIND challenge linkage (Phase 3A & Phase 1)
    op.add_column(
        "devices",
        sa.Column("biometric_enabled", sa.Boolean(), nullable=False, server_default=sa.false()),
    )
    op.add_column(
        "devices",
        sa.Column("biometric_enrolled_at", sa.DateTime(timezone=True), nullable=True),
    )

    op.add_column(
        "otp_challenges",
        sa.Column(
            "device_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("devices.id", ondelete="SET NULL"),
            nullable=True,
        ),
    )
    op.create_index("ix_otp_challenges_device_id", "otp_challenges", ["device_id"])

    op.create_index("ix_rate_limit_events_created_at", "rate_limit_events", ["created_at"])

    # 2. Customer Onboarding Profile Foundation (Phase 3B — Act 843 Data-Minimisation Safe)
    op.create_table(
        "customer_onboarding_profiles",
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("onboarding_status", sa.String(24), nullable=False, server_default="BASIC"),
        sa.Column(
            "email_verified_simulated", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column(
            "phone_verified_simulated", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column(
            "kyc_status_simulated", sa.String(24), nullable=False, server_default="NOT_STARTED"
        ),
        sa.Column("id_document_type_simulated", sa.String(32), nullable=True),
        sa.Column("employment_status", sa.String(48), nullable=True),
        sa.Column("monthly_income_band", sa.String(48), nullable=True),
        sa.Column("source_of_funds", sa.String(48), nullable=True),
        sa.Column("account_purpose", sa.String(64), nullable=True),
        sa.Column("preferred_account_label", sa.String(48), nullable=True),
        sa.Column(
            "communication_channel",
            sa.String(32),
            nullable=False,
            server_default="in_app_and_sms",
        ),
        sa.Column(
            "security_questions_configured",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
        sa.Column("terms_version", sa.String(24), nullable=False, server_default="v1.1"),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint(
            "onboarding_status IN ('BASIC', 'IN_PROGRESS', 'COMPLETED')",
            name="ck_onboarding_status",
        ),
        sa.CheckConstraint(
            "kyc_status_simulated IN ('NOT_STARTED', 'PENDING', 'VERIFIED', 'UNSUCCESSFUL')",
            name="ck_onboarding_kyc_status",
        ),
    )

    # 3. Virtual Banking Cards Foundation (Phase 3C — integer pesewas limits)
    op.create_table(
        "virtual_cards",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column("card_last4", sa.String(4), nullable=False),
        sa.Column("cardholder_name", sa.String(120), nullable=False),
        sa.Column("scheme", sa.String(24), nullable=False, server_default="VISA_SIMULATED"),
        sa.Column("status", sa.String(16), nullable=False, server_default="ACTIVE"),
        sa.Column("currency", sa.String(3), nullable=False, server_default="GHS"),
        sa.Column(
            "per_tx_limit_pesewas", sa.BigInteger(), nullable=False, server_default="200000"
        ),
        sa.Column(
            "monthly_limit_pesewas", sa.BigInteger(), nullable=False, server_default="1000000"
        ),
        sa.Column("online_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column(
            "international_enabled", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column("frozen_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint(
            "status IN ('ACTIVE', 'FROZEN', 'TERMINATED')",
            name="ck_virtual_cards_status",
        ),
        sa.CheckConstraint(
            "per_tx_limit_pesewas > 0",
            name="ck_virtual_cards_per_tx_positive",
        ),
        sa.CheckConstraint(
            "monthly_limit_pesewas >= per_tx_limit_pesewas",
            name="ck_virtual_cards_monthly_limit",
        ),
    )
    op.create_index("ix_virtual_cards_user_id", "virtual_cards", ["user_id"])
    op.create_index("ix_virtual_cards_account_id", "virtual_cards", ["account_id"])

    # 4. Notifications Enhancement (Phase 3D — category, severity, unread feed index)
    op.add_column(
        "alerts",
        sa.Column("category", sa.String(24), nullable=False, server_default="transaction"),
    )
    op.add_column(
        "alerts",
        sa.Column("severity", sa.String(16), nullable=False, server_default="info"),
    )
    op.create_check_constraint(
        "ck_alerts_category",
        "alerts",
        "category IN ('transaction', 'security', 'login', 'account', 'announcement')",
    )
    op.create_check_constraint(
        "ck_alerts_severity",
        "alerts",
        "severity IN ('info', 'warning', 'critical')",
    )
    op.create_index(
        "ix_alerts_user_unread_created", "alerts", ["user_id", "unread", "created_at"]
    )

    # 5. Financial Insights Foundation (Phase 3E — deterministic spending_category & composite index)
    op.add_column("transactions", sa.Column("spending_category", sa.String(32), nullable=True))
    op.execute(
        """
        UPDATE transactions
           SET spending_category = CASE
             WHEN kind = 'transfer' THEN 'transfers'
             WHEN kind = 'purchase' THEN 'airtime'
             WHEN lower(type_label) LIKE '%electric%' THEN 'electricity'
             WHEN lower(type_label) LIKE '%water%' THEN 'water'
             WHEN lower(type_label) LIKE '%internet%' THEN 'internet'
             ELSE 'bills_and_services'
           END
         WHERE spending_category IS NULL;
        """
    )
    op.create_index(
        "ix_transactions_acct_status_dir_created",
        "transactions",
        ["account_id", "internal_status", "direction", "created_at"],
    )

    # 6. Grant operational DML on new tables to least-privilege app role
    app_role = os.environ.get("APP_DB_USER", "emberbank_app")
    q_role = _quote_ident(app_role)
    op.execute(
        f"""
        DO $$
        BEGIN
          IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = {_quote_literal(app_role)}) THEN
            GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE customer_onboarding_profiles TO {q_role};
            GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE virtual_cards TO {q_role};
          END IF;
        END
        $$;
        """
    )


def downgrade() -> None:
    app_role = os.environ.get("APP_DB_USER", "emberbank_app")
    q_role = _quote_ident(app_role)
    op.execute(
        f"""
        DO $$
        BEGIN
          IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = {_quote_literal(app_role)}) THEN
            REVOKE ALL ON TABLE customer_onboarding_profiles FROM {q_role};
            REVOKE ALL ON TABLE virtual_cards FROM {q_role};
          END IF;
        END
        $$;
        """
    )

    op.drop_index("ix_transactions_acct_status_dir_created", table_name="transactions")
    op.drop_column("transactions", "spending_category")

    op.drop_index("ix_alerts_user_unread_created", table_name="alerts")
    op.drop_constraint("ck_alerts_severity", "alerts", type_="check")
    op.drop_constraint("ck_alerts_category", "alerts", type_="check")
    op.drop_column("alerts", "severity")
    op.drop_column("alerts", "category")

    op.drop_index("ix_virtual_cards_account_id", table_name="virtual_cards")
    op.drop_index("ix_virtual_cards_user_id", table_name="virtual_cards")
    op.drop_table("virtual_cards")

    op.drop_table("customer_onboarding_profiles")

    op.drop_index("ix_rate_limit_events_created_at", table_name="rate_limit_events")
    op.drop_index("ix_otp_challenges_device_id", table_name="otp_challenges")
    op.drop_column("otp_challenges", "device_id")

    op.drop_column("devices", "biometric_enrolled_at")
    op.drop_column("devices", "biometric_enabled")
