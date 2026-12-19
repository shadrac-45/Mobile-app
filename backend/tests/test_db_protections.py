"""Raw SQL tests proving database-enforced protections under the non-owner app role."""

from __future__ import annotations

import uuid

import psycopg
import pytest
from psycopg import errors as pg_errors

from app.core.config import get_settings


def _to_psycopg_dsn(sqlalchemy_url: str) -> str:
    return sqlalchemy_url.replace("postgresql+psycopg://", "postgresql://", 1)


def _app_conn() -> psycopg.Connection[tuple[object, ...]]:
    cfg = get_settings()
    return psycopg.connect(_to_psycopg_dsn(cfg.database_url), autocommit=False)


def _owner_conn() -> psycopg.Connection[tuple[object, ...]]:
    cfg = get_settings()
    return psycopg.connect(_to_psycopg_dsn(cfg.migration_database_url), autocommit=False)


def _ensure_test_accounts(cur: psycopg.Cursor[tuple[object, ...]]) -> tuple[uuid.UUID, uuid.UUID]:
    acct_a = uuid.uuid4()
    acct_b = uuid.uuid4()
    cur.execute(
        """
        INSERT INTO accounts
            (id, user_id, account_number, account_name, account_type, status, currency)
        VALUES (%s, NULL, %s, 'Test System A', 'SYSTEM', 'ACTIVE', 'GHS'),
               (%s, NULL, %s, 'Test System B', 'SYSTEM', 'ACTIVE', 'GHS')
        """,
        (acct_a, f"SYS-T-{acct_a.hex[:10]}", acct_b, f"SYS-T-{acct_b.hex[:10]}"),
    )
    return acct_a, acct_b


def test_app_role_is_non_superuser_and_does_not_own_tables() -> None:
    cfg = get_settings()
    with _app_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT rolsuper, rolcreatedb, rolcreaterole, rolbypassrls "
                "FROM pg_roles WHERE rolname = %s",
                (cfg.app_db_user,),
            )
            row = cur.fetchone()
            assert row == (False, False, False, False)

            cur.execute(
                """
                SELECT tablename, tableowner
                FROM pg_tables
                WHERE schemaname = 'public'
                  AND tablename IN ('ledger_entries', 'ledger_journals', 'audit_log')
                """
            )
            owners = cur.fetchall()
            assert len(owners) == 3
            for table, owner in owners:
                assert owner != cfg.app_db_user, f"{cfg.app_db_user} must not own {table}"


def test_app_role_can_insert_balanced_journal_and_audit_log() -> None:
    journal_id = uuid.uuid4()
    audit_id = uuid.uuid4()
    with _app_conn() as conn:
        with conn.cursor() as cur:
            acct_a, acct_b = _ensure_test_accounts(cur)
            cur.execute(
                """
                INSERT INTO ledger_journals (id, journal_type, description)
                VALUES (%s, 'TEST_BALANCED', 'Balanced test journal')
                """,
                (journal_id,),
            )
            cur.execute(
                """
                INSERT INTO ledger_entries (
                    id, journal_id, account_id, entry_type,
                    signed_amount_pesewas, currency, description
                )
                VALUES
                    (%s, %s, %s, 'DEBIT', -5000, 'GHS', 'Debit leg'),
                    (%s, %s, %s, 'CREDIT', 5000, 'GHS', 'Credit leg')
                """,
                (uuid.uuid4(), journal_id, acct_a, uuid.uuid4(), journal_id, acct_b),
            )
            cur.execute(
                """
                INSERT INTO audit_log (id, actor_type, action, resource_type, resource_id)
                VALUES (%s, 'SYSTEM', 'TEST_EVENT', 'ledger_journals', %s)
                """,
                (audit_id, str(journal_id)),
            )
        conn.commit()


def test_app_role_cannot_update_delete_or_truncate_ledger_entries() -> None:
    with _app_conn() as conn:
        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("UPDATE ledger_entries SET description = 'tampered'")
        conn.rollback()

        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("DELETE FROM ledger_entries")
        conn.rollback()

        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("TRUNCATE TABLE ledger_entries")
        conn.rollback()


def test_app_role_cannot_update_delete_or_truncate_audit_log() -> None:
    with _app_conn() as conn:
        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("UPDATE audit_log SET action = 'TAMPERED'")
        conn.rollback()

        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("DELETE FROM audit_log")
        conn.rollback()

        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("TRUNCATE TABLE audit_log")
        conn.rollback()


def test_app_role_cannot_disable_or_drop_triggers_or_bypass_replication_role() -> None:
    with _app_conn() as conn:
        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("ALTER TABLE ledger_entries DISABLE TRIGGER ALL")
        conn.rollback()

        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("DROP TRIGGER trg_ledger_entries_append_only ON ledger_entries")
        conn.rollback()

        with conn.cursor() as cur:
            with pytest.raises(pg_errors.InsufficientPrivilege):
                cur.execute("SET session_replication_role = 'replica'")
        conn.rollback()


def test_unbalanced_journal_rejected_at_commit_as_app_role() -> None:
    # Case 1: nonzero net sum (+5000 / -4000)
    with _app_conn() as conn:
        with conn.cursor() as cur:
            acct_a, acct_b = _ensure_test_accounts(cur)
            journal_id = uuid.uuid4()
            cur.execute(
                """
                INSERT INTO ledger_journals (id, journal_type, description)
                VALUES (%s, 'TEST_UNBALANCED', 'Should fail at commit')
                """,
                (journal_id,),
            )
            cur.execute(
                """
                INSERT INTO ledger_entries (
                    id, journal_id, account_id, entry_type,
                    signed_amount_pesewas, currency, description
                )
                VALUES
                    (%s, %s, %s, 'DEBIT', -4000, 'GHS', 'Short debit'),
                    (%s, %s, %s, 'CREDIT', 5000, 'GHS', 'Over credit')
                """,
                (uuid.uuid4(), journal_id, acct_a, uuid.uuid4(), journal_id, acct_b),
            )
        with pytest.raises(pg_errors.RaiseException, match="Unbalanced ledger journal"):
            conn.commit()
        conn.rollback()

    # Case 2: single-leg entry
    with _app_conn() as conn:
        with conn.cursor() as cur:
            acct_a, _ = _ensure_test_accounts(cur)
            journal_id = uuid.uuid4()
            cur.execute(
                """
                INSERT INTO ledger_journals (id, journal_type, description)
                VALUES (%s, 'TEST_SINGLE_LEG', 'Should fail at commit')
                """,
                (journal_id,),
            )
            cur.execute(
                """
                INSERT INTO ledger_entries (
                    id, journal_id, account_id, entry_type,
                    signed_amount_pesewas, currency, description
                )
                VALUES
                    (%s, %s, %s, 'CREDIT', 5000, 'GHS', 'Lonely leg')
                """,
                (uuid.uuid4(), journal_id, acct_a),
            )
        with pytest.raises(pg_errors.RaiseException, match="Unbalanced ledger journal"):
            conn.commit()
        conn.rollback()

    # Case 3: empty journal (0 entries)
    with _app_conn() as conn:
        with conn.cursor() as cur:
            journal_id = uuid.uuid4()
            cur.execute(
                """
                INSERT INTO ledger_journals (id, journal_type, description)
                VALUES (%s, 'TEST_EMPTY', 'Should fail at commit')
                """,
                (journal_id,),
            )
        with pytest.raises(pg_errors.RaiseException, match="Unbalanced ledger journal"):
            conn.commit()
        conn.rollback()


def test_owner_role_also_blocked_by_append_only_and_truncate_triggers() -> None:
    # Ensure at least one row exists in ledger_entries and audit_log first
    journal_id = uuid.uuid4()
    with _app_conn() as conn:
        with conn.cursor() as cur:
            acct_a, acct_b = _ensure_test_accounts(cur)
            cur.execute(
                "INSERT INTO ledger_journals (id, journal_type, description) VALUES (%s, 'T', 'T')",
                (journal_id,),
            )
            cur.execute(
                """
                INSERT INTO ledger_entries (
                    id, journal_id, account_id, entry_type,
                    signed_amount_pesewas, currency, description
                )
                VALUES
                    (%s, %s, %s, 'DEBIT', -100, 'GHS', 'D'),
                    (%s, %s, %s, 'CREDIT', 100, 'GHS', 'C')
                """,
                (uuid.uuid4(), journal_id, acct_a, uuid.uuid4(), journal_id, acct_b),
            )
            cur.execute(
                "INSERT INTO audit_log (id, actor_type, action, resource_type) "
                "VALUES (%s, 'SYSTEM', 'OWNER_CHECK', 'ledger_entries')",
                (uuid.uuid4(),),
            )
        conn.commit()

    with _owner_conn() as conn:
        for stmt in (
            "UPDATE ledger_entries SET description = 'nope'",
            "DELETE FROM ledger_entries",
            "TRUNCATE TABLE ledger_entries",
            "UPDATE audit_log SET action = 'nope'",
            "DELETE FROM audit_log",
            "TRUNCATE TABLE audit_log",
        ):
            with conn.cursor() as cur:
                with pytest.raises(pg_errors.RaiseException, match="append-only"):
                    cur.execute(stmt)
            conn.rollback()
