"""Initial schema v1.

Revision ID: 0001_initial
Revises:
"""
from alembic import op
import sqlalchemy as sa

revision = "0001_initial"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "users",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("login", sa.String(length=80), nullable=False),
        sa.Column("password_hash", sa.String(length=255), nullable=False),
        sa.Column("created_at", sa.DateTime(), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
    )
    op.create_index("ix_users_login", "users", ["login"], unique=True)

    op.create_table(
        "user_sessions",
        sa.Column("id", sa.String(length=64), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("expires_at", sa.DateTime(), nullable=False),
        sa.Column("revoked_at", sa.DateTime(), nullable=True),
        sa.Column("created_at", sa.DateTime(), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
    )
    op.create_index("ix_user_sessions_user_id", "user_sessions", ["user_id"])

    op.create_table(
        "cars",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("owner_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("brand", sa.String(length=80), nullable=False),
        sa.Column("model", sa.String(length=100), nullable=False),
        sa.Column("year", sa.Integer(), nullable=False),
        sa.Column("mileage", sa.Integer(), nullable=False),
        sa.Column("engine_type", sa.String(length=40), nullable=False),
        sa.Column("fuel_type", sa.String(length=40), nullable=False),
        sa.Column("created_at", sa.DateTime(), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.CheckConstraint("year >= 1900 AND year <= 2200", name="ck_cars_year"),
        sa.CheckConstraint("mileage >= 0", name="ck_cars_mileage"),
    )
    op.create_index("ix_cars_owner_id", "cars", ["owner_id"])

    op.create_table(
        "maintenance_records",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("car_id", sa.Integer(), sa.ForeignKey("cars.id", ondelete="CASCADE"), nullable=False),
        sa.Column("service_date", sa.Date(), nullable=False),
        sa.Column("mileage", sa.Integer(), nullable=False),
        sa.Column("record_type", sa.String(length=30), nullable=False),
        sa.Column("description", sa.String(length=2000), nullable=False),
        sa.Column("cost", sa.Numeric(12, 2), nullable=False),
        sa.Column("idempotency_key", sa.String(length=64), nullable=True),
        sa.Column("created_at", sa.DateTime(), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.CheckConstraint("mileage >= 0", name="ck_maintenance_mileage"),
        sa.CheckConstraint("cost >= 0", name="ck_maintenance_cost"),
        sa.UniqueConstraint("idempotency_key", name="uq_maintenance_idempotency_key"),
    )
    op.create_index("ix_maintenance_records_car_id", "maintenance_records", ["car_id"])

    op.create_table(
        "maintenance_parts",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("maintenance_record_id", sa.Integer(), sa.ForeignKey("maintenance_records.id", ondelete="CASCADE"), nullable=False),
        sa.Column("name", sa.String(length=160), nullable=False),
        sa.Column("part_number", sa.String(length=100), nullable=True),
        sa.Column("quantity", sa.Numeric(10, 2), nullable=False),
        sa.Column("unit_price", sa.Numeric(12, 2), nullable=False),
        sa.CheckConstraint("quantity > 0", name="ck_parts_quantity"),
        sa.CheckConstraint("unit_price >= 0", name="ck_parts_unit_price"),
    )
    op.create_index("ix_maintenance_parts_maintenance_record_id", "maintenance_parts", ["maintenance_record_id"])


def downgrade() -> None:
    op.drop_index("ix_maintenance_parts_maintenance_record_id", table_name="maintenance_parts")
    op.drop_table("maintenance_parts")
    op.drop_index("ix_maintenance_records_car_id", table_name="maintenance_records")
    op.drop_table("maintenance_records")
    op.drop_index("ix_cars_owner_id", table_name="cars")
    op.drop_table("cars")
    op.drop_index("ix_user_sessions_user_id", table_name="user_sessions")
    op.drop_table("user_sessions")
    op.drop_index("ix_users_login", table_name="users")
    op.drop_table("users")
