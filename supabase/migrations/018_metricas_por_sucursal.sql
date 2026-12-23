-- ==============================================================================
-- LATIDO - Migración 018: Métricas por sucursal en el panel del negocio
-- ------------------------------------------------------------------------------
--   1. `get_business_stats(p_days, p_branch_id)`: mismo resultado de siempre, con
--      filtro opcional por sucursal (compatible: llamar solo con p_days sigue igual).
--   2. `get_branch_stats(p_days)`: comparativa de TODAS las sucursales del negocio
--      (incluye las que no tienen soporte o no recibieron opiniones).
-- Ambas son SECURITY INVOKER: RLS garantiza que cada negocio vea solo lo suyo.
-- Es idempotente.
-- ==============================================================================

DROP FUNCTION IF EXISTS public.get_business_stats(integer);
DROP FUNCTION IF EXISTS public.get_business_stats(integer, uuid);

CREATE OR REPLACE FUNCTION public.get_business_stats(
  p_days      INTEGER DEFAULT 7,
  p_branch_id UUID    DEFAULT NULL
)
RETURNS JSONB
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = ''
AS $$
  WITH base AS (
    SELECT r.stars, r.tags
    FROM public.responses r
    WHERE r.business_id = public.my_business_id()
      AND (p_branch_id IS NULL OR r.branch_id = p_branch_id)
      AND r.created_at >= now() - make_interval(days => greatest(1, least(coalesce(p_days, 7), 365)))
  )
  SELECT jsonb_build_object(
    'total',        (SELECT count(*) FROM base),
    'avg',          (SELECT round(avg(stars)::numeric, 1) FROM base),
    'low',          (SELECT count(*) FROM base WHERE stars <= 2),
    'distribution', (SELECT coalesce(jsonb_object_agg(s::text, c), '{}'::jsonb)
                      FROM (SELECT stars AS s, count(*) AS c FROM base GROUP BY stars) d),
    'tags',         (SELECT coalesce(jsonb_object_agg(t, c), '{}'::jsonb)
                      FROM (SELECT unnest(tags) AS t, count(*) AS c FROM base GROUP BY 1) x)
  );
$$;

REVOKE EXECUTE ON FUNCTION public.get_business_stats(integer, uuid) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.get_business_stats(integer, uuid) TO authenticated;

DROP FUNCTION IF EXISTS public.get_branch_stats(integer);

CREATE OR REPLACE FUNCTION public.get_branch_stats(p_days INTEGER DEFAULT 30)
RETURNS JSONB
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = ''
AS $$
  WITH since AS (
    SELECT now() - make_interval(days => greatest(1, least(coalesce(p_days, 30), 365))) AS t
  )
  SELECT coalesce(jsonb_agg(row_to_json(x) ORDER BY x.total DESC, x.name), '[]'::jsonb)
  FROM (
    SELECT
      br.id   AS branch_id,
      br.name AS name,
      (SELECT count(*) FROM public.qr_codes q WHERE q.branch_id = br.id AND q.active)                   AS active_supports,
      count(r.id)                                                                                         AS total,
      round(avg(r.stars)::numeric, 1)                                                                     AS avg,
      count(r.id) FILTER (WHERE r.stars <= 2)                                                             AS low,
      (SELECT max(r2.created_at) FROM public.responses r2 WHERE r2.branch_id = br.id)                    AS last_at
    FROM public.branches br
    LEFT JOIN public.responses r
      ON r.branch_id = br.id AND r.created_at >= (SELECT t FROM since)
    WHERE br.business_id = public.my_business_id()
    GROUP BY br.id, br.name
  ) x;
$$;

REVOKE EXECUTE ON FUNCTION public.get_branch_stats(integer) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.get_branch_stats(integer) TO authenticated;
