-- =============================================================================
-- LATIDO · Datos DEMO (paso 2/2): 10 negocios, sucursales, soportes y reseñas
-- -----------------------------------------------------------------------------
-- Requiere haber corrido antes: node supabase/optional/demo/crear-usuarios-demo.mjs
-- Ejecutar:  supabase.cmd db query --linked -f supabase/optional/demo/seed_demo.sql
-- Borrar:    supabase.cmd db query --linked -f supabase/optional/demo/borrar_demo.sql
--
-- Todos los negocios llevan el prefijo "DEMO · " y los clientes usan example.com.
-- Idempotente: si el dueño DEMO ya tiene negocio, lo saltea.
-- Cubre: plan Base/Plus/Premium/Personalizado, sucursal sin soporte, sucursal con
-- 2 soportes, soporte desactivado, NFC pendiente / grabado / entregado, negocio
-- suspendido, destino Panel / Google / Ambos, Modo Rescate apagado, ticket 0,
-- negocio recién dado de alta sin reseñas y casos de rescate en todos los estados.
-- =============================================================================
DO $seed$
DECLARE
  cfg JSONB := $json$[
    {"email":"demo01.latido@example.com","name":"DEMO · Cafetería Aroma","plan":"base","dest":"both","google":"https://maps.google.com/?cid=1001","ticket":9000,"q":0.80,"branches":[
      {"name":"Centro","qrs":[{"nfc":"programmed","deliv":true,"notes":"Acrílico 10x15 en barra"}]}]},
    {"email":"demo02.latido@example.com","name":"DEMO · Pizzería Don Vito","plan":"plus","dest":"panel","ticket":18000,"q":0.60,"branches":[
      {"name":"Centro","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Yerba Buena","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Tafí Viejo","qrs":[{"nfc":"programmed","deliv":false,"notes":"Listo para entregar el viernes"}]}]},
    {"email":"demo03.latido@example.com","name":"DEMO · Gimnasio Levels","plan":"plus","dest":"panel","ticket":25000,"q":0.50,"branches":[
      {"name":"Centro","qrs":[{"nfc":"programmed","deliv":true,"notes":"Recepción"},{"nfc":"programmed","deliv":true,"notes":"Vestuarios"}]},
      {"name":"Barrio Norte","qrs":[{"nfc":"programmed","deliv":true}]}]},
    {"email":"demo04.latido@example.com","name":"DEMO · Heladería Polar","plan":"premium","dest":"both","google":"https://maps.google.com/?cid=1004","ticket":7000,"q":0.85,"branches":[
      {"name":"Centro","qrs":[{"nfc":"programmed","deliv":true,"notes":"Mostrador"},{"nfc":"programmed","deliv":true,"notes":"Mesas vereda"}]},
      {"name":"Barrio Sur","qrs":[{"nfc":"programmed","deliv":true},{"nfc":"inactive","deliv":true,"active":false,"notes":"Soporte roto, reemplazado"}]},
      {"name":"Shopping Portal","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Costanera","qrs":[{"nfc":"pending","deliv":false}]}]},
    {"email":"demo05.latido@example.com","name":"DEMO · Barbería Filo","plan":"base","dest":"panel","ticket":8000,"q":0.70,"fresh":true,"branches":[
      {"name":"Casa central","qrs":[{"nfc":"pending","deliv":false,"notes":"Cliente nuevo: falta grabar NFC"}]}]},
    {"email":"demo06.latido@example.com","name":"DEMO · Restó La Esquina","plan":"custom","override":8,"dest":"both","google":"https://maps.google.com/?cid=1006","ticket":30000,"sla":30,"q":0.55,"survey":true,"branches":[
      {"name":"Salón principal","qrs":[{"nfc":"programmed","deliv":true,"notes":"Salón"},{"nfc":"programmed","deliv":true,"notes":"Terraza"}]},
      {"name":"Palermo","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Nordelta","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Belgrano","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Pilar","qrs":[{"nfc":"programmed","deliv":false}]}]},
    {"email":"demo07.latido@example.com","name":"DEMO · Farmacia Salud+","plan":"plus","dest":"panel","ticket":12000,"q":0.70,"branches":[
      {"name":"Centro","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Sucursal Sur","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Depósito","qrs":[]}]},
    {"email":"demo08.latido@example.com","name":"DEMO · Hotel Mirador","plan":"premium","dest":"google","google":"https://maps.google.com/?cid=1008","ticket":80000,"threshold":3,"q":0.75,"branches":[
      {"name":"Recepción","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Restaurante","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Spa","qrs":[{"nfc":"programmed","deliv":true}]}]},
    {"email":"demo09.latido@example.com","name":"DEMO · Lavadero Burbuja","plan":"base","dest":"panel","ticket":0,"rescue":false,"q":0.40,"branches":[
      {"name":"Central","qrs":[{"nfc":"programmed","deliv":true}]}]},
    {"email":"demo10.latido@example.com","name":"DEMO · Óptica Visión","plan":"plus","dest":"panel","ticket":40000,"q":0.70,"suspended":true,"branches":[
      {"name":"Centro","qrs":[{"nfc":"programmed","deliv":true}]},
      {"name":"Barrio Norte","qrs":[{"nfc":"programmed","deliv":true}]}]}
  ]$json$;

  tags_all   TEXT[] := ARRAY['Rapidez','Atención','Precio','Limpieza','Ambiente','Calidad'];
  firsts     TEXT[] := ARRAY['Martín','Sofía','Lucas','Camila','Joaquín','Valentina','Mateo','Julieta','Tomás','Agustina','Nicolás','Florencia','Santiago','Micaela','Federico','Rocío','Gonzalo','Milagros','Emiliano','Brenda'];
  lasts      TEXT[] := ARRAY['Gómez','Fernández','López','Díaz','Martínez','Pérez','Romero','Sosa','Torres','Álvarez','Ruiz','Herrera','Medina','Castro','Molina'];
  c_good     TEXT[] := ARRAY['Excelente atención, volvemos seguro.','Todo impecable y rápido.','Muy buena calidad, súper recomendable.','Nos atendieron re bien.','El lugar está hermoso.',NULL,NULL];
  c_mid      TEXT[] := ARRAY['Estuvo bien, pero tardaron un poco.','Precio algo elevado para lo que es.','Normal, nada especial.',NULL];
  c_bad      TEXT[] := ARRAY['Esperamos más de 40 minutos.','El baño estaba sucio.','Me cobraron mal y nadie se hizo cargo.','La atención fue muy mala.','Pedí una cosa y trajeron otra.'];
  chans      TEXT[] := ARRAY['whatsapp','whatsapp','whatsapp','email','call'];

  b JSONB; br JSONB; qr JSONB;
  v_owner UUID; v_plan UUID; v_prov JSONB; v_biz UUID; v_first_branch UUID; v_first_qr UUID;
  v_branch UUID; v_qr UUID; v_idx INT; v_bidx INT;
  v_q NUMERIC; v_thr INT; v_rescue BOOL; v_ticket NUMERIC; v_sla INT;
  rec RECORD; n INT; i INT; r FLOAT; v_stars INT; v_at TIMESTAMPTZ; v_tags TEXT[]; v_comment TEXT;
  v_resp UUID; v_contact UUID; v_fn TEXT; v_ln TEXT; v_chan TEXT; v_status TEXT; v_outcome TEXT; v_res_at TIMESTAMPTZ;
  v_seq INT := 0; v_total_biz INT := 0;
BEGIN
  PERFORM setseed(0.4242);

  FOR b IN SELECT * FROM jsonb_array_elements(cfg) LOOP
    SELECT u.id INTO v_owner FROM auth.users u WHERE lower(u.email) = b->>'email';
    IF v_owner IS NULL THEN
      RAISE NOTICE 'Falta la cuenta %, corré crear-usuarios-demo.mjs', b->>'email';
      CONTINUE;
    END IF;
    IF (SELECT business_id FROM public.profiles WHERE id = v_owner) IS NOT NULL THEN
      RAISE NOTICE '% ya tiene negocio, se saltea', b->>'email';
      CONTINUE;
    END IF;

    SELECT id INTO v_plan FROM public.plans WHERE code = b->>'plan';
    v_prov := public.admin_provision_business(
      v_owner, b->>'name', b->'branches'->0->>'name',
      (SELECT full_name FROM public.profiles WHERE id = v_owner),
      v_plan, NULLIF(b->>'override','')::INT);
    v_biz := (v_prov->>'business_id')::UUID;
    v_total_biz := v_total_biz + 1;

    v_thr    := coalesce((b->>'threshold')::INT, 2);
    v_rescue := coalesce((b->>'rescue')::BOOL, true);
    v_ticket := coalesce((b->>'ticket')::NUMERIC, 0);
    v_sla    := coalesce((b->>'sla')::INT, 60);
    v_q      := coalesce((b->>'q')::NUMERIC, 0.6);

    UPDATE public.businesses SET
      review_destination = b->>'dest',
      google_review_url  = b->>'google',
      rescue_enabled     = v_rescue,
      rescue_threshold   = v_thr,
      rescue_sla_minutes = v_sla,
      avg_ticket_value   = v_ticket,
      created_at         = now() - interval '75 days'
    WHERE id = v_biz;

    IF coalesce((b->>'survey')::BOOL, false) THEN
      INSERT INTO public.survey_questions (business_id, question_text, type, options, active, order_index)
      VALUES (v_biz, '¿Cómo estuvo tu comida hoy?', 'stars', '{}', true, 0),
             (v_biz, '¿Qué destacarías?', 'tags', ARRAY['Mozo','Comida','Tiempo de espera','Precio','Ambiente'], true, 1);
    END IF;

    -- Sucursales y soportes
    SELECT id INTO v_first_branch FROM public.branches WHERE business_id = v_biz LIMIT 1;
    SELECT id INTO v_first_qr FROM public.qr_codes WHERE business_id = v_biz LIMIT 1;
    v_bidx := 0;
    FOR br IN SELECT * FROM jsonb_array_elements(b->'branches') LOOP
      IF v_bidx = 0 THEN
        v_branch := v_first_branch;
      ELSE
        INSERT INTO public.branches (business_id, name, created_at)
        VALUES (v_biz, br->>'name', now() - interval '70 days' + make_interval(days => v_bidx))
        RETURNING id INTO v_branch;
      END IF;

      v_idx := 0;
      FOR qr IN SELECT * FROM jsonb_array_elements(br->'qrs') LOOP
        IF v_bidx = 0 AND v_idx = 0 THEN
          v_qr := v_first_qr;
        ELSE
          INSERT INTO public.qr_codes (business_id, branch_id, token)
          VALUES (v_biz, v_branch, public.generate_qr_token((b->>'name') || ' ' || (br->>'name')))
          RETURNING id INTO v_qr;
        END IF;
        UPDATE public.qr_codes SET
          nfc_status   = coalesce(qr->>'nfc', 'pending'),
          active       = coalesce((qr->>'active')::BOOL, true),
          delivered_at = CASE WHEN coalesce((qr->>'deliv')::BOOL, false) THEN now() - interval '60 days' + make_interval(days => v_bidx) END,
          kit_notes    = qr->>'notes',
          created_at   = now() - interval '70 days' + make_interval(days => v_bidx)
        WHERE id = v_qr;
        v_idx := v_idx + 1;
      END LOOP;

      -- Sucursal de alta sin soporte: si el provisioning creó un QR en la 1.ª y no corresponde, se elimina
      IF v_bidx = 0 AND jsonb_array_length(br->'qrs') = 0 THEN
        DELETE FROM public.qr_codes WHERE id = v_first_qr;
      END IF;
      v_bidx := v_bidx + 1;
    END LOOP;

    IF coalesce((b->>'fresh')::BOOL, false) THEN
      UPDATE public.businesses SET created_at = now() - interval '1 day' WHERE id = v_biz;
      UPDATE public.qr_codes SET created_at = now() - interval '1 day' WHERE business_id = v_biz;
      UPDATE public.branches SET created_at = now() - interval '1 day' WHERE business_id = v_biz;
      CONTINUE; -- recién dado de alta: sin reseñas
    END IF;

    -- Reseñas por soporte (historial de 60 días + algunas de las últimas horas)
    FOR rec IN SELECT id, active FROM public.qr_codes WHERE business_id = v_biz ORDER BY created_at LOOP
      n := CASE WHEN b->>'dest' = 'google' THEN 6 + floor(random() * 8)::INT ELSE 14 + floor(random() * 36)::INT END;
      FOR i IN 1..n LOOP
        v_seq := v_seq + 1;
        IF i <= 2 AND rec.active THEN
          v_at := now() - make_interval(mins => 5 + floor(random() * 300)::INT);
        ELSIF NOT rec.active THEN
          v_at := now() - make_interval(days => 35 + floor(random() * 25)::INT, mins => floor(random() * 1440)::INT);
        ELSE
          v_at := now() - make_interval(days => floor(random() * 60)::INT, mins => floor(random() * 1440)::INT);
        END IF;

        r := random();
        v_stars := CASE
          WHEN r < 0.30 + 0.35 * v_q THEN 5
          WHEN r < 0.55 + 0.30 * v_q THEN 4
          WHEN r < 0.72 + 0.20 * v_q THEN 3
          WHEN r < 0.86 + 0.10 * v_q THEN 2
          ELSE 1 END;

        SELECT coalesce(array_agg(t), '{}') INTO v_tags
        FROM (SELECT t FROM unnest(tags_all) t ORDER BY random() LIMIT floor(random() * 3)::INT) s;

        v_comment := CASE
          WHEN v_stars >= 4 THEN c_good[1 + floor(random() * array_length(c_good, 1))::INT]
          WHEN v_stars = 3  THEN c_mid[1 + floor(random() * array_length(c_mid, 1))::INT]
          ELSE c_bad[1 + floor(random() * array_length(c_bad, 1))::INT] END;

        INSERT INTO public.responses (qr_code_id, stars, tags, comment, created_at)
        VALUES (rec.id, v_stars, v_tags, v_comment, v_at)
        RETURNING id INTO v_resp;

        -- Contacto opcional (más frecuente en reseñas bajas)
        IF random() < (CASE WHEN v_stars <= v_thr THEN 0.75 ELSE 0.30 END) THEN
          v_fn   := firsts[1 + floor(random() * array_length(firsts, 1))::INT];
          v_ln   := lasts[1 + floor(random() * array_length(lasts, 1))::INT];
          v_chan := chans[1 + floor(random() * array_length(chans, 1))::INT];
          INSERT INTO public.response_contacts (response_id, full_name, email, phone, preferred_channel, consent_at)
          VALUES (
            v_resp, v_fn || ' ' || v_ln,
            CASE WHEN v_chan = 'email' OR random() < 0.4
                 THEN lower(translate(v_fn || '.' || v_ln, 'áéíóúÁÉÍÓÚñÑ', 'aeiouAEIOUnN')) || v_seq || '@example.com' END,
            CASE WHEN v_chan <> 'email' OR random() < 0.5
                 THEN '549381' || lpad((floor(random() * 9000000) + 1000000)::INT::TEXT, 7, '0') END,
            v_chan, v_at)
          RETURNING id INTO v_contact;

          -- Caso de rescate con estados variados según antigüedad
          IF v_rescue AND v_stars <= v_thr THEN
            r := random();
            IF v_at > now() - make_interval(mins => v_sla) THEN
              v_status := 'open';
            ELSIF v_at > now() - interval '3 days' AND r < 0.45 THEN
              v_status := 'open';           -- vencido sin atender
            ELSIF r < 0.30 THEN
              v_status := 'contacted';
            ELSE
              v_status := 'resolved';
            END IF;

            r := random();
            v_outcome := CASE WHEN v_status <> 'resolved' THEN NULL
                              WHEN r < 0.60 THEN 'recovered'
                              WHEN r < 0.85 THEN 'no_response'
                              ELSE 'declined' END;
            v_res_at := v_at + make_interval(mins => 20 + floor(random() * 600)::INT);

            INSERT INTO public.rescue_cases (
              business_id, response_id, contact_id, stars_snapshot, created_at, sla_due_at, status,
              first_contacted_at, contact_channel, message_sent, outcome, resolved_at, resolved_by,
              resolution_note, avg_ticket_snapshot, recovered_value)
            VALUES (
              v_biz, v_resp, v_contact, v_stars, v_at, v_at + make_interval(mins => v_sla), v_status,
              CASE WHEN v_status <> 'open' THEN v_at + make_interval(mins => 10 + floor(random() * (v_sla + 30))::INT) END,
              (SELECT preferred_channel FROM public.response_contacts WHERE id = v_contact),
              CASE WHEN v_status <> 'open' THEN 'Hola ' || v_fn || ', gracias por avisarnos. Lamentamos lo que pasó y queremos compensarte.' END,
              v_outcome,
              CASE WHEN v_status = 'resolved' THEN v_res_at END,
              CASE WHEN v_status = 'resolved' THEN v_owner END,
              CASE WHEN v_outcome = 'recovered' THEN 'Le invitamos la próxima visita y volvió conforme.'
                   WHEN v_outcome = 'no_response' THEN 'Le escribimos dos veces sin respuesta.'
                   WHEN v_outcome = 'declined' THEN 'Agradeció el contacto pero no quiso volver.' END,
              v_ticket,
              CASE WHEN v_outcome = 'recovered' THEN v_ticket ELSE 0 END);

            UPDATE public.response_contacts
            SET status = CASE v_status WHEN 'resolved' THEN 'resolved' WHEN 'contacted' THEN 'contacted' ELSE 'pending' END
            WHERE id = v_contact;
          END IF;
        END IF;
      END LOOP;
    END LOOP;

    -- Suspensión al final (para que el historial quede cargado)
    IF coalesce((b->>'suspended')::BOOL, false) THEN
      UPDATE public.businesses SET active = false WHERE id = v_biz;
    END IF;
  END LOOP;

  RAISE NOTICE 'Negocios DEMO creados: %', v_total_biz;
END;
$seed$;

SELECT b.name, p.code AS plan, b.active,
       (SELECT count(*) FROM public.branches x WHERE x.business_id = b.id) AS sucursales,
       (SELECT count(*) FROM public.qr_codes x WHERE x.business_id = b.id AND x.active) AS soportes_activos,
       (SELECT count(*) FROM public.responses x WHERE x.business_id = b.id) AS resenas,
       (SELECT count(*) FROM public.response_contacts x WHERE x.business_id = b.id) AS contactos,
       (SELECT count(*) FROM public.rescue_cases x WHERE x.business_id = b.id) AS rescates
FROM public.businesses b JOIN public.plans p ON p.id = b.plan_id
WHERE b.name LIKE 'DEMO · %'
ORDER BY b.name;
