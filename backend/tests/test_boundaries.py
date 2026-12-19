from pathlib import Path

from scripts.check_boundaries import DEFAULT_MODULES_ROOT, check_boundaries


def test_real_modules_respect_boundaries() -> None:
    violations = check_boundaries(DEFAULT_MODULES_ROOT)
    assert violations == [], f"Unexpected boundary violations: {violations}"


def test_boundary_checker_catches_cross_module_repository_import(tmp_path: Path) -> None:
    mod_a = tmp_path / "payments"
    mod_b = tmp_path / "accounts"
    mod_a.mkdir()
    mod_b.mkdir()
    (mod_a / "service.py").write_text(
        "from app.modules.accounts.repository import AccountRepo\n", encoding="utf-8"
    )
    violations = check_boundaries(tmp_path)
    assert len(violations) == 1
    assert "must not import 'app.modules.accounts.repository'" in violations[0]


def test_boundary_checker_catches_cross_module_model_import(tmp_path: Path) -> None:
    mod_a = tmp_path / "disputes"
    mod_a.mkdir()
    (mod_a / "service.py").write_text(
        "from app.modules.payments.models import Transaction\n", encoding="utf-8"
    )
    violations = check_boundaries(tmp_path)
    assert len(violations) == 1
    assert "must not import 'app.modules.payments.models'" in violations[0]


def test_boundary_checker_catches_router_importing_repository_and_sqlalchemy(
    tmp_path: Path,
) -> None:
    mod = tmp_path / "customers"
    mod.mkdir()
    (mod / "router.py").write_text(
        "from sqlalchemy.orm import Session\nfrom .repository import repo\n",
        encoding="utf-8",
    )
    violations = check_boundaries(tmp_path)
    assert any("sqlalchemy.orm" in v for v in violations)
    assert any("relative '.repository'" in v for v in violations)


def test_boundary_checker_catches_non_ledger_importing_ledger_entry(tmp_path: Path) -> None:
    mod = tmp_path / "payments"
    mod.mkdir()
    (mod / "service.py").write_text(
        "from app.modules.ledger.models import LedgerEntry\n", encoding="utf-8"
    )
    violations = check_boundaries(tmp_path)
    assert any("LedgerEntry" in v for v in violations)
