"""Initial Compara Food schema with optional PostgreSQL/PostGIS & pg_trgm indexes.

Revision ID: 0001_initial
Revises:
Create Date: 2026-12-03
"""

import sqlalchemy as sa

from alembic import op
from app.core.database import Base
from app.models import entities  # noqa: F401

revision = "0001_initial"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute(sa.text("CREATE EXTENSION IF NOT EXISTS postgis"))
        op.execute(sa.text("CREATE EXTENSION IF NOT EXISTS pg_trgm"))

    Base.metadata.create_all(bind=bind)

    if bind.dialect.name == "postgresql":
        op.execute(
            sa.text(
                "CREATE INDEX IF NOT EXISTS ix_restaurants_geog "
                "ON canonical_restaurants USING GIST "
                "((CAST(ST_SetSRID(ST_MakePoint(longitude, latitude), 4326) AS geography)))"
            )
        )
        op.execute(
            sa.text(
                "CREATE INDEX IF NOT EXISTS ix_restaurants_name_trgm "
                "ON canonical_restaurants USING GIN (name gin_trgm_ops)"
            )
        )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute(sa.text("DROP INDEX IF EXISTS ix_restaurants_name_trgm"))
        op.execute(sa.text("DROP INDEX IF EXISTS ix_restaurants_geog"))
    Base.metadata.drop_all(bind=bind)
