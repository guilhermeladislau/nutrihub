-- Modulo 6: Gamificacao (razao de XP e ranks)
-- A razao e imutavel: so INSERT/SELECT pelo dono. O id e um UUID v5
-- deterministico de user|event_type|reference_id, entao dois aparelhos que
-- concedem a mesma recompensa convergem para a mesma linha.

CREATE TABLE IF NOT EXISTS public.xp_ledger (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  source_domain TEXT NOT NULL CHECK (source_domain IN ('nutrition', 'body', 'workout')),
  event_type TEXT NOT NULL CHECK (char_length(event_type) <= 40),
  xp_amount INTEGER NOT NULL CHECK (xp_amount BETWEEN 1 AND 400),
  reference_id TEXT NOT NULL CHECK (char_length(reference_id) <= 80),
  local_date DATE NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, event_type, reference_id)
);

CREATE INDEX IF NOT EXISTS idx_xp_ledger_user_date
  ON public.xp_ledger (user_id, local_date);

-- Teto diario no servidor tambem (300 XP por dia de referencia).
CREATE OR REPLACE FUNCTION public.enforce_xp_daily_cap()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  used INTEGER;
BEGIN
  SELECT COALESCE(SUM(xp_amount), 0) INTO used
  FROM public.xp_ledger
  WHERE user_id = NEW.user_id AND local_date = NEW.local_date AND id <> NEW.id;
  IF used + NEW.xp_amount > 300 THEN
    RAISE EXCEPTION 'Teto diario de XP excedido';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS xp_ledger_daily_cap ON public.xp_ledger;
CREATE TRIGGER xp_ledger_daily_cap
  BEFORE INSERT ON public.xp_ledger
  FOR EACH ROW EXECUTE FUNCTION public.enforce_xp_daily_cap();

ALTER TABLE public.xp_ledger ENABLE ROW LEVEL SECURITY;

CREATE POLICY xp_ledger_select_own ON public.xp_ledger
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
CREATE POLICY xp_ledger_insert_own ON public.xp_ledger
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
-- O upsert da outbox reenvia linhas iguais: UPDATE permitido so sem mudar o valor.
CREATE POLICY xp_ledger_update_same ON public.xp_ledger
  FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.xp_ledger_immutable()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.xp_amount <> OLD.xp_amount OR NEW.event_type <> OLD.event_type
     OR NEW.reference_id <> OLD.reference_id OR NEW.user_id <> OLD.user_id THEN
    RAISE EXCEPTION 'A razao de XP e imutavel';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS xp_ledger_no_edit ON public.xp_ledger;
CREATE TRIGGER xp_ledger_no_edit
  BEFORE UPDATE ON public.xp_ledger
  FOR EACH ROW EXECUTE FUNCTION public.xp_ledger_immutable();

CREATE TABLE IF NOT EXISTS public.user_ranks (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  rank_key TEXT NOT NULL CHECK (char_length(rank_key) <= 60),
  score INTEGER NOT NULL CHECK (score BETWEEN 1 AND 1000),
  best_score INTEGER NOT NULL CHECK (best_score BETWEEN 1 AND 1000),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, rank_key)
);

ALTER TABLE public.user_ranks ENABLE ROW LEVEL SECURITY;

CREATE POLICY user_ranks_select_own ON public.user_ranks
  FOR SELECT TO authenticated USING (auth.uid() = user_id);
CREATE POLICY user_ranks_insert_own ON public.user_ranks
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
CREATE POLICY user_ranks_update_own ON public.user_ranks
  FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY user_ranks_delete_own ON public.user_ranks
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
