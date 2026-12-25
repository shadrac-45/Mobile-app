"""AST-based import boundary checker for the Ember Bank 13-module monolith.

Enforces:
1. A module may NEVER import another module's `repository` or `models`.
2. Any `router.py` may NEVER import a `repository`, `models`, or `sqlalchemy`.
3. Only the `ledger` module may import `LedgerJournal`, `LedgerEntry`, `Hold`,
   or anything from `app.modules.ledger.models` / `app.modules.ledger.repository`.
"""

from __future__ import annotations

import ast
import sys
from pathlib import Path

LEDGER_PROTECTED_SYMBOLS = frozenset({"LedgerJournal", "LedgerEntry", "Hold"})
DEFAULT_MODULES_ROOT = Path(__file__).resolve().parent.parent / "app" / "modules"


def _module_name_for_file(file_path: Path, modules_root: Path) -> str:
    rel = file_path.relative_to(modules_root)
    return rel.parts[0]


def check_file(file_path: Path, modules_root: Path) -> list[str]:
    violations: list[str] = []
    source = file_path.read_text(encoding="utf-8")
    tree = ast.parse(source, filename=str(file_path))
    owner_module = _module_name_for_file(file_path, modules_root)
    is_router = file_path.name == "router.py"

    for node in ast.walk(tree):
        if isinstance(node, ast.ImportFrom):
            target = node.module or ""
            lineno = node.lineno
            imported_names = {alias.name for alias in node.names}

            # Rule 2: routers never import sqlalchemy, repositories, or models
            if is_router:
                if target == "sqlalchemy" or target.startswith("sqlalchemy."):
                    violations.append(
                        f"{file_path}:{lineno}: router must not import '{target}'"
                    )
                if target.endswith(".repository") or target == "repository":
                    violations.append(
                        f"{file_path}:{lineno}: router must not import repository '{target}'"
                    )
                if target.endswith(".models") or target == "models":
                    violations.append(
                        f"{file_path}:{lineno}: router must not import models '{target}'"
                    )

            # Check cross-module imports: app.modules.<other>.<submod>
            if target.startswith("app.modules."):
                parts = target.split(".")
                if len(parts) >= 3:
                    target_mod = parts[2]
                    submod = parts[3] if len(parts) >= 4 else ""

                    if target_mod != owner_module:
                        if submod in {"repository", "models"}:
                            violations.append(
                                f"{file_path}:{lineno}: module '{owner_module}' must not "
                                f"import '{target}'"
                            )
                        if target_mod == "ledger" and (
                            imported_names & LEDGER_PROTECTED_SYMBOLS
                        ):
                            bad = sorted(imported_names & LEDGER_PROTECTED_SYMBOLS)
                            violations.append(
                                f"{file_path}:{lineno}: module '{owner_module}' must not "
                                f"import ledger internals {bad}"
                            )
                    elif owner_module != "ledger" and (
                        imported_names & LEDGER_PROTECTED_SYMBOLS
                    ):
                        bad = sorted(imported_names & LEDGER_PROTECTED_SYMBOLS)
                        violations.append(
                            f"{file_path}:{lineno}: non-ledger module '{owner_module}' must not "
                            f"import ledger symbols {bad}"
                        )

            # Relative imports inside router.py (e.g., from .repository import ...)
            if node.level > 0 and is_router and target in {"repository", "models"}:
                violations.append(
                    f"{file_path}:{lineno}: router must not import relative '.{target}'"
                )

            # Catch wildcard/direct ledger model names even via unusual paths
            if owner_module != "ledger" and (imported_names & LEDGER_PROTECTED_SYMBOLS):
                msg = (
                    f"{file_path}:{lineno}: only 'ledger' may import "
                    f"{sorted(imported_names & LEDGER_PROTECTED_SYMBOLS)}"
                )
                if msg not in violations:
                    violations.append(msg)

        elif isinstance(node, ast.Import):
            lineno = node.lineno
            for alias in node.names:
                name = alias.name
                if is_router and (
                    name == "sqlalchemy"
                    or name.startswith("sqlalchemy.")
                    or name.endswith(".repository")
                    or name.endswith(".models")
                ):
                    violations.append(
                        f"{file_path}:{lineno}: router must not import '{name}'"
                    )
                if name.startswith("app.modules."):
                    parts = name.split(".")
                    if len(parts) >= 4:
                        target_mod, submod = parts[2], parts[3]
                        if target_mod != owner_module and submod in {"repository", "models"}:
                            violations.append(
                                f"{file_path}:{lineno}: module '{owner_module}' must not "
                                f"import '{name}'"
                            )

    return violations


def check_boundaries(modules_root: Path = DEFAULT_MODULES_ROOT) -> list[str]:
    violations: list[str] = []
    if not modules_root.exists():
        return [f"Modules directory does not exist: {modules_root}"]
    for py_file in sorted(modules_root.rglob("*.py")):
        if "__pycache__" in py_file.parts:
            continue
        violations.extend(check_file(py_file, modules_root))
    return violations


def main() -> int:
    modules_root = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_MODULES_ROOT
    violations = check_boundaries(modules_root)
    if violations:
        print("Module boundary violations found:")
        for v in violations:
            print(f"  - {v}")
        return 1
    print(f"Boundary check passed ({modules_root}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
