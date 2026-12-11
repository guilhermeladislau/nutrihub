-- Modulo 4: Registro por voz
-- Memoria pessoal (termo falado -> alimento confirmado). O audio da fala NUNCA
-- e persistido: vive so durante a requisicao da Edge Function parse-voice-meal.

CREATE TABLE IF NOT EXISTS public.voice_food_aliases (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  alias_key TEXT NOT NULL CHECK (char_length(alias_key) BETWEEN 1 AND 120),
  food_id TEXT NOT NULL,
  portion_unit_key TEXT,
  confirm_count INTEGER NOT NULL DEFAULT 1 CHECK (confirm_count >= 1),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, alias_key)
);

ALTER TABLE public.voice_food_aliases ENABLE ROW LEVEL SECURITY;

CREATE POLICY "voice_food_aliases_select_own"
  ON public.voice_food_aliases
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "voice_food_aliases_insert_own"
  ON public.voice_food_aliases
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "voice_food_aliases_update_own"
  ON public.voice_food_aliases
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "voice_food_aliases_delete_own"
  ON public.voice_food_aliases
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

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
