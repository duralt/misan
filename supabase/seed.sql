-- MiSan · datos de prueba (solo local y de pruebas; nunca se sube a producción).
-- Seis personas con teléfono +1809555000N y clave «misan1234»:
--   1 Yokasta (organiza la oficina) · 2 Darío · 3 Junior (organiza Contabilidad)
--   4 Ana Lucía · 5 Eddy · 6 Marisol (sin san)

insert into auth.users (instance_id, id, aud, role, email, phone, encrypted_password,
                        email_confirmed_at, phone_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                        created_at, updated_at, confirmation_token, recovery_token,
                        email_change_token_new, email_change)
select '00000000-0000-0000-0000-000000000000',
       ('a0000000-0000-4000-8000-00000000000' || n)::uuid,
       'authenticated', 'authenticated',
       unaccent_nombre || '@misan.test',
       '1809555000' || n,
       extensions.crypt('misan1234', extensions.gen_salt('bf')),
       now(), now(),
       '{"provider":"phone","providers":["phone"]}',
       jsonb_build_object('nombre', nombre, 'apellido', apellido),
       now(), now(), '', '', '', ''
from (values
  (1, 'Yokasta', 'Pérez', 'yokasta'),
  (2, 'Darío', 'Santos', 'dario'),
  (3, 'Junior', 'Rosario', 'junior'),
  (4, 'Ana Lucía', 'Mejía', 'analucia'),
  (5, 'Eddy', 'Féliz', 'eddy'),
  (6, 'Marisol', 'Cruz', 'marisol')
) as t(n, nombre, apellido, unaccent_nombre);

insert into public.cuentas_cobro (persona_id, banco, tipo, numero, titular, documento) values
  ('a0000000-0000-4000-8000-000000000001', 'Banco Popular', 'ahorro', '780123456', 'Yokasta Pérez', '00112345670'),
  ('a0000000-0000-4000-8000-000000000003', 'Banreservas', 'corriente', '9601234567', 'Junior Rosario', '00298765432');

-- ---------- San de la oficina (activo, 3 personas, semanal) ----------
insert into public.sanes (id, nombre, modalidad, frecuencia, dias, cuota, cupo, numeros_por_fecha,
                          tope_por_persona, pago_via, orden, primer_pago, estado, clave, organizadora_id)
values ('b0000000-0000-4000-8000-000000000001', 'San de la oficina', 'igual', 'semanal', '{1}', 1000, 3, 1,
        1, 'directo', 'sorteo_app', '2026-12-07', 'activo', 'OFIC-0001', 'a0000000-0000-4000-8000-000000000001');

insert into public.miembros (id, san_id, persona_id, nombre, numeros, rol, estado, unido) values
  ('c1000000-0000-4000-8000-000000000006', 'b0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Yokasta Pérez', 1, 'organizadora', 'activo', now()),
  ('c1000000-0000-4000-8000-000000000009', 'b0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'Darío Santos', 1, 'miembro', 'activo', now()),
  ('c1000000-0000-4000-8000-000000000007', 'b0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000003', 'Junior Rosario', 1, 'miembro', 'activo', now());

insert into public.miembros_contacto (miembro_id, telefono) values
  ('c1000000-0000-4000-8000-000000000006', '+18095550001'),
  ('c1000000-0000-4000-8000-000000000009', '+18095550002'),
  ('c1000000-0000-4000-8000-000000000007', '+18095550003');

insert into public.fechas (id, san_id, n, fecha) values
  ('d1000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 1, '2026-12-07'),
  ('d1000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 2, '2026-12-14'),
  ('d1000000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', 3, '2026-12-21');

insert into public.cobros (fecha_id, miembro_id, numeros, via) values
  ('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000009', 1, 'directo'),
  ('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000006', 1, 'directo'),
  ('d1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000007', 1, 'directo');

-- En la fecha 2 (cobra Yokasta): Darío ya pagó y está confirmado; Junior envió y espera revisión.
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, revisado_por, revisado) values
  ('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000009', 'c1000000-0000-4000-8000-000000000006', 'cuota', 1000, 'confirmado', 'a0000000-0000-4000-8000-000000000001', now());
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado) values
  ('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000007', 'c1000000-0000-4000-8000-000000000006', 'cuota', 1000, 'enviado');

-- ---------- San de Contabilidad (formando, reparto guardado, por números) ----------
-- Cupo 20, 5 números por fecha, tope 6. Y4 · J4 · D3 · A3 · E6.
insert into public.sanes (id, nombre, modalidad, frecuencia, dias, cuota, cupo, numeros_por_fecha,
                          tope_por_persona, pago_via, orden, primer_pago, estado, clave, organizadora_id)
values ('b0000000-0000-4000-8000-000000000002', 'San de Contabilidad', 'por_numeros', 'quincenal', '{15,30}', 500, 20, 5,
        6, 'directo', 'a_mano', '2027-01-15', 'formando', 'CONT-0002', 'a0000000-0000-4000-8000-000000000003');

insert into public.miembros (id, san_id, persona_id, nombre, numeros, rol, estado, unido) values
  ('c2000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000001', 'Yokasta Pérez', 4, 'miembro', 'activo', now()),
  ('c2000000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000003', 'Junior Rosario', 4, 'organizadora', 'activo', now()),
  ('c2000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002', 'Darío Santos', 3, 'miembro', 'activo', now()),
  ('c2000000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000004', 'Ana Lucía Mejía', 3, 'miembro', 'activo', now()),
  ('c2000000-0000-4000-8000-000000000005', 'b0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000005', 'Eddy Féliz', 6, 'miembro', 'activo', now());

insert into public.fechas (id, san_id, n, fecha) values
  ('d2000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000002', 1, '2027-01-15'),
  ('d2000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000002', 2, '2027-01-30'),
  ('d2000000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000002', 3, '2027-02-15'),
  ('d2000000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000002', 4, '2027-02-28');

insert into public.cobros (fecha_id, miembro_id, numeros, via) values
  ('d2000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 2, 'directo'),
  ('d2000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000003', 3, 'directo'),
  ('d2000000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000001', 2, 'directo'),
  ('d2000000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000002', 3, 'directo'),
  ('d2000000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000003', 1, 'directo'),
  ('d2000000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000004', 3, 'organizadora'),
  ('d2000000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000005', 1, 'directo'),
  ('d2000000-0000-4000-8000-000000000004', 'c2000000-0000-4000-8000-000000000005', 5, 'directo');

insert into public.ajustes_recordatorios (san_id) values
  ('b0000000-0000-4000-8000-000000000001'),
  ('b0000000-0000-4000-8000-000000000002');
