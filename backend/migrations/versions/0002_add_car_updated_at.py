"""Add cars.updated_at and populate existing rows (schema v2).

Revision ID: 0002_car_updated_at
Revises: 0001_initial
"""
from alembic import op
import sqlalchemy as sa

revision = "0002_car_updated_at"
down_revision = "0001_initial"
branch_labels = None
depends_on = None


def upgrade() -> None:
    with op.batch_alter_table("cars") as batch_op:
        batch_op.add_column(sa.Column("updated_at", sa.DateTime(), nullable=True))
    op.execute("UPDATE cars SET updated_at = created_at WHERE updated_at IS NULL")
    with op.batch_alter_table("cars") as batch_op:
        batch_op.alter_column(
            "updated_at",
            existing_type=sa.DateTime(),
            nullable=False,
            server_default=sa.text("CURRENT_TIMESTAMP"),
        )


def downgrade() -> None:
    with op.batch_alter_table("cars") as batch_op:
        batch_op.drop_column("updated_at")
