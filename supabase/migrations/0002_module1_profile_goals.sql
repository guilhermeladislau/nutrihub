-- Modulo 1: Perfil Fisiologico, Metas Personalizadas e Historico de Vigencias

CREATE TABLE IF NOT EXISTS public.user_profiles (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
  birth_date DATE NOT NULL,
  sex TEXT NOT NULL CHECK (sex IN ('male', 'female')),
  height_cm NUMERIC(5, 1) NOT NULL CHECK (height_cm BETWEEN 120 AND 230),
  weight_kg NUMERIC(5, 1) NOT NULL CHECK (weight_kg BETWEEN 30 AND 300),
  body_fat_percent NUMERIC(4, 1) CHECK (body_fat_percent BETWEEN 3 AND 60),
  activity_level TEXT NOT NULL
    CHECK (activity_level IN ('sedentary', 'light', 'moderate', 'active', 'very_active')),
  goal TEXT NOT NULL CHECK (goal IN ('cut', 'maintain', 'bulk')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "user_profiles_select_own"
  ON public.user_profiles
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "user_profiles_insert_own"
  ON public.user_profiles
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "user_profiles_update_own"
  ON public.user_profiles
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "user_profiles_delete_own"
  ON public.user_profiles
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- Historico append-only: a meta vigente em D e o maior valid_from <= D.
CREATE TABLE IF NOT EXISTS public.nutrition_targets_history (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  valid_from TIMESTAMPTZ NOT NULL,
  kcal INTEGER NOT NULL CHECK (kcal > 0),
  protein_g INTEGER NOT NULL CHECK (protein_g >= 0),
  carbs_g INTEGER NOT NULL CHECK (carbs_g >= 0),
  fat_g INTEGER NOT NULL CHECK (fat_g >= 0),
  fiber_g INTEGER NOT NULL CHECK (fiber_g >= 0),
  water_ml INTEGER NOT NULL CHECK (water_ml >= 0),
  source TEXT NOT NULL CHECK (source IN ('suggested', 'manual')),
  bmr_formula TEXT NOT NULL CHECK (bmr_formula IN ('mifflin_st_jeor', 'katch_mcardle')),
  bmr_kcal INTEGER NOT NULL,
  tdee_kcal INTEGER NOT NULL,
  goal TEXT NOT NULL CHECK (goal IN ('cut', 'maintain', 'bulk')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_nutrition_targets_user_valid
  ON public.nutrition_targets_history (user_id, valid_from DESC);

ALTER TABLE public.nutrition_targets_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY "nutrition_targets_select_own"
  ON public.nutrition_targets_history
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "nutrition_targets_insert_own"
  ON public.nutrition_targets_history
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

-- O cliente usa upsert (outbox reenviada apos falha de rede), que exige UPDATE.
CREATE POLICY "nutrition_targets_update_own"
  ON public.nutrition_targets_history
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "nutrition_targets_delete_own"
  ON public.nutrition_targets_history
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- Atualiza a exclusao LGPD para cobrir as tabelas do Modulo 1.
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

  DELETE FROM public.nutrition_targets_history WHERE user_id = current_uid;
  DELETE FROM public.user_profiles WHERE user_id = current_uid;
  DELETE FROM public.diagnostic_entries WHERE user_id = current_uid;
  DELETE FROM public.privacy_consents WHERE user_id = current_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_account_data() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_my_account_data() TO authenticated;
