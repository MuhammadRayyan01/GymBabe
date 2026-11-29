-- GymBabe bookkeeping schema reference (PostgreSQL).
<<<<<<< HEAD
=======


>>>>>>> a421d53c78acd20e724ee353d411dfd9978be68d
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE gyms (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  timezone TEXT NOT NULL DEFAULT 'Asia/Jakarta',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- user_id is the UUID from the selected authentication provider.
-- Passwords and provider secrets are not stored in this database schema.
CREATE TABLE gym_admins (
  gym_id UUID NOT NULL REFERENCES gyms(id) ON DELETE CASCADE,
  user_id UUID NOT NULL,
  display_name TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'owner' CHECK (role IN ('owner', 'admin', 'bookkeeper')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (gym_id, user_id)
);

CREATE TABLE financial_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gym_id UUID NOT NULL REFERENCES gyms(id) ON DELETE CASCADE,
  direction TEXT NOT NULL CHECK (direction IN ('income', 'expense')),
  name TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (gym_id, direction, name),
  UNIQUE (gym_id, id),
  UNIQUE (gym_id, id, direction)
);

-- One row per recorded cash event. Membership income can be recorded directly
CREATE TABLE financial_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gym_id UUID NOT NULL REFERENCES gyms(id) ON DELETE CASCADE,
  category_id UUID NOT NULL,
  direction TEXT NOT NULL CHECK (direction IN ('income', 'expense')),
  amount BIGINT NOT NULL CHECK (amount > 0),
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  payment_method TEXT NOT NULL DEFAULT 'cash'
    CHECK (payment_method IN ('cash', 'transfer', 'card', 'other')),
  description TEXT NOT NULL,
  reference TEXT,
  status TEXT NOT NULL DEFAULT 'posted' CHECK (status IN ('posted', 'voided')),
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (gym_id, id),
  FOREIGN KEY (gym_id, category_id, direction)
    REFERENCES financial_categories(gym_id, id, direction),
  FOREIGN KEY (gym_id, created_by) REFERENCES gym_admins(gym_id, user_id)
);


CREATE TABLE financial_entry_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gym_id UUID NOT NULL,
  entry_id UUID NOT NULL,
  item_name TEXT NOT NULL,
  sku TEXT,
  quantity NUMERIC(12, 3) NOT NULL CHECK (quantity > 0),
  unit_revenue BIGINT NOT NULL CHECK (unit_revenue >= 0),
  unit_cost BIGINT NOT NULL CHECK (unit_cost >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  FOREIGN KEY (gym_id, entry_id) REFERENCES financial_entries(gym_id, id) ON DELETE CASCADE
);

CREATE INDEX financial_entries_period_idx ON financial_entries(gym_id, occurred_at)
  WHERE status = 'posted';
CREATE INDEX financial_entries_category_idx ON financial_entries(gym_id, category_id, occurred_at)
  WHERE status = 'posted';
CREATE INDEX financial_entry_items_entry_idx ON financial_entry_items(gym_id, entry_id);

-- Reporting definitions:
-- Cash net = posted income - posted expenses for the selected period.
-- Product gross profit = SUM(quantity * (unit_revenue - unit_cost)) for product-sale lines.
-- Net profit for a period = income without item lines + product gross profit
-- (for income entries with item lines) - posted expenses. This avoids counting
-- product-sale revenue twice. Enforce that item lines are only attached to income
-- entries in the transaction/service layer.
