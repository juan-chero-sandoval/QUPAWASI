# Flujo de Levantamiento de Observaciones — Integrante 1

**Módulos asignados:** Autenticación, Perfil (cierre de sesión), Mensajería Offline/Sincronización, Mapa y Reciclaje/QR + Backend Supabase (materiales, duplicados, cooldown y caducidad).  
**Fuente analizada:** `Evidencias_QUPAWASI.pdf` (30 páginas: texto + capturas reales de Q'UPA WASI 0.4.1).  
**Documento par:** [Flujo de Levantamiento de Observaciones — Integrante 2](OBS-INTEGRANTE-2.md).

---

## 1. Propósito y Mapa de División entre los 2 Integrantes

Este documento constituye la guía técnica y operativa completa para que el **Integrante 1** levante, corrija, pruebe y cierre **10 bloques de observaciones (`OBS-01` a `OBS-10`)** provenientes del informe de evidencias `Evidencias_QUPAWASI.pdf` (apartados de Adriana, Brianna y trazabilidad de `ERR-001` reportada también por Carla).

### División global del trabajo (cero solapamiento)

| Integrante | Bloques asignados | Alcance funcional | Observaciones originales cubiertas |
| --- | --- | --- | --- |
| **Integrante 1 (este documento)** | `OBS-01` a `OBS-10` | Autenticación, confirmación de cierre de sesión, lenguaje offline sin jerga técnica, Mapa (km y aviso offline), Escaneo QR y RPC/reglas Supabase de reciclaje | Adriana: Mejoras 01, 02, 03, 04 · Brianna: I2-03, I2-07, I2-14 (`ERR-001`), I2-15 (`ERR-002`), I2-16 (`ERR-003`), I2-17 (Bloqueado), I2-19, I2-20 · Carla: auditoría interna `ERR-001` |
| **Integrante 2** ([OBS-INTEGRANTE-2.md](OBS-INTEGRANTE-2.md)) | `OBS-11` a `OBS-21` | Premios (íconos, tarjetas, filtros con indicador de scroll, variedad de catálogo), confirmación y comprobante de canje, «Mis canjes», cancelación y autosync de canjes pendientes | Carla: I3-15, I3-16, I3-17 (fecha/hora), I3-19, Incidencia de seguimiento, Mejoras 01 a 10 + pruebas de saldo límite |

### Frontera de archivos para evitar conflictos de merge con Integrante 2

- **Archivos exclusivos del Integrante 1:**
  - `apps/mobile/lib/presentation/account/connected_sign_in.dart`
  - `apps/mobile/lib/presentation/account/institutional_account_gate.dart`
  - `apps/mobile/lib/domain/policies/institutional_account_policy.dart`
  - `apps/mobile/lib/domain/policies/nearest_point.dart` (o nuevo `distance_format.dart`)
  - `apps/mobile/lib/presentation/map/map_view.dart`
  - `apps/mobile/lib/data/repositories/sqlite_deposits_repository.dart` y `apps/mobile/lib/presentation/recycling/qr_deposit_view_model.dart` (coherencia local de `ERR-002`)
  - Nuevos helpers puros recomendados: `apps/mobile/lib/presentation/account/widgets/material_format.dart` y `apps/mobile/lib/presentation/account/widgets/offline_map_notice.dart`
  - Migración SQL de reciclaje en `supabase/migrations/` (nueva migración aditiva con timestamp posterior a `20261203000100`) y pruebas en `supabase/tests/mobile_contract_test.sql`.
- **Archivos compartidos (editar solo las secciones asignadas):**
  - `apps/mobile/lib/presentation/account/connected_pages.dart`: **Integrante 1 SOLO toca** `_signOut`, AppBar de cierre de sesión, banner offline global, estado sin caché, `_confirmAndQueueOffline`, `_scan`, `_confirmCapture`, manejo de error de depósito vs carga, `_home`, `_recycling`, `_map`, `_OutboxBanner` y `_items`. **NO tocar** `_rewards`, `_redeem` ni el bloque de «Mis canjes» (son propiedad exclusiva del Integrante 2).
  - `apps/mobile/lib/presentation/account/connected_account_view_model.dart`: **Integrante 1 SOLO toca** `preview`, `claim`, `claimOrQueue`, `queueOfflineCapture`, estado de cooldown/error de acción y `findNearest`. **NO tocar** `redeem`, `cancel`, `pendingReward` ni la sincronización automática de `pendingReward` (son del Integrante 2).
  - `apps/mobile/lib/data/remote/supabase_account_repository.dart`: **Integrante 1 SOLO toca** `preview` y `claim`. **NO tocar** `rewards`, `redemptionsPage`, `prepareReward`, `redeem` ni `cancel`.

---

## 2. Protocolo Git y Preparación Obligatoria

> **ALERTA DE RAMA BASE:** En el repositorio actual, la rama `origin/develop` quedó detenida en C03 (`ecf3f61`). El código de Q'UPA WASI 0.4.1 (que incluye C04, C05, C06, escáner QR estilo Yape, modales y cola SQLite `sync_outbox`) vive en **`main` (`ac978e3`)**. **NO crear la rama desde `develop`.**

### Paso 0 — Preparar entorno y rama limpia

```bash
git status --short
git fetch origin
git switch main
git pull --ff-only origin main
git config user.name
git config user.email
git switch -c codex/obs-i1-acceso-mapa-qr
```

### Lectura obligatoria antes de tocar código

1. [AGENTS.md](../AGENTS.md)
2. [docs/CONTRATOS.md](../docs/CONTRATOS.md)
3. [design-system/qupawasi/MASTER.md](../design-system/qupawasi/MASTER.md)
4. [docs/ESTADO.md](../docs/ESTADO.md)
5. [docs/FLUJO_EQUIPO.md](../docs/FLUJO_EQUIPO.md)

### Invariantes que NO se pueden romper

- No usar fuentes de red ni hex dispersos fuera de `AppPalette` (`apps/mobile/lib/core/theme/app_palette.dart`).
- Mantener la compilación local SQLite funcionando 100% offline; no romper ninguno de los 245 tests existentes.
- Mantener contraste WCAG AA (≥ 4.5:1) en tema claro y oscuro, área táctil ≥ 48 dp, accesibilidad con texto 2× y ancho 320–800 dp.
- Nunca escribir nombres, correos ni coordenadas reales de estudiantes en tests, fixtures o logs.
- Toda nueva regla SQL debe preservar compatibilidad con el flujo web existente (`register_recycling` y políticas de lectura vigentes).

---

## 3. Especificación Detallada de Observaciones (`OBS-01` a `OBS-10`)

---

### OBS-01 — Confirmación obligatoria antes de cerrar sesión

- **Referencia en PDF:** Integrante 1 (Adriana) · **Mejora 01 – Confirmación de cierre de sesión** (Pág. 1).
- **Módulo:** Perfil / Cabecera de navegación (`ConnectedPages`).
- **Tipo / Prioridad:** Usabilidad / Prevención de errores — **Alta** (cierre accidental con riesgo sobre sesión offline).

#### Observación original y contexto detectado
Al presionar el ícono de cierre de sesión en la esquina superior derecha de Perfil (y en el estado sin perfil cargado), la aplicación ejecuta el cierre de sesión inmediatamente sin preguntar al usuario. En un entorno universitario donde el estudiante podría estar sin conexión a Internet (y **no podría volver a iniciar sesión hasta recuperar red**, como señala Adriana en Mejora 03), un toque accidental en el ícono de logout lo deja bloqueado fuera de la app y además podría dejar elementos pendientes en `sync_outbox` sin enviar.

#### Causa raíz exacta en el código
- Archivo: `apps/mobile/lib/presentation/account/connected_pages.dart`
  - Líneas **613–618**: el `IconButton(tooltip: 'Cerrar sesión', onPressed: account.working || _signingOut ? null : _signOut, icon: const WebIcon(Icons.logout))` llama directamente a `_signOut()`.
  - Líneas **478–488**: `_signOut()` llama inmediatamente a `await widget.onSignOut()` sin mostrar ningún modal de confirmación.

#### Especificación detallada de implementación
1. Crear un método `_confirmAndSignOut()` en `_ConnectedPagesState` (o interceptar dentro de `_signOut()`) que abra el modal estándar `AppModalSheet` reutilizando `_confirm(...)` con `destructive: true` y `icon: Icons.logout`.
2. **Microcopy exacto según estado actual de la cuenta:**
   - **Caso normal (sin envíos pendientes y con conexión):**
     - Título: `¿Cerrar sesión?`
     - Descripción: `Saldrás de tu cuenta institucional en este dispositivo. Necesitarás conexión a Internet para volver a iniciar sesión.`
     - Botón secundario: `Cancelar` (o `Volver`)
     - Botón primario destructivo: `Cerrar sesión`
   - **Caso con registros pendientes en cola (`_account.outbox.isNotEmpty`) o sin conexión (`_isOffline`):**
     - Título: `¿Cerrar sesión?`
     - Descripción dinámica que advierta claramente:
       - Si hay pendientes en cola (`pendingSyncCount > 0` o `hasFailedSync`): `Tienes ${_account.outbox.length} envío(s) pendiente(s) por sincronizar. Se conservarán en este dispositivo, pero necesitarás Internet para volver a ingresar y enviarlos.`
       - Si solo está sin conexión: `Estás sin conexión a Internet. Si cierras sesión ahora, no podrás volver a ingresar hasta recuperar conexión.`
3. **Protección de concurrencia:**
   - Verificar `if (_signingOut || _account.working) return;` **antes** de abrir el modal y nuevamente **después** de que el usuario confirme (evita dobles invocaciones si el estado cambió mientras el modal estuvo abierto).
   - Mientras `_signingOut == true`, mantener el botón deshabilitado.
4. **Cierre de modal por gesto atrás / tap fuera / botón `X`:** debe retornar `false` y NO cerrar sesión.
5. **Preservar el flujo de `InstitutionalAccountGate`:** en `institutional_account_gate.dart` (pantalla «Cuenta no institucional»), el botón «Cerrar sesión y usar otra cuenta» es una acción explícita de recuperación y **NO** requiere doble confirmación.

#### Pruebas obligatorias
- **Widget test** (en `apps/mobile/test/presentation/connected_account_loading_test.dart` o nuevo `connected_sign_out_test.dart`):
  1. Tocar ícono `Cerrar sesión` abre el modal con título `¿Cerrar sesión?` y NO invoca `onSignOut`.
  2. Tocar `Cancelar` / `Volver` o `X` cierra el modal y `onSignOut` se llama `0` veces.
  3. Tocar `Cerrar sesión` en el modal llama a `onSignOut` exactamente `1` vez.
  4. Con elementos en `outbox` o `InternetState.offline`, el modal muestra la advertencia contextual correspondiente.
- **Manual:** Abrir Perfil → pulsar ícono logout → cancelar → confirmar que sigue en sesión → volver a pulsar → confirmar → regresa a pantalla de bienvenida Google.

#### Criterios de aceptación
- [ ] Nunca se cierra sesión con un solo toque accidental en el AppBar.
- [ ] El modal usa `AppModalSheet` con estilos de `MASTER.md`, funciona en claro/oscuro y a 320 dp con texto 2×.
- [ ] Advierte si está sin conexión o si existen envíos pendientes en cola.

---

### OBS-02 — Aviso de conexión requerida para iniciar sesión y disponibilidad offline posterior

- **Referencia en PDF:** Integrante 1 (Adriana) · **Mejora 03 – Aviso de conexión requerida para iniciar sesión** (Pág. 2).
- **Módulo:** Autenticación (`ConnectedSignIn`).
- **Tipo / Prioridad:** Mejora de usabilidad — **Media/Baja**.

#### Observación original y análisis visual (Pág. 2)
En la captura de la página 2 (`ConnectedSignIn`), la tarjeta de bienvenida muestra:
1. Ícono de Q'UPA WASI.
2. Título: `Bienvenido a Q´UPA WASI`.
3. `StatusPill`: `Usa tu cuenta @alumnos.unp.edu.pe.`
4. Descripción: `Escanea los tachos del campus, acumula EcoPuntos y canjea recompensas.`
5. Botón inferior: `Continuar con Google`.

En ningún lugar se informa al estudiante que **necesita Internet para iniciar sesión**, ni que **una vez dentro podrá seguir registrando reciclajes sin conexión**. Si el estudiante abre la app por primera vez en el campus sin datos móviles, no sabe por qué falla Google ni sabe que luego podrá usarla offline.

#### Causa raíz exacta en el código
- Archivo: `apps/mobile/lib/presentation/account/connected_sign_in.dart` (líneas **78–159**).
- No existe texto informativo de requisitos de conectividad ni retroalimentación diferenciada cuando el usuario está offline antes de iniciar sesión.

#### Especificación detallada de implementación
1. En `ConnectedSignIn` (`apps/mobile/lib/presentation/account/connected_sign_in.dart`), debajo de la descripción principal (`Escanea los tachos del campus...`, línea **116**) y encima de los banners dinámicos (`_googleOpened` y `_error`), incorporar un bloque informativo discreto y claro:
   - Contenedor con fondo `palette.notice` (o `palette.background` con borde `palette.border`, radio `14`, padding `AppSpacing.sm + 4`), ícono `WebIcon(Icons.info_outline, size: 18, color: palette.brand)` (o `Icons.wifi_outlined`) + texto:
     > **Se requiere conexión a Internet para iniciar sesión. Una vez dentro, podrás registrar tus reciclajes sin conexión.**
2. **Verificar que no choque con tests existentes (`apps/mobile/test/presentation/connected_sign_in_test.dart`):**
   - El test exige:
     - `expect(find.text('Bienvenido a Q´UPA WASI'), findsOneWidget);`
     - `expect(find.text('Usa tu cuenta @alumnos.unp.edu.pe.'), findsOneWidget);`
     - `expect(find.textContaining('simulad'), findsNothing);` (¡no incluir la palabra "simulado"!)
     - `expect(find.byType(TextFormField), findsNothing);`
     - Layout sin overflow a **320×700 dp con `textScaleFactor = 2.0`** en tema claro y oscuro.
3. **Opcional recomendado (estado offline en login):** si `ConnectedSignIn` recibe opcionalmente `bool isOffline = false` (con default `false` para no romper constructores de test), cuando `isOffline == true` resaltar el aviso con ícono `Icons.wifi_off_rounded` para dar claridad inmediata antes de pulsar Google.

#### Pruebas obligatorias
- Actualizar `apps/mobile/test/presentation/connected_sign_in_test.dart`:
  - Verificar presencia del texto exacto: `'Se requiere conexión a Internet para iniciar sesión. Una vez dentro, podrás registrar tus reciclajes sin conexión.'`
  - Confirmar que el test de `320 dp` con texto `2x` en claro y oscuro sigue pasando sin overflow y con el botón `Continuar con Google` visible y `hitTestable()`.

#### Criterios de aceptación
- [ ] El mensaje aparece en `ConnectedSignIn` antes de intentar iniciar sesión.
- [ ] Redacción fiel a la propuesta de Adriana, legible en tema claro y oscuro.
- [ ] Sin overflow ni recorte en pantallas de 320 dp con escala de texto 2×.

---

### OBS-03 — Simplificación del mensaje de cuenta no autorizada

- **Referencia en PDF:** Integrante 1 (Adriana) · **Mejora 04 – Simplificación del mensaje de cuenta no autorizada** (Pág. 2 + captura real).
- **Módulo:** Autenticación (`InstitutionalAccountPolicy`, `ConnectedSignIn`, `InstitutionalAccountGate`).
- **Tipo / Prioridad:** Mejora de usabilidad e interfaz — **Media**.

#### Observación original y análisis visual (Pág. 2)
En la captura real de la página 2, la pantalla ya muestra arriba el chip `Usa tu cuenta @alumnos.unp.edu.pe.` y justo debajo despliega un recuadro rojo de **4 líneas** que repite la misma información con redacción larga y recargada:
> `No se pudo iniciar sesión con esa cuenta. Q´UPA WASI UNP es solo para cuentas @alumnos.unp.edu.pe — intenta con tu correo institucional.`

#### Causa raíz exacta en el código
- Archivo: `apps/mobile/lib/domain/policies/institutional_account_policy.dart` (líneas **3–4**):
  ```dart
  static const signInError =
      'No se pudo iniciar sesión con esa cuenta. Q´UPA WASI UNP es solo para cuentas @alumnos.unp.edu.pe — intenta con tu correo institucional.';
  ```
- Archivo: `apps/mobile/lib/presentation/account/institutional_account_gate.dart` (línea **69**):
  ```dart
  'Q´UPA WASI UNP es solo para cuentas @${InstitutionalAccountPolicy.domain}. Iniciaste sesión con ${widget.email ?? 'una cuenta sin correo'}.'
  ```
- Consumidores que usan `InstitutionalAccountPolicy.signInError`:
  - `apps/mobile/lib/presentation/account/connected_app.dart:112`
  - `apps/mobile/lib/presentation/account/google_account_auth.dart:99`
  - `apps/mobile/lib/data/remote/supabase_account_repository.dart:44`
  - Tests: `connected_sign_in_test.dart`, `google_account_auth_test.dart`, `institutional_account_gate_test.dart`.

#### Especificación detallada de implementación
1. Simplificar `InstitutionalAccountPolicy.signInError` en `apps/mobile/lib/domain/policies/institutional_account_policy.dart` a un mensaje breve (máximo 2 líneas en 360 dp), directo y orientado a la acción, sin repetir la bienvenida:
   ```dart
   static const signInError =
       'Cuenta no autorizada. Ingresa con tu correo @alumnos.unp.edu.pe.';
   ```
2. En `InstitutionalAccountGate` (`apps/mobile/lib/presentation/account/institutional_account_gate.dart` línea **69**), simplificar igualmente la redacción conservando el correo usado para que el alumno entienda qué cuenta escogió mal:
   ```dart
   'La cuenta ${widget.email ?? 'seleccionada'} no es institucional. Cambia a tu correo @${InstitutionalAccountPolicy.domain}.'
   ```
3. Revisar que el recuadro de error en `ConnectedSignIn` tenga ícono discreto o padding equilibrado (`AppSpacing.sm + 4`) y contraste AA (`scheme.errorContainer` / `scheme.onErrorContainer`).
4. Revisar y actualizar cualquier aserción literal en `google_account_auth_test.dart` e `institutional_account_gate_test.dart` para que valide el nuevo copy conciso (si usan la constante `InstitutionalAccountPolicy.signInError`, se actualizan automáticamente; verificar `find.textContaining(...)`).

#### Pruebas obligatorias
- Ejecutar y actualizar si corresponde:
  - `apps/mobile/test/presentation/connected_sign_in_test.dart`
  - `apps/mobile/test/presentation/google_account_auth_test.dart`
  - `apps/mobile/test/presentation/institutional_account_gate_test.dart`
- Verificar visualmente en emulador con una cuenta `@gmail.com` que el error ocupa ≤ 2 líneas, indica exactamente cómo solucionarlo y no repite el texto del saludo.

#### Criterios de aceptación
- [ ] El mensaje de error al usar correo no institucional es breve (≤ 2 líneas en teléfono estándar), claro y accionable.
- [ ] No repite innecesariamente la bienvenida ni el nombre de la app.
- [ ] Todas las pruebas de autenticación pasan en verde.

---

### OBS-04 — Simplificación integral del mensaje de modo offline (eliminar jerga técnica)

- **Referencia en PDF:** Integrante 1 (Adriana) · **Mejora 02 – Simplificación del mensaje de modo offline** (Pág. 1 + captura real) + hallazgos visuales en capturas de Brianna (Págs. 9 y 11) y Carla (Págs. 20 y 29).
- **Módulo:** Inicio y banners/diálogos globales de conectividad y sincronización (`ConnectedPages`).
- **Tipo / Prioridad:** Usabilidad / Comunicación con el usuario — **Alta**.

#### Observación original y auditoría exhaustiva de las capturas y código
En la captura de la página 1 (Inicio) y página 20 (Premios), el banner offline dice:
- Título: `Sin conexión · Modo local activo`
- Cuerpo: `Puedes escanear QR y guardar en SQLite; se enviará automáticamente al volver internet.`

Al auditar **todas las capturas y todo `connected_pages.dart`**, se detectó que la jerga técnica (`SQLite`, `Modo local activo`, `Supabase`, `guardar en cola`, `guardar local`) aparece fugada en **6 lugares distintos** visibles para el estudiante:

| Ubicación en `connected_pages.dart` | Texto técnico actual | Texto amigable requerido |
| --- | --- | --- |
| Líneas **530–545** (Banner offline global) | `Sin conexión · Modo local activo` / `Puedes escanear QR y guardar en SQLite; se enviará automáticamente al volver internet.` | Título: **`Estás sin conexión`** · Cuerpo: **`Puedes seguir registrando tus reciclajes. Los datos se sincronizarán automáticamente cuando recuperes Internet.`** |
| Línea **598** (Estado `Sin datos en caché aún`) | `Puedes escanear recibos QR ahora mismo: se guardarán en SQLite y se sincronizarán al conectar.` | Título: **`Sin conexión por ahora`** · Cuerpo: **`Puedes escanear los códigos QR ahora mismo. Se guardarán en tu dispositivo y se sincronizarán cuando recuperes Internet.`** |
| Líneas **235–237** (Modal `_confirmAndQueueOffline`) | `Guardar depósito sin conexión` / `Recibo $captureId.\nSe guardará en SQLite y se enviará automáticamente a Supabase en cuanto recuperes internet.` / botón `Guardar en cola` | Título: **`Guardar reciclaje sin conexión`** · Cuerpo: **`Este reciclaje se guardará en tu dispositivo y se sincronizará automáticamente cuando recuperes Internet.`** (mostrar código corto o referencia solo si aporta, no UUID crudo protagonista) · Botón: **`Guardar`** |
| Línea **631** (Botón inferior en Reciclar offline) | `Escanear QR (guardar local)` | **`Escanear QR del tacho`** (el banner ya explica que está sin conexión y el modal confirma el guardado en el dispositivo) |
| Líneas **1447–1449** (`_OutboxBanner`, visible en capturas Págs. 9 y 11!) | `Guardado en SQLite. Se enviará al conectar.` / `Listo para sincronizar con Supabase.` | **`Guardado en tu dispositivo. Se sincronizará cuando recuperes Internet.`** / **`Listo para sincronizar con tu cuenta.`** |
| Línea **249** y **473** (Toasts offline) | `Depósito guardado localmente. Se enviará al conectar.` / `Nota guardada localmente. Se enviará al conectar.` | **`Reciclaje guardado. Se sincronizará cuando recuperes Internet.`** / **`Nota guardada. Se sincronizará cuando recuperes Internet.`** |

#### Especificación detallada de implementación
1. Reemplazar los 6 puntos de la tabla anterior en `apps/mobile/lib/presentation/account/connected_pages.dart`.
2. Ejecutar una búsqueda global en `apps/mobile/lib/presentation/` (`grep -rn "SQLite\|Supabase\|Modo local activo" apps/mobile/lib/presentation/`) para asegurar que **ningún texto orientado al estudiante** en vistas conectadas exponga nombres de motor de base de datos o infraestructura.
   - *Excepción controlada:* mantener los avisos de la variante académica/simulada offline-only (`apps/mobile/lib/presentation/profile/supabase_connection_tile.dart` si se usa en modo demo/docente, o `ConnectedApp._ConfigurationError` de configuración de build), y nunca tocar `AGENTS.md` ni la regla de chip «Simulado» del modo local puro F01–F05.
3. Respetar exactamente el mensaje sugerido por Adriana en el banner offline principal:
   - **`Estás sin conexión`**
   - **`Puedes seguir registrando tus reciclajes. Los datos se sincronizarán automáticamente cuando recuperes Internet.`**
4. Mantener `Semantics(liveRegion: true, ...)` en el banner offline para lectores de pantalla.

#### Pruebas obligatorias
- Widget test verificando que en estado `InternetState.offline`:
  - Se muestran los textos `'Estás sin conexión'` y `'Puedes seguir registrando tus reciclajes. Los datos se sincronizarán automáticamente cuando recuperes Internet.'`.
  - `find.textContaining('SQLite')`, `find.textContaining('Modo local activo')` y `find.textContaining('Supabase')` retornan `findsNothing` en Inicio, Reciclar, Mapa y `_OutboxBanner`.

#### Criterios de aceptación
- [ ] Cero menciones a `SQLite`, `Modo local activo` o `Supabase` en la interfaz del estudiante conectado.
- [ ] El banner offline de Inicio/Reciclar/Mapa/Premios/Perfil muestra exactamente el mensaje amigable validado.
- [ ] Todos los tests existentes y nuevos de conectividad pasan.

---

### OBS-05 — Conversión automática de metros a kilómetros en Mapa y validación de distancia

- **Referencia en PDF:** Integrante 2 (Brianna) · **1.3. Prueba I2-03: Buscar el tacho más cercano** (Pág. 3 + captura real).
- **Módulo:** Mapa (`ConnectedPages._map`, `MapView`, `nearest_point.dart`).
- **Tipo / Prioridad:** Mejora funcional y de legibilidad — **Media**.

#### Observación original y análisis visual (Pág. 3)
Al pulsar «Buscar el tacho más cercano», la tarjeta mostró literalmente:
> **`Arquitectura · 35258 m`**

Leer `35258 m` obliga al usuario a convertir mentalmente a kilómetros (`35.3 km`). Además, Brianna anotó: *"Queda pendiente verificar la exactitud de la distancia."*

#### Causa raíz exacta en el código
1. `apps/mobile/lib/presentation/account/connected_pages.dart` línea **933**:
   ```dart
   '${nearest.point.name} · ${nearest.meters.round()} m'
   ```
2. `apps/mobile/lib/presentation/map/map_view.dart` (modo local — mismo defecto en 3 lugares):
   - Línea **305**: `'Más cercano: ${nearest.point.name} · ${nearest.meters.round()} m'`
   - Línea **344**: `StatusPill(label: '${meters.round()} m', highlighted: true)`
   - Línea **396**: `'${distances[p.id]!.round()} m en línea recta'`
3. `apps/mobile/lib/domain/policies/nearest_point.dart` líneas **6–12**: implementa Haversine (`R = 6371000` m), correcto matemáticamente, pero no tiene función de formateo ni batería de pruebas contra pares de coordenadas conocidas de Piura/UNP, ni verifica si la distancia en metros aparece en cada tarjeta de tacho cuando ya hay GPS.

#### Especificación detallada de implementación
1. **Crear función pura de formateo en `apps/mobile/lib/domain/policies/nearest_point.dart`:**
   ```dart
   /// Formatea una distancia en metros para lectura humana:
   /// - Menor a 1000 m → metros enteros (ej. "450 m", "0 m").
   /// - Igual o mayor a 1000 m → kilómetros con 1 decimal (ej. "1.0 km", "35.3 km";
   ///   o sin ".0" si se acuerda formato compacto: definir regla única).
   String formatDistanceMeters(double meters) {
     if (!meters.isFinite || meters < 0) return '0 m';
     final roundedMeters = meters.round();
     if (roundedMeters < 1000) return '$roundedMeters m';
     final km = meters / 1000;
     // Si se prefiere 1 decimal consistente (ej. 1.0 km, 1.5 km, 35.3 km):
     return '${km.toStringAsFixed(1)} km';
   }
   ```
   - *Caso de borde crítico:* si `meters = 999.6`, `meters.round()` da `1000` → debe entrar a la rama de km (`1.0 km`) para NO mostrar nunca `"1000 m"`! Con la guarda `if (roundedMeters < 1000)` ese caso borde queda 100% blindado.
   - *Nota de separador decimal:* en Perú se acepta tanto `.` (`35.3 km`) como `,` (`35,3 km`); usar un único formato consistente en toda la app (en Premios se usa `S/ 5.00` con punto, por lo que `35.3 km` mantiene consistencia numérica en toda la UI).
2. **Aplicar `formatDistanceMeters(...)` en TODOS los puntos del mapa:**
   - `connected_pages.dart` línea **933**: `'${nearest.point.name} · ${formatDistanceMeters(nearest.meters)}'`.
   - `map_view.dart` líneas **305**, **344** y **396**.
3. **Auditoría de exactitud de distancia (observación pendiente de I2-03):**
   - Escribir pruebas unitarias de `distanceMeters` con coordenadas geodésicas verificadas (ej. 0 m mismo punto; 1° latitud ≈ 111.195 km; campus UNP `(-5.1782, -80.6556)` vs Plaza de Armas de Piura `(-5.1945, -80.6328)` ≈ 3.1 km) comprobando tolerancia < 0.5%.
   - Verificar en Supabase que las coordenadas `(lat, lng)` de `Arquitectura` y demás tachos en `public.recycle_points` no estén invertidas ni desplazadas (confirmar por qué Brianna obtuvo 35.3 km: probable ubicación real en otro distrito como Catacaos/Paita/Sullana o GPS del emulador, pero **validar explícitamente** que `lat` sea ~`-5.17..` y `lng` sea ~`-80.65..` en Piura).

#### Pruebas obligatorias
- Unit tests en `apps/mobile/test/presentation/map_location_test.dart` (o nuevo `nearest_point_test.dart`):
  - `0` → `'0 m'`
  - `42.4` → `'42 m'`
  - `999.4` → `'999 m'`
  - `999.6` → `'1.0 km'`
  - `1000.0` → `'1.0 km'`
  - `1250.0` → `'1.3 km'`
  - `35258.0` → `'35.3 km'`
  - Validación geodésica de `distanceMeters` contra distancias reales conocidas.
- Widget tests en `map_widget_test.dart` y vista conectada confirmando que ≥ 1000 m se renderiza en `km` y < 1000 m en `m`.

#### Criterios de aceptación
- [ ] Distancias < 1000 m se muestran en metros (`m`); distancias ≥ 1000 m (incluyendo 999.6 m redondeado) se muestran en kilómetros (`km`).
- [ ] Aplicado tanto en el Mapa conectado (`connected_pages.dart`) como en el Mapa local (`map_view.dart`).
- [ ] Exactitud de Haversine verificada por pruebas unitarias y coordenadas de tachos en BD auditadas.

---

### OBS-06 — Mensaje claro dentro del área del mapa cuando no hay conexión a Internet

- **Referencia en PDF:** Integrante 2 (Brianna) · **1.7. Prueba I2-07: Visualización del mapa sin conexión a Internet** (Pág. 4).
- **Módulo:** Mapa (`ConnectedPages._map` y `MapView`).
- **Tipo / Prioridad:** Mejora de usabilidad — **Media**.

#### Observación original
Al desactivar Internet, `FlutterMap` deja de renderizar los mosaicos (tiles) de OpenStreetMap y queda un rectángulo vacío con únicamente los íconos de marcadores flotando en un fondo plano. Aunque arriba aparece el banner de desconexión, el área del mapa en sí parece "rota" o "que no terminó de cargar".

#### Causa raíz exacta en el código
- `apps/mobile/lib/presentation/account/connected_pages.dart` líneas **870–909**:
  ```dart
  if (!offline)
    TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', ...),
  MarkerLayer(...),
  ```
  Cuando `offline == true`, no se muestra ningún aviso dentro del contenedor de 250 dp del mapa.
- `apps/mobile/lib/presentation/map/map_view.dart` líneas **202–263**: exactamente el mismo comportamiento cuando `!online`.

#### Especificación detallada de implementación
1. Crear un widget reutilizable `OfflineMapOverlay` (en `apps/mobile/lib/presentation/account/widgets/offline_map_notice.dart` o en `core/widgets/`) para evitar duplicación entre `connected_pages.dart` y `map_view.dart`.
2. Envolver `FlutterMap` dentro de un `Stack` en el contenedor redondeado del mapa (`clipBehavior: Clip.antiAlias`):
   - Cuando `offline` (o `!online` en `map_view.dart`):
     - Aplicar un fondo suave coherente con el tema (`palette.surface` o `palette.background`) detrás de los marcadores.
     - Posicionar un banner/píldora discreto y de alto contraste dentro del área del mapa (anclado en la parte inferior o superior del recuadro del mapa con `Positioned(left: 12, right: 12, bottom: 12, ...)` para **no tapar el marcador central**):
       - Contenedor redondeado (`BorderRadius.circular(14)`), fondo `palette.surface.withValues(alpha: 0.94)` con borde `palette.border`, padding `10×12`.
       - Ícono `WebIcon(Icons.wifi_off_rounded, size: 18, color: palette.brand)` + texto:
         > **Mapa geográfico no disponible sin conexión a Internet.**  
         > *Puedes consultar la lista de tachos y usar el botón de escaneo.*
     - Envolver en `Semantics(liveRegion: true, ...)` y permitir wrap sin overflow hasta escala de texto 2×.
3. Cuando regrese la conexión (`!offline` / `online`), el overlay desaparece automáticamente y el `TileLayer` de OpenStreetMap vuelve a renderizarse normalmente.

#### Pruebas obligatorias
- Widget tests (modo conectado y `map_widget_test.dart`):
  - En estado `offline`, el contenedor del mapa renderiza el mensaje `'Mapa geográfico no disponible sin conexión a Internet.'` y conserva visibles los marcadores y la lista de tachos debajo.
  - En estado `online`, ese overlay NO se muestra y el `TileLayer` sí está presente.
  - Prueba de layout a 320 dp y texto 2× en claro y oscuro sin overflow.

#### Criterios de aceptación
- [ ] Al estar sin conexión, el área del mapa comunica claramente por qué no se ven las calles/tiles.
- [ ] Los marcadores y la lista inferior de tachos siguen visibles y funcionales (incluyendo escaneo QR offline).
- [ ] Al reconectar Internet, el aviso dentro del mapa desaparece y el mapa vuelve a cargar.

---

### OBS-07 — `ERR-001`: Auditoría definitiva y corrección integral del material aluminio (`aluminum` vs `can`) + nombres legibles en UI

- **Referencia en PDF:**
  - Integrante 2 (Brianna): **1.14. Prueba I2-14 (QR 06)** (Págs. 4–5), **1.19. Prueba I2-19 (QR 12 offline)** (Pág. 9), **1.20. Prueba I2-20 (QR 14 interrupción)** (Págs. 10–11).
  - Integrante 3 (Carla): **2. Hallazgos — ERR-001 (QR 16, 18, 20)** (Págs. 23 y 27, Evidencias 7 y 8).
- **Módulo:** Reciclaje / QR / Sincronización Offline (`sync_outbox`) / Backend Supabase (`_apply_recycling_credit`, `submit_device_capture`, catálogo de materiales).
- **Tipo / Severidad:** **Defecto crítico recurrente (`ERR-001`) — Severidad ALTA**.

#### Observación original y análisis forense de texto + capturas
1. En las pruebas de Brianna (QR 06, QR 12, QR 14) y en la prueba inicial de Carla (QR 16), el escaneo mostró en el modal `Confirmar depósito` **`1 × aluminum`** (Pág. 23, Evidencia 7), y al confirmar o al sincronizar desde la cola offline apareció:
   > **`Material desconocido o inhabilitado: aluminum`**
2. Posteriormente, un ajuste externo cambió los QR de Carla a emitir **`can`** (Pág. 23 y 27: `1 × can` → +15 pts, `3 × can` → +45 pts, `5 × can` → +75 pts), logrando registrar QR 16, 18 y 20. Sin embargo, **Carla advierte explícitamente**: *"la causa interna exacta no fue auditada."*
3. **Problema pendiente real:**
   - Cualquier código QR o registro en cola offline que use `aluminum` (como los de Brianna o el dominio local `RecyclingMaterial.aluminum` en `apps/mobile/lib/domain/entities/recycling_record.dart`) sigue siendo rechazado en Supabase.
   - Si el generador de QR, el tacho ESP32 o la app local usan `aluminum` mientras Supabase espera `can` (15 pts), el contrato entre hardware/QR, app y BD está fracturado.
   - **Hallazgo visual adicional en Págs. 5, 6, 8, 9, 17, 23 y 27:** la app imprime los códigos técnicos crudos en inglés en minúsculas (`5 × pet`, `1 × aluminum`, `3 × can`) tanto en `Confirmar depósito` como en `Mis depósitos`!

#### Causa raíz exacta en el código y base de datos
1. **Backend Supabase:** la función `public._apply_recycling_credit(...)` en la base alojada consulta los materiales habilitados (donde el código activo es `'can'` y NO `'aluminum'`), rechazando `'aluminum'` con `P0001: Material desconocido o inhabilitado: aluminum`. Por su parte, `submit_device_capture` (`supabase/migrations/20261119000100_mobile_transactions.sql` líneas **53–80**) **NO valida los códigos de material al crear la captura**, permitiendo emitir QR con `'aluminum'` que luego fallan al ser reclamados por el estudiante!
2. **UI Flutter (`apps/mobile/lib/presentation/account/connected_pages.dart` líneas 1552–1557):**
   ```dart
   String _items(Object? value) => value is List
       ? value
             .whereType<Map<String, dynamic>>()
             .map((row) => '${row['qty']} × ${row['material']}')
             .join(', ')
       : '';
   ```
   Renderiza `${row['material']}` sin formateo ni traducción.

#### Especificación detallada de implementación
1. **Auditoría y migración SQL definitiva en Supabase (nueva migración aditiva en `supabase/migrations/`):**
   - Inspeccionar en la BD alojada (mediante preflight/consulta administrativa autorizada) la tabla de materiales/tasas que lee `_apply_recycling_credit` (`materials` / `recycling_materials` / `settings`).
   - **Normalización canónica en servidor:** crear una función auxiliar determinista (o lógica dentro de `claim_device_capture` / `_apply_recycling_credit` y `submit_device_capture`) que:
     - Normalice en minúsculas/trim el material y mapee alias equivalentes hacia el identificador canónico vigente en Supabase: `'aluminum'`, `'aluminio'`, `'lata'`, `'latas'` → `'can'` (y `'pet'`, `'botella_pet'`, `'plastic'` → `'pet'` si corresponde al catálogo oficial), **validando contra los materiales habilitados en BD**.
     - Rechace en `submit_device_capture` cualquier captura cuyo material (tras normalización) no exista o esté inhabilitado, impidiendo emitir QR inválidos desde el origen.
     - Así, **tanto los QR emitidos como `can` como los QR legacy/offline en cola que vengan como `aluminum` se acreditarán correctamente** (+15 pts/unidad según tasa configurada en BD), tanto en línea (I2-14) como tras sincronización offline (I2-19 y I2-20)!
2. **Etiquetas legibles en español en Flutter (`apps/mobile/lib/presentation/account/widgets/material_format.dart`):**
   - Reemplazar la salida cruda de `_items(...)` en `connected_pages.dart:1552` por un formateador limpio y testeado:
     - `'pet'` → `'Botella PET'` (o `'PET'`, ej. `5 × Botella PET` / `1 × Botella PET` — usando singular/plural correcto: `1 × Botella PET`, `5 × Botellas PET`; `1 × Lata de aluminio`, `3 × Latas de aluminio`).
     - `'can'` / `'aluminum'` / `'aluminio'` → `'Lata de aluminio'` / `'Latas de aluminio'`.
     - Cualquier otro material futuro (`glass`, `paper`, `cardboard`, etc.): diccionario extensible + fallback capitalizado seguro (nunca texto vacío ni `null`).
3. **Documentar contrato oficial de materiales** en `docs/CONTRATOS.md` y `docs/QR_Y_UBICACIONES.md` dejando explícito el identificador canónico en servidor (`pet`, `can`) y la compatibilidad con el alias `aluminum`.

#### Pruebas obligatorias
- **SQL (`supabase/tests/mobile_contract_test.sql`):**
  - Captura con `[{"material":"can","qty":2}]` → acredita correctamente.
  - Captura con `[{"material":"aluminum","qty":2}]` → normaliza a `can` y acredita exactamente los mismos puntos sin error `Material desconocido o inhabilitado`.
  - Captura con material realmente inexistente (`[{"material":"uranium","qty":1}]`) → rechazada tanto en `submit_device_capture` como en `claim_device_capture`.
- **Flutter (`apps/mobile/test/data/connected_offline_sync_test.dart` y unit test de `material_format`):**
  - Re-probar el escenario I2-19/I2-20: encolar offline un QR de PET y uno de aluminio (`aluminum`/`can`), recuperar red → ambos sincronizan (`report.synced == 2`, `report.failed == 0`) y desaparecen de «Envíos por revisar».
  - Unit tests de formateo singular/plural para `pet`, `can`, `aluminum` y material desconocido.

#### Criterios de aceptación
- [ ] Causa raíz de `ERR-001` auditada y documentada formalmente.
- [ ] QR de aluminio (tanto `can` como `aluminum`) se registran sin error tanto online (I2-14) como al sincronizar desde cola offline (I2-19, I2-20).
- [ ] `Confirmar depósito` y `Mis depósitos` muestran nombres legibles en español (ej. `3 × Latas de aluminio`, `5 × Botellas PET`) en vez de `3 × can` o `5 × pet`.

---

### OBS-08 — `ERR-002`: Mensaje específico al escanear un código QR ya utilizado (evitar falso «Depósito registrado»)

- **Referencia en PDF:** Integrante 2 (Brianna) · **1.15. Prueba I2-15: Escaneo de un código QR utilizado anteriormente** (Pág. 6 + captura real).
- **Módulo:** Reciclaje / Escaneo QR (`ConnectedPages._scan`, `ConnectedAccountViewModel`, `SupabaseAccountRepository`, RPCs `preview_mobile_capture` y `claim_device_capture`).
- **Tipo / Severidad:** **Defecto funcional (`ERR-002`) — Severidad Media/Baja** (confusión directa al usuario).

#### Observación original y análisis visual (Pág. 6)
Al volver a escanear el QR 05 (ya registrado por el mismo estudiante):
- La app volvió a abrir/procesar el QR y mostró el **toast verde de éxito `Depósito registrado`** (visible en la captura de Pág. 6).
- El saldo permaneció en 50 EcoPuntos y no hubo duplicado en historial (la idempotencia protegió el saldo), pero el mensaje mintió al usuario haciéndole creer que se acreditó un nuevo depósito.

#### Causa raíz exacta en el código
1. **`supabase/migrations/20261119000100_mobile_transactions.sql` líneas 83–104 (`preview_mobile_capture`):**
   ```sql
   where c.id = p_capture_id
     and (
       (not c.consumed and c.created_at >= now() - ...)
       or exists (select 1 from public.activity a where a.capture_id = c.id and a.user_id = v_user)
     );
   ```
   ¡El `preview` retorna la fila **incluso si ya fue reclamada por el usuario**, pero NO devuelve una columna `already_claimed boolean`!
2. **`supabase/migrations/20261119000100_mobile_transactions.sql` líneas 121–122 (`claim_device_capture`):**
   ```sql
   select * into v_entry from public.activity where capture_id = p_capture_id and user_id = v_user;
   if found then return v_entry; end if;
   ```
   Devuelve el registro previo silenciosamente (bueno para idempotencia de reintento de red, malo para distinguir un reescaneo manual).
3. **`apps/mobile/lib/presentation/account/connected_pages.dart` líneas 171–193:**
   - `preview(...)` tiene éxito → abre `_confirmCapture(capture)` → usuario pulsa `Registrar` → `claimOrQueue` termina en `SyncWriteOutcome.synced` → muestra `AppToast.success(context, 'Depósito registrado')`!
4. **Modo local (`apps/mobile/lib/data/repositories/sqlite_deposits_repository.dart` líneas 35–52):**
   - Si el mismo `depositId` con payload idéntico ya existe en `deposit_receipts`, devuelve `record` sin diferenciar si era nuevo o ya registrado (revisar `QrDepositViewModel` para dar el mismo feedback honesto!).

#### Especificación detallada de implementación
1. **Backend Supabase (migración SQL compatible hacia atrás):**
   - En `preview_mobile_capture(p_capture_id uuid)`, agregar columna de retorno `already_claimed boolean` (o crear `preview_mobile_capture_v2` / recrear `preview_mobile_capture` retornando `already_claimed := exists (select 1 from public.activity a where a.capture_id = c.id and a.user_id = v_user)`).
   - **Mantener la idempotencia en `claim_device_capture`** (si llega un reintento de red por timeout desde `sync_outbox` para la misma captura, debe seguir sin duplicar puntos y cerrar el item de outbox limpiamente!).
   - *Respaldo adicional en cliente:* además de `capture['already_claimed'] == true` (desde servidor), en `ConnectedAccountViewModel` también comprobar si el `captureId` ya figura localmente en `activity` (en caso de tener el campo `capture_id` en `_activityColumns` o en `preview`). ¡Añadir `capture_id` a `_activityColumns` en `supabase_account_repository.dart:34` también ayuda cuando el usuario está **offline**!
2. **Flujo interactivo en `ConnectedPages._scan` (`connected_pages.dart` líneas 151–208):**
   - **Online:** Al obtener `capture = await _account.preview(raw, expectedPoint: pointId)`:
     - Si `capture['already_claimed'] == true`:
       - **NO** abrir el modal `Confirmar depósito` para volver a acreditar.
       - Mostrar inmediatamente un aviso claro (toast informativo/advertencia, NO verde de éxito):
         > **`Este código QR ya fue registrado. No se agregarán EcoPuntos adicionales.`**
       - Retornar inmediatamente.
   - **Offline:** En `queueOfflineCapture(...)`, antes de encolar en `sync_outbox`:
     - Si el `captureId` ya está en `activity` en caché (`row['capture_id'] == captureId`) o ya existe en `outbox` con `dedupKey == captureId`:
       - Mostrar el aviso específico (`Este código QR ya fue registrado. No se agregarán EcoPuntos adicionales.` o `Este código QR ya está guardado y pendiente de sincronizar.`) en lugar de decir nuevamente `Depósito guardado`.
3. **Consistencia en modo local (opcional recomendado):**
   - En `SqliteDepositsRepository` / `QrDepositViewModel`, si se reescanea un QR ya acreditado, informar `Este código QR ya fue registrado. No se agregarán EcoPuntos adicionales.` en vez de mostrar éxito de nuevo registro.

#### Pruebas obligatorias
- **SQL (`supabase/tests/mobile_contract_test.sql`):**
  - Antes de reclamar: `preview_mobile_capture` devuelve `already_claimed = false`.
  - Después de `claim_device_capture`: `preview_mobile_capture` devuelve `already_claimed = true` para el mismo usuario, y sigue ocultando la captura para otro usuario.
  - Reinvocar `claim_device_capture` mantiene idempotencia (1 fila en `activity`, saldo sin duplicar).
- **Flutter (unit + widget tests):**
  - Cuando `preview` retorna `already_claimed: true`, `_scan` NO llama a `claim`, NO abre el modal `Confirmar depósito` y muestra el toast con `'Este código QR ya fue registrado. No se agregarán EcoPuntos adicionales.'`.
  - En modo offline, escanear dos veces el mismo QR muestra aviso de QR ya en cola/registrado en lugar de engañar con éxito repetido.

#### Criterios de aceptación
- [ ] Re-escanear un QR ya acreditado muestra exactamente el mensaje específico de QR ya registrado (nunca «Depósito registrado»).
- [ ] El saldo y el historial siguen intactos sin duplicaciones.
- [ ] La sincronización automática por reintento de red conserva su idempotencia sin marcar falsos errores.

---

### OBS-09 — `ERR-003`: Cooldown en registros consecutivos de varios QR + corrección del título de error + contador regresivo visible

- **Referencia en PDF:** Integrante 2 (Brianna) · **1.16. Prueba I2-16: Registro consecutivo de varios códigos QR** (Págs. 7–8 + 2 capturas reales).
- **Módulo:** Reciclaje / Escaneo QR (`ConnectedPages`, `ConnectedAccountViewModel`) + Backend Supabase (`_apply_recycling_credit`).
- **Tipo / Severidad:** **Defecto funcional (`ERR-003`) — Severidad ALTA** + Mejora recomendada de UX (contador).

#### Observación original y análisis visual profundo (Págs. 7–8)
Al intentar registrar 4 QR consecutivos (QR 07 PET, QR 08 aluminio, QR 09 PET, QR 10 aluminio):
- QR 07 y QR 09 (PET) se registraron correctamente.
- QR 08 y QR 10 (aluminio) fallaron mostrando en la parte superior de `Reciclar`:
  - Título: **`No se pudo actualizar`**
  - Cuerpo: **`Espera unos segundos antes de registrar otro reciclaje.`**
  - Botón: **`Reintentar`**
- Brianna reporta que **el inconveniente persistió incluso después de esperar y reintentar**.

#### Causas raíz exactas (3 fallos combinados!)
1. **Regla de cooldown en Supabase (`_apply_recycling_credit`) y su interacción con `ERR-001` y `sync_outbox`:**
   - El servidor impone un cooldown por usuario (`_setting_number('recycle_cooldown_seconds', ...)` o similar) al ejecutar `_apply_recycling_credit`.
   - El mensaje genérico `'Espera unos segundos antes de registrar otro reciclaje.'` **no informa cuántos segundos faltan** (podrían ser 30 s, 60 s o más), por lo que el estudiante espera "unos segundos" (ej. 5–10 s), vuelve a escanear y choca de nuevo con el mismo error.
   - Además, cuando el usuario escanea varios QR válidos emitidos por el tacho (`source = 'esp32'`), o cuando `sync_outbox` intenta enviar **varios QR acumulados offline en bucle FIFO** (`connected_account_view_model.dart:498`), ¡el 2.º QR del outbox dispara instantáneamente el cooldown del 1.º y queda marcado como `failed`!! **ESTE ES UN BUG ARQUITECTÓNICO GRAVÍSIMO QUE DEBE RESOLVERSE AQUÍ.**
2. **Error de acción mezclado con error de carga en `ConnectedPages` (`connected_pages.dart` líneas 571–585):**
   - Cuando `claimOrQueue` falla, asigna `_account.error = accountError(failure)`.
   - `ConnectedPages.build` renderiza cualquier `account.errorForTab(_tab)` en un `StateMessage` gigante con el título fijo **`No se pudo actualizar`** y el botón **`Reintentar`** que llama a `_syncNow()` (que solo refresca la pantalla, NO reintenta el depósito!).
   - Peor aún: ese error queda pegado arriba de la lista incluso después de cerrar el flujo del QR, confundiendo al usuario.
3. **Ausencia de contador regresivo visual:**
   - No existe ningún temporizador en la UI que indique cuántos segundos restan antes del siguiente depósito permitido.

#### Especificación detallada de implementación
1. **Auditoría y corrección en Backend Supabase (migración SQL):**
   - Auditar el valor real y lógica del cooldown en `public._apply_recycling_credit(...)` en la BD alojada.
   - **Decisión técnica obligatoria (documentar en `docs/CONTRATOS.md`):**
     - **A. Para capturas verificadas del tacho (`p_source = 'esp32'` / `claim_device_capture`):** evaluar si el cooldown debe eliminarse o reducirse drásticamente (ej. 0 s o ≤ 5 s) porque cada captura tiene un `capture_id` único generado por el hardware/tacho (ya protegido por `capture_id UNIQUE`, `consumed = true` y tope diario `daily_cap`). **CRÍTICO:** garantizar que `syncPending()` pueda sincronizar 2+ capturas `esp32` guardadas offline sin que el 2.º QR falle por cooldown del 1.º!
     - **B. Si se mantiene un cooldown intencional (> 0 s):**
       1. Validar **primero** que el material exista y esté habilitado (evitar enmascarar errores de material con cooldown).
       2. Devolver los **segundos exactos restantes** en el mensaje `P0001` (ej. `Espera 15 segundos antes de registrar otro reciclaje.`) para que el cliente pueda inicializar un contador exacto!
2. **Separación de errores de acción vs errores de carga en Flutter (`connected_account_view_model.dart` y `connected_pages.dart`):**
   - Los errores puntuales de una acción interactiva (`claimOrQueue`, `preview`, `redeem`, `cancel`) deben reportarse claramente mediante `AppToast.error(...)` (o banner contextual específico de la acción, ej. título `No se pudo registrar el depósito`), **NUNCA** con el título engañoso `No se pudo actualizar` que pertenece exclusivamente a fallos de lectura/recarga de pestaña (`sectionErrors`)!
   - Limpiar el error de acción automáticamente al iniciar un nuevo escaneo o al cerrar el toast.
3. **Contador regresivo visible en UI (si existe cooldown activo):**
   - Añadir en `ConnectedAccountViewModel` un estado `DateTime? cooldownUntil` y getter `int get cooldownRemainingSeconds` (con un `Timer.periodic(const Duration(seconds: 1), ...)` que se cancela automáticamente al llegar a `0` y en `dispose()`!).
   - Extraer segundos restantes si el servidor retorna un error de cooldown con patrón `r'Espera (\d+) segundo'` (o fallback de cooldown configurado si el servidor devolviera el texto antiguo).
   - En `ConnectedPages._recycling` (encima de la lista y/o en el botón inferior `Escanear QR del tacho`):
     - Mientras `cooldownRemainingSeconds > 0`, mostrar un aviso compacto con ícono de reloj (`Icons.timer_outlined`) y texto en vivo: **`Espera XX s para registrar otro reciclaje`**, y reflejar la cuenta regresiva en el botón (deshabilitado con etiqueta `Disponible en XX s` hasta llegar a `0`).
   - En `syncPending()` (`connected_account_view_model.dart:498`): si un item de outbox recibe un error de cooldown, **NO marcarlo permanentemente como `failed`**, sino conservarlo en `pending` y reintentar tras el intervalo (o si el servidor exime `esp32` del cooldown, validar que 4 capturas consecutivas se sincronicen en lote sin error!).

#### Pruebas obligatorias
- **SQL (`supabase/tests/mobile_contract_test.sql`):**
  - Probar el registro consecutivo de 4 capturas válidas alternadas (`pet`, `can`, `pet`, `can`) — equivalente exacto a QR 07, 08, 09, 10 — verificando que todas se acreditan o que, si existe cooldown, devuelve los segundos exactos y tras transcurrir el tiempo permite registrar el siguiente QR sin bloqueo residual.
- **Flutter (unit + widget tests):**
  - Registrar múltiples QR válidos en secuencia y en lote offline (`syncPending` con 4 capturas) → `synced == 4, failed == 0`.
  - Simular respuesta de cooldown (`'Espera 12 segundos antes de registrar otro reciclaje.'`) → verificar que NO aparece el título `'No se pudo actualizar'`, que el contador muestra cuenta regresiva, que al expirar el tiempo el botón vuelve a habilitarse y el `Timer` se cancela limpiamente en `dispose()`.

#### Criterios de aceptación
- [ ] 4 códigos QR válidos consecutivos (PET y aluminio mezclados) se registran correctamente tanto online (I2-16) como en lote desde cola offline.
- [ ] Un error de escaneo/registro de depósito NUNCA muestra el título `No se pudo actualizar`.
- [ ] Si el backend mantiene un cooldown intencional, la UI muestra un contador regresivo claro en segundos y se desbloquea automáticamente al llegar a 0.

---

### OBS-10 — Desbloqueo de Prueba I2-17: Escaneo de código QR caducado (mensaje diferenciado + fixture reproducible de QA)

- **Referencia en PDF:** Integrante 2 (Brianna) · **1.17. Prueba I2-17: Escaneo de un código QR caducado** (Pág. 8 — Estado: **Bloqueado**).
- **Módulo:** Reciclaje / QR (`preview_mobile_capture`, `claim_device_capture`, `SupabaseAccountRepository`, `ConnectedPages`) + Herramienta QA.
- **Tipo / Prioridad:** Caso de prueba bloqueado + mejora de diagnóstico de error — **Media**.

#### Observación original
La prueba I2-17 no pudo ejecutarse porque QA no contaba con un QR caducado confirmado ni con acceso a la base de datos para generarlo. Además, revisando el código actual, **un QR caducado devuelve el mismo mensaje genérico** que un QR inexistente o ya usado por otra persona (`'La captura expiró o ya no está disponible.'`).

#### Causa raíz exacta en el código
- `supabase/migrations/20261119000100_mobile_transactions.sql`:
  - `preview_mobile_capture` (líneas **98–101**): filtra con `WHERE` las capturas caducadas y simplemente retorna 0 filas (`null`).
  - `claim_device_capture` (líneas **124–126**): agrupa `v_capture.id is null`, `v_capture.consumed` y `created_at < now() - expiry` en una sola excepción `'La captura expiró o ya no está disponible.'`.
- `apps/mobile/lib/data/remote/supabase_account_repository.dart` (líneas **117–125**): al recibir `row == null`, lanza `'La captura expiró o ya no está disponible.'`.

#### Especificación detallada de implementación
1. **Diferenciación explícita de error de caducidad en Backend Supabase (migración SQL):**
   - En `preview_mobile_capture(p_capture_id uuid)` y `claim_device_capture(...)`:
     - Comprobar existencia de la captura por UUID exacto:
       1. Si **no existe**: lanzar `P0001`: `'Código QR no válido o no reconocido.'`
       2. Si **ya fue reclamada por el mismo usuario**: `preview` retorna `already_claimed = true` (ver `OBS-08`).
       3. Si **`consumed = true` (usada por otro usuario)**: lanzar `P0001`: `'Este código QR ya fue utilizado.'`
       4. Si **`created_at < now() - make_interval(mins => capture_expiry_minutes)` (caducado)**: lanzar `P0001`: **`'Este código QR ha caducado. Solicita un nuevo código en el tacho.'`**
   - *Seguridad preservada:* seguir exigiendo UUID exacto (`p_capture_id`) y cuenta institucional autenticada (`mobile_user_id()`); no revelar datos del propietario que lo usó ni exponer listas de capturas.
2. **Validación en Flutter:**
   - Verificar que `ConnectedPages._scan` muestre el mensaje `P0001` devuelto por `preview` o `claim` mediante `AppToast.error(...)` (sin encolar en SQLite un error de negocio `PostgrestException(code: 'P0001')` — **OJO:** mirar `connected_pages.dart` línea **175**: `if (error is! AccountFailure)` actualmente ¡encolaría en offline cualquier `PostgrestException` que venga de `preview`!!).
   - **¡HALLAZGO CRÍTICO EN `connected_pages.dart` LÍNEA 175!**
     - Mira líneas 171–184 de `connected_pages.dart`:
       ```dart
       try {
         capture = await _account.preview(raw, expectedPoint: pointId);
       } catch (error) {
         if (!mounted) return;
         // Si cayó la red justo al consultar el recibo, guardar en cola SQLite.
         if (error is! AccountFailure) {
           await _confirmAndQueueOffline(...);
           return;
         }
         rethrow;
       }
       ```
     - ¡Si `preview` lanza `PostgrestException(code: 'P0001', message: 'Este código QR ha caducado...')`, como `PostgrestException` **no es** `AccountFailure`, el código actual lo trataría como caída de red y ofrecería guardarlo en la cola offline!!
     - **Corrección obligatoria:** cambiar esa condición a encolar offline **SOLO** si es un error transitorio de red (`ConnectedAccountViewModel.isTransientError(error)`), nunca ante `PostgrestException` o `AccountFailure`!
3. **Desbloqueo reproducible para QA (Prueba I2-17):**
   - Crear un script SQL/documento de prueba controlada en `supabase/tests/` (o sección dedicada en `docs/VALIDACION.md`) que indique cómo generar una captura expirada con `created_at = now() - interval '10 minutes'` en el tacho de pruebas y generar su QR UUID (usando `scripts/generar_qr_demo.py` o QR de texto plano con el UUID), para que QA pueda ejecutar y documentar la evidencia real de I2-17 sin depender de acceso manual ad-hoc.

#### Pruebas obligatorias
- **SQL (`supabase/tests/mobile_contract_test.sql`):**
  - Insertar captura con `created_at = now() - interval '10 minutes'` → `preview_mobile_capture` y `claim_device_capture` lanzan `P0001` con mensaje que contiene `'caducado'`, saldo intacto y sin filas nuevas en `activity`.
- **Flutter (widget/unit test):**
  - Simular `PostgrestException(code: 'P0001', message: 'Este código QR ha caducado. Solicita un nuevo código en el tacho.')` en `preview` → verificar que **NO** abre el diálogo de guardar offline, **NO** encola nada en `sync_outbox`, y muestra el toast de error con el mensaje exacto de QR caducado.

#### Criterios de aceptación
- [ ] Un QR caducado es rechazado con mensaje claro (`Este código QR ha caducado...`) sin acreditar EcoPuntos ni encolarse falsamente como envío offline.
- [ ] Corregido el bug de `connected_pages.dart:175` donde errores `PostgrestException` de `preview` se confundían con falta de red.
- [ ] Existe procedimiento y prueba automatizada reproducible que desbloquea formalmente la prueba I2-17.

---

## 4. Orden Recomendado de Ejecución (Secuencia Interna)

1. **Fase A — Autenticación y Mensajería (`OBS-03`, `OBS-02`, `OBS-04`, `OBS-01`):** cambios puramente de presentación/política en Flutter; rápidos de validar con tests de widgets.
2. **Fase B — Mapa (`OBS-05`, `OBS-06`):** `formatDistanceMeters`, pruebas geodésicas de Haversine y `OfflineMapOverlay` en mapa conectado y local.
3. **Fase C — Reciclaje, QR y Migración SQL (`OBS-07`, `OBS-08`, `OBS-09`, `OBS-10`):** nueva migración SQL aditiva en `supabase/migrations/`, actualización de `supabase/tests/mobile_contract_test.sql`, corrección de `_scan` / `_items` / cooldown / `preview` en Flutter, y pruebas offline/online.
4. **Fase D — Verificación integral y cierre de rama:** suite completa, análisis estático, formato, validación documental y PR hacia `main`.

---

## 5. Comandos de Validación Obligatorios (Ejecutar y Registrar Salida Real)

```bash
# 1. Formato y análisis estático Dart/Flutter
cd apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze

# 2. Suite completa de pruebas unitarias y de widgets (incluyendo nuevas pruebas de OBS-01..OBS-10)
flutter test

# 3. Validación del contexto documental del repositorio
cd ../..
python3 scripts/validar_contexto.py

# 4. Validación del contrato SQL en PostgreSQL local (si está disponible en el entorno; si no, registrar bloqueo real)
# Ejecutar base_fixture.sql + migraciones en orden + supabase/tests/mobile_contract_test.sql

# 5. Revisión de espacios y diff limpio antes de commit
git diff --check
git status --short
```

*(Nota: si se aplica la migración SQL al proyecto alojado de Supabase, coordinar previamente con el owner y confirmar compatibilidad con la web desplegada antes de declarar pruebas remotas aprobadas.)*

---

## 6. Matriz de Trazabilidad del Integrante 1

| Código | Observación origen (`Evidencias_QUPAWASI.pdf`) | Pág. PDF | Archivos principales afectados |
| --- | --- | --- | --- |
| `OBS-01` | Adriana · Mejora 01 (Confirmación cierre de sesión) | 1 | `connected_pages.dart` |
| `OBS-02` | Adriana · Mejora 03 (Aviso conexión para login) | 2 | `connected_sign_in.dart` |
| `OBS-03` | Adriana · Mejora 04 (Simplificar error cuenta no autorizada) | 2 | `institutional_account_policy.dart`, `institutional_account_gate.dart`, `connected_sign_in.dart` |
| `OBS-04` | Adriana · Mejora 02 + capturas Brianna/Carla (Lenguaje offline) | 1, 9, 11, 20, 29 | `connected_pages.dart` (`_OutboxBanner`, banner offline, modales/toasts) |
| `OBS-05` | Brianna · I2-03 (Conversión m → km + exactitud distancia) | 3 | `nearest_point.dart`, `connected_pages.dart`, `map_view.dart` |
| `OBS-06` | Brianna · I2-07 (Aviso dentro del área del mapa offline) | 4 | `offline_map_notice.dart` (nuevo), `connected_pages.dart`, `map_view.dart` |
| `OBS-07` | Brianna · I2-14, I2-19, I2-20 + Carla · `ERR-001` (Aluminio + nombres materiales) | 4–5, 9–11, 23, 27 | `supabase/migrations/<nueva>.sql`, `material_format.dart` (nuevo), `connected_pages.dart` |
| `OBS-08` | Brianna · I2-15 / `ERR-002` (QR ya utilizado) | 6 | `supabase/migrations/<nueva>.sql`, `supabase_account_repository.dart`, `connected_account_view_model.dart`, `connected_pages.dart`, `sqlite_deposits_repository.dart` |
| `OBS-09` | Brianna · I2-16 / `ERR-003` (Registros consecutivos / cooldown + contador) | 7–8 | `supabase/migrations/<nueva>.sql`, `connected_account_view_model.dart`, `connected_pages.dart` |
| `OBS-10` | Brianna · I2-17 Bloqueado (QR caducado + bug `preview` offline + fixture QA) | 8 | `supabase/migrations/<nueva>.sql`, `connected_pages.dart`, `supabase/tests/mobile_contract_test.sql`, `docs/VALIDACION.md` |

---

## 7. Cierre de Turno y Entrega

1. Actualizar `docs/ESTADO.md` registrando el cierre de `OBS-01` a `OBS-10`, los comandos ejecutados, número real de pruebas aprobadas y cualquier despliegue SQL pendiente en Supabase alojado.
2. Verificar identidad Git propia (`git config user.name` y `git config user.email`).
3. Añadir explícitamente solo los archivos de este flujo (`git add ...`, revisar `git diff --cached --stat`).
4. Hacer commit con mensaje descriptivo:
   ```bash
   git commit -m "fix(mobile,supabase): levantar observaciones de acceso, mapa y escaneo QR (OBS-01..OBS-10)"
   git push -u origin codex/obs-i1-acceso-mapa-qr
   ```
5. Abrir PR hacia `main` y avisar al **Integrante 2** (o coordinar rebase limpio si trabajan en paralelo) respetando la frontera de archivos de la Sección 1.

---

## 8. Mensaje Listo para Usar con la IA (Integrante 1)

> Estoy ejecutando el flujo del **Integrante 1** de levantamiento de observaciones de Q'UPA WASI. Lee `AGENTS.md`, `docs/CONTRATOS.md`, `design-system/qupawasi/MASTER.md`, `docs/ESTADO.md` y `prps/OBS-INTEGRANTE-1.md`. Verifica que partimos de la rama `main` actualizada y crea la rama `codex/obs-i1-acceso-mapa-qr`. Implementa únicamente los bloques `OBS-01` a `OBS-10` respetando estrictamente la frontera de archivos para no interferir con el Integrante 2 (no modificar `_rewards`, `_redeem` ni `pendingReward`). Escribe y ejecuta todas las pruebas unitarias, de widgets y SQL correspondientes, corre `dart format`, `flutter analyze`, `flutter test` y `python3 scripts/validar_contexto.py`, y reporta resultados reales sin declarar aprobada ninguna prueba no ejecutada.
