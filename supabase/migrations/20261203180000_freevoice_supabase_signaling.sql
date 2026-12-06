-- FreeVoice authenticated call signaling support.
-- Safe to apply to the existing project; the client_call_id column/index and
-- publication membership are guarded so this migration is repeatable.

ALTER TABLE public.calls
  ADD COLUMN IF NOT EXISTS client_call_id uuid NOT NULL DEFAULT gen_random_uuid();

CREATE UNIQUE INDEX IF NOT EXISTS calls_client_call_id_key
  ON public.calls (client_call_id);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'call_signals'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.call_signals;
  END IF;
END
$$;

CREATE OR REPLACE FUNCTION public.lookup_call_user_by_email(input_email text)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.id
  FROM public.users AS u
  WHERE lower(u.email) = lower(trim(input_email))
    AND u.id <> auth.uid()
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.lookup_call_user_by_email(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_call_user_by_email(text) TO authenticated;
