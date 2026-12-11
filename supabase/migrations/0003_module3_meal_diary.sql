-- Modulo 3: Diario Alimentar (refeicoes, registros, favoritos e combos)
-- O cliente envia upserts/deletes pela sync_outbox; RLS limita tudo ao dono.

CREATE TABLE IF NOT EXISTS public.meal_slots (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  slot_key TEXT NOT NULL,
  name TEXT NOT NULL CHECK (char_length(name) BETWEEN 1 AND 60),
  sort_order INTEGER NOT NULL,
  is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  default_time TEXT CHECK (default_time ~ '^[0-2][0-9]:[0-5][0-9]$'),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_meal_slots_user
  ON public.meal_slots (user_id, sort_order);

ALTER TABLE public.meal_slots ENABLE ROW LEVEL SECURITY;

CREATE POLICY "meal_slots_select_own"
  ON public.meal_slots
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "meal_slots_insert_own"
  ON public.meal_slots
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "meal_slots_update_own"
  ON public.meal_slots
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "meal_slots_delete_own"
  ON public.meal_slots
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- Snapshot nutricional no momento do registro (historico nao muda se o
-- catalogo for atualizado). food_id e texto: 'taco-3', 'off-789...', etc.
CREATE TABLE IF NOT EXISTS public.meal_entries (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  local_date DATE NOT NULL,
  slot_id UUID NOT NULL REFERENCES public.meal_slots(id) ON DELETE CASCADE,
  food_id TEXT NOT NULL,
  food_name TEXT NOT NULL,
  food_source TEXT NOT NULL,
  portion_unit_key TEXT NOT NULL,
  portion_label TEXT NOT NULL,
  portion_grams NUMERIC(8, 2) NOT NULL CHECK (portion_grams > 0),
  quantity NUMERIC(8, 2) NOT NULL CHECK (quantity > 0),
  grams NUMERIC(9, 2) NOT NULL CHECK (grams > 0),
  kcal NUMERIC(8, 2) NOT NULL CHECK (kcal >= 0),
  protein_g NUMERIC(8, 2) NOT NULL CHECK (protein_g >= 0),
  carbs_g NUMERIC(8, 2) NOT NULL CHECK (carbs_g >= 0),
  fat_g NUMERIC(8, 2) NOT NULL CHECK (fat_g >= 0),
  fiber_g NUMERIC(8, 2) NOT NULL CHECK (fiber_g >= 0),
  sodium_mg NUMERIC(9, 2) CHECK (sodium_mg >= 0),
  entry_source TEXT NOT NULL
    CHECK (entry_source IN ('search', 'recent', 'favorite', 'combo', 'copy', 'barcode', 'voice')),
  is_estimated BOOLEAN NOT NULL DEFAULT FALSE,
  logged_at TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_meal_entries_user_date
  ON public.meal_entries (user_id, local_date);

ALTER TABLE public.meal_entries ENABLE ROW LEVEL SECURITY;

CREATE POLICY "meal_entries_select_own"
  ON public.meal_entries
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "meal_entries_insert_own"
  ON public.meal_entries
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "meal_entries_update_own"
  ON public.meal_entries
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "meal_entries_delete_own"
  ON public.meal_entries
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.favorite_foods (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  food_id TEXT NOT NULL,
  item JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, food_id)
);

ALTER TABLE public.favorite_foods ENABLE ROW LEVEL SECURITY;

CREATE POLICY "favorite_foods_select_own"
  ON public.favorite_foods
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "favorite_foods_insert_own"
  ON public.favorite_foods
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "favorite_foods_update_own"
  ON public.favorite_foods
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "favorite_foods_delete_own"
  ON public.favorite_foods
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.favorite_meals (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (char_length(name) BETWEEN 1 AND 80),
  items JSONB NOT NULL CHECK (jsonb_typeof(items) = 'array'),
  default_slot_key TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.favorite_meals ENABLE ROW LEVEL SECURITY;

CREATE POLICY "favorite_meals_select_own"
  ON public.favorite_meals
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "favorite_meals_insert_own"
  ON public.favorite_meals
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "favorite_meals_update_own"
  ON public.favorite_meals
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "favorite_meals_delete_own"
  ON public.favorite_meals
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- Atualiza a exclusao LGPD para cobrir as tabelas do Modulo 3.
CREATE OR REPLACE FUNCTION public.delete_my_account_data()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  current_uid UUID := auth.uid();
BEGIN
  IF current_uid IS NULL THEN
    RAISE EXCEPTION 'Autenticacao obrigatoria para excluir dados.';
  END IF;

  DELETE FROM public.meal_entries WHERE user_id = current_uid;
  DELETE FROM public.meal_slots WHERE user_id = current_uid;
  DELETE FROM public.favorite_foods WHERE user_id = current_uid;
  DELETE FROM public.favorite_meals WHERE user_id = current_uid;
  DELETE FROM public.nutrition_targets_history WHERE user_id = current_uid;
  DELETE FROM public.user_profiles WHERE user_id = current_uid;
  DELETE FROM public.diagnostic_entries WHERE user_id = current_uid;
  DELETE FROM public.privacy_consents WHERE user_id = current_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_account_data() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_my_account_data() TO authenticated;

-- Cache compartilhado de produtos com codigo de barras (Open Food Facts).
-- Qualquer usuario autenticado le; a primeira contribuicao vale (sem UPDATE),
-- evitando que um cliente sobrescreva o produto de outro.
CREATE TABLE IF NOT EXISTS public.food_products (
  barcode TEXT PRIMARY KEY CHECK (barcode ~ '^[0-9]{8,14}$'),
  food JSONB NOT NULL CHECK (jsonb_typeof(food) = 'object'),
  source TEXT NOT NULL CHECK (source IN ('off')),
  contributed_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.food_products ENABLE ROW LEVEL SECURITY;

CREATE POLICY "food_products_select_authenticated"
  ON public.food_products
  FOR SELECT
  TO authenticated
  USING (TRUE);

CREATE POLICY "food_products_insert_own_contribution"
  ON public.food_products
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = contributed_by);
