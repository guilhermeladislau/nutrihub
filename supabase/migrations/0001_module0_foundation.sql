-- Modulo 0: Fundacao, Conformidade LGPD e Row Level Security (RLS)

CREATE TABLE IF NOT EXISTS public.privacy_consents (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  policy_version TEXT NOT NULL,
  health_data_consent BOOLEAN NOT NULL,
  clinical_disclaimer_ack BOOLEAN NOT NULL,
  ai_ephemeral_processing_consent BOOLEAN NOT NULL DEFAULT FALSE,
  consented_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  revoked_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_privacy_consents_user_date
  ON public.privacy_consents (user_id, consented_at DESC);

ALTER TABLE public.privacy_consents ENABLE ROW LEVEL SECURITY;

CREATE POLICY "privacy_consents_select_own"
  ON public.privacy_consents
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "privacy_consents_insert_own"
  ON public.privacy_consents
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "privacy_consents_update_own"
  ON public.privacy_consents
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "privacy_consents_delete_own"
  ON public.privacy_consents
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.diagnostic_entries (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_diagnostic_entries_user_date
  ON public.diagnostic_entries (user_id, created_at DESC);

ALTER TABLE public.diagnostic_entries ENABLE ROW LEVEL SECURITY;

CREATE POLICY "diagnostic_entries_select_own"
  ON public.diagnostic_entries
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "diagnostic_entries_insert_own"
  ON public.diagnostic_entries
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "diagnostic_entries_update_own"
  ON public.diagnostic_entries
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "diagnostic_entries_delete_own"
  ON public.diagnostic_entries
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- Exclusao completa dos dados de dominio do usuario autenticado (LGPD)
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

  DELETE FROM public.diagnostic_entries WHERE user_id = current_uid;
  DELETE FROM public.privacy_consents WHERE user_id = current_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_account_data() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_my_account_data() TO authenticated;
