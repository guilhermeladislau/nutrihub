-- Modulo 7: Alimentos personalizados (formulario, voz e rotulo)
-- Nutrientes por 100 g (ou 100 ml), como o catalogo local. O id e texto
-- ('custom-<uuid v7>') porque meal_entries.food_id ja aponta para ids de
-- varias fontes ('taco-3', 'off-789...').

CREATE TABLE IF NOT EXISTS public.custom_foods (
  id TEXT PRIMARY KEY CHECK (id LIKE 'custom-%'),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (char_length(name) BETWEEN 2 AND 120),
  brand TEXT CHECK (char_length(brand) <= 80),
  barcode TEXT CHECK (char_length(barcode) <= 32),
  is_liquid BOOLEAN NOT NULL DEFAULT FALSE,
  kcal_100g NUMERIC(7, 1) NOT NULL CHECK (kcal_100g BETWEEN 0 AND 950),
  protein_g_100g NUMERIC(6, 1) NOT NULL CHECK (protein_g_100g BETWEEN 0 AND 100),
  carbs_g_100g NUMERIC(6, 1) NOT NULL CHECK (carbs_g_100g BETWEEN 0 AND 100),
  fat_g_100g NUMERIC(6, 1) NOT NULL CHECK (fat_g_100g BETWEEN 0 AND 100),
  fiber_g_100g NUMERIC(6, 1) NOT NULL DEFAULT 0 CHECK (fiber_g_100g BETWEEN 0 AND 100),
  sodium_mg_100g NUMERIC(8, 1) CHECK (sodium_mg_100g BETWEEN 0 AND 40000),
  saturated_fat_g_100g NUMERIC(6, 1) CHECK (saturated_fat_g_100g BETWEEN 0 AND 100),
  -- [{unit_key, label, grams, is_default}]
  portions JSONB NOT NULL DEFAULT '[]'::JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS custom_foods_user_idx
  ON public.custom_foods (user_id, updated_at DESC);

ALTER TABLE public.custom_foods ENABLE ROW LEVEL SECURITY;

CREATE POLICY custom_foods_select_own ON public.custom_foods
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
CREATE POLICY custom_foods_insert_own ON public.custom_foods
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
CREATE POLICY custom_foods_update_own ON public.custom_foods
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY custom_foods_delete_own ON public.custom_foods
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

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

  DELETE FROM public.custom_foods WHERE user_id = current_uid;
  DELETE FROM public.user_ranks WHERE user_id = current_uid;
  DELETE FROM public.xp_ledger WHERE user_id = current_uid;
  DELETE FROM public.progress_photos WHERE user_id = current_uid;
  DELETE FROM public.body_measurements WHERE user_id = current_uid;
  DELETE FROM public.weight_entries WHERE user_id = current_uid;
  DELETE FROM public.voice_food_aliases WHERE user_id = current_uid;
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
