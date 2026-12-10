# Especificación de Requisitos — Servicios en Segundo Plano para Q'UPA WASI

**Proyecto:** Q'UPA WASI (Aplicación móvil Android de reciclaje universitario — UNP).  
**Stack base:** Flutter/Dart (Clean Architecture + MVVM), Drift/SQLite v4 (`connected_cache`, `sync_outbox`), `FlutterSecureStorage`, `SharedPreferencesAsync` y Supabase (Auth PKCE + RPCs transaccionales).  
**Propósito:** Definir de manera formal y accionable los **requisitos funcionales (RF)**, **requisitos no funcionales (RNF)**, la arquitectura de integración y los criterios de verificación para incorporar **servicios en segundo plano** útiles, seguros y eficientes en batería dentro de Q'UPA WASI.

---

## 1. Diagnóstico Actual vs. Capacidades Objetivo

Actualmente, Q'UPA WASI ya posee la base de persistencia offline (`sync_outbox`, `connected_cache` y `pendingReward`), pero **toda sincronización depende de que la aplicación esté abierta en primer plano** (`WidgetsBindingObserver` + `ConnectionViewModel`). No existe ningún componente nativo Android (`WorkManager`, `Service` ni `BroadcastReceiver`) configurado en [AndroidManifest.xml](../apps/mobile/android/app/src/main/AndroidManifest.xml).

| Capacidad | Estado actual (`main`) | Con Servicios en Segundo Plano |
| --- | --- | --- |
| Escaneo QR offline + cerrar la app | Queda en SQLite; **no se envía** hasta reabrir la app | **`SSB-01` (`WorkManager`)** lo sincroniza automáticamente en cuanto el teléfono recupera Internet, incluso con la app cerrada |
| Canje pendiente (`pendingReward`) al recuperar red con app minimizada | Solo se reintenta al volver a abrir la app | **`SSB-01`** completa el canje idempotente en segundo plano y avisa con notificación local |
| Actualización de catálogo de tachos y recompensas | Solo al abrir la app con red o pulsar Actualizar | **`SSB-02`** refresca `connected_cache` periódicamente en segundo plano para garantizar datos vigentes sin conexión |
| Prevención de pérdida de racha (`streak_days`) | Sin recordatorios; el alumno debe acordarse | **`SSB-03`** evalúa localmente si el alumno recicló hoy y envía 1 recordatorio discreto opt-in en horario hábil |
| Limpieza de borradores, caché obsoleta y envíos vencidos | Manual / al iniciar sesión | **`SSB-04`** mantiene SQLite compacto, detecta envíos irrecuperables y limpia residuos automáticamente |

---

## 2. Catálogo de Servicios en Segundo Plano Propuestos

Para cumplir con las políticas modernas de Android (API 31–36 / Android 12–16, Doze Mode y App Standby Buckets), la arquitectura se basa en **Android WorkManager** (`workmanager` en Flutter) junto con **notificaciones locales** (`flutter_local_notifications`), evitando servicios persistentes innecesarios (`ForegroundService` continuo) o rastreo GPS en segundo plano.

| Código | Servicio / Worker | Tipo de ejecución | Disparador | Restricciones (`Constraints`) | Valor directo para Q'UPA WASI |
| --- | --- | --- | --- | --- | --- |
| **`SSB-01`** | **Sincronización Diferida de Operaciones Offline** (`OutboxSyncWorker`) | `OneTimeWorkRequest` (único por usuario, política `keep`/`replace` con backoff exponencial) | Al encolar cualquier ítem en `sync_outbox` (`claim_capture`, `update_note`) o crear `pendingReward` sin conexión | `NetworkType.connected` | Evita que las capturas QR expiren (`capture_expiry_minutes`) y acredita EcoPuntos/canjes sin obligar a mantener la app abierta |
| **`SSB-02`** | **Actualización Periódica de Catálogo y Perfil** (`CatalogRefreshWorker`) | `PeriodicWorkRequest` (cada 6–12 h, ventana flexible) | Registro al iniciar sesión institucional válida | `NetworkType.connected` + `requiresBatteryNotLow: true` | Mantiene actualizados tachos activos, coordenadas, stock de premios y saldo en `connected_cache` para zonas del campus sin señal |
| **`SSB-03`** | **Recordatorio de Racha y Alertas de Sincronización** (`StreakReminderWorker` + notificaciones locales) | `PeriodicWorkRequest` (1 vez al día en franja 18:00–20:00) + notificación puntual disparada por `SSB-01` | Opt-in del estudiante desde Perfil y resultado de `SSB-01` | Ninguna de red (evalúa `connected_cache` local); `requiresBatteryNotLow: true` | Aumenta retención y reciclaje diario protegiendo `streak_days` y confirmando al estudiante cuando sus envíos offline se acreditan |
| **`SSB-04`** | **Mantenimiento e Higiene de Almacenamiento Local** (`LocalMaintenanceWorker`) | `PeriodicWorkRequest` (semanal) | Registro al inicializar la app | `requiresBatteryNotLow: true` + `requiresDeviceIdle: true` (si el SO lo admite) | Depura borradores vencidos, limpia cachés huérfanos de sesiones pasadas y marca ítems `sync_outbox` que excedieron su límite de reintentos |
| **`SSB-05`** | **Trabajo Expedito para Cierre de Envío en Curso** (`ExpeditedSyncWork`, opcional acotado) | `OneTimeWorkRequest` con `OutOfQuotaPolicy` (`expedited` corto < 30 s, degradable a trabajo normal) | Al pasar la app a segundo plano con envíos `pending` recién creados y red activa | `NetworkType.connected` | Permite terminar un lote recién escaneado si el usuario bloquea la pantalla inmediatamente, sin recurrir a un `ForegroundService` permanente |

### Servicios descartados deliberadamente (anti-patrones)

- **Geolocalización continua en segundo plano (`ACCESS_BACKGROUND_LOCATION`):** descartada por privacidad, consumo de batería y política de Google Play. El GPS en Q'UPA WASI se consulta únicamente bajo demanda en Mapa o al validar un tacho con `requires_location = true` ([CONTRATOS.md](CONTRATOS.md)).
- **`ForegroundService` permanente 24/7:** descartado porque drena batería, muestra una notificación fija intrusiva y es restringido por Android 14–16 (`foregroundServiceType="dataSync"` con límite de 6 h). `WorkManager` resuelve todos los casos de Q'UPA WASI de forma nativa y eficiente.

---

## 3. Requisitos Funcionales (RF)

### 3.1 `SSB-01` — Sincronización Diferida de Operaciones Offline

#### `RF-BG-01` — Programación automática al encolar operaciones offline
- **Descripción:** Cada vez que el usuario encola un depósito QR (`OutboxKind.claimCapture`), una actualización de nota (`OutboxKind.updateNote`) en `sync_outbox`, o queda un canje pendiente (`pendingReward`) por pérdida de red, la app debe programar automáticamente un trabajo único `qupawasi.bg.outbox_sync` en `WorkManager` con restricción `NetworkType.connected`.
- **Reglas de negocio:** Usar `ExistingWorkPolicy.replace` o `keep` para no multiplicar tareas paralelas; si la app permanece en primer plano y recupera conexión antes de que corra el worker, ambos mecanismos deben coordinarse sin duplicar envíos.
- **Criterio de aceptación:** Escanear un QR en modo avión y cerrar la app programa 1 tarea única visible en `WorkManager`; al desactivar modo avión (con la app cerrada), el worker arranca automáticamente.

#### `RF-BG-02` — Procesamiento FIFO e idempotente de `sync_outbox` en segundo plano
- **Descripción:** Al ejecutarse en un isolate headless (`@pragma('vm:entry-point')`), `OutboxSyncWorker` debe abrir `AppDatabase`, leer los ítems en estado `pending` de `sync_outbox` para el usuario autenticado en orden FIFO (`created_at ASC, id ASC`) y enviarlos mediante las RPCs oficiales (`claim_device_capture`, `update_recycling_note`).
- **Reglas de negocio:**
  - Éxito: eliminar el ítem de `sync_outbox` y contar `+1` sincronizado.
  - Error transitorio de red (`SocketException`, `TimeoutException`, `ClientException`) o cooldown temporal del servidor (`Espera N segundos...`): detener el lote conservando el ítem en `pending` y retornar `Result.retry()` para que `WorkManager` reintente con backoff exponencial.
  - Error definitivo de negocio (`PostgrestException` `P0001` distinto de cooldown, p. ej. QR caducado o ya usado por otro): marcar el ítem como `failed` con `error_message` legible en `sync_outbox` y continuar con el siguiente ítem sin entrar en bucle infinito.
- **Criterio de aceptación:** Lote de 3 depósitos offline (2 válidos + 1 caducado) ejecutado en segundo plano acredita los 2 válidos, marca 1 como `failed` para revisión y termina sin reintentos infinitos.

#### `RF-BG-03` — Confirmación automática de `pendingReward` en segundo plano
- **Descripción:** En la misma ejecución de `OutboxSyncWorker`, si existe un canje pendiente persistido en `qupawasi.remote.pending.<userId>`, el worker debe invocar `redeem_reward(p_reward_id, p_operation_id)` reutilizando exactamente el mismo `operationId`.
- **Reglas de negocio:** Si el servidor responde éxito, eliminar `pendingReward` y refrescar saldo/canjes en `connected_cache`. Si responde `P0001` definitivo (agotado/saldo insuficiente), limpiar `pendingReward` y registrar el aviso para el usuario. Si falla por red, conservar `pendingReward` y retornar `Result.retry()`.
- **Criterio de aceptación:** Un canje interrumpido por desconexión se confirma estando la app cerrada al volver Internet, descontando los puntos exactamente una vez y conservando un único registro en `redemptions`.

#### `RF-BG-04` — Actualización inmediata de `connected_cache` tras sincronizar
- **Descripción:** Si `OutboxSyncWorker` sincroniza al menos 1 operación exitosa, debe refrescar `profile`, `activity` (página 0) y `redemptions` (página 0) en la tabla `connected_cache` de SQLite.
- **Criterio de aceptación:** Al reabrir la app (incluso si volvió a quedarse sin señal después de la sincronización en background), el estudiante ve de inmediato su saldo e historial ya actualizados.

#### `RF-BG-05` — Notificación local de resultado de sincronización en segundo plano
- **Descripción:** Cuando `OutboxSyncWorker` finalice con al menos 1 envío exitoso o 1 envío que requiere revisión (`failed`) **y la app esté en segundo plano**, debe mostrar una notificación local resumen (si el usuario concedió permiso).
- **Textos esperados:**
  - Éxito: *«Reciclajes sincronizados — Se acreditaron N movimiento(s) en tu cuenta Q’UPA WASI.»*
  - Revisión requerida: *«Envíos pendientes por revisar — Algunos registros no pudieron enviarse. Toca para ver detalles.»*
  - Canje confirmado: *«Canje confirmado — Tu recompensa ya está disponible en Mis canjes.»*
- **Criterio de aceptación:** Tocar la notificación abre la app directamente en la pestaña correspondiente (`Reciclar` o `Premios`).

---

### 3.2 `SSB-02` — Actualización Periódica de Catálogo y Perfil

#### `RF-BG-06` — Registro de sincronización periódica autenticada
- **Descripción:** Al completar el inicio de sesión con cuenta institucional `@alumnos.unp.edu.pe`, la app debe registrar un trabajo periódico único `qupawasi.bg.catalog_refresh` (frecuencia configurable, por defecto cada 12 horas; mínimo permitido por Android: 15 minutos) con restricciones `NetworkType.connected` y `requiresBatteryNotLow: true`.
- **Criterio de aceptación:** Solo existe 1 registro periódico activo por dispositivo; reabrir la app no duplica trabajos periódicos (`ExistingPeriodicWorkPolicy.keep`).

#### `RF-BG-07` — Refresco silencioso de `connected_cache`
- **Descripción:** `CatalogRefreshWorker` consulta en solo lectura `profiles`, `recycle_points` (activos), `rewards` (habilitados) y las primeras 30 filas de `activity` y `redemptions`, actualizando `connected_cache` en SQLite sin mostrar notificaciones intrusivas ni interrumpir al usuario.
- **Reglas de negocio:** Si existen operaciones pendientes en `sync_outbox` o `pendingReward`, delega o ejecuta primero la lógica de `SSB-01` antes de sobreescribir caché para no pisar notas locales pendientes.
- **Criterio de aceptación:** Un cambio de precio/stock o un nuevo tacho publicado desde `/admin` aparece disponible offline tras la ejecución del worker periódico.

#### `RF-BG-08` — Registro de trazabilidad de última sincronización
- **Descripción:** Tanto `SSB-01` como `SSB-02` deben guardar en preferencias/SQLite la marca temporal UTC de última sincronización exitosa (`lastBackgroundSyncAt`) y resultado resumido (`ok` / `partial` / `failed`), consultable de forma discreta en la pestaña Perfil o en la tarjeta de estado de sincronización.
- **Criterio de aceptación:** El estudiante o evaluador puede verificar fecha y hora exacta de la última sincronización en segundo plano sin abrir logs técnicos.

---

### 3.3 `SSB-03` — Recordatorio de Racha y Preferencias de Notificaciones

#### `RF-BG-09` — Control opt-in desde Perfil
- **Descripción:** En la pestaña Perfil (modo conectado), ofrecer una sección **«Notificaciones y segundo plano»** con interruptores independientes persistidos en `SharedPreferencesAsync` (`qupawasi.v1.*`):
  1. *«Sincronización automática en segundo plano»* (activo por defecto en modo conectado).
  2. *«Avisos de sincronización completada»* (opt-in tras conceder permiso).
  3. *«Recordatorio diario de racha»* (opt-in; desactivado hasta que el usuario lo habilite).
- **Reglas de negocio:** Al activar cualquier interruptor que requiera notificaciones en Android 13+, solicitar el permiso `POST_NOTIFICATIONS` con explicación previa clara; si el usuario lo deniega, mantener desactivado el aviso visual sin desactivar la sincronización silenciosa de datos.
- **Criterio de aceptación:** Cambiar un interruptor persiste tras reiniciar el dispositivo y programa o cancela el worker correspondiente de inmediato.

#### `RF-BG-10` — Evaluación local de riesgo de pérdida de racha
- **Descripción:** Si *«Recordatorio diario de racha»* está activo, `StreakReminderWorker` se ejecuta una vez al día en franja horaria permitida (18:00–20:00 hora local) leyendo únicamente `connected_cache` (sin exigir red).
- **Reglas de negocio:**
  - Solo notifica si `streak_days >= 1` **Y** no existe ningún movimiento `type == 'recycle'` con fecha local igual al día actual **Y** no existen depósitos `claim_capture` en `sync_outbox` creados hoy.
  - Garantizar **máximo 1 notificación por día calendario** (persistiendo `lastStreakReminderDate` en formato `YYYY-MM-DD`).
  - No mostrar nunca notificaciones en horario nocturno (21:00–07:59).
- **Criterio de aceptación:** Si el estudiante ya recicló hoy (online u offline), el worker termina en silencio sin notificar; si tiene racha activa y aún no recicló hoy, emite exactamente 1 recordatorio.

#### `RF-BG-11` — Navegación contextual desde notificaciones locales (Deep Link interno)
- **Descripción:** Cada notificación local emitida por `SSB-01` o `SSB-03` debe incluir un `payload` estructurado mínimo (ej. `{"targetTab": 1}` para Reciclar o `{"targetTab": 3}` para Premios) que, al tocarse, abra `ConnectedPages` directamente en la pestaña correspondiente.
- **Criterio de aceptación:** Tocar una notificación con la app en background o cerrada abre directamente la pestaña objetivo sin excepciones ni pantallas en blanco.

---

### 3.4 `SSB-04` — Mantenimiento e Higiene de Almacenamiento Local

#### `RF-BG-12` — Limpieza periódica de datos temporales y expirados
- **Descripción:** `LocalMaintenanceWorker` corre semanalmente para:
  1. Eliminar entradas en `connected_cache` pertenecientes a `user_id` distintos del usuario actualmente autenticado.
  2. Marcar como `failed` con mensaje explicativo (*«Este registro superó el tiempo máximo de envío»*) los ítems `claim_capture` en `sync_outbox` que lleven más de un umbral configurable (p. ej. 24 horas) sin poder acreditarse por expiración del recibo.
  3. Eliminar borradores huérfanos antiguos (`form_drafts`) con más de 30 días de antigüedad.
- **Reglas de negocio:** Nunca eliminar registros locales del modo académico offline (`recycling_records`, `redemptions` locales) ni ítems `sync_outbox` recientes pendientes de red.
- **Criterio de aceptación:** Tras simular entradas caducadas/huérfanas y ejecutar el worker, se depuran solo los residuos definidos sin afectar datos activos del usuario.

---

### 3.5 Transversales — Ciclo de Vida de Sesión y Seguridad Funcional

#### `RF-BG-13` — Cancelación total al cerrar sesión o rechazar cuenta no institucional
- **Descripción:** Al ejecutar `onSignOut()` en [connected_app.dart](../apps/mobile/lib/presentation/account/connected_app.dart) o al bloquear una cuenta en [institutional_account_gate.dart](../apps/mobile/lib/presentation/account/institutional_account_gate.dart), se deben cancelar **todos** los trabajos activos y periódicos en `WorkManager` (`cancelAll()`), limpiar notificaciones pendientes de la sesión anterior y evitar cualquier ejecución posterior sin sesión.
- **Criterio de aceptación:** Tras cerrar sesión, ningún worker realiza peticiones a Supabase ni emite notificaciones de la cuenta anterior.

#### `RF-BG-14` — Revalidación de sesión y refresh de token en isolate headless
- **Descripción:** Antes de invocar cualquier RPC desde un worker en segundo plano, este debe leer la sesión persistida en `FlutterSecureStorage` (`qupawasi.auth.<host>`), refrescar el token si el `access_token` expiró y validar `InstitutionalAccountPolicy.allows(email)` exactamente igual que en primer plano.
- **Reglas de negocio:** Si el `refresh_token` fue revocado o la sesión ya no es válida, el worker no reintenta indefinidamente: aborta limpiamente (`Result.success()` sin borrar `sync_outbox`) y marca un indicador interno para pedir re-autenticación al abrir la app.
- **Criterio de aceptación:** Un worker con token expirado pero `refresh_token` válido refresca y sincroniza correctamente; uno con sesión revocada no genera tormentas de reintentos ni pierde los ítems en `sync_outbox`.

#### `RF-BG-15` — Exclusión automática en compilación académica 100% offline
- **Descripción:** Cuando la app se compila en su variante académica local predeterminada (`SUPABASE_TRANSACTIONS=false`), **NO se deben programar `SSB-01` ni `SSB-02`** ni realizar conexiones de red en segundo plano, preservando el invariante offline de Unidad II ([AGENTS.md](../AGENTS.md)).
- **Criterio de aceptación:** En compilación por defecto (`SUPABASE_TRANSACTIONS=false`), no existe tráfico de red ni workers conectados registrados.

---

## 4. Requisitos No Funcionales (RNF)

### 4.1 Rendimiento, Batería y Cuotas del Sistema Operativo

| Código | Categoría | Requisito cuantificable | Verificación |
| --- | --- | --- | --- |
| **`RNF-BG-01`** | Tiempo de ejecución | Cada ejecución de `OutboxSyncWorker` y `CatalogRefreshWorker` debe completarse en **≤ 25 segundos** (con timeout individual por petición HTTP de **15 s**, alineado a `SupabaseAccountRepository._request`), dejando margen amplio frente al límite de ejecución de `WorkManager`. | Logs de duración y pruebas con timeout simulado |
| **`RNF-BG-02`** | Eficiencia energética | Todos los workers periódicos (`SSB-02`, `SSB-03`, `SSB-04`) deben respetar **Doze Mode**, **App Standby Buckets** y la restricción `requiresBatteryNotLow: true`. Prohibido usar `WakeLock` manuales o sondeos en bucle (`while`/`Timer` continuo en background). | Inspección de código y `adb shell dumpsys batterystats` |
| **`RNF-BG-03`** | Backoff y control de red | Ante fallos transitorios de red, `WorkManager` debe aplicar **backoff exponencial** (retraso inicial ≥ 30 s, tope de reintentos controlados) evitando tormentas de peticiones contra Supabase. | Configuración de `BackoffPolicy.exponential` + test unitario |
| **`RNF-BG-04`** | Uso de memoria | El isolate headless de fondo debe inicializar únicamente dependencias ligeras (SQLite + cliente HTTP/Supabase + `FlutterSecureStorage`), **sin montar widgets Flutter ni cargar fuentes/activos gráficos**. | Revisión del entrypoint `callbackDispatcher` |

### 4.2 Confiabilidad, Idempotencia y Concurrencia

| Código | Categoría | Requisito cuantificable | Verificación |
| --- | --- | --- | --- |
| **`RNF-BG-05`** | Idempotencia estricta | Ejecutar simultánea o repetidamente `OutboxSyncWorker` y `ConnectedPages._syncNow()` sobre el mismo `captureId` o `operationId` **nunca** debe duplicar EcoPuntos, registros en `activity` ni canjes en `redemptions`. | Pruebas de concurrencia Dart + `mobile_contract_test.sql` |
| **`RNF-BG-06`** | Concurrencia segura en SQLite | `AppDatabase` debe habilitar modo **WAL (`PRAGMA journal_mode = WAL`)** y `busy_timeout` (≥ 5000 ms) además de una exclusión mutua / lock lógico entre primer plano y worker de fondo para evitar `SQLITE_BUSY` / corrupción al leer/escribir `sync_outbox` y `connected_cache`. | Pruebas concurrentes de lectura/escritura en archivo SQLite real |
| **`RNF-BG-07`** | Persistencia ante reinicio y `force-stop` | Los trabajos pendientes programados en `WorkManager` y los ítems de `sync_outbox`/`pendingReward` deben sobrevivir a reinicios del teléfono y cierres de proceso por Android (bajo reglas estándar de `WorkManager`; tras `force-stop` manual del usuario, Android reanuda trabajos al volver a abrir la app). | Prueba manual en dispositivo físico con reinicio |
| **`RNF-BG-08`** | Degradación elegante | Si el plugin de notificaciones falla o el permiso `POST_NOTIFICATIONS` es denegado/revocado, la sincronización de datos (`SSB-01`, `SSB-02`) debe completarse con éxito sin lanzar excepciones no capturadas. | Test unitario con adaptador de notificaciones fallido |

### 4.3 Seguridad y Privacidad

| Código | Categoría | Requisito cuantificable | Verificación |
| --- | --- | --- | --- |
| **`RNF-BG-09`** | Protección de credenciales | Las sesiones y tokens usados en segundo plano deben leerse exclusivamente desde `FlutterSecureStorage` (cifrado con Android Keystore). Prohibido pasar `access_token`, `refresh_token`, correo o claves en `inputData` de `WorkManager` (que se persiste en texto plano en SQLite interno de Android). | Auditoría de `inputData` en todos los registros de `WorkManager` |
| **`RNF-BG-10`** | Validación institucional en servidor y cliente | Cada ejecución en segundo plano debe pasar `InstitutionalAccountPolicy.allows(email)` en cliente **y** depender de `public.mobile_user_id()` en PostgreSQL. | Test con cuenta externa y rechazo `42501` |
| **`RNF-BG-11`** | Privacidad de ubicación y datos en logs | Ningún servicio en segundo plano solicitará ni almacenará coordenadas GPS. Los logs de diagnóstico nunca deben imprimir tokens JWT, códigos de canje (`ECO-...`), correos ni datos personales de estudiantes. | Revisión estática y revisión de `adb logcat` |
| **`RNF-BG-12`** | Mínimo privilegio en `AndroidManifest.xml` | Solo añadir los permisos estrictamente necesarios (`POST_NOTIFICATIONS` para Android 13+, y los que `WorkManager` declare por fusión automática de manifiesto). No declarar `ACCESS_BACKGROUND_LOCATION` ni `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`. | Revisión de `AndroidManifest.xml` y manifiesto fusionado del APK |

### 4.4 Compatibilidad, Mantenibilidad y Testabilidad

| Código | Categoría | Requisito cuantificable | Verificación |
| --- | --- | --- | --- |
| **`RNF-BG-13`** | Compatibilidad Android | Operación verificada desde `minSdk` del proyecto hasta **Android 16 (API 36)**, respetando cambios de permisos en Android 13+ (`POST_NOTIFICATIONS`) y restricciones de inicio de servicios en segundo plano de Android 12+. | Build APK debug/release y prueba en emulador API 33–36 |
| **`RNF-BG-14`** | Desacoplamiento MVVM / Clean Architecture | La capa de dominio (`lib/domain/`) no importa `workmanager` ni `flutter_local_notifications`. Toda programación pasa por una interfaz abstracta `BackgroundWorkScheduler` inyectada en `ConnectedAccountViewModel` / `ConnectedApp`. | `flutter analyze` + revisión de imports en `lib/domain/` |
| **`RNF-BG-15`** | Testabilidad automatizada | Toda lógica de negocio de los workers (`OutboxSyncRunner`, `CatalogRefreshRunner`, `StreakReminderEvaluator`, `LocalMaintenanceRunner`) debe vivir en clases Dart puras probables en `flutter test` sin depender de Android ni del plugin nativo. | Cobertura de tests unitarios en `apps/mobile/test/` |
| **`RNF-BG-16`** | Observabilidad controlada | Exponer en `ConnectedSyncStore` o preferencias el estado del último ciclo (`lastRunAt`, `lastOutcome`, `lastSyncedCount`) para diagnóstico de QA sin exponer jerga técnica al estudiante en pantallas principales. | Tests de estado y verificación en Perfil |

---

## 5. Arquitectura de Integración en Q'UPA WASI

```mermaid
flowchart TD
    UI["ConnectedPages / ProfileView"] --> VM["ConnectedAccountViewModel"]
    VM -->|"Encola QR, nota o canje"| STORE["SqliteConnectedSyncStore (SQLite WAL)"]
    VM -->|"Programa tarea unica"| SCHED["BackgroundWorkScheduler (Interfaz)"]
    SCHED --> WM["Android WorkManager"]

    WM -->|"Red disponible (app cerrada o minimizada)"| ENTRY["callbackDispatcher (@pragma vm:entry-point)"]
    ENTRY --> AUTH["FlutterSecureStorage (JWT + Refresh)"]
    AUTH -->|"Valida @alumnos.unp.edu.pe"| RUNNER["OutboxSyncRunner / CatalogRefreshRunner"]
    RUNNER <-->|"Lock + WAL"| STORE
    RUNNER <-->|"RPCs idempotentes"| SUPA["Supabase (claim_device_capture, redeem_reward, select)"]
    RUNNER -->|"Resumen opcional"| NOTIF["LocalNotificationsService"]
    NOTIF -->|"Tap con deep link"| UI
```

### Paquetes y configuración técnica prevista

1. **Dependencias en `apps/mobile/pubspec.yaml`:**
   - `workmanager` (versión compatible con Dart 3.13 / Flutter 3.47 y Android Gradle Plugin vigente).
   - `flutter_local_notifications` (para alertas locales de `SSB-01` y `SSB-03`, con canales Android dedicados: `qupawasi_sync` y `qupawasi_streak`).
2. **Permisos en [AndroidManifest.xml](../apps/mobile/android/app/src/main/AndroidManifest.xml):**
   - `<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />` (solicitado en tiempo de ejecución en Android 13+ solo cuando el usuario habilita avisos).
3. **Configuración SQLite en [app_database.dart](../apps/mobile/lib/data/local/app_database.dart):**
   - Ejecutar `PRAGMA journal_mode = WAL;` y `PRAGMA busy_timeout = 5000;` en `beforeOpen` para garantizar acceso concurrente seguro entre el isolate de la UI y el isolate de `WorkManager`.
4. **Nuevos módulos sugeridos (manteniendo arquitectura existente):**
   - `apps/mobile/lib/domain/services/background_work_scheduler.dart` (contrato abstracto + `NoopBackgroundWorkScheduler` para modo local offline y tests).
   - `apps/mobile/lib/data/background/workmanager_scheduler.dart` (adaptador concreto Android `WorkManager`).
   - `apps/mobile/lib/data/background/background_dispatcher.dart` (`@pragma('vm:entry-point')` + `OutboxSyncRunner`, `CatalogRefreshRunner`, `StreakReminderEvaluator`, `LocalMaintenanceRunner`).
   - `apps/mobile/lib/data/notifications/local_notifications_service.dart` (gestión de canales, permisos y payloads de deep link).

---

## 6. Riesgos Técnicos y Mitigaciones

| Riesgo | Impacto | Mitigación obligatoria |
| --- | --- | --- |
| **Colisión UI vs. Worker sobre `qupawasi.sqlite`** | Error `database is locked` (`SQLITE_BUSY`) | Habilitar `WAL` + `busy_timeout = 5000`, usar transacciones cortas y verificar `pending` antes de enviar cada ítem |
| **Doble envío simultáneo (reconexión con app abierta + worker despertando)** | Riesgo de doble petición RPC | Idempotencia atómica en PostgreSQL (`capture_id UNIQUE` y `redemptions_user_operation_uidx`) + bandera/timestamp de coordinación local |
| **Expiración de `access_token` mientras la app estuvo cerrada horas** | Fallo `401`/`42501` en background | Inicializar cliente Supabase con `_SecureSession` (`FlutterSecureStorage`), refrescar sesión antes de invocar RPCs y detener reintentos si el refresh token fue revocado |
| **Restricciones agresivas de fabricantes Android (OPPO, Xiaomi, Samsung)** | Retraso de workers periódicos | Usar `WorkManager` estándar (que respeta `JobScheduler`), mantener el autosync de primer plano (`_onConnectionChanged` + `resumed`) como respaldo garantizado y no prometer ejecución al segundo exacto |
| **Fuga de datos al cambiar de cuenta en el mismo teléfono** | Notificación o sync de otra cuenta | Cancelar todos los workers (`cancelAll()`) y limpiar notificaciones al cerrar sesión (`RF-BG-13`), y aislar cada tabla por `user_id` |

---

## 7. Plan de Validación y Evidencias de Aceptación

### 7.1 Pruebas automatizadas (`flutter test`)
1. `OutboxSyncRunner`: sincroniza FIFO 2 depósitos + 1 nota + 1 `pendingReward`; ante `SocketException` retorna `retry` conservando `pending`; ante cooldown retorna `retry` sin marcar `failed`; ante `P0001` caducado marca `failed` y continúa con el resto.
2. `StreakReminderEvaluator`: no notifica si `streak_days == 0`, no notifica si ya recicló hoy (online u offline), no notifica fuera de franja 18:00–20:00, y notifica máximo 1 vez al día cuando aplica.
3. `LocalMaintenanceRunner`: limpia caché de otros `user_id` y borradores > 30 días sin tocar registros locales vigentes.
4. `ConnectedAccountViewModel`: verifica que encolar offline invoca `scheduler.scheduleOutboxSync()`, y que cerrar sesión invoca `scheduler.cancelAll()`.

### 7.2 Pruebas reales en Android (emulador o dispositivo físico con ADB)
1. **Prueba `BG-01` (Sync con app cerrada):** activar modo avión → escanear QR válido → verificar 1 pendiente en `sync_outbox` → **cerrar la app desde Recientes** → desactivar modo avión → esperar ejecución de `WorkManager` (o inspeccionar con `adb shell dumpsys jobscheduler | grep qupawasi`) → verificar notificación local y saldo acreditado al reabrir la app.
2. **Prueba `BG-02` (Canje pendiente en background):** provocar `pendingReward` por corte de red → minimizar/cerrar app → recuperar red → verificar confirmación automática en segundo plano sin duplicados.
3. **Prueba `BG-03` (Cierre de sesión):** cerrar sesión desde Perfil → verificar con `adb shell dumpsys jobscheduler` que no quedan jobs pendientes de `pe.edu.unp.qupawasi`.
4. **Prueba `BG-04` (Permiso denegado en Android 13+):** denegar permiso de notificaciones → repetir `BG-01` → confirmar que la sincronización en segundo plano sigue funcionando en silencio sin errores ni crashes.
5. **Prueba `BG-05` (Variante académica local):** compilar sin `-Connected` → verificar que no se registra ningún worker remoto ni tráfico de red en segundo plano.
