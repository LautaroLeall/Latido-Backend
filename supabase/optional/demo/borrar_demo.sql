-- =============================================================================
-- LATIDO · Borrar TODOS los datos DEMO en un solo paso
-- Ejecutar:  supabase.cmd db query --linked -f supabase/optional/demo/borrar_demo.sql
-- Elimina los negocios "DEMO · ..." (en cascada: sucursales, soportes, reseñas,
-- contactos, rescates, encuestas, anti-spam) y las cuentas demoNN.latido@example.com.
-- No toca ningún otro negocio ni cuenta.
-- =============================================================================
DELETE FROM public.businesses
WHERE owner_id IN (SELECT id FROM auth.users WHERE email LIKE 'demo__.latido@example.com');

DELETE FROM auth.users WHERE email LIKE 'demo__.latido@example.com';

SELECT
  (SELECT count(*) FROM public.businesses WHERE name LIKE 'DEMO · %')            AS negocios_demo_restantes,
  (SELECT count(*) FROM auth.users WHERE email LIKE 'demo__.latido@example.com') AS cuentas_demo_restantes;
