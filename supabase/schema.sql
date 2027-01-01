-- ============================================================================
-- HustlePOS — Supabase Multi-Tenant Schema, Monetization & Super-Admin Portal
-- Run this in your Supabase Dashboard -> SQL Editor.
-- ============================================================================

-- 1. Platform Admins (You / Codegraspers Technologies)
-- Insert your own Supabase auth.users UUID here after signing up:
--   INSERT INTO public.platform_admins (user_id, email) VALUES ('<your-uuid>', 'you@example.com');
CREATE TABLE IF NOT EXISTS public.platform_admins (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Helper: returns true if the current authenticated user is a platform admin.
CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_admins WHERE user_id = auth.uid()
  );
$$;

-- 2. Shops (Tenants) + Subscription / Monetization State
CREATE TABLE IF NOT EXISTS public.shops (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  business_name TEXT NOT NULL,
  shop_type TEXT NOT NULL DEFAULT 'Tuckshop / Grocery',
  enabled_modules JSONB NOT NULL DEFAULT '["groceries"]'::jsonb,
  primary_currency TEXT NOT NULL DEFAULT 'USD',
  zig_rate_per_usd DOUBLE PRECISION NOT NULL DEFAULT 27.0,
  -- Registration & Approval fields
  owner_name TEXT,
  owner_phone TEXT,
  owner_email TEXT,
  approval_status TEXT NOT NULL DEFAULT 'pending' CHECK (approval_status IN ('pending', 'approved', 'rejected')),
  registration_notes TEXT,
  approved_at TIMESTAMPTZ,
  -- Monetization fields
  plan TEXT NOT NULL DEFAULT 'free' CHECK (plan IN ('free', 'pro')),
  subscription_expires_at TIMESTAMPTZ,
  is_waived BOOLEAN NOT NULL DEFAULT FALSE,
  waiver_reason TEXT,
  is_suspended BOOLEAN NOT NULL DEFAULT FALSE,
  last_synced_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Safe migrations when re-running schema.sql on an existing project
ALTER TABLE public.shops ADD COLUMN IF NOT EXISTS owner_name TEXT;
ALTER TABLE public.shops ADD COLUMN IF NOT EXISTS owner_phone TEXT;
ALTER TABLE public.shops ADD COLUMN IF NOT EXISTS owner_email TEXT;
ALTER TABLE public.shops ADD COLUMN IF NOT EXISTS approval_status TEXT NOT NULL DEFAULT 'pending';
ALTER TABLE public.shops ADD COLUMN IF NOT EXISTS registration_notes TEXT;
ALTER TABLE public.shops ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;

-- 3. Branches (Multi-branch ready; defaults to 'main')
CREATE TABLE IF NOT EXISTS public.branches (
  id TEXT NOT NULL,
  shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
  name TEXT NOT NULL DEFAULT 'Main Branch',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (shop_id, id)
);

-- 4. Staff / Cashiers (Multi-cashier ready)
CREATE TABLE IF NOT EXISTS public.staff (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
  branch_id TEXT NOT NULL DEFAULT 'main',
  full_name TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'cashier' CHECK (role IN ('owner', 'manager', 'cashier')),
  pin_hash TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 5. Products
CREATE TABLE IF NOT EXISTS public.products (
  id UUID PRIMARY KEY,
  shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
  branch_id TEXT NOT NULL DEFAULT 'main',
  module_id TEXT NOT NULL,
  name TEXT NOT NULL,
  sku TEXT,
  barcode TEXT,
  category TEXT NOT NULL DEFAULT 'General',
  price_usd DOUBLE PRECISION NOT NULL,
  cost_usd DOUBLE PRECISION NOT NULL DEFAULT 0,
  unit_type TEXT NOT NULL DEFAULT 'unit',
  stock_qty DOUBLE PRECISION NOT NULL DEFAULT 0,
  reorder_level DOUBLE PRECISION NOT NULL DEFAULT 5,
  is_favorite BOOLEAN NOT NULL DEFAULT FALSE,
  is_alcoholic BOOLEAN NOT NULL DEFAULT FALSE,
  expiry_date TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

-- 6. Sales & Sale Items
CREATE TABLE IF NOT EXISTS public.sales (
  id UUID PRIMARY KEY,
  shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
  branch_id TEXT NOT NULL DEFAULT 'main',
  cashier_id UUID,
  cashier_name TEXT DEFAULT 'Owner',
  device_id TEXT,
  receipt_number TEXT NOT NULL,
  currency_code TEXT NOT NULL,
  total_usd DOUBLE PRECISION NOT NULL,
  total_zig DOUBLE PRECISION NOT NULL,
  exchange_rate DOUBLE PRECISION NOT NULL,
  payment_method TEXT NOT NULL,
  amount_tendered DOUBLE PRECISION NOT NULL,
  change_given DOUBLE PRECISION NOT NULL DEFAULT 0,
  change_left DOUBLE PRECISION NOT NULL DEFAULT 0,
  customer_contact TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.sale_items (
  id UUID PRIMARY KEY,
  shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
  sale_id UUID NOT NULL REFERENCES public.sales(id) ON DELETE CASCADE,
  product_id UUID NOT NULL,
  product_name TEXT NOT NULL,
  quantity DOUBLE PRECISION NOT NULL,
  unit_price_usd DOUBLE PRECISION NOT NULL,
  line_total_usd DOUBLE PRECISION NOT NULL,
  is_deposit BOOLEAN NOT NULL DEFAULT FALSE
);

-- 7. Stock Movements (Append-only event log for multi-device safety)
CREATE TABLE IF NOT EXISTS public.stock_movements (
  id UUID PRIMARY KEY,
  shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
  branch_id TEXT NOT NULL DEFAULT 'main',
  product_id UUID NOT NULL,
  cashier_id UUID,
  cashier_name TEXT DEFAULT 'Owner',
  device_id TEXT,
  movement_type TEXT NOT NULL,
  quantity_delta DOUBLE PRECISION NOT NULL,
  reason TEXT,
  reference_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. Expenses
CREATE TABLE IF NOT EXISTS public.expenses (
  id UUID PRIMARY KEY,
  shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
  branch_id TEXT NOT NULL DEFAULT 'main',
  cashier_id UUID,
  cashier_name TEXT DEFAULT 'Owner',
  category TEXT NOT NULL,
  description TEXT NOT NULL,
  currency_code TEXT NOT NULL,
  amount_usd DOUBLE PRECISION NOT NULL,
  amount_zig DOUBLE PRECISION NOT NULL,
  exchange_rate DOUBLE PRECISION NOT NULL,
  payment_method TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Helper: checks if auth.uid() owns the given shop_id
CREATE OR REPLACE FUNCTION public.owns_shop(target_shop_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.shops
    WHERE id = target_shop_id AND owner_user_id = auth.uid()
  );
$$;

-- ============================================================================
-- Row-Level Security (RLS)
-- ============================================================================
ALTER TABLE public.platform_admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;

-- Platform admins can view their own admin row
DROP POLICY IF EXISTS "Admins read own row" ON public.platform_admins;
CREATE POLICY "Admins read own row"
  ON public.platform_admins FOR SELECT
  USING (user_id = auth.uid());

-- Shops: owners manage their shop; platform admins can view & update plans
DROP POLICY IF EXISTS "Owners and admins can select shops" ON public.shops;
CREATE POLICY "Owners and admins can select shops"
  ON public.shops FOR SELECT
  USING (owner_user_id = auth.uid() OR public.is_platform_admin());

DROP POLICY IF EXISTS "Owners can insert own shop" ON public.shops;
CREATE POLICY "Owners can insert own shop"
  ON public.shops FOR INSERT
  WITH CHECK (owner_user_id = auth.uid());

DROP POLICY IF EXISTS "Owners and admins can update shops" ON public.shops;
CREATE POLICY "Owners and admins can update shops"
  ON public.shops FOR UPDATE
  USING (owner_user_id = auth.uid() OR public.is_platform_admin());

-- Prevent non-admin users from modifying billing/admin-only fields
CREATE OR REPLACE FUNCTION public.protect_shop_billing_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  IF NOT public.is_platform_admin() THEN
    IF TG_OP = 'INSERT' THEN
      NEW.approval_status := 'pending';
      NEW.approved_at := NULL;
      NEW.plan := 'free';
      NEW.subscription_expires_at := NULL;
      NEW.is_waived := FALSE;
      NEW.waiver_reason := NULL;
      NEW.is_suspended := FALSE;
    ELSIF TG_OP = 'UPDATE' THEN
      NEW.owner_user_id := OLD.owner_user_id;
      NEW.approval_status := OLD.approval_status;
      NEW.approved_at := OLD.approved_at;
      NEW.plan := OLD.plan;
      NEW.subscription_expires_at := OLD.subscription_expires_at;
      NEW.is_waived := OLD.is_waived;
      NEW.waiver_reason := OLD.waiver_reason;
      NEW.is_suspended := OLD.is_suspended;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_shop_billing ON public.shops;
CREATE TRIGGER trg_protect_shop_billing
  BEFORE INSERT OR UPDATE ON public.shops
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_shop_billing_fields();

-- Shop-scoped tables: owner or platform admin
DROP POLICY IF EXISTS "Shop access branches" ON public.branches;
CREATE POLICY "Shop access branches" ON public.branches
  FOR ALL USING (public.owns_shop(shop_id) OR public.is_platform_admin());

DROP POLICY IF EXISTS "Shop access staff" ON public.staff;
CREATE POLICY "Shop access staff" ON public.staff
  FOR ALL USING (public.owns_shop(shop_id) OR public.is_platform_admin());

DROP POLICY IF EXISTS "Shop access products" ON public.products;
CREATE POLICY "Shop access products" ON public.products
  FOR ALL USING (public.owns_shop(shop_id) OR public.is_platform_admin());

DROP POLICY IF EXISTS "Shop access sales" ON public.sales;
CREATE POLICY "Shop access sales" ON public.sales
  FOR ALL USING (public.owns_shop(shop_id) OR public.is_platform_admin());

DROP POLICY IF EXISTS "Shop access sale_items" ON public.sale_items;
CREATE POLICY "Shop access sale_items" ON public.sale_items
  FOR ALL USING (public.owns_shop(shop_id) OR public.is_platform_admin());

DROP POLICY IF EXISTS "Shop access stock_movements" ON public.stock_movements;
CREATE POLICY "Shop access stock_movements" ON public.stock_movements
  FOR ALL USING (public.owns_shop(shop_id) OR public.is_platform_admin());

DROP POLICY IF EXISTS "Shop access expenses" ON public.expenses;
CREATE POLICY "Shop access expenses" ON public.expenses
  FOR ALL USING (public.owns_shop(shop_id) OR public.is_platform_admin());

-- ============================================================================
-- Storage Bucket for .db Backups
-- ============================================================================
INSERT INTO storage.buckets (id, name, public)
VALUES ('shop-backups', 'shop-backups', false)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Owners manage own shop backups" ON storage.objects;
CREATE POLICY "Owners manage own shop backups"
  ON storage.objects FOR ALL
  USING (
    bucket_id = 'shop-backups'
    AND (
      public.owns_shop((storage.foldername(name))[1]::uuid)
      OR public.is_platform_admin()
    )
  )
  WITH CHECK (
    bucket_id = 'shop-backups'
    AND (
      public.owns_shop((storage.foldername(name))[1]::uuid)
      OR public.is_platform_admin()
    )
  );

-- ============================================================================
-- Self-Service Account Deletion (Required for Google Play / App Store)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.delete_my_account()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, storage
AS $$
DECLARE
  v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated.';
  END IF;

  IF public.is_platform_admin() THEN
    RAISE EXCEPTION 'Platform admins cannot self-delete from the app.';
  END IF;

  DELETE FROM storage.objects
  WHERE bucket_id = 'shop-backups'
    AND (storage.foldername(name))[1] IN (
      SELECT id::text FROM public.shops WHERE owner_user_id = v_uid
    );

  DELETE FROM auth.users WHERE id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_account() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_my_account() TO authenticated;
