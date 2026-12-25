"""Initial Ember Bank backend schema (36 tables, DB triggers, least-privilege app role).

Revision ID: 20261214_0001
Revises:
Create Date: 2026-12-14 07:35:00+00:00
"""

import os
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "20261214_0001"
down_revision: str | Sequence[str] | None = None
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def _quote_ident(ident: str) -> str:
    return '"' + ident.replace('"', '""') + '"'


def _quote_literal(val: str) -> str:
    return "'" + val.replace("'", "''") + "'"


def upgrade() -> None:
    # 1. customers
    op.create_table(
        "users",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("full_name", sa.String(120), nullable=False),
        sa.Column("mobile_number", sa.String(20), nullable=False),
        sa.Column("email", sa.String(160), nullable=False),
        sa.Column("region", sa.String(64), nullable=False),
        sa.Column("consent_accepted", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column(
            "consent_accepted_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column(
            "preferences",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index("ix_users_mobile_number", "users", ["mobile_number"], unique=True)

    # 2. identity
    op.create_table(
        "credentials",
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("pin_hash", sa.Text(), nullable=False),
        sa.Column("failed_attempts", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("locked_until", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "pin_updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )

    op.create_table(
        "devices",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("device_fingerprint", sa.String(128), nullable=False),
        sa.Column("device_name", sa.String(120), nullable=False, server_default="Mobile Device"),
        sa.Column("is_trusted", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column(
            "last_seen_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.UniqueConstraint("user_id", "device_fingerprint", name="uq_devices_user_fingerprint"),
    )
    op.create_index("ix_devices_user_id", "devices", ["user_id"])

    op.create_table(
        "sessions",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "device_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("devices.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("refresh_token_hash", sa.String(64), nullable=False, unique=True),
        sa.Column("token_family_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "last_activity_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index("ix_sessions_user_id", "sessions", ["user_id"])
    op.create_index("ix_sessions_device_id", "sessions", ["device_id"])
    op.create_index("ix_sessions_token_family_id", "sessions", ["token_family_id"])

    op.create_table(
        "otp_challenges",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=True,
        ),
        sa.Column("mobile_number", sa.String(20), nullable=False),
        sa.Column("purpose", sa.String(32), nullable=False),
        sa.Column("code_hash", sa.Text(), nullable=False),
        sa.Column("dev_code_plaintext", sa.String(12), nullable=True),
        sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("max_attempts", sa.Integer(), nullable=False, server_default="5"),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("consumed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint(
            "purpose IN ('REGISTER', 'DEVICE_BIND', 'PIN_RESET')",
            name="ck_otp_challenges_purpose",
        ),
        sa.CheckConstraint("max_attempts > 0", name="ck_otp_challenges_max_attempts"),
    )
    op.create_index("ix_otp_challenges_user_id", "otp_challenges", ["user_id"])
    op.create_index("ix_otp_challenges_mobile_number", "otp_challenges", ["mobile_number"])

    op.create_table(
        "pending_registrations",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "otp_challenge_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("otp_challenges.id", ondelete="CASCADE"),
            nullable=False,
            unique=True,
        ),
        sa.Column("full_name", sa.String(120), nullable=False),
        sa.Column("mobile_number", sa.String(20), nullable=False),
        sa.Column("region", sa.String(64), nullable=False),
        sa.Column("consent_accepted", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column(
            "consent_accepted_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column("pin_hash", sa.Text(), nullable=False),
        sa.Column("device_fingerprint", sa.String(128), nullable=False),
        sa.Column("device_name", sa.String(120), nullable=False, server_default="Mobile Device"),
        sa.Column(
            "is_existing_user_shadow", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column("status", sa.String(16), nullable=False, server_default="PENDING"),
        sa.Column(
            "created_user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint(
            "status IN ('PENDING', 'COMPLETED', 'EXPIRED', 'REJECTED')",
            name="ck_pending_registrations_status",
        ),
    )
    op.create_index(
        "ix_pending_registrations_mobile_number", "pending_registrations", ["mobile_number"]
    )

    op.create_table(
        "rate_limit_events",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("bucket_key", sa.String(160), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index(
        "ix_rate_limit_events_bucket_created", "rate_limit_events", ["bucket_key", "created_at"]
    )

    # 3. accounts
    op.create_table(
        "accounts",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=True,
        ),
        sa.Column("account_number", sa.String(32), nullable=False),
        sa.Column("account_name", sa.String(80), nullable=False),
        sa.Column("account_type", sa.String(24), nullable=False, server_default="EVERYDAY"),
        sa.Column("status", sa.String(16), nullable=False, server_default="ACTIVE"),
        sa.Column("currency", sa.String(3), nullable=False, server_default="GHS"),
        sa.Column("cached_posted_pesewas", sa.BigInteger(), nullable=False, server_default="0"),
        sa.Column("cached_available_pesewas", sa.BigInteger(), nullable=False, server_default="0"),
        sa.Column("frozen_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("freeze_reason", sa.String(200), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint("account_type IN ('EVERYDAY', 'SYSTEM')", name="ck_accounts_type"),
        sa.CheckConstraint("status IN ('ACTIVE', 'FROZEN')", name="ck_accounts_status"),
    )
    op.create_index("ix_accounts_user_id", "accounts", ["user_id"])
    op.create_index("ix_accounts_account_number", "accounts", ["account_number"], unique=True)

    # 4. limits
    op.create_table(
        "fee_limit_configs",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("version", sa.Integer(), nullable=False, unique=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("transfer_fee_tier1_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("transfer_tier1_max_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("transfer_fee_tier2_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("bill_fee_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("airtime_fee_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("per_tx_limit_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("daily_limit_pesewas", sa.BigInteger(), nullable=False),
        sa.Column(
            "effective_from",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint("version > 0", name="ck_fee_limit_configs_version_positive"),
        sa.CheckConstraint("per_tx_limit_pesewas > 0", name="ck_fee_limit_per_tx_positive"),
        sa.CheckConstraint("daily_limit_pesewas >= per_tx_limit_pesewas", name="ck_fee_limit_daily"),
    )

    op.create_table(
        "daily_usage_rollups",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("usage_date", sa.Date(), nullable=False),
        sa.Column("total_debited_pesewas", sa.BigInteger(), nullable=False, server_default="0"),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.UniqueConstraint("account_id", "usage_date", name="uq_daily_usage_account_date"),
        sa.CheckConstraint("total_debited_pesewas >= 0", name="ck_daily_usage_non_negative"),
    )

    # 5. recipients
    op.create_table(
        "banks",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("code", sa.String(32), nullable=False, unique=True),
        sa.Column("name", sa.String(120), nullable=False, unique=True),
    )

    op.create_table(
        "recipients",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "bank_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("banks.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column("account_number", sa.String(32), nullable=False),
        sa.Column("recipient_name", sa.String(120), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.UniqueConstraint(
            "user_id", "bank_id", "account_number", name="uq_recipients_user_bank_acct"
        ),
    )
    op.create_index("ix_recipients_user_id", "recipients", ["user_id"])

    op.create_table(
        "external_directory_accounts",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "bank_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("banks.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column("account_number", sa.String(32), nullable=False),
        sa.Column("account_name", sa.String(120), nullable=False),
        sa.UniqueConstraint("bank_id", "account_number", name="uq_external_dir_bank_acct"),
    )
    op.create_index(
        "ix_external_directory_accounts_account_number",
        "external_directory_accounts",
        ["account_number"],
    )

    # 6. billing
    op.create_table(
        "billers",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("code", sa.String(48), nullable=False, unique=True),
        sa.Column("category", sa.String(32), nullable=False),
        sa.Column("name", sa.String(120), nullable=False),
        sa.Column("description", sa.String(200), nullable=False),
        sa.Column(
            "options",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
    )
    op.create_index("ix_billers_category", "billers", ["category"])

    op.create_table(
        "bill_customers",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "biller_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("billers.id", ondelete="CASCADE"),
            nullable=True,
        ),
        sa.Column("customer_ref", sa.String(32), nullable=False),
        sa.Column("customer_name", sa.String(120), nullable=False),
        sa.UniqueConstraint("biller_id", "customer_ref", name="uq_bill_customers_biller_ref"),
    )
    op.create_index("ix_bill_customers_customer_ref", "bill_customers", ["customer_ref"])

    op.create_table(
        "networks",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("code", sa.String(32), nullable=False, unique=True),
        sa.Column("name", sa.String(80), nullable=False, unique=True),
    )

    # 7. payments
    op.create_table(
        "quotes",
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
        sa.Column("config_version", sa.Integer(), nullable=False),
        sa.Column("kind", sa.String(24), nullable=False),
        sa.Column(
            "payload",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column("amount_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("fee_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("total_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("currency", sa.String(3), nullable=False, server_default="GHS"),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("consumed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint("kind IN ('transfer', 'payment', 'purchase')", name="ck_quotes_kind"),
        sa.CheckConstraint("amount_pesewas > 0", name="ck_quotes_amount_positive"),
        sa.CheckConstraint("fee_pesewas >= 0", name="ck_quotes_fee_non_negative"),
        sa.CheckConstraint("total_pesewas = amount_pesewas + fee_pesewas", name="ck_quotes_total"),
    )
    op.create_index("ix_quotes_user_id", "quotes", ["user_id"])

    op.create_table(
        "transactions",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("reference", sa.String(32), nullable=False),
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
        sa.Column(
            "quote_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("quotes.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("idempotency_key", sa.String(128), nullable=True),
        sa.Column("kind", sa.String(24), nullable=False),
        sa.Column("type_label", sa.String(64), nullable=False),
        sa.Column("direction", sa.String(8), nullable=False),
        sa.Column("counterparty_name", sa.String(120), nullable=False),
        sa.Column("internal_status", sa.String(16), nullable=False, server_default="CREATED"),
        sa.Column("reversal_status", sa.String(16), nullable=False, server_default="NONE"),
        sa.Column("money_deducted", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("amount_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("fee_pesewas", sa.BigInteger(), nullable=False, server_default="0"),
        sa.Column("total_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("currency", sa.String(3), nullable=False, server_default="GHS"),
        sa.Column("provider_ref", sa.String(128), nullable=True),
        sa.Column(
            "extra_data",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column("failure_reason", sa.String(200), nullable=True),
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
        sa.CheckConstraint("amount_pesewas > 0", name="ck_transactions_amount_positive"),
        sa.CheckConstraint("fee_pesewas >= 0", name="ck_transactions_fee_non_negative"),
        sa.CheckConstraint(
            "total_pesewas = amount_pesewas + fee_pesewas", name="ck_transactions_total"
        ),
        sa.CheckConstraint(
            "internal_status IN ('CREATED', 'PROCESSING', 'SUCCESSFUL', 'FAILED')",
            name="ck_transactions_internal_status",
        ),
        sa.CheckConstraint(
            "reversal_status IN ('NONE', 'IN_PROGRESS', 'COMPLETED')",
            name="ck_transactions_reversal_status",
        ),
        sa.CheckConstraint("direction IN ('in', 'out')", name="ck_transactions_direction"),
    )
    op.create_index("ix_transactions_reference", "transactions", ["reference"], unique=True)
    op.create_index("ix_transactions_user_id", "transactions", ["user_id"])
    op.create_index("ix_transactions_account_id", "transactions", ["account_id"])
    op.create_index("ix_transactions_idempotency_key", "transactions", ["idempotency_key"])
    op.create_index("ix_transactions_provider_ref", "transactions", ["provider_ref"])
    op.create_index("ix_transactions_user_created", "transactions", ["user_id", "created_at"])

    op.create_table(
        "idempotency_keys",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("scope", sa.String(48), nullable=False),
        sa.Column("key", sa.String(128), nullable=False),
        sa.Column("state", sa.String(16), nullable=False, server_default="IN_PROGRESS"),
        sa.Column("request_hash", sa.String(64), nullable=False),
        sa.Column("response_status", sa.Integer(), nullable=True),
        sa.Column(
            "response_body",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column(
            "transaction_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("transactions.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.UniqueConstraint("user_id", "scope", "key", name="uq_idempotency_user_scope_key"),
        sa.CheckConstraint(
            "state IN ('IN_PROGRESS', 'COMPLETED', 'VOID')",
            name="ck_idempotency_state",
        ),
    )
    op.create_index("ix_idempotency_keys_user_id", "idempotency_keys", ["user_id"])

    op.create_table(
        "outbox_events",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("aggregate_type", sa.String(48), nullable=False),
        sa.Column("aggregate_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("event_type", sa.String(64), nullable=False),
        sa.Column(
            "payload",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column("published_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index(
        "ix_outbox_events_unpublished", "outbox_events", ["published_at", "created_at"]
    )

    op.create_table(
        "jobs",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("job_type", sa.String(48), nullable=False),
        sa.Column("dedupe_key", sa.String(160), nullable=False, unique=True),
        sa.Column(
            "payload",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column("status", sa.String(16), nullable=False, server_default="PENDING"),
        sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("max_attempts", sa.Integer(), nullable=False, server_default="5"),
        sa.Column(
            "run_after",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column("locked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("last_error", sa.Text(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint(
            "status IN ('PENDING', 'PROCESSING', 'COMPLETED', 'FAILED')", name="ck_jobs_status"
        ),
        sa.CheckConstraint("max_attempts > 0", name="ck_jobs_max_attempts_positive"),
    )
    op.create_index("ix_jobs_status_run_after", "jobs", ["status", "run_after"])

    op.create_table(
        "webhook_receipts",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("provider_event_id", sa.String(128), nullable=False, unique=True),
        sa.Column("signature", sa.String(256), nullable=False),
        sa.Column(
            "received_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column(
            "payload",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
    )

    # 8. ledger
    op.create_table(
        "ledger_journals",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "transaction_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("transactions.id", ondelete="RESTRICT"),
            nullable=True,
        ),
        sa.Column(
            "reverses_journal_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("ledger_journals.id", ondelete="RESTRICT"),
            nullable=True,
        ),
        sa.Column("idempotency_ref", sa.String(128), nullable=True),
        sa.Column("journal_type", sa.String(48), nullable=False),
        sa.Column("description", sa.String(200), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index(
        "ix_ledger_journals_idempotency_ref",
        "ledger_journals",
        ["idempotency_ref"],
        unique=True,
    )

    op.create_table(
        "ledger_entries",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "journal_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("ledger_journals.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column(
            "reverses_entry_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("ledger_entries.id", ondelete="RESTRICT"),
            nullable=True,
        ),
        sa.Column("entry_type", sa.String(8), nullable=False),
        sa.Column("signed_amount_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("currency", sa.String(3), nullable=False, server_default="GHS"),
        sa.Column("description", sa.String(200), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint("signed_amount_pesewas <> 0", name="ck_ledger_signed_amount_nonzero"),
        sa.CheckConstraint("entry_type IN ('DEBIT', 'CREDIT')", name="ck_ledger_entry_type"),
        sa.CheckConstraint(
            "(entry_type = 'CREDIT' AND signed_amount_pesewas > 0) "
            "OR (entry_type = 'DEBIT' AND signed_amount_pesewas < 0)",
            name="ck_ledger_entry_sign_matches_type",
        ),
    )
    op.create_index("ix_ledger_entries_journal_id", "ledger_entries", ["journal_id"])
    op.create_index("ix_ledger_account_created", "ledger_entries", ["account_id", "created_at"])

    op.create_table(
        "holds",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column(
            "transaction_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("transactions.id", ondelete="RESTRICT"),
            nullable=False,
            unique=True,
        ),
        sa.Column("amount_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("currency", sa.String(3), nullable=False, server_default="GHS"),
        sa.Column("status", sa.String(16), nullable=False, server_default="ACTIVE"),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column("released_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("amount_pesewas > 0", name="ck_holds_amount_positive"),
        sa.CheckConstraint("status IN ('ACTIVE', 'CAPTURED', 'RELEASED')", name="ck_holds_status"),
    )
    op.create_index("ix_holds_account_status", "holds", ["account_id", "status"])

    # 9. notifications
    op.create_table(
        "alerts",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "transaction_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("transactions.id", ondelete="CASCADE"),
            nullable=True,
        ),
        sa.Column("kind", sa.String(24), nullable=False),
        sa.Column("title", sa.String(160), nullable=False),
        sa.Column("subtitle", sa.String(200), nullable=False),
        sa.Column("unread", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("resolved", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index("ix_alerts_user_id", "alerts", ["user_id"])

    # 10. disputes
    op.create_table(
        "dispute_reports",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("reference", sa.String(32), nullable=False),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "transaction_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("transactions.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("title", sa.String(160), nullable=False),
        sa.Column("reason", sa.String(200), nullable=False),
        sa.Column("status", sa.String(24), nullable=False, server_default="RECEIVED"),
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
            "status IN ('RECEIVED', 'UNDER_REVIEW', 'RESOLVED')",
            name="ck_dispute_reports_status",
        ),
    )
    op.create_index("ix_dispute_reports_reference", "dispute_reports", ["reference"], unique=True)
    op.create_index("ix_dispute_reports_user_id", "dispute_reports", ["user_id"])

    op.create_table(
        "dispute_events",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "dispute_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("dispute_reports.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("stage", sa.String(24), nullable=False),
        sa.Column("description", sa.String(240), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index("ix_dispute_events_dispute_id", "dispute_events", ["dispute_id"])

    # 11. backoffice
    op.create_table(
        "staff_users",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("email", sa.String(160), nullable=False),
        sa.Column("full_name", sa.String(120), nullable=False),
        sa.Column("role", sa.String(24), nullable=False),
        sa.Column("password_hash", sa.Text(), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.CheckConstraint(
            "role IN ('support', 'operations', 'supervisor')",
            name="ck_staff_users_role",
        ),
    )
    op.create_index("ix_staff_users_email", "staff_users", ["email"], unique=True)

    op.create_table(
        "staff_sessions",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "staff_user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("staff_users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("refresh_token_hash", sa.String(64), nullable=False, unique=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index("ix_staff_sessions_staff_user_id", "staff_sessions", ["staff_user_id"])

    op.create_table(
        "maker_checker_requests",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("request_type", sa.String(48), nullable=False),
        sa.Column(
            "target_transaction_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("transactions.id", ondelete="RESTRICT"),
            nullable=True,
        ),
        sa.Column(
            "target_account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id", ondelete="RESTRICT"),
            nullable=True,
        ),
        sa.Column("amount_pesewas", sa.BigInteger(), nullable=False),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("status", sa.String(24), nullable=False, server_default="PENDING_APPROVAL"),
        sa.Column(
            "maker_staff_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("staff_users.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column(
            "checker_staff_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("staff_users.id", ondelete="RESTRICT"),
            nullable=True,
        ),
        sa.Column("checker_note", sa.Text(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column("decided_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "status IN ('PENDING_APPROVAL', 'APPROVED', 'REJECTED', 'EXECUTED')",
            name="ck_maker_checker_status",
        ),
        sa.CheckConstraint(
            "checker_staff_id IS NULL OR checker_staff_id <> maker_staff_id",
            name="ck_maker_checker_distinct_staff",
        ),
    )

    op.create_table(
        "reconciliation_runs",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("run_date", sa.Date(), nullable=False),
        sa.Column("status", sa.String(24), nullable=False, server_default="RUNNING"),
        sa.Column("provider_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("ledger_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("mismatch_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column(
            "started_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index("ix_reconciliation_runs_run_date", "reconciliation_runs", ["run_date"])

    op.create_table(
        "reconciliation_mismatches",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "run_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("reconciliation_runs.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("reference", sa.String(64), nullable=True),
        sa.Column("provider_ref", sa.String(128), nullable=True),
        sa.Column("mismatch_type", sa.String(48), nullable=False),
        sa.Column("ledger_amount_pesewas", sa.BigInteger(), nullable=True),
        sa.Column("provider_amount_pesewas", sa.BigInteger(), nullable=True),
        sa.Column(
            "details",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
    )
    op.create_index("ix_reconciliation_mismatches_run_id", "reconciliation_mismatches", ["run_id"])

    op.create_table(
        "ops_escalations",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column(
            "transaction_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("transactions.id", ondelete="RESTRICT"),
            nullable=False,
            unique=True,
        ),
        sa.Column("reason", sa.String(200), nullable=False),
        sa.Column("status", sa.String(24), nullable=False, server_default="OPEN"),
        sa.Column(
            "assigned_staff_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("staff_users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("resolution_note", sa.Text(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
        sa.Column("resolved_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "status IN ('OPEN', 'IN_REVIEW', 'RESOLVED')",
            name="ck_ops_escalations_status",
        ),
    )

    # 12. audit
    op.create_table(
        "audit_log",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("actor_type", sa.String(24), nullable=False),
        sa.Column("actor_id", postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column("action", sa.String(64), nullable=False),
        sa.Column("resource_type", sa.String(48), nullable=False),
        sa.Column("resource_id", sa.String(64), nullable=True),
        sa.Column(
            "details",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column("request_id", sa.String(64), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )
    op.create_index("ix_audit_log_actor_id", "audit_log", ["actor_id"])
    op.create_index("ix_audit_log_action", "audit_log", ["action"])

    # 13. providers
    op.create_table(
        "dev_state",
        sa.Column("key", sa.String(64), primary_key=True),
        sa.Column("value", sa.Text(), nullable=False),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now()"),
        ),
    )

    # Database-enforced append-only protections (UPDATE, DELETE, and TRUNCATE)
    op.execute(
        """
        CREATE OR REPLACE FUNCTION forbid_mutation() RETURNS trigger AS $$
        BEGIN
          RAISE EXCEPTION '% is append-only; % is not allowed', TG_TABLE_NAME, TG_OP;
        END;
        $$ LANGUAGE plpgsql;
        """
    )
    for immutable_table in ("ledger_entries", "ledger_journals", "audit_log"):
        op.execute(
            f"""
            CREATE TRIGGER trg_{immutable_table}_append_only
              BEFORE UPDATE OR DELETE ON {immutable_table}
              FOR EACH ROW EXECUTE FUNCTION forbid_mutation();
            """
        )
        op.execute(
            f"""
            CREATE TRIGGER trg_{immutable_table}_no_truncate
              BEFORE TRUNCATE ON {immutable_table}
              FOR EACH STATEMENT EXECUTE FUNCTION forbid_mutation();
            """
        )

    # Database-enforced balanced zero-sum journal constraint at COMMIT
    op.execute(
        """
        CREATE OR REPLACE FUNCTION enforce_balanced_journal_from_entry() RETURNS trigger AS $$
        DECLARE
          net_sum BIGINT;
          entry_count INT;
        BEGIN
          SELECT COALESCE(SUM(signed_amount_pesewas), 0), COUNT(*)
            INTO net_sum, entry_count
            FROM ledger_entries
           WHERE journal_id = NEW.journal_id;
          IF entry_count < 2 OR net_sum <> 0 THEN
            RAISE EXCEPTION 'Unbalanced ledger journal %: count=%, net_sum=%',
              NEW.journal_id, entry_count, net_sum;
          END IF;
          RETURN NULL;
        END;
        $$ LANGUAGE plpgsql;
        """
    )
    op.execute(
        """
        CREATE CONSTRAINT TRIGGER trg_ledger_entries_balanced
          AFTER INSERT ON ledger_entries
          DEFERRABLE INITIALLY DEFERRED
          FOR EACH ROW EXECUTE FUNCTION enforce_balanced_journal_from_entry();
        """
    )

    op.execute(
        """
        CREATE OR REPLACE FUNCTION enforce_balanced_journal_from_journal() RETURNS trigger AS $$
        DECLARE
          net_sum BIGINT;
          entry_count INT;
        BEGIN
          SELECT COALESCE(SUM(signed_amount_pesewas), 0), COUNT(*)
            INTO net_sum, entry_count
            FROM ledger_entries
           WHERE journal_id = NEW.id;
          IF entry_count < 2 OR net_sum <> 0 THEN
            RAISE EXCEPTION 'Unbalanced ledger journal %: count=%, net_sum=%',
              NEW.id, entry_count, net_sum;
          END IF;
          RETURN NULL;
        END;
        $$ LANGUAGE plpgsql;
        """
    )
    op.execute(
        """
        CREATE CONSTRAINT TRIGGER trg_ledger_journals_balanced
          AFTER INSERT ON ledger_journals
          DEFERRABLE INITIALLY DEFERRED
          FOR EACH ROW EXECUTE FUNCTION enforce_balanced_journal_from_journal();
        """
    )

    # Least-privilege non-owner runtime database role
    app_role = os.environ.get("APP_DB_USER", "emberbank_app")
    app_password = os.environ.get("APP_DB_PASSWORD", "emberbank_app_dev_password")
    q_role = _quote_ident(app_role)
    q_pass = _quote_literal(app_password)

    op.execute(
        f"""
        DO $$
        BEGIN
          IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = { _quote_literal(app_role) }) THEN
            CREATE ROLE {q_role}
              LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD {q_pass};
          ELSE
            ALTER ROLE {q_role}
              WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD {q_pass};
          END IF;
        END
        $$;
        """
    )
    op.execute("REVOKE CREATE ON SCHEMA public FROM PUBLIC;")
    op.execute(f"REVOKE CREATE ON SCHEMA public FROM {q_role};")
    op.execute(f"GRANT USAGE ON SCHEMA public TO {q_role};")

    # Operational tables: full DML for app role, zero ownership/DDL
    operational_tables = [
        "users",
        "credentials",
        "devices",
        "sessions",
        "otp_challenges",
        "pending_registrations",
        "rate_limit_events",
        "accounts",
        "fee_limit_configs",
        "daily_usage_rollups",
        "banks",
        "recipients",
        "external_directory_accounts",
        "billers",
        "bill_customers",
        "networks",
        "quotes",
        "transactions",
        "idempotency_keys",
        "outbox_events",
        "jobs",
        "webhook_receipts",
        "holds",
        "alerts",
        "dispute_reports",
        "dispute_events",
        "staff_users",
        "staff_sessions",
        "maker_checker_requests",
        "reconciliation_runs",
        "reconciliation_mismatches",
        "ops_escalations",
        "dev_state",
    ]
    for table in operational_tables:
        op.execute(f"REVOKE ALL ON TABLE {table} FROM {q_role};")
        op.execute(f"GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE {table} TO {q_role};")

    # Append-only tables: SELECT & INSERT ONLY (no UPDATE, DELETE, TRUNCATE, TRIGGER)
    for immutable_table in ("ledger_journals", "ledger_entries", "audit_log"):
        op.execute(f"REVOKE ALL ON TABLE {immutable_table} FROM {q_role};")
        op.execute(f"GRANT SELECT, INSERT ON TABLE {immutable_table} TO {q_role};")

    # Read-only migration version access for /ready endpoint
    op.execute(f"GRANT SELECT ON TABLE alembic_version TO {q_role};")


def downgrade() -> None:
    app_role = os.environ.get("APP_DB_USER", "emberbank_app")
    q_role = _quote_ident(app_role)
    op.execute(
        f"""
        DO $$
        BEGIN
          IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = {_quote_literal(app_role)}) THEN
            REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM {q_role};
            REVOKE USAGE ON SCHEMA public FROM {q_role};
          END IF;
        END
        $$;
        """
    )

    op.execute("DROP TRIGGER IF EXISTS trg_ledger_journals_balanced ON ledger_journals;")
    op.execute("DROP TRIGGER IF EXISTS trg_ledger_entries_balanced ON ledger_entries;")
    op.execute("DROP FUNCTION IF EXISTS enforce_balanced_journal_from_journal();")
    op.execute("DROP FUNCTION IF EXISTS enforce_balanced_journal_from_entry();")

    for immutable_table in ("audit_log", "ledger_journals", "ledger_entries"):
        op.execute(f"DROP TRIGGER IF EXISTS trg_{immutable_table}_no_truncate ON {immutable_table};")
        op.execute(f"DROP TRIGGER IF EXISTS trg_{immutable_table}_append_only ON {immutable_table};")
    op.execute("DROP FUNCTION IF EXISTS forbid_mutation();")

    for table in [
        "dev_state",
        "audit_log",
        "ops_escalations",
        "reconciliation_mismatches",
        "reconciliation_runs",
        "maker_checker_requests",
        "staff_sessions",
        "staff_users",
        "dispute_events",
        "dispute_reports",
        "alerts",
        "holds",
        "ledger_entries",
        "ledger_journals",
        "webhook_receipts",
        "jobs",
        "outbox_events",
        "idempotency_keys",
        "transactions",
        "quotes",
        "networks",
        "bill_customers",
        "billers",
        "external_directory_accounts",
        "recipients",
        "banks",
        "daily_usage_rollups",
        "fee_limit_configs",
        "accounts",
        "rate_limit_events",
        "pending_registrations",
        "otp_challenges",
        "sessions",
        "devices",
        "credentials",
        "users",
    ]:
        op.drop_table(table)
