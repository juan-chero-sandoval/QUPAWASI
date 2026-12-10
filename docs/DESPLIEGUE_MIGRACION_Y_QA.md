# Guía de Despliegue en Supabase, Compilación de APK y QA Final (`OBS-01`–`OBS-21`)

**Destinatario:** Integrante con acceso administrativo al proyecto Supabase de Q'UPA WASI (y su agente IA).  
**Base de código requerida:** rama `main` actualizada (`bf0696d` o posterior, con las fusiones de `OBS-01`–`OBS-10` y `OBS-11`–`OBS-21`).  
**Objetivo:** Dejar la base de datos alojada en Supabase, los datos/QR de prueba y el APK conectado completamente listos para que el equipo ejecute la ronda final de pruebas en dispositivo físico y cierre todas las observaciones de `Evidencias_QUPAWASI.pdf`.

---

## 1. Reglas de Seguridad e Invariantes (Leer Antes de Ejecutar)

1. **No usar `aplicar-mobile.sql` completo si la base ya tenía C05/C06:** `supabase/preflight_mobile.sql` abortará si detecta columnas ya existentes (`activity.capture_id`, `redemptions.operation_id`, etc.). Ejecutar primero el diagnóstico de solo lectura del **Paso 1**.
2. **Conservar compatibilidad con la web desplegada:** no revocar ni modificar `public.register_recycling` ni la política `device_captures: select pending`.
3. **Nunca subir secretos al repositorio:** no commitear `SUPABASE_SERVICE_ROLE_KEY`, contraseñas de BD, tokens OAuth, keystores ni archivos `.env` o `.jks`.
4. **No borrar cuentas, saldos ni historial real** de estudiantes durante la preparación de QA.
5. **Confirmar antes de cambios opcionales de producto:** las consultas de catálogo opcional (`OBS-14`) o cambios de cooldown en producción requieren confirmación del owner.

---

## 2. Paso 0 — Sincronizar Repositorio Local con `main`

```bash
git status --short
git fetch origin
git switch main
git pull --ff-only origin main
git log -n 4 --oneline
```

Verificar que existan estos archivos en tu clon actualizado:
- [20261210000100_mobile_qr_hardening.sql](../supabase/migrations/20261210000100_mobile_qr_hardening.sql)
- [verify_mobile.sql](../supabase/verify_mobile.sql)
- [qa_expired_capture.sql](../supabase/tests/qa_expired_capture.sql)
- [optional_university_rewards.sql](../supabase/seeds/optional_university_rewards.sql)
- [validar_mobile.ps1](../scripts/validar_mobile.ps1)

---

## 3. Paso 1 — Diagnóstico de Solo Lectura en Supabase

Ejecutar en **Supabase Dashboard → SQL Editor** (o mediante herramienta MCP/CLI con sesión administrativa autorizada):

```sql
-- 1A. Verificar qué funciones móviles ya existen en public
select p.oid::regprocedure as firma
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'mobile_user_id',
    'preview_mobile_capture',
    'claim_device_capture',
    'submit_device_capture',
    '_apply_recycling_credit',
    'redeem_reward',
    'cancel_mobile_redemption'
  )
order by 1;

-- 1B. Revisar tachos activos (anotar un point_id real para pruebas QA)
select id, name, enabled, lat, lng
from public.recycle_points
order by name;

-- 1C. Revisar si existe tabla public.materials y sus códigos habilitados (ERR-001)
select to_regclass('public.materials') as tabla_materials;

-- 1D. Inspeccionar definición actual de _apply_recycling_credit (auditar cooldown ERR-003 y nombres de material ERR-001)
select pg_get_functiondef(
  to_regprocedure('public._apply_recycling_credit(uuid,text,jsonb,public.activity_source,double precision,double precision)')
) as def_apply_credit;
```

### Interpretación del diagnóstico

- **Escenario A (caso normal — el proyecto ya tenía C05/C06 aplicados):** aparecen `mobile_user_id`, `preview_mobile_capture`, `claim_device_capture`, `redeem_reward`, `cancel_mobile_redemption`. → **Ir directamente al Paso 2A.**
- **Escenario B (proyecto Supabase nuevo sin migraciones móviles previas):** faltan `mobile_user_id`, `preview_mobile_capture` y `claim_device_capture`. → **Ejecutar el Paso 2B.**

---

## 4. Paso 2 — Desplegar la Migración SQL

### Escenario A (recomendado cuando ya existe C05/C06): Migración incremental

Ejecutar **todo el contenido** de [20261210000100_mobile_qr_hardening.sql](../supabase/migrations/20261210000100_mobile_qr_hardening.sql) en el **SQL Editor** de Supabase (o vía `supabase db push` solo si tu proyecto usa historial gestionado por Supabase CLI).

Qué aplica exactamente esta migración (atómica `begin; ... commit;` + `notify pgrst, 'reload schema';`):
1. Crea `public._normalize_mobile_items(jsonb)` que normaliza `aluminum` / `aluminium` / `aluminio` / `lata` / `latas` → `can` y `botella` / `botella_pet` → `pet`, validando contra `public.materials` si existe (`ERR-001`).
2. Actualiza `submit_device_capture(...)` para normalizar y validar materiales al crear la captura.
3. Reemplaza `preview_mobile_capture(uuid)` añadiendo la columna `already_claimed boolean` (`ERR-002`) y diferenciando errores `P0001` para QR inválido, usado por otro usuario y caducado (`I2-17`).
4. Actualiza `claim_device_capture(...)` para normalizar materiales heredados (`aluminum → can`) antes de acreditar, diferenciar caducado/usado, conservar idempotencia y devolver los segundos exactos restantes si `_apply_recycling_credit` dispara un cooldown genérico (`ERR-003`).

### Escenario B (solo si la BD nunca tuvo C05/C06): Paquete completo

En PowerShell desde la raíz del repositorio:
```powershell
.\scripts\preparar_sql_mobile.ps1
```
Luego ejecutar `artifacts/c06-despliegue/aplicar-mobile.sql` en el SQL Editor de Supabase (ya incluye `preflight_mobile.sql`, C05, C06 y `20261210000100_mobile_qr_hardening.sql` en orden).

---

### Verificación post-migración obligatoria (Paso 2C)

1. Ejecutar completo [verify_mobile.sql](../supabase/verify_mobile.sql).
2. Ejecutar esta comprobación de firma y permisos:

```sql
-- Debe terminar en: "... requires_location boolean, already_claimed boolean"
select pg_get_function_result(
  to_regprocedure('public.preview_mobile_capture(uuid)')
) as retorno_preview;

-- Verificar permisos estrictos (anon=false, authenticated=true)
select
  p.oid::regprocedure as firma,
  has_function_privilege('anon', p.oid, 'execute') as anon_exec,
  has_function_privilege('authenticated', p.oid, 'execute') as auth_exec
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('preview_mobile_capture', 'claim_device_capture', '_normalize_mobile_items')
order by 1;
```

**Criterios obligatorios de aprobación del despliegue SQL:**
- `retorno_preview` contiene `already_claimed boolean`.
- `_normalize_mobile_items`: `anon_exec = false`, `auth_exec = false` (helper interno).
- `preview_mobile_capture` y `claim_device_capture`: `anon_exec = false`, `auth_exec = true`.

---

## 5. Paso 3 — Auditoría de Configuración y Preparación de Datos/QR para QA

### 3.1 Auditar materiales y cooldown (`ERR-001` y `ERR-003`)

```sql
-- Si existe tabla public.materials, comprobar que 'pet' y 'can' están habilitados:
select * from public.materials order by id;

-- Revisar settings relacionados con capturas y cooldown (si existe tabla public.settings):
select * from public.settings
where key ilike '%cooldown%' or key ilike '%capture%' or key ilike '%expiry%';
```

- **Regla `ERR-001`:** confirmar que `pet` (10 pts) y `can` (15 pts) existan y estén habilitados. Con la migración aplicada, cualquier QR viejo que traiga `aluminum` se acreditará automáticamente como `can`.
- **Regla `ERR-003`:** si el cooldown en `settings` es muy largo para las pruebas consecutivas (por ejemplo > 15 s), decidir con el equipo si se ajusta temporalmente (ej. `5` o `10` segundos) o si se conserva el valor actual para probar el nuevo **contador regresivo en pantalla** (`Disponible en XX s`). Documentar el valor real configurado.

### 3.2 Alinear copy de Yapeo en `public.rewards` (`OBS-15` — recomendado)

La app móvil ya reemplaza este texto en pantalla, pero actualizarlo en BD mantiene coherencia también en la web:

```sql
-- Previsualizar antes de actualizar
select id, title, detail from public.rewards where detail ilike '%número Yape registrado%';

-- Aplicar actualización (solo si coincide con la fila esperada)
update public.rewards
set detail = 'Presenta tu código de canje en el módulo Q’UPA WASI con tu número Yape.'
where detail ilike '%número Yape registrado%';
```

### 3.3 Catálogo extendido de recompensas (`OBS-14` — opcional, requiere aprobación del owner)

Solo si el owner decide ampliar el catálogo ahora, ejecutar [optional_university_rewards.sql](../supabase/seeds/optional_university_rewards.sql). Si se desea conservar los 6 premios exactos de las pruebas base (`I3-01`–`I3-06`), **omitir** este paso.

### 3.4 Generar capturas QR frescas y caducada para la ronda de QA (`I2-14`–`I2-20`)

Reemplazar `'ID_TACHO_PRUEBAS'` por un `id` real activo devuelto en el Paso 1B (por ejemplo, el tacho de pruebas PDF o Arquitectura):

```sql
-- A) Captura CADUCADA para desbloquear Prueba I2-17 (OBS-10)
insert into public.device_captures (id, point_id, items, raw_label, created_at, consumed)
values (
  '20000000-0000-4000-8000-000000000017',
  'ID_TACHO_PRUEBAS',
  '[{"material":"pet","qty":1}]'::jsonb,
  'qa-expired-i2-17',
  now() - interval '10 minutes',
  false
)
on conflict (id) do update
  set point_id = excluded.point_id,
      created_at = now() - interval '10 minutes',
      consumed = false;

-- B) Captura fresca con alias histórico 'aluminum' para verificar ERR-001 (I2-14 / I2-19)
insert into public.device_captures (id, point_id, items, raw_label, created_at, consumed)
values (
  '20000000-0000-4000-8000-000000000101',
  'ID_TACHO_PRUEBAS',
  '[{"material":"aluminum","qty":2}]'::jsonb,
  'qa-aluminum-alias',
  now(),
  false
)
on conflict (id) do update
  set point_id = excluded.point_id,
      items = excluded.items,
      created_at = now(),
      consumed = false;

-- C) Captura fresca de PET para probar registro + reescaneo duplicado ERR-002 (I2-15)
insert into public.device_captures (id, point_id, items, raw_label, created_at, consumed)
values (
  '20000000-0000-4000-8000-000000000102',
  'ID_TACHO_PRUEBAS',
  '[{"material":"pet","qty":2}]'::jsonb,
  'qa-pet-dup-check',
  now(),
  false
)
on conflict (id) do update
  set point_id = excluded.point_id,
      items = excluded.items,
      created_at = now(),
      consumed = false;
```

> **Nota de vigencia:** las capturas frescas (B y C) caducan según `capture_expiry_minutes` (3 min por defecto). Si se necesitan con más margen para la sesión de QA, volver a ejecutar el `insert ... on conflict do update set created_at = now(), consumed = false` justo antes de escanear, o generar los QR desde el generador habitual del proyecto usando los UUID indicados.

---

## 6. Paso 4 — Compilar e Instalar el APK Conectado Actualizado

### Opción A — Windows PowerShell (script oficial del repo)

```powershell
.\scripts\validar_mobile.ps1 -Connected `
  -SupabaseUrl "https://TU-PROYECTO.supabase.co" `
  -SupabasePublishableKey "sb_publishable_TU_CLAVE" `
  -GoogleWebClientId "TU_GOOGLE_WEB_CLIENT_ID.apps.googleusercontent.com"
```

*(Para compilar versión release firmada, añadir `-Release` después de verificar `android/key.properties` según [ENTORNO_Y_APK.md](ENTORNO_Y_APK.md)).*

### Opción B — Linux / macOS (manual equivalente)

```bash
cd apps/mobile
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug \
  --dart-define=SUPABASE_TRANSACTIONS=true \
  --dart-define=SUPABASE_URL="https://TU-PROYECTO.supabase.co" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="sb_publishable_TU_CLAVE" \
  --dart-define=GOOGLE_WEB_CLIENT_ID="TU_GOOGLE_WEB_CLIENT_ID.apps.googleusercontent.com"
```

### Verificación del artefacto e instalación en Android

```bash
# Verificar hash SHA-256 del APK generado
sha256sum apps/mobile/build/app/outputs/flutter-apk/app-debug.apk

# Instalar conservando datos en teléfono/emulador conectado por ADB
adb devices
adb install -r apps/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

---

## 7. Paso 5 — Checklist de Pruebas Manuales Finales (Cierre de `Evidencias_QUPAWASI.pdf`)

Ejecutar en dispositivo Android real con la app instalada desde `main` (`bf0696d`+):

| # | Código | Qué probar en el celular | Resultado esperado |
| --- | --- | --- | --- |
| 1 | `OBS-02` / `OBS-03` | Abrir app sin sesión; intentar entrar con correo `@gmail.com` | Aparece aviso de que se requiere Internet para login y luego funciona offline; error conciso sin repetir la bienvenida. |
| 2 | `OBS-01` | Ir a Perfil → tocar ícono de cerrar sesión → pulsar `Volver` → volver a tocar y confirmar | No cierra al primer toque; muestra modal `¿Cerrar sesión?` con advertencia contextual si hay pendientes o está offline. |
| 3 | `OBS-04` | Activar modo avión y revisar Inicio, Reciclar, Mapa y Premios | Banner muestra **`Estás sin conexión`** y texto amigable sin mencionar `SQLite`, `Modo local activo` ni `Supabase`. |
| 4 | `OBS-05` / `OBS-06` | En Mapa: probar sin conexión y luego con GPS buscando tacho más cercano | Sin conexión aparece el aviso dentro del área del mapa; distancias ≥ 1000 m se muestran en `km` (ej. `35.3 km`). |
| 5 | `OBS-07` (`ERR-001`) | Escanear QR de aluminio (`aluminum` y `can`), online y offline → reconectar | Ambos se acreditan (+15 pts/unidad) sin error `Material desconocido o inhabilitado`; lista muestra `Latas de aluminio` y `Botellas PET`. |
| 6 | `OBS-08` (`ERR-002`) | Volver a escanear un QR ya acreditado | Muestra toast informativo **`Este código QR ya fue registrado. No se agregarán EcoPuntos adicionales.`** (NO «Depósito registrado»). |
| 7 | `OBS-09` (`ERR-003`) | Escanear 2–4 QR seguidos (o provocar cooldown) | Nunca aparece el título `No se pudo actualizar`; si hay cooldown, muestra cuenta regresiva `Disponible en XX s` y luego habilita el botón. |
| 8 | `OBS-10` (`I2-17`) | Escanear QR caducado `20000000-0000-4000-8000-000000000017` | Muestra toast **`Este código QR ha caducado. Solicita un nuevo código en el tacho.`** y NO abre diálogo de guardado offline. |
| 9 | `OBS-11`–`OBS-13` | Abrir Premios (claro y oscuro) | Íconos distintos por categoría (billetera, celular, taza, hojas), tarjetas ordenadas con puntos faltantes e indicador lateral de scroll en categorías. |
| 10 | `OBS-15`–`OBS-17` | Abrir confirmación de Recarga S/1 o Yape; activar modo avión con modal abierto; reconectar y hacer doble tap rápido en `Canjear` | Muestra instrucciones claras de reclamo con código; sin red deshabilita `Canjear` en vivo; doble tap registra exactamente 1 canje. |
| 11 | `OBS-18`–`OBS-20` | Revisar «Canje registrado» en tema oscuro → `Ver código` → `Copiar código` → revisar «Mis canjes» → `Cancelar canje` | Contraste legible en oscuro, copia al portapapeles, «Mis canjes» muestra fecha/hora sin código largo de 36 chars, y cancelar advierte invalidación permanente + devolución de puntos. |
| 12 | `OBS-21` (`I3-19`) | Con un canje pendiente tras pérdida de red, reactivar Wi-Fi/datos | El canje pendiente se confirma **automáticamente** al volver Internet (toast `Canje confirmado: ...`), saldo se actualiza sin duplicados. |

---

## 8. Prompt Listo para Darle a tu IA (Integrante con Acceso a Supabase)

Copia y pega este mensaje directamente a la IA que tiene acceso a tu entorno y a Supabase:

> Necesito dejar completamente listo el backend en Supabase y el APK conectado de Q'UPA WASI para que el equipo realice las pruebas finales de aceptación de `OBS-01`–`OBS-21`.
>
> Lee `AGENTS.md`, `docs/CONTRATOS.md`, `docs/ESTADO.md` y sigue paso a paso **`docs/DESPLIEGUE_MIGRACION_Y_QA.md`**:
> 1. Verifica que estamos en `main` actualizada (`git pull --ff-only origin main`).
> 2. Ejecuta primero el diagnóstico de solo lectura del **Paso 1** sobre el proyecto Supabase conectado (sin modificar nada todavía) y repórtame si estamos en Escenario A (ya tiene C05/C06) o Escenario B, qué materiales existen en `public.materials`, qué cooldown tiene `_apply_recycling_credit` / `settings` y qué `point_id` activos existen.
> 3. Aplica la migración correspondiente (`supabase/migrations/20261210000100_mobile_qr_hardening.sql` en Escenario A) y valida inmediatamente con `supabase/verify_mobile.sql` y la comprobación de `already_claimed boolean` y permisos (`anon=false`, `authenticated=true`).
> 4. Prepara las capturas de prueba del **Paso 3.4** usando un `point_id` activo real (incluyendo la captura caducada `20000000-0000-4000-8000-000000000017` para `I2-17`) y consúltame antes de ejecutar los opcionales (cambio de cooldown, actualización de copy de Yapeo o catálogo opcional `optional_university_rewards.sql`).
> 5. Compila el APK conectado desde `main` (`scripts/validar_mobile.ps1 -Connected ...` o `flutter build apk`) con mis variables públicas (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `GOOGLE_WEB_CLIENT_ID`), calcula su SHA-256 y entrégame el resumen real de cada paso sin omitir bloqueos ni exponer secretos.
