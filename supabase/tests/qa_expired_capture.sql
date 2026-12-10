-- Procedimiento QA reproducible para desbloquear la Prueba I2-17
-- (Escaneo de un codigo QR caducado).
--
-- Ejecutar solo en un entorno de pruebas controlado (o con autorizacion del owner
-- en el proyecto de pruebas), sustituyendo 'test-point' por un id activo de
-- public.recycle_points. No contiene datos personales ni afecta saldos.

insert into public.device_captures (id, point_id, items, raw_label, created_at, consumed)
values (
  '20000000-0000-4000-8000-000000000017',
  'test-point',
  '[{"material":"pet","qty":1}]'::jsonb,
  'qa-expired-i2-17',
  now() - interval '10 minutes',
  false
)
on conflict (id) do update
  set created_at = now() - interval '10 minutes',
      consumed = false;

-- UUID a codificar en QR para probar I2-17 desde la app movil:
-- 20000000-0000-4000-8000-000000000017
-- Resultado esperado en la app:
--   Toast de error: "Este codigo QR ha caducado. Solicita un nuevo codigo en el tacho."
--   Sin acreditar EcoPuntos ni encolar el QR en modo offline.
