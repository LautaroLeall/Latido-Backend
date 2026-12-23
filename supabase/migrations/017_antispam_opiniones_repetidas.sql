-- ==============================================================================
-- LATIDO - Migración 017: Anti-spam de opiniones repetidas (cooldown de 10 minutos)
-- ------------------------------------------------------------------------------
-- Regla de negocio:
--   * La misma persona (mismo email/teléfono, o el mismo dispositivo si es anónima)
--     SÍ puede volver a opinar, pero tienen que pasar al menos 10 minutos desde su
--     opinión anterior en ese negocio (cualquier sucursal / soporte).
--   * Tope blando por red (IP): máx. 10 opiniones cada 10 min por negocio, para no
--     castigar a todos los comensales que comparten el Wi-Fi del local.
--
-- Privacidad: la tabla `feedback_throttle` guarda SOLO hashes SHA-256 (nunca el
-- email, teléfono, IP ni identificador de dispositivo en claro), no es accesible
-- por la API y se depura sola pasadas 24 horas.
--
-- `submit_feedback` suma un parámetro opcional `p_device_id` (compatible hacia
-- atrás: los clientes viejos que no lo envían siguen funcionando).
-- Es idempotente.
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. Tabla técnica de control (solo hashes, sin acceso desde la API)
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.feedback_throttle (
  id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  business_id UUID        NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  key_hash    TEXT        NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_feedback_throttle_lookup
  ON public.feedback_throttle (business_id, key_hash, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_feedback_throttle_created
  ON public.feedback_throttle (created_at);

ALTER TABLE public.feedback_throttle ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.feedback_throttle FROM PUBLIC, anon, authenticated;

-- ------------------------------------------------------------------------------
-- 2. submit_feedback con cooldown de 10 minutos
-- ------------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.submit_feedback(text, integer, text[], text, text, text, text, text, boolean, text);

CREATE OR REPLACE FUNCTION public.submit_feedback(
  p_token             TEXT,
  p_stars             INTEGER,
  p_tags              TEXT[]  DEFAULT '{}',
  p_comment           TEXT    DEFAULT NULL,
  p_contact_name      TEXT    DEFAULT NULL,
  p_contact_email     TEXT    DEFAULT NULL,
  p_contact_phone     TEXT    DEFAULT NULL,
  p_preferred_channel TEXT    DEFAULT 'whatsapp',
  p_consent           BOOLEAN DEFAULT false,
  p_website           TEXT    DEFAULT NULL,   -- honeypot: los humanos nunca lo completan
  p_device_id         TEXT    DEFAULT NULL    -- id anónimo del navegador (anti-repetición)
)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  c_cooldown    CONSTANT INTERVAL := interval '10 minutes';
  c_ip_cap      CONSTANT INTEGER  := 10;
  v_qr          RECORD;
  v_recent      INTEGER;
  v_tags        TEXT[];
  v_comment     TEXT;
  v_name        TEXT;
  v_email       TEXT;
  v_phone       TEXT;
  v_phone_dig   TEXT;
  v_channel     TEXT;
  v_response_id UUID;
  v_contact_id  UUID;
  v_case_id     UUID;
  v_device      TEXT;
  v_ip          TEXT;
  v_ip_hash     TEXT;
  v_keys        TEXT[] := '{}';
  v_last        TIMESTAMPTZ;
  v_wait_min    INTEGER;
  v_ip_count    INTEGER;
BEGIN
  -- Honeypot: respondemos OK para no darle pistas al bot, pero no guardamos nada
  IF coalesce(btrim(p_website), '') <> '' THEN
    RETURN jsonb_build_object('success', true, 'rescue', false);
  END IF;

  IF p_stars IS NULL OR p_stars NOT BETWEEN 1 AND 5 THEN
    RAISE EXCEPTION 'Elegí una calificación de 1 a 5 estrellas' USING ERRCODE = '22023';
  END IF;

  -- QR + negocio activos
  SELECT qc.id AS qr_id,
          b.id  AS business_id,
          b.rescue_enabled,
          b.rescue_threshold,
          b.rescue_sla_minutes,
          b.avg_ticket_value
  INTO v_qr
  FROM public.qr_codes qc
  JOIN public.businesses b ON b.id = qc.business_id
  WHERE qc.token = p_token AND qc.active AND b.active;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Token de QR no válido o inactivo' USING ERRCODE = 'P0002';
  END IF;

  -- Anti-flood por QR (máx. 20 opiniones por minuto en un mismo punto físico)
  SELECT count(*) INTO v_recent
  FROM public.responses r
  WHERE r.qr_code_id = v_qr.qr_id
    AND r.created_at > now() - interval '1 minute';

  IF v_recent >= 20 THEN
    RAISE EXCEPTION 'Recibimos muchas opiniones seguidas. Probá de nuevo en un minuto.'
      USING ERRCODE = 'P0001';
  END IF;

  -- Saneamiento de etiquetas y comentario
  SELECT coalesce(array_agg(DISTINCT left(btrim(t), 30)), '{}')
  INTO v_tags
  FROM unnest(coalesce(p_tags, '{}'::TEXT[])) AS t
  WHERE btrim(t) <> '';

  IF cardinality(v_tags) > 10 THEN
    v_tags := v_tags[1:10];
  END IF;

  v_comment := nullif(left(btrim(coalesce(p_comment, '')), 1000), '');

  -- Saneamiento de contacto (opcional)
  v_name      := nullif(left(btrim(coalesce(p_contact_name, '')), 120), '');
  v_email     := nullif(lower(btrim(coalesce(p_contact_email, ''))), '');
  v_phone_dig := regexp_replace(coalesce(p_contact_phone, ''), '[^0-9]', '', 'g');
  v_phone     := nullif(v_phone_dig, '');

  IF v_name IS NOT NULL OR v_email IS NOT NULL OR v_phone IS NOT NULL THEN
    IF v_name IS NULL OR char_length(v_name) < 3 THEN
      RAISE EXCEPTION 'Ingresá tu nombre y apellido' USING ERRCODE = '22023';
    END IF;
    IF v_email IS NOT NULL AND (char_length(v_email) > 254 OR v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$') THEN
      RAISE EXCEPTION 'El formato del email no es válido' USING ERRCODE = '22023';
    END IF;
    IF v_phone IS NOT NULL AND char_length(v_phone) NOT BETWEEN 8 AND 15 THEN
      RAISE EXCEPTION 'El teléfono debe tener entre 8 y 15 dígitos' USING ERRCODE = '22023';
    END IF;
    IF v_email IS NULL AND v_phone IS NULL THEN
      RAISE EXCEPTION 'Completá al menos un medio de contacto (email o teléfono)' USING ERRCODE = '22023';
    END IF;
    IF NOT coalesce(p_consent, false) THEN
      RAISE EXCEPTION 'Necesitamos tu consentimiento para poder contactarte' USING ERRCODE = '22023';
    END IF;

    -- Canal coherente con los datos disponibles
    v_channel := coalesce(p_preferred_channel, 'whatsapp');
    IF v_channel NOT IN ('whatsapp', 'email', 'call') THEN
      v_channel := 'whatsapp';
    END IF;
    IF v_channel IN ('whatsapp', 'call') AND v_phone IS NULL THEN
      v_channel := 'email';
    ELSIF v_channel = 'email' AND v_email IS NULL THEN
      v_channel := 'whatsapp';
    END IF;
  END IF;

  -- ----------------------------------------------------------------------------
  -- Anti-repetición: misma persona / mismo dispositivo → 10 min entre opiniones
  -- ----------------------------------------------------------------------------
  DELETE FROM public.feedback_throttle WHERE created_at < now() - interval '1 day';

  v_device := CASE WHEN p_device_id ~ '^[A-Za-z0-9_-]{16,64}$' THEN p_device_id ELSE NULL END;

  IF v_email  IS NOT NULL THEN v_keys := v_keys || ('e:' || v_email);  END IF;
  IF v_phone  IS NOT NULL THEN v_keys := v_keys || ('p:' || v_phone);  END IF;
  IF v_device IS NOT NULL THEN v_keys := v_keys || ('d:' || v_device); END IF;

  -- Normalizamos a hash (el negocio entra en la sal: la misma persona en dos negocios no se cruza)
  SELECT coalesce(array_agg(encode(sha256(convert_to(v_qr.business_id::text || '|' || k, 'UTF8')), 'hex')), '{}')
  INTO v_keys
  FROM unnest(v_keys) AS k;

  IF cardinality(v_keys) > 0 THEN
    SELECT max(t.created_at) INTO v_last
    FROM public.feedback_throttle t
    WHERE t.business_id = v_qr.business_id
      AND t.key_hash = ANY (v_keys)
      AND t.created_at > now() - c_cooldown;

    IF v_last IS NOT NULL THEN
      v_wait_min := greatest(1, ceil(extract(epoch FROM (v_last + c_cooldown - now())) / 60.0)::INTEGER);
      RAISE EXCEPTION 'Ya recibimos tu opinión hace instantes. Probá de nuevo en % min para evitar duplicados.', v_wait_min
        USING ERRCODE = 'P0001';
    END IF;
  END IF;

  -- Tope blando por red (IP): protege del spam sin bloquear al Wi-Fi compartido del local
  BEGIN
    v_ip := btrim(split_part(coalesce(((current_setting('request.headers', true))::json) ->> 'x-forwarded-for', ''), ',', 1));
  EXCEPTION WHEN OTHERS THEN
    v_ip := '';
  END;

  IF coalesce(v_ip, '') <> '' THEN
    v_ip_hash := encode(sha256(convert_to(v_qr.business_id::text || '|i:' || v_ip, 'UTF8')), 'hex');

    SELECT count(*) INTO v_ip_count
    FROM public.feedback_throttle t
    WHERE t.business_id = v_qr.business_id
      AND t.key_hash = v_ip_hash
      AND t.created_at > now() - c_cooldown;

    IF v_ip_count >= c_ip_cap THEN
      RAISE EXCEPTION 'Recibimos muchas opiniones desde tu red. Probá de nuevo en unos minutos.'
        USING ERRCODE = 'P0001';
    END IF;

    v_keys := v_keys || v_ip_hash;
  END IF;

  -- 1) Respuesta anónima (el trigger asigna business_id / branch_id)
  INSERT INTO public.responses (qr_code_id, stars, tags, comment)
  VALUES (v_qr.qr_id, p_stars, v_tags, v_comment)
  RETURNING id INTO v_response_id;

  -- Registramos las huellas (hashes) para el próximo cooldown
  INSERT INTO public.feedback_throttle (business_id, key_hash)
  SELECT v_qr.business_id, k FROM unnest(v_keys) AS k;

  -- 2) Contacto aislado (solo con consentimiento)
  IF v_name IS NOT NULL THEN
    INSERT INTO public.response_contacts (response_id, full_name, email, phone, preferred_channel, consent_at)
    VALUES (v_response_id, v_name, v_email, v_phone, v_channel, now())
    RETURNING id INTO v_contact_id;

    -- 3) Caso de rescate con reloj si corresponde
    IF v_qr.rescue_enabled AND p_stars <= v_qr.rescue_threshold THEN
      INSERT INTO public.rescue_cases (
        business_id, response_id, contact_id, stars_snapshot,
        sla_due_at, status, contact_channel, avg_ticket_snapshot
      )
      VALUES (
        v_qr.business_id, v_response_id, v_contact_id, p_stars,
        now() + make_interval(mins => v_qr.rescue_sla_minutes),
        'open', v_channel, v_qr.avg_ticket_value
      )
      RETURNING id INTO v_case_id;
    END IF;
  END IF;

  RETURN jsonb_build_object('success', true, 'rescue', v_case_id IS NOT NULL);
END;
$$;

REVOKE EXECUTE ON FUNCTION public.submit_feedback(text, integer, text[], text, text, text, text, text, boolean, text, text) FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION public.submit_feedback(text, integer, text[], text, text, text, text, text, boolean, text, text) TO anon, authenticated;
