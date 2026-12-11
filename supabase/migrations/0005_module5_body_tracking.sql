-- Modulo 5: Peso, medidas e fotos de progresso
-- Pesagens e medidas sincronizam pela sync_outbox. Fotos so vao para a nuvem
-- se a pessoa ligar o backup: bucket privado, pasta = auth.uid(), acesso so
-- por URL assinada temporaria.

CREATE TABLE IF NOT EXISTS public.weight_entries (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  local_date DATE NOT NULL,
  weight_kg NUMERIC(5, 2) NOT NULL CHECK (weight_kg BETWEEN 20 AND 400),
  body_fat_percent NUMERIC(4, 1) CHECK (body_fat_percent BETWEEN 2 AND 70),
  note TEXT CHECK (char_length(note) <= 280),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, local_date)
);

CREATE TABLE IF NOT EXISTS public.body_measurements (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  local_date DATE NOT NULL,
  site TEXT NOT NULL CHECK (site IN (
    'neck', 'chest', 'waist', 'abdomen', 'hip',
    'arm_relaxed', 'arm_flexed', 'thigh', 'calf'
  )),
  value_cm NUMERIC(5, 1) NOT NULL CHECK (value_cm BETWEEN 10 AND 300),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, local_date, site)
);

-- Metadados das fotos com backup ligado (a imagem fica no Storage).
CREATE TABLE IF NOT EXISTS public.progress_photos (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  local_date DATE NOT NULL,
  pose TEXT NOT NULL CHECK (pose IN ('front', 'side', 'back')),
  storage_path TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['weight_entries', 'body_measurements', 'progress_photos']
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (auth.uid() = user_id)',
      t || '_select_own', t);
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id)',
      t || '_insert_own', t);
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id)',
      t || '_update_own', t);
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (auth.uid() = user_id)',
      t || '_delete_own', t);
  END LOOP;
END;
$$;

-- Bucket privado (sem URL publica) com limite de 5 MB por imagem.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('progress-photos', 'progress-photos', FALSE, 5242880, ARRAY['image/jpeg', 'image/png'])
ON CONFLICT (id) DO NOTHING;

CREATE POLICY "progress_photos_storage_select_own"
  ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'progress-photos' AND (storage.foldername(name))[1] = auth.uid()::text);

CREATE POLICY "progress_photos_storage_insert_own"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'progress-photos' AND (storage.foldername(name))[1] = auth.uid()::text);

CREATE POLICY "progress_photos_storage_delete_own"
  ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'progress-photos' AND (storage.foldername(name))[1] = auth.uid()::text);

-- Os arquivos do Storage sao apagados pelo app (API) antes deste RPC.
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
