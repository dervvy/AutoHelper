"""Add optional registration number to cars.

Revision ID: 0003_car_registration_number
Revises: 0002_car_updated_at
"""
from alembic import op
import sqlalchemy as sa

revision = "0003_car_registration_number"
down_revision = "0002_car_updated_at"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "cars",
        sa.Column("registration_number", sa.String(length=32), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("cars", "registration_number")
