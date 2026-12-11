# Arquitectura y contratos comunes

## Iconos y horario de recordatorios · 10/12/2026

La administración de recompensas permite seleccionar 22 opciones visuales y
conserva la elección en `rewards.icon`; `gift` mantiene la detección por categoría.
Los lectores de estudiante y administrador consultan `icon`. Las claves no
reconocidas se muestran con el icono de categoría. La migración incremental
`20261210000200_mobile_reward_icons.sql` amplía la RPC existente sin cambiar
permisos, revisiones ni idempotencia. Clientes antiguos que omiten `icon`
conservan el icono al editar; el alta conserva `gift` como predeterminado.

Perfil y el acceso de Administración permiten ajustar una franja local de
recordatorio entre 08:00 y 20:59. Las preferencias son del dispositivo, igual
que los interruptores existentes; no son ajustes globales del servidor.
Sin configuración nueva se mantiene 18:00–20:59. Se guarda en preferencias y
el runner consulta ese horario en cada ejecución. Cambiar una franja activa
cancela y reprograma la tarea, sin reiniciar el marcador del aviso ya emitido.
WorkManager comprueba caché cada 15 minutos con restricción de batería; Android
puede retrasarlo. Se conserva un aviso máximo diario, racha activa, ausencia
de reciclaje confirmado o pendiente ese día y silencio entre 21:00 y 07:59.

## Servicios en segundo plano (`SSB-01`–`SSB-05`)

Especificación completa en [Servicios en segundo plano](SERVICIOS_SEGUNDO_PLANO.md).
Implementados exclusivamente para el modo conectado (`SUPABASE_TRANSACTIONS=true`);
el modo académico local (`QupaWasiApp`) no inicializa `WorkManager` ni genera
tráfico de red en segundo plano (`RF-BG-15`).

- **Dominio puro (`apps/mobile/lib/domain/`):** `BackgroundWorkScheduler`
  (`NoopBackgroundWorkScheduler` para modo local/pruebas), entidades inmutables
  `BackgroundPreferences` / `BackgroundSyncStatus` / `BackgroundSyncSummary` y
  evaluador `StreakReminderEvaluator` (franja local 18:00–20:59, máximo 1 aviso
  por día, requiere `streakDays >= 1` y ausencia de reciclaje hoy en caché o cola).
- **Datos y ejecución headless (`apps/mobile/lib/data/background/`):**
  `OutboxSyncRunner` (`SSB-01`, cola FIFO idempotente + `pendingReward` +
  refresco `connected_cache`), `CatalogRefreshRunner` (`SSB-02`, cada 12 h con
  batería no baja), `StreakReminderRunner` (`SSB-03`, evaluación puramente local),
  `LocalMaintenanceRunner` (`SSB-04`, semanal con dispositivo inactivo: purga
  caché de otras cuentas, expira capturas QR en cola > 24 h y depura
  `form_drafts` > 30 días sin afectar datos activos) y `WorkmanagerScheduler`
  con política exponencial y `scheduleExpeditedSync` (`SSB-05`, al pausar app
  con pendientes).
- **Seguridad y concurrencia:** `AppDatabase` activa `PRAGMA journal_mode = WAL`
  junto con `PRAGMA busy_timeout = 5000`; `qupawasiBackgroundDispatcher`
  recupera la sesión desde `FlutterSecureStorage` (`qupawasi.auth.<host>`),
  nunca via `inputData` de `WorkManager`, revalida `@alumnos.unp.edu.pe` y
  cierra `SupabaseClient` y `AppDatabase` en `finally`. El cierre de sesión
  cancela todas las tareas programadas, notificaciones y estado de sesión.
- **Notificaciones y UI Perfil:** `FlutterLocalNotificationsService` crea los
  canales Android `qupawasi_sync` y `qupawasi_streak` con deep link JSON
  (`{"targetTab": 1|3}`), solicita `POST_NOTIFICATIONS` solo al activar avisos
  opt-in y degrada en silencio si se deniega. `BackgroundSettingsCard` en
  Perfil muestra estado de última sincronización, alerta `reauthRequired` e
  interruptores persistidos en `qupawasi.v1.bg.*`.

## Recuperación C06

Endurecimiento Integrante 1 (`OBS-01`–`OBS-10`, migración aditiva
`supabase/migrations/20261210000100_mobile_qr_hardening.sql`):

- **Acceso y sesión:** cierre de sesión desde Perfil requiere confirmación modal
  (`AppModalSheet`) con advertencia si hay envíos pendientes o falta conexión;
  `ConnectedSignIn` informa que el inicio de sesión requiere Internet y el uso
  posterior opera sin conexión; el error de cuenta no institucional es conciso.
- **Lenguaje offline:** las vistas conectadas usan lenguaje orientado al
  estudiante («Estás sin conexión…») sin jerga de infraestructura (`SQLite`,
  `Modo local activo`, `Supabase`).
- **Mapa:** distancias < 1000 m se muestran en metros y ≥ 1000 m en kilómetros
  (`formatDistanceMeters`); sin conexión el mapa muestra un aviso superpuesto
  dentro del área geográfica (`OfflineMapNotice`).
- **QR y backend (`ERR-001`–`ERR-003`, `I2-17`):** `_normalize_mobile_items`
  normaliza alias históricos (`aluminum`, `aluminio`, `lata`) al identificador
  canónico `can` y la UI muestra etiquetas legibles en español; `preview_mobile_capture`
  retorna `already_claimed` para informar que un QR ya fue registrado sin mostrar
  falso éxito y conservando idempotencia en `claim_device_capture`; errores
  `PostgrestException` de `preview` no se encolan como fallos de red; los QR
  caducados se diferencian explícitamente (`qa_expired_capture.sql` para QA);
  y ante cooldown del servidor la app separa errores de acción del banner de carga,
  conserva los envíos en cola sin marcarlos fallidos y muestra cuenta regresiva.

El arranque muestra progreso y permite reintentar una apertura fallida sin
borrar datos. La confirmación SQLite comprueba el tacho activo dentro de la
transacción; los reintentos de recibos ya guardados conservan su resultado.
Si falla descartar un borrador administrativo, se conserva la oferta de
recuperarlo. Si el elemento ya se guardó y falla limpiar su borrador, el
formulario bloquea nuevas ediciones y ofrece reintentar únicamente la limpieza.
El script móvil exige `-Connected` y configuración pública explícita para
construir la variante con login; no sustituye la validación del servidor.

## Variante transaccional C05

Mejoras Integrante 2 (`OBS-11`–`OBS-21` en módulo Premios y Canjes):

- **Entrega de premios y cancelación:** todos los canjes (incluyendo Yape y
  recargas móviles) emiten un código de canje para presentar en el módulo
  Q’UPA WASI; `RedemptionConfirmSheet` comunica esta regla explícitamente antes
  de confirmar, bloquea doble pulsación y deshabilita el botón final en vivo al
  perder conectividad (`ConnectionViewModel`). Antes de cancelar un canje
  activo (`fulfilled = false` y `stock_reserved` presente), `RedemptionCancelSheet`
  advierte que el código queda anulado permanentemente y que los EcoPuntos se
  devuelven al saldo disponible.
- **Comprobante, contraste y «Mis canjes»:** `RedemptionSuccessSheet` destaca
  el premio y reserva el código extenso para `RedemptionCodeSheet` con par
  `palette.onNotice` sobre `palette.notice` (contraste WCAG ≥ 4.5:1 en claro y
  oscuro) y acción «Copiar código». «Mis canjes» (`RedemptionHistoryCard`) oculta
  el código largo en la lista, muestra costo y fecha/hora local (`created_at`) y
  ofrece «Ver código».
- **Confirmación automática de canje pendiente:** `ConnectedAccountViewModel.syncPendingReward`
  reintenta automáticamente `pendingReward` al recuperar Internet (`_syncNow` /
  `_onConnectionChanged`) reutilizando el mismo `operationId` idempotente con
  backoff corto ante errores transitorios y conservando el botón manual
  «Reintentar» como respaldo.

Cierre C06: el primer salto OAuth se comprueba en la app mediante GET HTTPS
sin seguir redirecciones; solo se abre `accounts.google.com` por HTTPS con
estado OAuth presente. El SDK crea PKCE y conserva su verificador en almacén
seguro separado por proyecto, al igual que la sesión. La apertura no acredita
login; se sigue esperando el callback y AuthState.

La cuenta `profiles.role = admin` habilita la administración conectada de
tachos y recompensas. El repositorio revalida cuenta/rol; las RPC verifican en
PostgreSQL el rol y correo institucional firmado, sin confiar en preferencias
locales ni metadatos editables. El alta conserva su UUID en reintentos; los
catálogos tienen `mobile_revision` incrementada también ante cambios web o de
stock. Una revisión antigua se rechaza. Una entidad usada se desactiva al
eliminar; el historial y saldo no se borran. Cada formulario carga por ID y
muestra estado inexistente, error y reintento.

El paquete SQL C06 conserva `register_recycling` y las políticas de lectura de
capturas pendientes que usa la web. Su flujo manual existente continúa bajo
las reglas del helper original. Los clientes no pueden alterar directamente
ID/saldos del perfil ni autoasignarse un rol; las funciones contables de
servidor mantienen esas escrituras. No se hace una promoción de roles desde
la app ni se crean cuentas administrativas como fixture.

El login Android conectado replica el acceso de la web: bienvenida y Google
como único acceso visible. Usa OAuth externo y PKCE. Retorno exclusivo
`pe.edu.unp.qupawasi://auth/callback`, que debe
figurar en la allow list de Redirect URLs de Supabase sin reemplazar la Site URL
de la web. El SDK procesa solo ese esquema/host/path con código o error, y el
estado de Auth confirma la sesión; abrir el navegador no equivale a autenticarse.
La pista Google `hd=alumnos.unp.edu.pe` no sustituye la validación del servidor.
Se valida el correo de la sesión antes de construir servicios y antes de cada
solicitud del repositorio remoto. Correos ausentes o fuera del dominio quedan
en «Cuenta no institucional», con cambio de cuenta mediante cierre local de
sesión (las sesiones de otros dispositivos permanecen). Las políticas de
servidor siguen siendo necesarias para clientes distintos del móvil.

Con `SUPABASE_TRANSACTIONS=true`, Flutter abre la sesión de Supabase Auth y
consulta `profiles`, `activity`, `redemptions` y el catálogo remoto. El detalle
consulta el depósito por UUID y la nota se escribe por RPC. El QR usa el UUID
de `device_captures` y el mismo `operation_id` se conserva al reintentar un
canje. Saldo, consumo de la captura y stock se cambian en transacciones de
PostgreSQL. La configuración académica sigue entrando por `AppDependencies`
y SQLite. [Contrato y activación de C05](entregas/C05.md)

## Compatibilidad opcional C04

`AppDependencies.supabase` expone el adaptador de lectura Data API para el
esquema `public`, separado de `AppDependencies.local`. Las variables de
compilación y el contrato de acceso están en la [entrega C04](entregas/C04.md).

## Ampliación C03 · administrador simulado

Modo administrador **simulado** (sin cuenta ni permisos reales), activado en
Perfil y guardado en Shared Preferences `qupawasi.v1.adminMode`
(`PreferencesRepository.setAdminMode`). Habilita el CRUD de tachos y de
recompensas mediante `LocalServices.admin` (`AdminCatalogUseCases`).

SQLite v3, migración aditiva v2 → v3 probada con datos: `recycling_points.is_active`,
tabla `form_drafts(key, payload JSON ≤ 4000, updated_at)` para los borradores
de los formularios de admin y `app_flags` para sembrar los datos de ejemplo una
sola vez (lo que el admin borra no reaparece). Un tacho con registros o una
recompensa con canjes no se borra (`LocalDataError.conflict`): se desactiva y
deja de ofrecerse, conservando historial y snapshots. Coordenadas del tacho
obligatorias y validadas; se rellenan con GPS o se escriben.

| Ruta | Semántica |
| --- | --- |
| `/admin/points` · `/admin/points/new` · `/admin/points/:pointId` | Lista, alta y edición de tachos |
| `/admin/rewards` · `/admin/rewards/new` · `/admin/rewards/:rewardId` | Lista, alta y edición de recompensas |

Sin modo administrador activo, toda ruta `/admin` redirige a `/profile`.

## Contrato vigente C01

Consultar [QR y ubicaciones](QR_Y_UBICACIONES.md). Sustituye el alta manual
de `/recycling/new?pointId=...` por `QrDepositView`; pointId exige coincidencia
con el QR cuando procede del mapa. Edición histórica por ID sigue disponible;
datos del tacho no editables, protegido también mediante trigger SQLite.
En registros QR se permite editar solo la nota local (sin cambiar puntos).

SQLite v2 agrega `qr_deposit_id UNIQUE`, `latitude`, `longitude` a registros y
`deposit_receipts(deposit_id PRIMARY KEY, record_id UNIQUE, payload)`. Migración
v1 → v2 conserva datos; recibo sin FK deliberadamente para deduplicar tras
eliminar. Registro y recibo se insertan en la misma transacción.

`local.deposits.decode(raw)` valida JSON/fecha/zona/cantidad/material/ubicación;
`accept(receipt)` valida tacho, coincidencia de coordenadas conocidas y guarda
idempotentemente. Un ID con distinto payload falla. Los puntos se calculan
desde política local, nunca desde un campo points del QR.

`local.catalog.importJson(raw)` valida catálogo completo antes de aplicar
upserts atómicos por ID. No borra puntos omitidos. `MapViewModel` consulta el
stream SQLite, solicita GPS mediante adaptador y ordena con Haversine solo
tachos no demo con coordenadas válidas. Sin datos reales muestra pendiente,
sin inventar coordenadas. No persiste GPS del usuario. Mapa base remoto opcional.

`ConnectionViewModel` expone unknown/online/offline, escucha cambios de acceso
a internet y reconsulta al reanudar. Banner conserva simulación y solo muestra
“Sin conexión” en offline. Internet no implica sincronización ni cuenta remota.
Sin accesos a Sugerencias en Inicio/Perfil; ruta histórica y datos conservados.

Las secciones siguientes documentan la base F01–F05; alta manual/esquema del
mapa/aviso fijo quedan sustituidos por esta sección.

Estado: F01 integrada; contratos F02 implementados en `apps/mobile/lib/domain/` y adaptadores en `data/`. La interfaz CRUD visible sigue asignada a F03. Si se ajustan nombres, actualizar este archivo y consumidores juntos.

## Dependencias y composición

```text
apps/mobile/lib/
  main.dart
  app/                 app.dart, router.dart, dependencies.dart
  core/                theme/, widgets/, errors/, clock/
  domain/
    entities/          recycling_record, recycling_point, reward, redemption, draft
    repositories/      contratos de persistencia y preferencias
    usecases/          CRUD, estadísticas, canjes y borradores
  data/
    local/             Drift, tablas, migraciones y seeds
    preferences/       Shared Preferences
    repositories/      implementaciones de contratos de dominio
  presentation/
    onboarding/ home/ recycling/ map/ rewards/ profile/ suggestions/
apps/mobile/test/       domain/, data/, presentation/
apps/mobile/integration_test/
supabase/              NO crear en Unidad II
```

Presentación → casos de uso/dominio. Datos → interfaces de dominio. El dominio no importa Flutter, Drift, Provider o plugins. La composición inyecta dependencias en el arranque; no usar singletons globales de DB desde widgets. Estado MVVM con ChangeNotifier/Provider y modelos de estado inmutables; no persistir ChangeNotifier ni objetos BuildContext.

SQLite mediante Drift sobre conexión asíncrona/isolate compatible con versión elegida. Shared Preferences para configuración simple; no sustituye la base. F02 crea la DB; F01 solo declara adaptadores de preferencias y deja el punto de composición.

## Rutas estables

| Ruta | Parámetros | Semántica |
| --- | --- | --- |
| `/welcome` | ninguno | Bienvenida; onboarding en preferencias |
| `/home` | ninguno | Inicio y datos locales |
| `/recycling` | filtro opcional | Lista de registros y acceso a crear |
| `/recycling/new?pointId=...` | `pointId` opcional | Nuevo registro con punto preseleccionado |
| `/recycling/:recordId` | ID obligatorio | Detalle; inexistente muestra mensaje y volver |
| `/recycling/:recordId/edit` | ID obligatorio | Formulario precargado; no crea otro al guardar |
| `/map` | `pointId` opcional | Esquema/lista local |
| `/rewards` | categoría opcional | Catálogo y canjes |
| `/profile` | ninguno | Perfil de demo, tema y niveles |
| `/ranking` | ninguno | Datos de demostración, no estudiantes reales |
| `/suggestions` | ninguno | Sugerencias locales |

Declarar `/new` antes de la ruta dinámica si el router lo requiere. Pasar IDs serializables; recargar entidad por repositorio. No depender únicamente de `extra` con objetos en memoria, pues se perderían al restaurar. Back de Android respeta pila; barra inferior mantiene pestaña coherente. Guardar destino de borrador solo si existe y es válido.

## Entidades y esquema SQLite

Todos los ID son texto UUID generados en la capa de aplicación/datos, nunca índice de lista. Fechas persistidas UTC; mostrar en hora local. Cantidades enteras 1..100 por registro (límite **propuesto para demo**, no medido en documentos). Texto nota máximo 200 caracteres y alias 2..40 tras trim. Material: `pet` o `aluminum`. Sin valores nulos que produzcan crashes; errores tipados con mensaje de usuario.

| Tabla | Campos mínimos | Restricciones |
| --- | --- | --- |
| `recycling_points` | id, name, description, occupancy, latitude?, longitude?, is_demo | Nombre no vacío; occupancy 0..100; coordenadas nulas si no verificadas |
| `recycling_records` | id, point_id, material, quantity, unit_points, occurred_at, note, created_at, updated_at | FK punto, cantidad entera 1..100, material permitido, fechas no futuras |
| `rewards` | id, title, category, cost_points, description, is_active | Costo entero positivo |
| `redemptions` | id, operation_id, reward_id, title_snapshot, cost_snapshot, created_at, canceled_at? | operation_id UNIQUE; snapshot de costo/título; activo si canceled_at null |
| `drafts` | key, record_id?, point_id?, material?, quantity_text, note, step, updated_at, occurred_at? | Una fila por formulario; conserva entrada inválida como texto de borrador; paso 0..2 |
| `suggestions` | id, message, created_at | Mensaje 5..500; local, no estado “enviado” |

No borrar puntos/recompensas referenciados al editar seeds. Sembrar solo si faltan: no duplicar al iniciar ni reactivar registros que el usuario eliminó. Punto demo “Arquitectura”, “Biblioteca” y “Comedor”; no afirmar horarios, disponibilidad o ubicación real. Iniciar sin registros, saldo cero. Catálogo de demostración: fotocopias 80, recarga simulada 100 y cafetería 150, según capturas; todos con aviso sin entrega comercial.

Perfil local (`alias`, facultad de demostración opcional), `themeMode` (`system/light/dark`) y `onboardingCompleted` en Shared Preferences con claves versionadas `qupawasi.v1.*`. No sesión remota ni password. Aplicar `system` en primera instalación; permitir tema explícito. Un perfil local no representa autenticación. Reiniciar configuración no borra registros salvo acción separada confirmada; no añadir reset destructivo por defecto.

## Contratos semánticos de repositorio

```text
RecordsRepository
  watchAll(filter?) -> Stream<List<RecyclingRecord>>
  getById(id) -> Future<RecyclingRecord?>
  create(input) -> Future<RecyclingRecord>
  update(id, input) -> Future<RecyclingRecord>
  delete(id) -> Future<void>
PointsRepository: watchPoints(), listPoints()
StatisticsRepository: watchStatistics()
RewardsRepository: watchCatalog(category?), watchRedemptions()
  redeem(rewardId, operationId) -> Future<Redemption>
  cancelRedemption(id) -> Future<void>
DraftRepository: load(key), save(draft), clear(key)
SuggestionsRepository: list(), create(message), delete(id)
PreferencesRepository: loadPreferences(), setTheme(mode), setAlias(alias), completeOnboarding()
  loadPendingRedemption(), setPendingRedemption(PendingRedemption? pending)
```

Los casos de uso validan entradas antes de escribir y normalizan errores; repositorios validan invariantes también en la transacción. La vista no captura excepciones SQL sin traducir ni calcula estadísticas. `getById` devuelve null para inexistente; update/delete sobre inexistente tienen resultado tipado `notFound`. Cargar, guardar y eliminar tienen estados visibles y posibilidad de reintentar. Streams cancelados en dispose.

## Reglas de puntos y consistencia

Valores propuestos para simular: PET = 10 puntos/unidad; aluminio = 5. Guardar política en un único módulo `DemoScoringPolicy`, con pruebas. No se atribuyen estas tasas a las fuentes académicas. Unidades no son dinero y la equivalencia S/1.00 de la captura es solo referencial; preferible no mostrarla.

`earnedPoints = suma(quantity × tasa)` de registros activos. `spentPoints = suma(cost_snapshot)` de canjes no cancelados. `availablePoints = earnedPoints - spentPoints`. Niveles por **earnedPoints**, no saldo: Semilla 0, Brote 200, Árbol joven 500, Guardián del bosque 1000. El progreso nunca divide por cero y se acota entre 0 y 1.

Crear/editar/eliminar no incrementa un contador acumulado: recalcula desde los registros. Canjear valida saldo en la misma transacción que inserta el canje. `operationId` se genera al confirmar y se conserva en un reintento: el mismo ID devuelve el mismo canje, sin descontar dos veces. Si se repite con otro rewardId, devolver conflicto, no cambiar el canje original.

F02 guarda `unit_points` como snapshot de la política demo aplicada al crear/editar cada registro. El saldo consulta `sum(quantity * unit_points)`. Las tasas 10/5 existen solo en `DemoScoringPolicy`; los triggers SQLite protegen saldo sin duplicar esas tasas. Las fechas SQLite son enteros de milisegundos UTC. No existe tolerancia de fecha futura: `occurredAt <= clock()`.

Editar o eliminar un registro que dejaría `earnedPoints < spentPoints` se rechaza atómicamente con mensaje “Cancela primero un canje simulado para liberar puntos”. La UI de Premios permite cancelar el canje; no restituye dos veces. No ocultar un saldo negativo con `max(0, saldo)`; mantener el invariante en DB. El CRUD de evaluación se demuestra inicialmente sin canjes, y después se demuestra el bloqueo/cancelación.

Impacto: contar PET/latas exactamente; masa/CO₂ solo si se define una política de factores de demostración documentada y probada. Sin fuente validada usar “Estimación no configurada”, no números presentados como medidos. Racha calculada por días locales distintos con registros (no número de clics); probar días consecutivos y vacío. Insignias derivadas de datos: primer registro, cinco días, 25 PET, tres puntos distintos, primer canje activo, 30 días. Una edición/eliminación puede revocar una insignia en esta simulación.

## Borrador y ciclo de vida

F04 guarda una sola confirmación pendiente de canje (`rewardId`, `operationId`)
en la clave `qupawasi.v1.pendingRedemption` de Shared Preferences **antes** de
llamar a SQLite. No es el historial ni el saldo: ambos siguen en SQLite. Tras
éxito se limpia; si falla o se cierra el proceso, Premios ofrece reintentar con
el mismo identificador. Una confirmación pendiente bloquea otros canjes hasta
recuperarla o cerrarla explícitamente. Cerrar la confirmación no cancela un canje
ya guardado; el historial tiene su propia cancelación confirmada.

`OverviewViewModel` comparte el stream de estadísticas entre Inicio, Perfil y
Premios, lo vuelve a consultar al reanudar y al detectar cambio de día (revisión
cada minuto mientras la app está abierta). Dispone stream, observador y timer.

Persistir borrador con debounce aproximado 400 ms tras inputs y un flush al pausar/inactive; serializar guardados para impedir que un evento viejo sobrescriba otro. Guardar de forma incremental es necesario porque Android puede matar el proceso sin enviar callback final. Una operación pendiente de debounce se confirma al pasar de paso o navegar atrás.

Restaurar borrador tras abrir proceso nuevo, usando recordId para verificar si aún existe. Si el registro fue eliminado, ofrecer convertir el borrador a nuevo o descartarlo, nunca sobreescribir otro ID. No limpiar borrador antes de que el registro se guarde exitosamente. Cerrar streams/observadores al desmontar y liberar sensores si se añaden. No persistir un flag `isSaving=true` que bloquee tras un reinicio.

## Extensibilidad posterior

No migrar registros demo a puntos verificados. Una futura integración añadirá identidad, outbox, estados pendientes/aceptados/rechazados y RPC atómica; necesitará migraciones nuevas. No añadir hoy firmas, tokens o columnas especulativas que retrasen el CRUD.

## API Dart disponible para F03 y F04

La composición de producción `AppDependencies.create()` abre SQLite en directorio de soporte interno, archivo `qupawasi.sqlite`, en un isolate nativo. `dependencies.local` expone:

| Acceso | Operaciones |
| --- | --- |
| `local.recycling` (`RecyclingUseCases`) | `watch({RecordsFilter? filter})`, `get(id)`, `create(RecordInput)`, `update(id, RecordInput)`, `delete(id)` |
| `local.overview` (`OverviewUseCases`) | `listPoints()`, `watchPoints()`, `getStatistics()`, `watchStatistics()` |
| `local.rewards` (`RewardsUseCases`) | `watchCatalog({RewardCategory? category})`, `watchRedemptions()`, `redeem(rewardId, operationId)`, `cancel(redemptionId)` |
| `local.drafts` (`DraftUseCases`) | `load(key)`, `save(RecyclingDraft)`, `clear(key)` |
| `local.suggestions` (`SuggestionsUseCases`) | `list()`, `create(message)`, `delete(id)` |

Estas fachadas están en dominio, no importan Flutter y se pueden inyectar a ViewModels sin exponer SQL. Los repositorios concretos se construyen en `LocalServices.withDatabase`; para tests abrir DB temporal, `await db.ensureReady()` y pasar reloj controlado. El propietario llama `await dependencies.close()`/`local.close()` al liberar el entorno; **no** cerrar la DB al pasar la app a segundo plano.

`LocalDataException.code` distingue `validation`, `notFound`, `insufficientPoints`, `committedPoints`, `conflict` y `storage`; `.message` es presentable. No mostrar errores SQL crudos. `get` de ID inexistente devuelve null; update/delete devuelven notFound. Listas/sets de salida son inmutables. `RecyclingMaterial` usa `pet`/`aluminum`; `RewardCategory` usa `photocopies`/`mobile`/`cafeteria`.

Los IDs de puntos/recompensas demo son UUID estables en `DemoSeed`; no usar los alias de preview F01 (`biblioteca`, `demo-0001`) para escribir registros. F03 reemplaza/adapta el preview al repositorio real y actualiza sus pruebas de navegación con IDs obtenidos de SQLite, conservando la cobertura de F01.

Para borradores, una escritura con `updatedAt` anterior a la ya guardada no la sobrescribe. En empate gana la última escritura recibida. F03 igualmente serializa debounce/flush y espera guardados pendientes antes de `clear`: una escritura que llegue **después** de borrar podría recrear el borrador si la UI no la cancela/espera. F02 persiste datos; F03 implementa callbacks y restauración de pantalla.

`watchStatistics` se invalida por cambios de registros/canjes. La racha se calcula por días locales distintos y se considera actual si hay registro hoy o ayer. Al reanudar/cambiar de día sin escrituras, el ViewModel debe volver a consultar/resuscribirse para actualizar la racha; F02 no instala un temporizador global.
