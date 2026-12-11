# Iconos y configuración de recordatorios · 10/12/2026

Solicitud del owner: ampliar iconos y hacer más configurable la administración,
incluyendo el horario del recordatorio de racha. Base `main` `5230364`; se conserva
el ajuste anterior `compileSdk = 37` y la firma Android existente.

## Cambios

- Selector visual con 22 opciones para recompensas. Cinco SVG nuevos locales:
  educación, alimentación, deporte, compras y salud. Las demás opciones reutilizan
  la familia SVG existente; el color responde al tema. Los iconos explícitos se
  recuperan en ambos repositorios y se muestran en catálogo y premios.
- Acceso desde Administración a recordatorios y sincronización del dispositivo.
  Perfil mantiene ese mismo control accesible para las demás cuentas.
- Franja de inicio/fin configurable entre 08:00 y 20:59, persistida en preferencias.
  Instalaciones existentes mantienen 18:00–20:59. Horarios inválidos se rechazan
  al guardar o se restauran al predeterminado al leer.
- Cambiar un horario activo cancela/reprograma su tarea. El runner lee las
  preferencias; no se reinicia la deduplicación diaria. WorkManager evalúa cada
  15 minutos cuando la batería lo permite; no promete una alarma exacta.
- Conserva un aviso diario solo con racha activa, sin reciclaje confirmado ni
  captura pendiente de hoy y sin avisos nocturnos. Son preferencias de esta
  instalación, no una configuración global para todos los usuarios.

## Base alojada

Ejecutar **solo** `supabase/migrations/20261210000200_mobile_reward_icons.sql`
cuando C06 ya esté instalado. La migración amplía la RPC existente para admitir
`icon`, conserva administrador institucional, revisión optimista e idempotencia.
Las actualizaciones de clientes anteriores que no envían `icon` conservan su
valor. No cambia saldos, roles, políticas ni registros de reciclaje.
No se ejecutó en Supabase durante esta entrega.

## Verificación

- Análisis `lib test`: sin problemas.
- Suite final Flutter: **280 pruebas aprobadas**; incluye persistencia del horario,
  reprogramación, franja/casos de deduplicación, guardado del icono desde el
  formulario, recuperación remota y layout a 320 dp con texto 2×.
- PostgreSQL 18 local: contratos aprobados con datos sintéticos; nuevo guardado
  de icono, rechazo de clave inválida y conservación al editar con cliente viejo.
  Se corrigió la preparación del test de administrador externo: antes conservaba
  el correo institucional de la prueba anterior.
- Formato y contexto documental comprobados. Publicación en `main` solicitada
  posteriormente por el owner; no incluye despliegue de la base de datos.

El recorrido manual en Android, permisos y recepción real de notificaciones
queda pendiente. La validación local no acredita la migración del servidor.

APK release conectado compilado en 156,4 s y firma verificada, conservando el
certificado release anterior. Entrega en
`artifacts/apk-admin-config-20261210/qupawasi-admin-config-release.apk`
(84.417.916 bytes; SHA-256
`81e030140c992e4fcd7fbf13ef6b3a5eeceb7f077cb4ff9fbe3962c3747083b4`).
Incluye Supabase y el identificador público Google ya configurados. No se instaló
en el dispositivo autenticado ni se borraron datos.
