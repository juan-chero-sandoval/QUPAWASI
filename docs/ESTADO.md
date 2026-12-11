# Estado y siguiente turno

## Iconos y administración configurable · 10/12/2026

Implementadas 22 opciones de icono en recompensas, incluidos cinco SVG locales
nuevos (educación, alimentación, deporte, compras y salud). La elección se
recupera en catálogo administrativo y premios. Añadido acceso administrativo a
preferencias de recordatorios/sincronización del dispositivo y franja horaria
editable, persistida y usada por el runner. Mantiene deduplicación diaria,
horario silencioso y comportamiento predeterminado de instalaciones anteriores.
La migración incremental de iconos conserva seguridad y compatibilidad previa;
probada en PostgreSQL local con fixture sintético. No aplicada en Supabase.
Validación final: **280 pruebas**, análisis limpio, formato/contexto correctos
y APK release conectado compilado con firma anterior verificada. Pendiente
aplicar la migración incremental en Supabase y probar avisos reales en Android.

## Compilación Android de `main` · 10/12/2026

Descargado `origin/main` por avance directo hasta `5230364`. La validación local
completó contexto documental, dependencias con lockfile, generación Drift,
formato (194 archivos sin cambios), análisis limpio y **274 pruebas aprobadas**.
El primer build release falló en `checkReleaseAarMetadata`: las dependencias
de notificaciones/AndroidX requieren API 37 y Flutter configuraba API 36.
Se fijó `compileSdk = 37`; la recompilación release conectada con Google nativo
aprobó (258,6 s), con la misma firma release anterior. El APK incluye WorkManager,
notificaciones y el permiso `POST_NOTIFICATIONS`. Ajuste incluido en `main`.
Falta el recorrido manual en dispositivo; no se aplicaron migraciones alojadas.

## Servicios en segundo plano (`SSB-01`–`SSB-05`) · rama `codex/bg-servicios-segundo-plano`

Implementación completa sobre `main` (`bf0696d`) de los requisitos funcionales
(`RF-BG-01`–`RF-BG-15`) y no funcionales (`RNF-BG-01`–`RNF-BG-16`) detallados en
[Servicios en segundo plano](SERVICIOS_SEGUNDO_PLANO.md):

- **Dependencias y configuración Android:** agregados `workmanager ^0.10.10` y
  `flutter_local_notifications ^23.0.4`, permiso mínimo `POST_NOTIFICATIONS` en
  `AndroidManifest.xml` (sin `ACCESS_BACKGROUND_LOCATION` ni exención de
  batería) y core library desugaring (`desugar_jdk_libs:2.1.4`) en
  `build.gradle.kts`.
- **Dominio puro y almacenamiento concurrente:** `BackgroundWorkScheduler`,
  entidades `BackgroundPreferences`/`BackgroundSyncStatus`/`BackgroundSyncSummary`
  y `StreakReminderEvaluator` en `apps/mobile/lib/domain/`; `AppDatabase` activa
  `PRAGMA journal_mode = WAL` junto con `busy_timeout = 5000`; `ConnectedSyncStore`
  añade limpieza de caché de otras cuentas, expiración de capturas QR en cola > 24 h
  y purga de borradores > 30 días sin tocar datos activos.
- **Runners, dispatcher headless y WorkManager:** `OutboxSyncRunner` (`SSB-01`),
  `CatalogRefreshRunner` (`SSB-02`), `StreakReminderRunner` (`SSB-03`),
  `LocalMaintenanceRunner` (`SSB-04`), `WorkmanagerScheduler` (incluyendo
  `scheduleExpeditedSync` para `SSB-05`), `qupawasiBackgroundDispatcher`
  (recuperación de sesión desde `FlutterSecureStorage`, revalidación de dominio
  `@alumnos.unp.edu.pe` y cierre garantizado de cliente y SQLite en `finally`) y
  `FlutterLocalNotificationsService` (canales `qupawasi_sync`/`qupawasi_streak`
  con deep link JSON y degradación elegante sin permisos).
- **UI y aislamiento del modo académico:** `BackgroundSyncViewModel` y
  `BackgroundSettingsCard` integrados en Perfil del modo conectado, junto con
  `AppLifecycleState.paused`/`resumed`, deep links a pestañas en `ConnectedPages`
  y cancelación total de tareas/notificaciones al cerrar sesión en `ConnectedApp`.
  El modo académico offline (`QupaWasiApp`) no inicializa `WorkManager` ni genera
  tráfico en segundo plano.
- **Validación ejecutada:** `dart format --output=none --set-exit-if-changed lib test`,
  `dart analyze lib test` (`No issues found!`), **274 pruebas aprobadas**
  (`flutter test --no-pub`, incluyendo 12 pruebas nuevas de runners, SQLite WAL,
  mantenimiento, ViewModel y widgets), `python3 scripts/validar_contexto.py` y
  `git diff --check`.
- **Pendientes / bloqueos reales:** compilación de APK Android con Gradle y
  recorrido manual en dispositivo físico Android 13+ (`BG-01`–`BG-05`: Doze/red
  recuperada, permisos `POST_NOTIFICATIONS`, deep link al tocar notificación y
  cierre de sesión).

## Integración en `main` — Observaciones Integrante 1 (`OBS-01`–`OBS-10`) e Integrante 2 (`OBS-11`–`OBS-21`)

Ambas ramas (`codex/obs-i1-acceso-mapa-qr` y `codex/obs-i2-premios-canjes-autosync`) integradas en `main` preservando sus commits.

### Observaciones Integrante 2 (`OBS-11`–`OBS-21`) · rama `codex/obs-i2-premios-canjes-autosync`

Trabajo sobre `main` (`ac978e3`) siguiendo [el flujo del Integrante 2](../prps/OBS-INTEGRANTE-2.md) (módulo Premios, Canjes, «Mis canjes» y autosync de canjes pendientes), modularizado en `apps/mobile/lib/presentation/account/widgets/` y `apps/mobile/lib/core/widgets/category_filter_bar.dart`:

- **Catálogo, íconos y filtros (`OBS-11`–`OBS-14`):** agregados `wallet.svg` y `pages.svg` en la misma familia SVG (`stroke-width="1.7"`) y mapeados en `WebIcon.assets`; `reward_category_icon.dart` asigna íconos diferenciados (billetera/Yape, celular/recargas, taza/cafetería, hojas/fotocopias, extensible a nuevas categorías); `RewardCard` ordena jerarquía visual e indica puntos faltantes/stock bajo; `CategoryFilterBar` añade indicadores laterales reactivos de desplazamiento horizontal (conectado y local); `supabase/seeds/optional_university_rewards.sql` deja catálogo universitario sugerido opcional sin alterar pruebas base.
- **Confirmación, seguridad y contraste (`OBS-15`–`OBS-18`):** `RedemptionConfirmSheet` agrega instrucciones explícitas de entrega por categoría (corrigiendo también el copy heredado de Yape), protección contra doble/triple pulsación (`_decided` + `_redeeming`, cerrando `I3-16`) y reactividad en vivo a `ConnectionViewModel` al perder red con el modal abierto; `RedemptionSuccessSheet` y `RedemptionCodeSheet` corrigen el contraste roto en modo oscuro (`palette.onNotice` sobre `palette.notice`, ≥ 4.5:1) y añaden «Copiar código».
- **«Mis canjes» y cancelación (`OBS-19`, `OBS-20`):** `RedemptionHistoryCard` oculta el código de 36 caracteres en la lista, muestra costo y fecha/hora local (`created_at`), ofrece «Ver código» y `RedemptionCancelSheet` advierte la anulación permanente del código y devolución de puntos antes de cancelar.
- **Autosync de canjes pendientes (`OBS-21` / `I3-19`):** `ConnectedAccountViewModel.syncPendingReward` conectado a `_syncNow` confirma automáticamente `pendingReward` al recuperar Internet usando el mismo `operationId` idempotente con backoff corto, manteniendo «Reintentar» manual como respaldo.

### Observaciones Integrante 1 (`OBS-01`–`OBS-10`) · rama `codex/obs-i1-acceso-mapa-qr`

Trabajo sobre `main` (`ac978e3`) siguiendo [el flujo del Integrante 1](../prps/OBS-INTEGRANTE-1.md):

- **Acceso y perfil (`OBS-01`–`OBS-03`):** confirmación modal `AppModalSheet` antes de cerrar sesión (con advertencia si está offline o con envíos en cola), aviso de Internet requerido para iniciar sesión y uso posterior offline en `ConnectedSignIn`, y simplificación del error de cuenta no institucional (`InstitutionalAccountPolicy`, `InstitutionalAccountGate`).
- **Lenguaje offline (`OBS-04`):** reemplazados los textos técnicos (`SQLite`, `Modo local activo`, `Supabase`) en el banner offline global, pantalla sin caché, modales/toasts offline y `_OutboxBanner` por mensajes orientados al estudiante.
- **Mapa (`OBS-05`, `OBS-06`):** `formatDistanceMeters` convierte automáticamente metros a kilómetros desde 1000 m (conectado y local) con validación geodésica Haversine; agregado `OfflineMapNotice` superpuesto dentro del área del mapa sin conexión.
- **QR, materiales y backend (`OBS-07`–`OBS-10`):** nueva migración aditiva `supabase/migrations/20261210000100_mobile_qr_hardening.sql` (añadida a `scripts/preparar_sql_mobile.ps1`) con `_normalize_mobile_items` (`aluminum` → `can`), `already_claimed` en `preview_mobile_capture`, mensajes diferenciados de QR caducado/usado/inválido y reporte de segundos restantes ante cooldown; en Flutter se agregaron etiquetas en español (`material_format.dart`), aviso específico de QR ya registrado (`ERR-002`), separación de `actionError` con contador regresivo de cooldown (`ERR-003`), corrección de `preview` para no encolar `PostgrestException` como offline y script reproducible `supabase/tests/qa_expired_capture.sql` (`I2-17`).

### Validación integrada en `main`
- `dart format --output=none --set-exit-if-changed lib test`, `dart analyze lib test`, `python3 scripts/validar_contexto.py` y `git diff --check`: **aprobados**.
- Pruebas combinadas de ambos integrantes (`OBS-01`–`OBS-21`) y regresión verificadas en verde tras la fusión.
- **Pendientes / bloqueos reales:** validación SQL con PostgreSQL 18 (`psql`/`pg_ctl` no instalado en este equipo Linux), despliegue administrativo de la migración en Supabase alojado y recorrido manual en dispositivo Android físico.

## C06 · recuperación, rediseño modal/QR y cierre funcional

Actualización sobre `main` (`f8fc673`, donde ya estaban fusionados C04 y C06):
se restauró la vista de escáner QR inmersiva estilo Yape (`QrCameraView` con
máscara oscura, ventana redondeada con esquinas lima, línea animada con soporte
de movimiento reducido y botón de linterna), se migraron formularios y
confirmaciones a hojas modales accesibles (`AppModalSheet` para alias, notas de
depósito, importación JSON del mapa y CRUD local/conectado conservando rutas
profundas `/admin/...`), se pulió la ubicación de elementos y estética en vistas
locales y conectadas con `ui-ux-pro-max` + `MASTER.md`, y se corrigieron errores
pendientes de compilación/análisis/pruebas de C06 (`WebIcon.assets`,
`ConnectionStatusChip`, aviso local en bienvenida y contraste de iconos SVG).
Validación ejecutada localmente: **245 pruebas aprobadas** (incluyendo layout
320–800 dp hasta texto 2×, accesibilidad/contraste claro/oscuro, escáner QR y
modales, caché/cola SQLite v4 `connected_cache`/`sync_outbox` con sincronización
automática al recuperar internet, solicitud directa de permisos GPS con
reanudación automática en Mapa y selector modal nativo de cuentas Google con
`google_sign_in` + `signInWithIdToken` vía `GOOGLE_WEB_CLIENT_ID`), `dart analyze`
limpio, formato verificado y contexto documental OK.

Ampliación previa «resuelve lo que falta»: administración conectada implementada con
rol real, revisión optimista, reintentos de alta e historial conservado. El
primer salto OAuth se controla en la app y PKCE usa almacenamiento seguro.
Validación completa actual: **232 pruebas**, análisis limpio y APK debug
conectado aprobados. Paquete SQL atómico con preflight y protecciones de
rol/saldos probado en PostgreSQL 18.6 local con fixture sintético; conserva los
accesos utilizados por la web. Firma privada release generada y excluida de
Git; APK release compilado, firma verificada e instalación en clon de prueba
aprobada. Transporte OAuth Android contra el proyecto real **aprobado** sin
iniciar cuenta: PKCE en memoria y destino Google correcto. No equivale al login
completo ni verifica el retorno después de introducir credenciales.

La base alojada sigue sin migrar. Falta autorización específica para aplicar
`artifacts/c06-despliegue/aplicar-mobile.sql` usando una sesión administrativa;
la clave publicable ya autorizada no tiene ese permiso. OAuth completo y las
operaciones alojadas siguen pendientes de aceptación real.

### Historial de recuperación y acceso

Acceso conectado equiparado con la web desplegada: bienvenida, solo Google,
rechazo institucional antes de datos y cambio de cuenta con cierre local.
OAuth externo/PKCE con retorno Android restringido, **220 pruebas** y análisis limpio.
APK actualizado instalado en emulador conservando datos; resolver del callback
aprobado. Google está habilitado en el proyecto. El owner informa haber añadido
`pe.edu.unp.qupawasi://auth/callback` en Redirect URLs. El intento anterior quedó
en blanco en Chrome y no creó sesión móvil. DNS, TCP 443 y HTTPS público del
emulador funcionan; Supabase redirige a Google en la comprobación pública desde
el equipo. Pendiente reiniciar el acceso manual y verificar el retorno real;
no se declara todavía OAuth extremo a extremo aprobado.

El 03/12/2026 se recuperó `main` por fast-forward a `43bc224` después de
respaldar los archivos locales que bloqueaban el pull. C05/login ya están en
esa base. Las correcciones se trabajan en `codex/c06-recuperacion-cierre`.
Línea base: 202 pruebas. Cierre local: análisis limpio, **210 pruebas**, APK
SQLite debug con firma comprobada y **4 integraciones Android offline** aprobadas
en 16:41. [Plan](../prps/C06-RECUPERACION-Y-CIERRE.md)
y [evidencia actual](entregas/C06.md). El destino y la clave publicable ya fueron
proporcionados para login/lecturas. El cierre alojado requiere autorización y
sesión administrativa para la migración, revisión de compatibilidad web y
pruebas funcionales reales; no afirmar entrega completa.

## C05 · depósitos y canjes conectados

Código móvil y migración local sobre la estructura de Supabase compartida.
Las pruebas transaccionales y concurrentes pasaron en PostgreSQL local y
Flutter pasó análisis y pruebas locales. Faltan el despliegue administrativo
tras revisar los flujos web, la verificación en Supabase alojado y el APK.
[Entrega C05](entregas/C05.md)

## C04 · compatibilidad con Supabase

Adaptador móvil de lectura opcional para el esquema compartido por el owner.
La compilación predeterminada usa SQLite. Las 12 proyecciones coinciden con
el esquema, el análisis es limpio y 199 pruebas pasaron. El APK debug 0.4.0+4
se generó y su firma fue verificada. La activación y la huella constan en la
[entrega C04](entregas/C04.md). La instalación, la conexión real, el login y las
operaciones remotas siguen pendientes.

## Rediseño C03 · avisos y textos

Rama `codex/c03-rediseno-ui` desde `develop` (`b77628c`), de Cristopher. Chip
«Simulado» en la cabecera, toasts superiores en lugar de SnackBars y mensajes en
línea, y textos mínimos; paleta, rutas y dominio sin cambios. 164 tests,
análisis y APK debug aprobados; revisión en emulador. [Entrega C03](entregas/C03.md).
Segunda parte (rúbrica): CRUD de tachos con GPS y de recompensas en modo
administrador simulado, migración SQLite v3, borradores de formularios y botón
principal fijo (corrige el CI `android-integration`). 189 tests. Guion del video
actualizado al flujo actual.
La activación con EcoPuntos verificados, login institucional y roles sigue
como trabajo posterior a C04.

## Diseño C02

En trabajo local en `codex/f05-diseno-c02`, conservando C01 sin commit/push.
Skill UI/UX Pro Max instalada y aplicada desde `.agents/skills/ui-ux-pro-max/`.
[Plan C02](../prps/C02-DISENO.md), [sistema visual](../design-system/qupawasi/MASTER.md).
Rediseño de las cinco secciones, bienvenida, componentes y fuentes locales.
Validación de layout y accesibilidad en curso; no declarar APK/Android aún.

## Corrección C01 posterior a F05

Implementada localmente en `codex/f05-qr-mapa-conexion`: QR del tacho,
catálogo SQLite con mapa/proximidad, retiro de botones Sugerencias y conexión
dinámica. [Plan](../prps/C01-QR-MAPA-CONEXION.md),
[contrato QR/catálogo](QR_Y_UBICACIONES.md), [entrega](entregas/C01.md).
La solicitud del owner sustituye el alta manual y el aviso offline fijo de
las fases originales. 150 tests/análisis/build debug y cuatro integraciones
Android offline aprobados, con resultados reales en la entrega;
no confundir este trabajo local con una integración publicada en GitHub.

Actualizado el 29/10/2026 tras verificar e integrar las cinco fases. F05 de Carla, [PR #9](https://github.com/juan-chero-sandoval/QUPAWASI/pull/9), integrada en develop por merge `20fbc52b8a7f00718448b20b31cb817990f02014`, conservando sus commits. Código `c367b2e` y corrección visual `1cb94a3`; 117 tests/análisis/build y [CI móvil con tres integraciones Android aprobados](https://github.com/juan-chero-sandoval/QUPAWASI/actions/runs/40823391705) sobre head `a4cfe5f`. [Informe F05](entregas/F05.md) distingue automatización y manuales. El código queda preparado para integrar develop en main; video real y sustentación siguen pendientes.

- Base remota inspeccionada: `95ac9db6112a4d9cb3d8bdfe141bb49d69c3b46c`, `main`, solo README.
- Cuenta conectada a GitHub: `juan-chero-sandoval`; permisos `admin`, lectura y escritura confirmados por conector.
- Preparación publicada e integrada; ya disponible para todos los colaboradores.
- F01: [PR #2](https://github.com/juan-chero-sandoval/QUPAWASI/pull/2) comprobado con CI de contexto/móvil aprobado y fusionado conservando el commit/autor de Cristopher. [Informe F01](entregas/F01.md).
- F02: commit de Juan `5ac9450`, dominio/casos de uso y persistencia Drift/SQLite; 70 tests aprobados. [CI móvil con APK y artefacto aprobado](https://github.com/juan-chero-sandoval/QUPAWASI/actions/runs/40772687468) y contexto aprobado. APK debug también compilado en Windows; ruta/hash en [informe y API F02](entregas/F02.md). [PR #4](https://github.com/juan-chero-sandoval/QUPAWASI/pull/4) fusionado en `develop` (`ebe30f7`) con CI de develop aprobado. No se declara instalación Android local de F02: ADB unauthorized.
- F03: CRUD visible (lista, detalle, crear/editar en 3 pasos, eliminar con confirmación) sobre SQLite, borrador con debounce/flush en lifecycle y restauración. 99 tests, `validar_mobile.ps1` e `integration_test` en emulador API 37 aprobados; M04, M05, M07, M08 y M10 manuales en el emulador. [Informe F03](entregas/F03.md).
- F04: Inicio/Perfil reactivos, esquema local por UUID, catálogo/canjes/cancelación con recuperación idempotente, ranking ficticio y sugerencias SQLite. Validación local: 114 tests, análisis/build debug, integración Android F03 y F04, layout con scroll/texto 2× y accesibilidad automática. Canje/sugerencia comprobados con force-stop en modo avión. [Informe F04](entregas/F04.md), [descripción preparada del PR](entregas/F04-PR.md). [PR #7](https://github.com/juan-chero-sandoval/QUPAWASI/pull/7), implementación `79d4d4d` de Adriana; [CI móvil con APK aprobada](https://github.com/juan-chero-sandoval/QUPAWASI/actions/runs/40790805913) y contexto aprobado sobre la implementación. Integrada mediante merge `f18b8dc`; este cierre solo completa documentación.
- Unidad II recibida y leída: alcance offline y rúbrica incorporados. No requiere Supabase para estas fases.
- Se debe explicar/confirmar con docente la adaptación de la consigna genérica de MYPE al proyecto UNP ya trabajado.
- Preparación validada: enlaces locales, tres skills con validador oficial, sintaxis YAML/PowerShell y comprobación de espacios. [Registro histórico](entregas/PREPARACION.md). Desde F02 el script móvil genera Drift antes de análisis/test/build.

| Fase | Responsable | Estado | Evidencia |
| --- | --- | --- | --- |
| F01 | Cristhoper | INTEGRADA en develop, CI aprobado | [F01](entregas/F01.md), PR #2 |
| F02 | Juan | INTEGRADA en develop (`ebe30f7`), CI aprobado | [F02](entregas/F02.md), PR #4 |
| F03 | Brianna | INTEGRADA en develop (`1fed2b2`), PR #6 | [F03](entregas/F03.md), commit `1088394` |
| F04 | Adriana | INTEGRADA en develop (`f18b8dc`), PR #7; implementación `79d4d4d`, CI aprobada | [F04](entregas/F04.md) |
| F05 | Carla | INTEGRADA en develop (`20fbc52`), PR #9; contexto, APK e integración Android aprobados | [F05](entregas/F05.md) |

Cada cierre actualiza esta tabla, añade el informe de fase en `docs/entregas/` y registra su commit y bloqueos reales. Tener permiso en el conector no demuestra las credenciales Git de cada compañero: cada uno las verifica al publicar su rama.


El cierre original F05 se integró en main por [PR #10](https://github.com/juan-chero-sandoval/QUPAWASI/pull/10), merge `4494e7ac8cf44b9c4223794eec860138f79318f9`, conservando autores. El siguiente trabajo de repositorio es revisar y publicar C01 desde su rama hacia develop, cuando el owner lo indique. Carla/equipo aún completan video ≤5 minutos/enlace autorizado y sustentación. No hay F06 ni publicación externa automática. El APK histórico local 0.2.0+2 tenía SHA-256 `ed1cb2e0735af9853bb8c3c341e1b375e8fb2de33ab1cc24fd53e0b4a9e76a92`; el nuevo APK y su firma están en la entrega C01. La integración del código no certifica la entrega académica completa ni una firma de producción.
