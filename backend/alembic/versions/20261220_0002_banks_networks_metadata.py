"""Add metadata columns for banks (official_name, search_terms) and networks (helper_text, sort_order).

Revision ID: 20261220_0002
Revises: 20261214_0001
Create Date: 2026-12-20 08:15:00+00:00
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "20261220_0002"
down_revision: str | Sequence[str] | None = "20261214_0001"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("banks", sa.Column("official_name", sa.String(length=160), nullable=True))
    op.add_column("banks", sa.Column("search_terms", sa.String(length=160), nullable=True))
    op.add_column("networks", sa.Column("helper_text", sa.String(length=120), nullable=True))
    op.add_column(
        "networks",
        sa.Column("sort_order", sa.Integer(), nullable=False, server_default="0"),
    )


def downgrade() -> None:
    op.drop_column("networks", "sort_order")
    op.drop_column("networks", "helper_text")
    op.drop_column("banks", "search_terms")
    op.drop_column("banks", "official_name")
