"""Deterministic OpenAPI 3.1 schema exporter.

Usage:
    python -m scripts.export_openapi [output_path]
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from app.core.config import Settings
from app.main import create_app


def export_openapi(output_path: Path) -> None:
    cfg = Settings(dev_tools_enabled=False, scenario_switch_enabled=False)
    app = create_app(cfg)
    schema = app.openapi()
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(
        json.dumps(schema, sort_keys=True, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Exported OpenAPI schema ({len(schema.get('paths', {}))} paths) to {output_path}")


def main() -> None:
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("openapi.json")
    export_openapi(target)


if __name__ == "__main__":
    main()
