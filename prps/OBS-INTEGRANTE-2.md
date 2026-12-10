# Flujo de Levantamiento de Observaciones — Integrante 2

**Módulos asignados:** Premios (catálogo, íconos por categoría, tarjetas, filtros con indicador de desplazamiento, extensibilidad de recompensas), Flujo de Canje (instrucciones de entrega, blindaje contra doble toque, reactividad offline en modal, comprobante con contraste corregido), Historial «Mis canjes» (ocultar código largo, fecha/hora local, política explícita de cancelación) y Sincronización Automática de Canjes Pendientes.  
**Fuente analizada:** `Evidencias_QUPAWASI.pdf` (30 páginas: texto + capturas reales de Q'UPA WASI 0.4.1).  
**Documento par:** [Flujo de Levantamiento de Observaciones — Integrante 1](OBS-INTEGRANTE-1.md).

---

## 1. Propósito y Mapa de División entre los 2 Integrantes

Este documento constituye la guía técnica y operativa completa para que el **Integrante 2** levante, corrija, pruebe y cierre **11 bloques de observaciones (`OBS-11` a `OBS-21`)** provenientes del informe de evidencias `Evidencias_QUPAWASI.pdf` (apartado completo de Carla: casos parciales `I3-15`, `I3-19`, caso pendiente `I3-16`, observación de `I3-17`, Incidencia de seguimiento de autosync, Mejoras 01 a 10 y pruebas de saldo límite).

### División global del trabajo (cero solapamiento)

| Integrante | Bloques asignados | Alcance funcional | Observaciones originales cubiertas |
| --- | --- | --- | --- |
| **Integrante 1** ([OBS-INTEGRANTE-1.md](OBS-INTEGRANTE-1.md)) | `OBS-01` a `OBS-10` | Autenticación, confirmación de cierre de sesión, lenguaje offline sin jerga técnica, Mapa (km y aviso offline), Escaneo QR y RPC/reglas Supabase de reciclaje | Adriana: Mejoras 01–04 · Brianna: I2-03, I2-07, I2-14 (`ERR-001`), I2-15 (`ERR-002`), I2-16 (`ERR-003`), I2-17, I2-19, I2-20 · Carla: auditoría `ERR-001` |
| **Integrante 2 (este documento)** | `OBS-11` a `OBS-21` | Premios, filtros, tarjetas, confirmación y comprobante de canje, «Mis canjes», cancelación y sincronización automática de canjes pendientes | Carla: I3-15, I3-16, I3-17 (fecha/hora), I3-19, Incidencia de seguimiento, Mejoras 01 a 10 + casos borde de saldo exacto y −1 punto |

### Estrategia de modularización para evitar conflictos de merge con Integrante 1

Para minimizar al máximo las líneas tocadas en archivos compartidos, el Integrante 2 debe **extraer los nuevos componentes de Premios y Canjes a archivos dedicados**:

- **Archivos exclusivos del Integrante 2:**
  - `apps/mobile/lib/core/widgets/web_icon.dart` y nuevos SVGs en `apps/mobile/assets/icons/web/` (ej. `wallet.svg` si se agrega ícono de billetera para Yape)
  - `apps/mobile/lib/presentation/rewards/rewards_view.dart` (coherencia de filtros con scroll indicator y mejoras aplicables en modo local)
  - **Nuevos widgets modulares recomendados en `apps/mobile/lib/presentation/account/widgets/`:**
    - `reward_category_icon.dart` (mapeo uniforme de categoría/título → `IconData` / `WebIcon`)
    - `category_filter_bar.dart` (barra horizontal de chips con fade lateral e indicador reactivo de scroll)
    - `reward_card.dart` (tarjeta ordenada y consistente de recompensa)
    - `redemption_confirm_sheet.dart` (hoja modal de confirmación reactiva a `ConnectionViewModel`, con instrucciones por tipo y bloqueo de doble toque)
    - `redemption_code_sheet.dart` (hoja modal reutilizable para «Canje registrado» y «Ver código» con alto contraste WCAG AA en tema claro/oscuro y botón «Copiar código»)
    - `redemption_history_card.dart` (tarjeta limpia de «Mis canjes» con fecha/hora, estado, botón «Ver código» y cancelación advertida)
  - Migración SQL opcional si se ajusta política de cancelación o catálogo de recompensas (con timestamp coordinado y sin tocar `preview_mobile_capture`, `claim_device_capture` ni `_apply_recycling_credit`).
- **Archivos compartidos (editar solo las secciones asignadas):**
  - `apps/mobile/lib/presentation/account/connected_pages.dart`: **Integrante 2 SOLO toca** `_redeem`, `_rewards` (delegando a los nuevos widgets modulares) y el disparo de recuperación automática de `pendingReward` dentro de `_syncNow`. **NO tocar** `_signOut`, banner offline, `_scan`, `_home`, `_recycling`, `_map`, `_profile`, `_OutboxBanner` ni `_items`.
  - `apps/mobile/lib/presentation/account/connected_account_view_model.dart`: **Integrante 2 SOLO toca** `redeem`, `cancel`, `pendingReward` y la nueva lógica de `syncPendingRedemption()` / `syncPending()` para canjes pendientes. **NO tocar** `preview`, `claim`, `claimOrQueue`, `findNearest` ni `cooldown`.
  - `apps/mobile/lib/data/remote/supabase_account_repository.dart`: **Integrante 2 SOLO toca** `rewards`, `redemptionsPage`, `loadPending`, `prepareReward`, `redeem`, `cancel` (y limpieza segura de `pendingReward`).

---

## 2. Protocolo Git y Preparación Obligatoria

> **ALERTA DE RAMA BASE:** El código actual de Q'UPA WASI 0.4.1 vive en **`main` (`ac978e3`)**, NO en `origin/develop` (que quedó en C03). Crear la rama siempre desde `main` actualizado (o sobre `main` una vez fusionado el PR del Integrante 1 si trabajan secuencialmente).

### Paso 0 — Preparar entorno y rama limpia

```bash
git status --short
git fetch origin
git switch main
git pull --ff-only origin main
git config user.name
git config user.email
git switch -c codex/obs-i2-premios-canjes-autosync
```

### Lectura obligatoria antes de tocar código

1. [AGENTS.md](../AGENTS.md)
2. [docs/CONTRATOS.md](../docs/CONTRATOS.md)
3. [design-system/qupawasi/MASTER.md](../design-system/qupawasi/MASTER.md)
4. [docs/ESTADO.md](../docs/ESTADO.md)
5. `.agents/skills/ui-ux-pro-max/SKILL.md` y `.agents/skills/qupawasi-ui/SKILL.md`

### Invariantes que NO se pueden romper

- Usar únicamente tokens de `AppPalette` y `AppSpacing`; nunca colores hex dispersos en widgets.
- Contraste de texto ≥ **4.5:1** en tema claro y tema oscuro (verificado en pruebas automáticas).
- Área táctil mínima 48×48 dp, navegación accesible y cero overflow en anchos 320–800 dp con texto hasta 2×.
- Preservar idempotencia estricta de canjes mediante `operationId` (`qupawasi.remote.pending.$userId` y `redemptions_user_operation_uidx`): **nunca descontar dos veces** ni duplicar registros ante reintentos o doble tap.
- No introducir pasarelas de pago reales, ni simular entrega financiera real si el backend no tiene integración con Yape/operadores.

---

## 3. Especificación Detallada de Observaciones (`OBS-11` a `OBS-21`)

---

### OBS-11 — Íconos diferenciados y uniformes para las categorías de premios

- **Referencia en PDF:** Integrante 3 (Carla) · **Mejora 01 – Íconos diferenciados para las categorías de premios** (Págs. 23–24; visible en capturas Págs. 13, 14, 16, 21 y 28).
- **Módulo:** Premios (`ConnectedPages._rewards`, `WebIcon`, `apps/mobile/assets/icons/web/`).
- **Tipo / Prioridad:** Usabilidad / Jerarquía visual — **Baja/Media** (alto impacto percibido).

#### Observación original y análisis visual
En las capturas de las páginas 13, 14, 16, 21 y 28, **todas las tarjetas de recompensa** («Yapeo de S/ 5.00», «Yapeo de S/ 10.00», «Recarga S/ 1.00», «Café americano gratis», «50% en fotocopias», «20% en cafetería UNP») muestran exactamente el mismo ícono genérico de caja de regalo (`gift.svg`).

#### Causa raíz exacta en el código
- `apps/mobile/lib/presentation/account/connected_pages.dart` líneas **1121–1124**:
  ```dart
  const IconBadge(
    icon: Icons.card_giftcard_outlined,
    size: 44,
  ),
  ```
  Está fijo en `Icons.card_giftcard_outlined` para todas las filas, a pesar de que:
  1. `SupabaseAccountRepository.rewards()` (línea **91**) ya consulta `category_id, categories(name)` y `title`.
  2. `apps/mobile/assets/icons/web/` **ya incluye SVGs uniformes de la misma familia** (`phone.svg`, `coffee.svg`, `printer.svg`, `book.svg`, `card.svg`, `cup.svg`, `bus.svg`, `tag.svg`, `ticket.svg`, `gift.svg`) y `WebIcon.assets` (`web_icon.dart`) ya mapea la mayoría!
  3. **Detalle técnico descubierto:** `Icons.account_balance_wallet_outlined` (billetera) NO está mapeado aún en `WebIcon.assets` (`web_icon.dart:14-84`), por lo que si se usa sin mapear cae al ícono Material nativo con trazo diferente al resto de SVGs.

#### Especificación detallada de implementación
1. **Completar familia uniforme de SVGs en `apps/mobile/assets/icons/web/` y `web_icon.dart`:**
   - Agregar `wallet.svg` en `apps/mobile/assets/icons/web/wallet.svg` con exactamente el mismo `viewBox="0 0 24 24"`, grosor de trazo (`stroke-width="2"`) y estilo lineal de `phone.svg`, `coffee.svg` y `printer.svg` (o mapear `Icons.account_balance_wallet_outlined` → `'wallet'` en `WebIcon.assets`).
   - Revisar también si se requiere `document.svg` / `pages.svg` (hojas) o usar `printer.svg` / `book.svg` de la misma familia (Carla sugirió: *billetera para Yape, celular para recargas, taza para cafetería y hojas para fotocopias* — crear `pages.svg` o `document.svg` con estilo idéntico si se desea literalmente «hojas», y mapear `Icons.description_outlined` → `'pages'`).
   - Declarar/verificar que el directorio `assets/icons/web/` ya está incluido en `apps/mobile/pubspec.yaml`.
2. **Crear `apps/mobile/lib/presentation/account/widgets/reward_category_icon.dart`:**
   - Implementar función pura `IconData rewardIconFor(Map<String, dynamic> reward)` (insensible a mayúsculas/tildes) evaluando primero el nombre de categoría `(reward['categories'] as Map?)?['name']`, luego `reward['category_id']` y como respaldo `reward['title']`:
     - **Yape / billetera / transferencia** (`yape`, `wallet`, `billetera`) → `Icons.account_balance_wallet_outlined` (billetera SVG)
     - **Saldo móvil / recarga / celular** (`movil`, `mobile`, `recarga`, `saldo`, `telefono`) → `Icons.phone_android` (`phone.svg`)
     - **Cafetería / café / comida / bebida** (`cafeteria`, `cafe`, `coffee`, `bebida`, `comedor`) → `Icons.local_cafe_outlined` (`coffee.svg`)
     - **Fotocopias / impresiones / librería / copias** (`fotocopia`, `photocop`, `impresion`, `copia`, `hojas`) → `Icons.description_outlined` (hojas SVG) o `Icons.print_outlined` (`printer.svg`)
     - **Transporte / movilidad** (`bus`, `transporte`) → `Icons.directions_bus_outlined` (`bus.svg`)
     - **Descuentos / vales / cupones** (`descuento`, `cupon`, `vale`) → `Icons.local_offer_outlined` (`tag.svg`)
     - **Fallback genérico** → `Icons.card_giftcard_outlined` (`gift.svg`)
3. Usar `IconBadge(icon: rewardIconFor(reward), size: 44)` tanto en `RewardCard` (Premios) como en `RedemptionConfirmSheet` (modal de confirmación de canje) para coherencia visual total.
4. Asegurar mismo tamaño (`44 dp` en badge, `22 dp` interno) y colorización vía `ColorFilter` de `WebIcon` en claro y oscuro.

#### Pruebas obligatorias
- Actualizar `apps/mobile/test/presentation/web_icons_test.dart` para verificar que todos los nuevos SVGs existen y se cargan sin error.
- Unit tests de `rewardIconFor` cubriendo las 4 categorías actuales (Yape, Saldo móvil, Cafetería, Fotocopias), tildes/mayúsculas, categorías futuras y fallback seguro ante nulos.

#### Criterios de aceptación
- [ ] Yape muestra billetera, Saldo móvil muestra celular, Cafetería muestra taza y Fotocopias muestra hojas/impresiones.
- [ ] Todos los íconos pertenecen a la misma familia SVG, con trazos y tamaños uniformes en claro y oscuro.
- [ ] `web_icons_test.dart` valida cada nuevo asset.

---

### OBS-12 — Mayor orden visual en las tarjetas de premios

- **Referencia en PDF:** Integrante 3 (Carla) · **Mejora 09 – Mayor orden visual en las tarjetas de premios** (Pág. 25; visible en capturas Págs. 13, 14, 16, 21 y 28).
- **Módulo:** Premios (`RewardCard` en `apps/mobile/lib/presentation/account/widgets/reward_card.dart`).
- **Tipo / Prioridad:** Diseño UI / Jerarquía visual — **Baja/Media**.

#### Observación original y análisis visual
En las capturas de las páginas 13, 14 y 28, cada tarjeta apila 5 bloques verticales independientes con mucho aire vertical y estructura repetitiva: primero `[Ícono] ... [Bloqueado]`, luego título, luego descripción, luego `80 EcoPuntos`, luego botón `Canjear` ancho completo. El ojo tiene que recorrer toda la tarjeta para relacionar ícono, nombre, precio y disponibilidad.

#### Causa raíz exacta en el código
- `apps/mobile/lib/presentation/account/connected_pages.dart` líneas **1111–1181**: layout vertical plano sin agrupar visualmente la cabecera de identidad (ícono + título + descripción) ni destacar la relación entre costo y estado.

#### Especificación detallada de implementación
1. Extraer y diseñar `RewardCard` (`apps/mobile/lib/presentation/account/widgets/reward_card.dart`) siguiendo estrictamente `design-system/qupawasi/MASTER.md`:
   - **Fila superior (identidad y estado):**
     - Izquierda: `IconBadge(icon: rewardIconFor(reward), size: 44)` alineado al tope del texto.
     - Centro (`Expanded`):
       1. **Título del premio** (`Theme.of(context).textTheme.titleMedium` o `titleLarge` con `fontWeight: FontWeight.w700`, protagonista visual inmediato).
       2. **Descripción breve** (`palette.textMuted`, `fontSize: 13.5`, `height: 1.35`, sin recortar información clave).
     - Derecha / Wrap seguro (para escala de texto 2× y 320 dp): `StatusPill` (`Disponible` / `Bloqueado` / `Agotado`) con ícono + texto.
   - **Fila de precio y progreso (jerarquía secundaria limpia):**
     - Costo destacado en `Outfit` (`fontSize: 20`, `fontWeight: FontWeight.w700`, `color: palette.brand`): **`$cost EcoPuntos`**.
     - Cuando esté bloqueado por saldo (`!soldOut && available < cost`), mostrar texto discreto al lado o debajo: **`Te faltan ${cost - available} EcoPuntos`** (`palette.textMuted`, `12.5–13 sp`, exactamente como ya hace `rewards_view.dart:231`, ayudando al estudiante a saber qué tan cerca está!).
     - Si `stock` es finito y bajo (ej. `stock != null && stock > 0 && stock <= 5`), mostrar opcionalmente un indicador discreto (`Quedan $stock`).
   - **Acción principal:**
     - `FilledButton` de ancho completo (`minHeight: 48 dp`): `Canjear` (o `Agotado`), con estados habilitado/deshabilitado claros tanto por color como por etiqueta.
   - **Espaciados uniformes:** únicamente `AppSpacing.xs` (4), `AppSpacing.sm` (8), `AppSpacing.md` (16), sin elementos decorativos innecesarios.
2. Verificar comportamiento con `textScaleFactor = 2.0` en ancho `320 dp`: la fila superior debe usar `LayoutBuilder` o `Wrap` / columna adaptativa cuando el texto es gigante para **garantizar cero `RenderFlex overflow`**.

#### Pruebas obligatorias
- Widget tests en claro y oscuro a `320 dp` y `800 dp` con texto `1×` y `2×`, probando los 3 estados (`Disponible`, `Bloqueado` con texto `Te faltan X EcoPuntos`, y `Agotado`) y los casos límite **`available == cost` (desbloqueado)** y **`available == cost - 1` (bloqueado, falta 1 EcoPunto)** — cubriendo de paso los escenarios de saldo límite reasignados mencionados en la Pág. 13/30 del PDF!

#### Criterios de aceptación
- [ ] El usuario identifica en un vistazo: 1.º ícono + nombre del premio, 2.º costo en EcoPuntos y estado, 3.º botón de acción.
- [ ] Espaciados consistentes con `AppSpacing` y tokens de `AppPalette`.
- [ ] Cero solapamientos ni overflows entre 320 dp y 800 dp hasta texto 2× en claro y oscuro.

---

### OBS-13 — Indicador evidente de desplazamiento horizontal en filtros de categorías

- **Referencia en PDF:** Integrante 3 (Carla) · **Mejora 10 – Hacer más evidente el desplazamiento de los filtros** (Pág. 25; visible en capturas Págs. 14, 16, 20, 21 y 28).
- **Módulo:** Premios / Categorías (`CategoryFilterBar` en `connected_pages.dart` y `rewards_view.dart`).
- **Tipo / Prioridad:** Usabilidad — **Baja/Media**.

#### Observación original y análisis visual (Págs. 14, 16, 20 y 21)
En las capturas de las páginas 14, 16 y 20, los chips visibles son `Todas`, `Yape`, `Saldo móvil` y apenas se asoma un borde redondeado sin texto de la siguiente categoría (`Cafetería`), quedando totalmente oculta `Fotocopias`. En la página 21 derecha, al estar deslizado a la derecha, `Saldo móvil` aparece cortado abruptamente como `ldo móvil` sin degradado ni señal visual.

#### Causa raíz exacta en el código
- `apps/mobile/lib/presentation/account/connected_pages.dart` líneas **1063–1092**: `SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(...))` sin `ScrollController`, sin máscara de degradado lateral ni indicador de que hay más categorías.
- `apps/mobile/lib/presentation/rewards/rewards_view.dart` líneas **143–158**: mismo `SingleChildScrollView` simple.

#### Especificación detallada de implementación
1. Crear un widget reutilizable `CategoryFilterBar` (`apps/mobile/lib/presentation/account/widgets/category_filter_bar.dart` o en `core/widgets/category_filter_bar.dart` para compartirlo también con `rewards_view.dart`):
   - Recibe `List<({String? id, String label})> items`, `String? selectedId` y `ValueChanged<String?> onSelected`.
   - Usa un `ScrollController` con listener que calcula `bool _canScrollLeft` (`offset > 2`) y `bool _canScrollRight` (`offset < maxScrollExtent - 2`), recalculado también tras el primer frame (`WidgetsBinding.instance.addPostFrameCallback`) y en `didUpdateWidget` / cambios de métricas (`NotificationListener<ScrollMetricsNotification>`).
   - **Indicador visual discreto y limpio (sin recargar el diseño):**
     - Cuando `_canScrollRight` es `true`: mostrar en el borde derecho un degradado sutil (`IgnorePointer` con `LinearGradient` de `palette.background.withValues(alpha: 0)` → `palette.background`) + un pequeño botón/indicador circular o chevron discreto (`Icons.chevron_right_rounded`, tocable para desplazar suavemente `140 px` hacia la derecha con `animateTo` respetando `MediaQuery.disableAnimationsOf(context)`).
     - Cuando `_canScrollLeft` es `true`: mismo degradado sutil y chevron izquierdo discreto (`Icons.chevron_left_rounded`).
     - Cuando todas las categorías caben en pantalla (ej. tablet 800 dp), ambos indicadores desaparecen por completo.
   - Mantener claramente resaltado el `ChoiceChip` seleccionado (`selected: selectedId == item.id`, buen contraste en claro y oscuro).
2. Integrar `CategoryFilterBar` tanto en `ConnectedPages._rewards` como en `RewardsView`.

#### Pruebas obligatorias
- Widget tests:
  - En ancho angosto (`360 dp`) con 5 categorías: el indicador derecho es visible inicialmente; al tocarlo o hacer scroll al final, desaparece el derecho y aparece el izquierdo.
  - En ancho amplio (`800 dp`) donde caben todos los chips: ningún indicador lateral se muestra.
  - Seleccionar una categoría oculta tras deslizar filtra correctamente sin duplicar tarjetas.

#### Criterios de aceptación
- [ ] Un usuario nuevo percibe inmediatamente que existen más categorías hacia la derecha.
- [ ] El indicador desaparece dinámicamente al llegar al extremo del desplazamiento o si todo cabe en pantalla.
- [ ] Respeto estricto a movimiento reducido y accesibilidad en claro/oscuro.

---

### OBS-14 — Escalabilidad y propuesta de ampliación del catálogo de recompensas

- **Referencia en PDF:** Integrante 3 (Carla) · **Mejora 02 — Mayor variedad de recompensas** (Pág. 24).
- **Módulo:** Premios / Catálogo / Administración.
- **Tipo / Prioridad:** Producto / Extensibilidad — **Baja** (sugerencia de producto, no error funcional).

#### Observación original
El catálogo base cuenta con 6 recompensas en 4 categorías (Yape S/5 y S/10, Recarga S/1, Café americano, 50% fotocopias y 20% cafetería UNP). Aunque es suficiente para pruebas, en uso real universitario puede percibirse limitado.

#### Análisis técnico y decisión de alcance
No se deben insertar arbitrariamente premios ficticios que alteren las verificaciones de catálogo actual (`I3-01`..`I3-06`) ni prometer convenios inexistentes sin aprobación del owner. Lo correcto a nivel de ingeniería es:
1. **Hacer el cliente 100% preparado para nuevas categorías y premios dinámicos** (sin hardcodear listas cerradas de categorías en `connected_pages.dart` — la barra `CategoryFilterBar` y `rewardIconFor` ya deben soportar cualquier categoría nueva desde Supabase, incluyendo útiles/librería, comedor universitario, transporte, eventos/talleres y merchandising UNP).
2. **Preparar un paquete de catálogo sugerido opcional** (archivo SQL documentado `supabase/seeds/optional_university_rewards.sql` o documentación en `docs/ENTORNO_Y_APK.md` / `docs/VALIDACION.md`, **NO ejecutado automáticamente en tests de regresión**) con 4–5 ejemplos realistas de convenios universitarios listos para aprobar o dar de alta desde el panel `/admin` conectado:
   - *Librería / Útiles*: «Cuaderno ecológico UNP» (180 EcoPuntos), «Pack de lapiceros reciclados» (120 EcoPuntos).
   - *Impresiones / Académico*: «Anillado gratuito en biblioteca» (140 EcoPuntos).
   - *Alimentación*: «Bebida natural en comedor» (160 EcoPuntos).
   - *Merchandising*: «Tomatodo reutilizable Q'UPA WASI» (350 EcoPuntos).
3. Validar que la UI de Premios con 10+ recompensas y 6+ categorías mantenga fluidez, scroll correcto y `CategoryFilterBar` limpio.

#### Pruebas obligatorias
- Widget test con catálogo extendido (10 recompensas en 6 categorías distintas) verificando filtrado, asignación de íconos diferenciados y scroll suave sin duplicaciones ni pérdidas de estado al cambiar de pestaña.

#### Criterios de aceptación
- [ ] La UI soporta dinámicamente nuevas categorías e íconos sin cambios de código futuros.
- [ ] Existe catálogo opcional documentado para aprobación del owner / carga vía `/admin`, sin romper los 6 premios base de las pruebas I3-01..I3-06.

---

### OBS-15 — Regla explícita e instrucciones claras para canjes de Recarga móvil y Yape (cierre de I3-15)

- **Referencia en PDF:** Integrante 3 (Carla) · **1.13. Prueba I3-15 (Estado: Parcial)** (Pág. 18) + **Mejora 06 — Instrucciones claras para recarga móvil** (Pág. 24) + capturas Págs. 14, 16 y 29.
- **Módulo:** Premios / Confirmación de canje (`RedemptionConfirmSheet`, `RedemptionCodeSheet`, catálogo de recompensas).
- **Tipo / Prioridad:** Usabilidad y coherencia funcional — **Media/Alta**.

#### Observación original y contradicción detectada en las capturas (Págs. 14, 16, 29)
Al revisar las capturas reales, aparece una **contradicción grave de producto**:
1. En Pág. 14 y 16, la descripción de «Yapeo de S/ 5.00» y «Yapeo de S/ 10.00» dice: **`"Se envía a tu número Yape registrado."`** — pero **la app no tiene ningún campo para registrar un número Yape**!
2. En Pág. 16 y 29, «Recarga S/ 1.00» dice **`"Saldo para cualquier operador."`** y al abrir la confirmación (`Canjear recompensa`, Pág. 29) solo muestra `Recarga S/ 1.00 · 100 EcoPuntos`, **no solicita celular ni operador**, y al confirmar entrega un código `ECO-...` con el texto genérico `"Presenta este código para recibir tu recompensa"`.

El estudiante queda desconcertado: no sabe si la recarga/Yape llega automáticamente a su teléfono o si debe ir presencialmente a un módulo con el código.

#### Causa raíz exacta en el código
- `apps/mobile/lib/presentation/account/connected_pages.dart` líneas **364–374**: `_redeem` usa el diálogo genérico `_confirm('Canjear recompensa', '${reward['title']} · ${reward['cost']} EcoPuntos', 'Canjear')` sin instrucciones de entrega por categoría ni validación de datos de destino.
- `supabase/migrations/20261119000100_mobile_transactions.sql` líneas **164–209**: `redeem_reward(p_reward_id text, p_operation_id uuid)` genera siempre un código de canje (`ECO-...`) y NO recibe número celular ni operador.

#### Especificación detallada de implementación
Dado que la arquitectura actual no tiene pasarela automática de pagos/recargas (invariante de `AGENTS.md`: pagos reales y Yape automatizado están fuera de alcance), **el flujo oficial es entrega presencial/asistida mediante código de canje en módulo universitario**, y debe comunicarse con **100% honestidad y claridad** en toda la experiencia (con opción documentada si el owner decide luego añadir captura de celular):

1. **En `RedemptionConfirmSheet` (`redemption_confirm_sheet.dart`):**
   - Mostrar claramente:
     - Ícono de categoría + Nombre del premio + Costo (`-100 EcoPuntos`) + Saldo resultante estimado (`Te quedarán X EcoPuntos`).
     - **Bloque «¿Cómo recibir tu premio?» dinámico según categoría:**
       - **Saldo móvil / Recarga:** `Al confirmar recibirás un código de canje. Preséntalo en el módulo de atención Q'UPA WASI e indica tu número celular y operador para recibir tu recarga.`
       - **Yape:** `Al confirmar recibirás un código de canje. Preséntalo en el módulo de atención Q'UPA WASI junto a tu número Yape para validar y procesar el envío.`
       - **Fotocopias / Cafetería / Otros:** mostrar la indicación de uso (`reward['detail']` y `reward['partner']` si existe) + `Al confirmar se generará un código para presentar en el establecimiento indicado.`
2. **En `RedemptionCodeSheet` (comprobante post-canje y «Ver código»):**
   - Reproducir el mismo paso concreto de reclamo según la recompensa para que el estudiante siempre sepa dónde y cómo reclamar su código.
3. **Corrección de copy inconsistente en BD/catálogo (coordinar script SQL con owner):**
   - Actualizar la descripción (`detail`) de los premios Yapeo en Supabase para que **no diga** `"Se envía a tu número Yape registrado."`, sino `"Presenta tu código de canje en el módulo Q'UPA WASI con tu número Yape."` (y para Recarga: `"Reclama tu recarga presentando el código de canje con tu número y operador."`).
   - *(Alternativa opcional si el owner aprueba cambio de esquema en BD)*: si en lugar de reclamo por código se decidiera pedir número celular (9 dígitos iniciando en `9`) y operador (`Claro`, `Movistar`, `Entel`, `Bitel`), crear un campo `delivery_info jsonb` en `redemptions`, añadir validación en `RedemptionConfirmSheet` (con errores inline claros si falta dato o formato inválido) y pasar el parámetro opcional a `redeem_reward`. **Elegir una sola regla con el owner antes de codificar y documentarla en `docs/CONTRATOS.md`!**

#### Pruebas obligatorias
- Widget tests de `RedemptionConfirmSheet` para Recarga móvil, Yape, Fotocopias y Cafetería verificando que cada uno muestra instrucciones claras de entrega sin contradicciones, y que el costo/saldo resultante se calculan con exactitud.
- Si se adopta la alternativa con formulario celular/operador: tests de validación (vacío, menos de 9 dígitos, no inicia en `9`, sin operador, y envío válido).

#### Criterios de aceptación
- [ ] Queda eliminada toda ambigüedad sobre cómo se reclama una recarga móvil o un Yapeo.
- [ ] Las tarjetas, el modal de confirmación y el comprobante cuentan la misma historia sin contradecirse.
- [ ] Prueba `I3-15` pasa de estado *Parcial* a *Correcto* con evidencia documentada.

---

### OBS-16 — Blindaje estricto y pruebas específicas frente a confirmaciones duplicadas (cierre de I3-16)

- **Referencia en PDF:** Integrante 3 (Carla) · **1.14. Prueba I3-16: Protección frente a confirmaciones duplicadas** (Pág. 18 — Estado: **Pendiente de prueba específica**).
- **Módulo:** Premios / Confirmación de canje (`RedemptionConfirmSheet`, `ConnectedPages._redeem`, `ConnectedAccountViewModel.redeem`).
- **Tipo / Prioridad:** Integridad transaccional y QA — **Alta**.

#### Observación original
Carla indicó honestamente que en uso normal solo pulsó una vez y que **no se ha evaluado específicamente doble/triple pulsación rápida** sobre el botón `Canjear` en la confirmación ni sobre `Reintentar` en un canje pendiente.

#### Causa raíz y brechas detectadas en el código
1. **`apps/mobile/lib/presentation/account/connected_pages.dart` líneas 349–350 (`_confirm`):**
   - `onPressed: () => Navigator.pop(sheetContext, true)` NO tiene guarda contra doble tap rápido antes de que termine la transición de cierre del modal; dos toques en 50 ms pueden intentar hacer `pop` dos veces (incluso sacando una ruta padre si no se verifica `Navigator.canPop` o un flag `_submitted`!).
2. **`connected_pages.dart` líneas 364–376 (`_redeem`) y 1053–1056 (`Reintentar`):**
   - No hay un flag `_redeeming` en `_ConnectedPagesState` que bloquee un segundo toque en el botón del catálogo o `Reintentar` durante el micro-intervalo `await _confirm(...)` o antes de que `account.working` pase a `true`.
3. **Ausencia de test automatizado de multi-tap en Premios conectados.**

#### Especificación detallada de implementación
1. **Guarda en `RedemptionConfirmSheet` (StatefulWidget):**
   - Mantener `bool _decided = false;`. Al pulsar `Canjear` o `Volver`:
     ```dart
     if (_decided) return;
     setState(() => _decided = true);
     Navigator.pop(context, confirmed);
     ```
   - Deshabilitar ambos botones inmediatamente en cuanto `_decided == true`.
2. **Guarda en `ConnectedPages._redeem`:**
   - Añadir `bool _redeeming = false;` en `_ConnectedPagesState` (o bloquear el botón cuando `_redeeming || _account.working`).
   - Envolver todo `_redeem` (desde antes de abrir el modal hasta finalizar `_account.redeem(...)`) con `if (_redeeming || _account.working) return; setState(() => _redeeming = true); ... finally { if (mounted) setState(() => _redeeming = false); }`.
3. **Mantener intacta la protección en capas inferiores:**
   - `ConnectedAccountViewModel._run` rechaza concurrencia (`if (working || loading || _disposed) return false;`).
   - `SupabaseAccountRepository.prepareReward` reutiliza el mismo `operationId` y bloquea iniciar otro premio mientras exista `pendingReward`.
   - PostgreSQL `redeem_reward(p_reward_id, p_operation_id)` garantiza idempotencia atómica vía índice único `redemptions_user_operation_uidx`.

#### Pruebas obligatorias (cierran formalmente I3-16!)
- **Widget test específico de doble/triple pulsación rápida:**
  1. Abrir `RedemptionConfirmSheet` y ejecutar 3 `tester.tap(find.text('Canjear'))` consecutivos sin `pumpAndSettle` intermedio → verificar exactamente **1 invocación** a `repository.redeem(...)`, **1 solo registro** en `redemptions`, **1 solo descuento** de saldo y **ninguna excepción de Navigator**.
  2. Con un `pendingReward` visible y una llamada `redeem` lenta (`Completer`), pulsar 3 veces rápidas en `Reintentar` → verificar exactamente **1 llamada RPC** con el mismo `operationId`.
- **Unit test en `supabase_account_repository_test.dart`:** confirmar que 2 llamadas simultáneas/secuenciales con el mismo `PendingReward` producen exactamente 1 canje sin doble descuento.

#### Criterios de aceptación
- [ ] Doble o triple pulsación rápida en `Canjear` o `Reintentar` nunca genera dos canjes, nunca descuenta dos veces y nunca hace doble `Navigator.pop`.
- [ ] Prueba `I3-16` pasa de *Pendiente* a *Correcto* respaldada por tests automatizados y verificación manual.

---

### OBS-17 — Estado de conexión en vivo dentro del modal de confirmación de canje

- **Referencia en PDF:** Integrante 3 (Carla) · **Mejora 07 — Estado de conexión en el botón final** (Pág. 25; evidencia en Pág. 29 izquierda, Evidencia 10: *«Confirmación abierta sin conexión»*).
- **Módulo:** Premios / Confirmación de canje (`RedemptionConfirmSheet`).
- **Tipo / Prioridad:** Consistencia de estado y usabilidad — **Media**.

#### Observación original y análisis visual (Pág. 29 izquierda)
En la captura de la página 29 izquierda (*«Confirmación abierta sin conexión»*), el teléfono ya activó modo avión (icono de avión arriba) y detrás del modal se ve claramente el banner de desconexión. Sin embargo, dentro del modal `Canjear recompensa`, **el botón verde `Canjear` siguió completamente habilitado y sin ningún aviso de falta de conexión**.

#### Causa raíz exacta en el código
- `apps/mobile/lib/presentation/account/connected_pages.dart` líneas **317–362**: `showAppModalSheet` crea una nueva ruta en el `Navigator` sin leer ni escuchar `ConnectionViewModel`. Por lo tanto, cuando `ConnectionViewModel.state` cambia a `InternetState.offline` mientras el modal ya está abierto, el modal **no se reconstruye** y deja el botón `Canjear` activo!

#### Especificación detallada de implementación
1. Pasar `ConnectionViewModel` (o suscribirse a él vía `ListenableBuilder(listenable: connection, ...)` — **importante:** pasar la instancia explícitamente a `RedemptionConfirmSheet` porque `showModalBottomSheet` a veces se monta en el `Overlay` raíz fuera del `MultiProvider` si hay navegadores anidados, o garantizar que `showAppModalSheet` use el `BuildContext` bajo `MultiProvider`). Usar `ListenableBuilder(listenable: connection, ...)` directamente garantiza 100% reactividad en cualquier árbol!
2. Dentro de `RedemptionConfirmSheet`, calcular `final offline = connection.state == InternetState.offline;`:
   - **Cuando `offline == true`:**
     - Mostrar un aviso inline claro dentro del modal (fondo `palette.notice`, ícono `Icons.wifi_off_rounded`, `Semantics(liveRegion: true)`):
       > **Sin conexión a Internet.** Conéctate para confirmar este canje.
     - **Deshabilitar el botón final `Canjear`** (`onPressed: offline || _decided ? null : _submit`) y ajustar la etiqueta o mantener `Canjear` claramente deshabilitado.
   - **Cuando vuelve Internet (`offline == false`):**
     - El aviso desaparece automáticamente y el botón `Canjear` se vuelve a habilitar sin tener que cerrar y reabrir el modal!
3. Aplicar la misma reactividad offline al modal de **cancelación de canje** (`OBS-20`) para que tampoco permita pulsar `Cancelar canje` si se cayó Internet con el diálogo abierto.

#### Pruebas obligatorias
- **Widget test reactivo:**
  1. Abrir `RedemptionConfirmSheet` con `ConnectionViewModel` en estado `online` → botón `Canjear` habilitado (`onPressed != null`).
  2. Emitir transición a `offline` en `ConnectionViewModel` mientras el modal sigue abierto → `tester.pump()` → aparece `'Sin conexión a Internet'` y el botón `Canjear` queda deshabilitado (`onPressed == null`).
  3. Emitir transición de vuelta a `online` → `tester.pump()` → el aviso desaparece y el botón `Canjear` se rehabilita.

#### Criterios de aceptación
- [ ] Perder Internet con la confirmación abierta deshabilita inmediatamente el botón final y muestra aviso claro.
- [ ] Recuperar Internet con la confirmación abierta rehabilita el botón automáticamente.
- [ ] Coherencia total entre el catálogo de fondo y el modal abierto.

---

### OBS-18 — Rediseño de la ventana «Canje registrado» y corrección crítica de contraste en tema oscuro

- **Referencia en PDF:** Integrante 3 (Carla) · **Mejora 08 — Ventana de canje registrado más clara** (Pág. 25).
- **Módulo:** Premios / Comprobante de canje (`RedemptionCodeSheet`, `ConnectedPages._redeem`).
- **Tipo / Prioridad:** Accesibilidad (contraste roto en tema oscuro) y UI — **ALTA**.

#### Observación original y CAUSA RAÍZ VERIFICADA EN `app_palette.dart`
Carla reportó: *"el mensaje de «Canje registrado» presenta un código extenso en un recuadro grande; **en el tema oscuro sus caracteres tienen poco contraste con el fondo.**"*

Al auditar el código exacto se confirmó un **defecto severo de accesibilidad WCAG** en `apps/mobile/lib/presentation/account/connected_pages.dart` (líneas **392–418**) combinado con `apps/mobile/lib/core/theme/app_palette.dart` (líneas **45–51**):
- Fondo del recuadro del código: `color: palette.notice` → en **tema oscuro** es **`#263D27`** (verde muy oscuro).
- Color del texto del código: `color: palette.brandStrong` → en **tema oscuro** es **`#144D39`** (¡otro verde muy oscuro sobre fondo verde muy oscuro! Contraste ~**1.1:1**, completamente ilegible, cuando WCAG AA exige ≥ **4.5:1**!).
- Además, el modal ni siquiera muestra el **nombre de la recompensa canjeada**, ni el costo descontado, ni ofrece botón **«Copiar código»**!

#### Especificación detallada de implementación
1. **Rediseñar la ventana «Canje registrado» (`connected_pages.dart._redeem` → delegada a `RedemptionSuccessSheet` / `RedemptionCodeSheet`):**
   - **Protagonista visual:**
     - Ícono de éxito (`Icons.check_circle_rounded`), título **`Canje registrado`**.
     - Tarjeta resumen con:
       - **Nombre de la recompensa** (destacado en `titleLarge` / `titleMedium`, ej. `50% en fotocopias`).
       - **Costo descontado** (ej. `-80 EcoPuntos`) y **fecha/hora**.
       - Instrucción breve de reclamo (coherente con `OBS-15`).
   - **Presentación del código (vista secundaria limpia o bloque dedicado de alto contraste):**
     - Opción recomendada (siguiendo exactamente la propuesta de Carla en Mejora 08 y Mejora 03):
       - Botón secundario / acción destacada **`Ver código de canje`** que abre la vista dedicada **`RedemptionCodeSheet`** (la misma que usa «Mis canjes» en `OBS-19`), O sección expandible con estado inicial limpio.
       - Dentro de **`RedemptionCodeSheet`**:
         - Fondo de tarjeta: `palette.surface` (o `palette.notice`) con borde `palette.border` / `palette.brand.withValues(alpha: 0.4)`.
         - **Color del texto del código:** usar **`palette.text`** (`#EFF6F0` en oscuro / `#17392D` en claro → contraste > **11:1**!) o **`palette.onNotice`** (`#E1EFD2` en oscuro sobre `#263D27` → contraste > **8.5:1**!). **NUNCA `palette.brandStrong` sobre `palette.notice`!**
         - Tipografía legible (`fontFamily: 'WorkSans'` o monoespaciada con `fontFeatures: [FontFeature.tabularFigures()]`, `letterSpacing: 1.2`, `fontWeight: FontWeight.w700`, `fontSize: 16–18` para evitar saltos feos y mantener legibilidad con texto 2×).
         - Botón **`Copiar código`** (`Icons.copy_rounded` / `Clipboard.setData(ClipboardData(text: code))` + `AppToast.success(context, 'Código copiado')`).
         - Botón **`Cerrar`**.
2. **Revisar todo el código en busca de otros usos de `palette.brandStrong` como color de texto** (`grep -rn "brandStrong" apps/mobile/lib/`) para asegurarse de que no exista otro bug de contraste similar en modo oscuro (`brandStrong` es un color de *superficie/hero*, nunca de texto en modo oscuro!).

#### Pruebas obligatorias
- **Test de contraste y widgets (claro y oscuro):**
  - Verificar programáticamente (calculando luminancia relativa WCAG, similar a `experience_accessibility_test.dart`) que el texto del código sobre su contenedor cumple **ratio ≥ 4.5:1** en `AppTheme.light()` y `AppTheme.dark()`.
  - Verificar que el modal «Canje registrado» muestra el nombre de la recompensa, permite abrir «Ver código» y copiar el código al portapapeles (`Clipboard.setData`) mostrando confirmación.
  - Verificar layout sin overflow a `320 dp` con texto `2×` y códigos largos de 36 caracteres (`ECO-...`).

#### Criterios de aceptación
- [ ] El nombre de la recompensa y la confirmación de éxito son los protagonistas de «Canje registrado».
- [ ] El código tiene contraste ≥ 4.5:1 tanto en tema claro como en tema oscuro (bug `#144D39` sobre `#263D27` eliminado).
- [ ] Existe botón funcional «Copiar código» con feedback inmediato (`AppToast.success`).

---

### OBS-19 — Simplificar tarjetas de «Mis canjes» (ocultar código largo + botón «Ver código» + mostrar fecha y hora)

- **Referencia en PDF:** Integrante 3 (Carla) · **Mejora 03 — Simplificar los códigos de canje visibles** (Pág. 24), **Mejora 04 — Mostrar fecha y hora del canje** (Pág. 24), **1.15. Prueba I3-17 observación** (Pág. 19) y captura Pág. 30 (Evidencia 11).
- **Módulo:** Premios / Mis canjes (`RedemptionHistoryCard`, `RedemptionCodeSheet`, `ConnectedPages._rewards`).
- **Tipo / Prioridad:** Usabilidad / Estética / Información clave — **Media**.

#### Observación original y hallazgos en el código (Pág. 30)
En la captura de la página 30 («Mis canjes»), cada tarjeta mostraba:
1. El código completo de **36 caracteres** (`ECO-` + 32 hex de UUID, generado en `20261119000100_mobile_transactions.sql:205`) en letras grandes y verdes ocupando varias líneas, dominando visualmente la tarjeta.
2. **NO mostraba fecha ni hora del canje**, a pesar de que:
   - `SupabaseAccountRepository.redemptionsPage()` (`supabase_account_repository.dart:101`) **YA consulta `created_at` y `cost` desde Supabase**!
   - `RecordFormat.dateTime(context, DateTime)` (`apps/mobile/lib/presentation/recycling/record_format.dart:7`) **YA existe** en el proyecto y formatea fecha y hora en hora local (`es`)!

#### Causa raíz exacta en el código
- `apps/mobile/lib/presentation/account/connected_pages.dart` líneas **1191–1259**:
  - Imprime directamente `SelectableText('Código ${row['code']}')` (línea **1224**).
  - Ignora completamente `row['created_at']` y `row['cost']` al construir la tarjeta!

#### Especificación detallada de implementación
1. **Crear `RedemptionHistoryCard` (`apps/mobile/lib/presentation/account/widgets/redemption_history_card.dart`):**
   - **Encabezado:** Nombre del premio (`row['reward_title']`, `titleMedium`, `fontWeight: FontWeight.w700`) + `StatusPill` (`Activo` / `Entregado` / `Cancelado`).
   - **Subtítulo informativo (siempre visible para todos los estados: Activo, Entregado y Cancelado):**
     - Formatear fecha y hora local desde `row['created_at']` usando `DateTime.tryParse(...)` + `RecordFormat.dateTime(context, parsed.toLocal())` (con manejo defensivo si `created_at` fuera nulo o inválido).
     - Mostrar costo y fecha/hora: ej. **`80 EcoPuntos · 9 dic 2026, 11:40 a. m.`** en `palette.textMuted` (`13 sp`).
     - Si el canje está cancelado y `row['canceled_at']` existe, se puede indicar opcionalmente la fecha de cancelación o mantener estado `Cancelado`.
   - **Eliminar el código largo de la tarjeta principal:** NO mostrar `ECO-...` en la lista!
   - **Acciones discretas para canjes activos (`canceled_at == null && fulfilled != true`):**
     - Botón principal/tonal discreto: **`Ver código`** (ícono `Icons.visibility` / `Icons.qr_code_2`), que abre **`RedemptionCodeSheet`** (reutilizado de `OBS-18`) mostrando premio, fecha/hora, instrucciones de reclamo, código en alto contraste y botón **`Copiar código`**.
     - Botón secundario (si aplica según política de `OBS-20`): **`Cancelar canje`**, dispuesto en fila/wrap ordenado junto a `Ver código` (respetando ancho 320 dp y texto 2× con `Wrap` o botones apilados).
2. **Integrar `RedemptionHistoryCard`** en `ConnectedPages._rewards` (reemplazando el bloque inline de líneas 1191–1259).

#### Pruebas obligatorias
- Widget tests de `RedemptionHistoryCard`:
  - Verifica que el código completo (`ECO-123456...`) **NO** aparece en la tarjeta de la lista.
  - Verifica que sí aparecen: nombre del premio, estado (`Activo` / `Entregado` / `Cancelado`), costo en EcoPuntos y fecha/hora en hora local.
  - Al pulsar `Ver código`, se abre `RedemptionCodeSheet` con el código completo legible, alto contraste en claro/oscuro y botón `Copiar código` funcional.
  - En estados `Entregado` y `Cancelado`, no se muestran botones `Ver código` ni `Cancelar canje`, pero sí se conserva nombre, estado, costo y fecha/hora.

#### Criterios de aceptación
- [ ] Ninguna tarjeta de «Mis canjes» exhibe códigos largos de 36 caracteres permanentemente.
- [ ] Todas las tarjetas de «Mis canjes» muestran fecha y hora local legibles + costo + estado.
- [ ] La opción «Ver código» abre el detalle accesible con copia al portapapeles.

---

### OBS-20 — Advertencia explícita antes de cancelar un canje activo y regla clara de reembolso

- **Referencia en PDF:** Integrante 3 (Carla) · **Mejora 05 — Advertencia antes de cancelar un canje activo** (Pág. 24; captura del botón en Pág. 30).
- **Módulo:** Premios / Mis canjes (`RedemptionHistoryCard`, `ConnectedPages`, y verificación en `cancel_mobile_redemption`).
- **Tipo / Prioridad:** Regla de negocio / Prevención de errores — **Media**.

#### Observación original
Actualmente, el modal de cancelación (`connected_pages.dart` líneas **1236–1241**) solo dice:
- Título: `'Cancelar canje'`
- Descripción: `'Los EcoPuntos se devolverán a tu saldo.'`

No advierte que **el código de canje quedará invalidado permanentemente** ni deja explícita la política de reembolso por tipo de premio (el informe señala que el desarrollador planteó que determinadas recompensas no deberían reembolsarse, pero esa regla no está definida ni comunicada al estudiante).

#### Causa raíz exacta en el código
- `apps/mobile/lib/presentation/account/connected_pages.dart` líneas **1231–1254**: muestra el botón `Cancelar canje` siempre que `row['canceled_at'] == null && row['fulfilled'] != true && row['stock_reserved'] != null`, con una sola frase breve.
- `supabase/migrations/20261119000100_mobile_transactions.sql` líneas **219–247** (`cancel_mobile_redemption`): cuando `fulfilled = false` y `stock_reserved is not null`, anula el canje (`canceled_at = now()`), restituye stock si estaba reservado y devuelve `v_redemption.cost` a `profiles.points`.

#### Especificación detallada de implementación
1. **Alineación obligatoria de la regla de negocio (Frontend + Backend):**
   - Confirmar con el owner cuál de las dos políticas rige para el lanzamiento:
     - **Política A (Cancelable mientras esté `Activo` y no `Entregado`, con reembolso total):** aplica a todos los canjes aún no entregados (`fulfilled == false && stock_reserved != null`).
     - **Política B (No cancelable / no reembolsable en categorías específicas como Yape o Recarga móvil una vez generados):** si el owner elige esta política, **debe aplicarse en el servidor (`cancel_mobile_redemption`)** y NO solo ocultando el botón en UI, devolviendo `P0001: Este tipo de recompensa no admite cancelación ni devolución de EcoPuntos.` y omitiendo el botón `Cancelar canje` en esas tarjetas con una nota discreta (`No reembolsable`).
   - Documentar la política elegida en `docs/CONTRATOS.md`.
2. **Diálogo modal de confirmación mejorado (`AppModalSheet` con `destructive: true`):**
   - Cuando el canje es cancelable, mostrar un modal claro y estructurado antes de llamar a `_account.cancel(id)`:
     - Título: **`¿Cancelar este canje?`**
     - Subtítulo: `${row['reward_title']} · ${row['cost']} EcoPuntos`
     - Cuerpo con advertencias explícitas:
       1. **`El código de canje quedará anulado de forma permanente y ya no podrás usarlo para reclamar el premio.`**
       2. **`Se devolverán ${row['cost']} EcoPuntos a tu saldo disponible.`** (o el texto exacto de la Política B si aplica una regla diferente).
     - Acciones: `Volver` (seguro, sin cambios) y botón destructivo `Sí, cancelar canje` (protegido contra doble toque y deshabilitado si se pierde Internet, alineado con `OBS-16` y `OBS-17`).
3. **Feedback posterior:** tras confirmar con éxito, mostrar `AppToast.success(context, 'Canje cancelado. Se devolvieron ${row['cost']} EcoPuntos.')` y actualizar saldo + estado de la tarjeta a `Cancelado`.

#### Pruebas obligatorias
- **Widget tests:**
  - Pulsar `Cancelar canje` abre el modal con ambas advertencias explícitas (anulación del código + política de puntos).
  - Pulsar `Volver` no invoca `cancel` y conserva el canje `Activo`.
  - Pulsar `Sí, cancelar canje` invoca `cancel` una sola vez, actualiza el estado a `Cancelado` y devuelve los puntos.
- **SQL (`supabase/tests/mobile_contract_test.sql`):** si se activa Política B, añadir test verificando que la RPC rechaza cancelar recompensas marcadas no reembolsables y que las cancelables sí devuelven saldo sin duplicar en reintento.

#### Criterios de aceptación
- [ ] Antes de cancelar un canje activo, el usuario ve explícitamente que el código se invalida y qué ocurre con sus EcoPuntos.
- [ ] La regla visible en UI coincide 100% con el comportamiento real de `cancel_mobile_redemption` en Supabase.
- [ ] Cancelar y volver desde el modal deja saldo e historial sin cambios.

---

### OBS-21 — Confirmación automática de canjes pendientes al recuperar Internet (cierre de I3-19 e Incidencia de seguimiento)

- **Referencia en PDF:** Integrante 3 (Carla) · **1.17. Prueba I3-19 (Estado: Parcial)** (Págs. 20–21), **Incidencia de seguimiento — Confirmación automática de canjes pendientes** (Pág. 26) y evidencias Págs. 29–30 (Evidencias 10 y 11).
- **Módulo:** Premios / Sincronización Offline (`ConnectedPages._onConnectionChanged`, `_syncNow`, `ConnectedAccountViewModel`, `SupabaseAccountRepository`).
- **Tipo / Severidad:** **Defecto funcional / Brecha de arquitectura offline — Severidad ALTA**.

#### Observación original
Al intentar confirmar una recarga S/ 1.00 (100 puntos) sin conexión, se guardó correctamente el estado `Hay un canje pendiente de confirmar` con saldo en 165. Sin embargo, **al reconectar Internet**:
1. El canje pendiente **NO se confirmó automáticamente** (siguió mostrando el aviso pendiente).
2. Apareció brevemente un error de comunicación (`No se pudo conectar con Q'UPA WASI`).
3. Solo al pulsar manualmente **`Reintentar`** se registró la recarga (pasando saldo de 165 a 65, sin duplicados).

#### CAUSA RAÍZ EXACTA VERIFICADA EN EL CÓDIGO!!
El análisis del código reveló **3 bugs concatenados** que explican al 100% lo que observó Carla:

1. **`pendingReward` no forma parte del disparador de autosync al reconectar:**
   - En `ConnectedAccountViewModel.redeem()` (`connected_account_view_model.dart:465-477`), el canje pendiente se persiste en **`SharedPreferences`** (`qupawasi.remote.pending.$userId`), **NO en `sync_outbox` de SQLite**.
   - Cuando el teléfono recupera Internet, `ConnectedPages._onConnectionChanged()` (`connected_pages.dart:71-80`) llama a `_syncNow(silentIfEmpty: true)`.
   - Mira `connected_pages.dart:112-130`:
     ```dart
     final hadPending = _account.pendingSyncCount > 0;
     if (hadPending) {
       final report = await _account.syncPending();
       ...
     } else if (!silentIfEmpty || _account.profile == null) {
       await _account.refresh();
     }
     ```
   - `pendingSyncCount` solo cuenta filas de `outbox` (SQLite), que es `0`! Por lo tanto, cuando vuelve Internet, **`_syncNow` NO hace absolutamente nada con `pendingReward`!**
2. **Condición de carrera de DNS/TLS justo al reconectar Internet:**
   - `InternetConnection.onStatusChange` emite `InternetStatus.connected` en el instante en que cambia la interfaz de red, a veces 0.5–2 segundos antes de que el socket/DNS de Supabase responda; un único intento inmediato sin pequeño backoff produce el error transitorio `No se pudo conectar con Q'UPA WASI` que vio Carla.
3. **Sin opción de descartar una confirmación pendiente abandonada (a diferencia del modo local):**
   - Si un usuario quedó con `pendingReward` (por ejemplo antes de que existiera `OBS-17` o si se cortó la red justo durante el envío) y el backend nunca llegó a recibirlo, además del reintento automático y el botón `Reintentar`, conviene tener la UX clara de estado (mostrar `Sincronizando canje pendiente…` mientras reintenta automáticamente!).

#### Especificación detallada de implementación
1. **Incluir `pendingReward` en el ciclo de sincronización de `ConnectedAccountViewModel` (`connected_account_view_model.dart`):**
   - Agregar getter `bool get hasPendingWork => pendingSyncCount > 0 || pendingReward != null;`.
   - Implementar método `Future<AccountRow?> syncPendingReward({bool withReconnectRetry = false})` (o integrarlo dentro de `syncPending()` / `_syncNow()`):
     - Verifica `if (pendingReward == null || working || syncing || _disposed) return null;`.
     - Asegura cargar `pendingReward ??= await _repository.loadPending();`.
     - Si `withReconnectRetry == true`, tolera hasta **2 reintentos cortos con backoff** (ej. 1.5 s y 3 s) **únicamente** ante errores transitorios (`TimeoutException`, `SocketException`, `http.ClientException`), reutilizando **exactamente el mismo `PendingReward(rewardId, operationId)`** (idempotencia garantizada por `redemptions_user_operation_uidx` en PostgreSQL!).
     - Si `redeem(pending)` retorna éxito (`AccountRow`):
       - Limpia `pendingReward = null` (ya lo hace `SupabaseAccountRepository.redeem` en línea 197).
       - Refresca saldo, actividad e historial (`await refresh()`).
       - Retorna el `AccountRow` registrado para que la UI muestre `AppToast.success(context, 'Canje pendiente confirmado: ${result['reward_title']}')`!
     - Si el servidor devuelve un error definitivo de negocio `PostgrestException(code: 'P0001')` (ej. recompensa agotada o saldo insuficiente tras cambios):
       - `SupabaseAccountRepository.redeem` (línea 192–194) ya limpia `_pendingKey`; refrescar `pendingReward = null`, limpiar bandera y mostrar el mensaje de error claro al usuario para que no quede un pendiente eterno.
     - Si persiste error transitorio de red tras los reintentos cortos:
       - **Conservar `pendingReward` intacto** (sin borrar `operationId`), y mantener visible la tarjeta `Hay un canje pendiente de confirmar` con el botón manual `Reintentar` como respaldo seguro!
2. **Conectar el disparador en `ConnectedPages._onConnectionChanged` y `_syncNow` (`connected_pages.dart`):**
   - En `_syncNow`: comprobar también `final hadPendingReward = _account.pendingReward != null;` (y si `pendingReward == null`, asegurarse de que `hydrate`/carga inicial haya leído `loadPending()` al iniciar la app!).
   - Al detectar reconexión (`reconnected == true`) o al volver a primer plano (`AppLifecycleState.resumed`) con internet:
     - Si `_account.pendingReward != null`: disparar automáticamente `_syncPendingReward()` con `withReconnectRetry: true`!
     - Mientras corre la sincronización automática, mostrar en la tarjeta de canje pendiente un estado claro: **`Confirmando canje pendiente…`** con `CircularProgressIndicator` pequeño y botón `Reintentar` deshabilitado (evita doble toque durante el autosync!).
3. **Verificación de concurrencia crítica:**
   - Garantizar con un lock/flag compartido (`_syncingReward` o `working`) que un autosync disparado por `_onConnectionChanged` + `didChangeAppLifecycleState(resumed)` + toque manual en `Reintentar` **NUNCA** ejecuten dos llamadas paralelas a `redeem`, y que en cualquier caso usen el mismo `operationId`.
4. **Cobertura de la tarjeta de canje pendiente en `ConnectedPages._rewards`:**
   - Mostrar el nombre del premio pendiente (buscándolo en `account.rewards` por `pending.rewardId`) en lugar del texto genérico: ej. **`Canje pendiente: Recarga S/ 1.00`** + subtítulo (`Se confirmará automáticamente al recuperar Internet` si está offline, o `Confirmando automáticamente…` si está sincronizando).

#### Pruebas obligatorias (cierran formalmente I3-19 y la Incidencia de seguimiento!)
- **Unit tests en `apps/mobile/test/data/connected_offline_sync_test.dart` (o nuevo `connected_pending_redemption_sync_test.dart`):**
  1. **Flujo completo offline → reconexión automática:**
     - Simular caída de red durante `redeem('reward-1')` → `pendingReward` queda persistido con `operationId` UUID, saldo intacto.
     - Simular recuperación de red (incluso con 1 fallo transitorio inicial `SocketException` seguido de éxito en el 2.º intento de backoff) → disparar `syncPendingReward(withReconnectRetry: true)` → se registra el canje automáticamente con el **mismo `operationId`**, `pendingReward` pasa a `null`, el saldo se descuenta exactamente 1 vez y el historial contiene 1 canje activo.
  2. **Error de negocio `P0001` al reconectar (ej. agotado):**
     - `pendingReward` se limpia, no entra en bucle infinito y expone el mensaje claro del servidor.
  3. **Reapertura de la app con red activa:**
     - Nueva instancia de `ConnectedAccountViewModel` carga `pendingReward` desde `SharedPreferences` y logra completarlo automáticamente sin duplicados.
- **Widget test de reconexión:**
  - Con `ConnectionViewModel` pasando de `offline` → `online` mientras existe `pendingReward`, verificar que se dispara la confirmación automática sin que el usuario pulse `Reintentar` y se muestra toast de confirmación.

#### Criterios de aceptación
- [ ] Un canje interrumpido por pérdida de conexión se confirma **automáticamente** al recuperar Internet sin intervención manual.
- [ ] Tolera el micro-retardo de reconexión de red (backoff corto) sin fallar al primer milisegundo ni duplicar el canje.
- [ ] El botón manual `Reintentar` permanece disponible como respaldo si la red sigue inestable.
- [ ] Prueba `I3-19` e Incidencia de seguimiento pasan a estado *Correcto* con tests automatizados y prueba manual en dispositivo.

---

## 4. Orden Recomendado de Ejecución (Secuencia Interna)

1. **Fase A — Fundación visual e íconos (`OBS-11`, `OBS-13`, `OBS-12`, `OBS-14`):**
   - SVGs faltantes + `web_icon.dart` + `reward_category_icon.dart`.
   - `category_filter_bar.dart` (aplicado en `connected_pages.dart` y `rewards_view.dart`).
   - `reward_card.dart` (incluyendo pruebas de saldo límite `available == cost` y `available == cost - 1`).
2. **Fase B — Flujo de confirmación, comprobante y «Mis canjes» (`OBS-18`, `OBS-19`, `OBS-15`, `OBS-17`, `OBS-16`, `OBS-20`):**
   - `redemption_code_sheet.dart` (contraste AA corregido + «Copiar código»).
   - `redemption_history_card.dart` (fecha/hora local, sin código largo, «Ver código», cancelación advertida).
   - `redemption_confirm_sheet.dart` (instrucciones claras por tipo, reactivo a `ConnectionViewModel`, bloqueo estricto contra doble toque).
3. **Fase C — Autosync de canjes pendientes (`OBS-21`):**
   - Integración de `pendingReward` en `ConnectedAccountViewModel` + `_onConnectionChanged`/`_syncNow` con backoff corto e idempotencia.
   - Suite de pruebas de reconexión y concurrencia.
4. **Fase D — Verificación integral y cierre de rama:**
   - Análisis, formato, tests completos (locales + conectados + accesibilidad/contraste claro/oscuro + layout 320–800 dp texto 2×), validación documental y PR hacia `main`.

---

## 5. Comandos de Validación Obligatorios (Ejecutar y Registrar Salida Real)

```bash
# 1. Formato y análisis estático Dart/Flutter
cd apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze

# 2. Suite completa de pruebas unitarias, widgets y accesibilidad/contraste
flutter test

# 3. Verificación específica de pruebas críticas tocadas por Integrante 2
flutter test test/presentation/web_icons_test.dart
flutter test test/presentation/experience_accessibility_test.dart
flutter test test/presentation/layout_test.dart
flutter test test/data/connected_offline_sync_test.dart

# 4. Validación del contexto documental del repositorio
cd ../..
python3 scripts/validar_contexto.py

# 5. Revisión de espacios y diff limpio antes de commit
git diff --check
git status --short
```

---

## 6. Matriz de Trazabilidad del Integrante 2

| Código | Observación origen (`Evidencias_QUPAWASI.pdf`) | Pág. PDF | Archivos principales afectados |
| --- | --- | --- | --- |
| `OBS-11` | Carla · Mejora 01 (Íconos diferenciados por categoría) | 13, 14, 16, 23–24, 28 | `web_icon.dart`, `assets/icons/web/`, `reward_category_icon.dart` (nuevo) |
| `OBS-12` | Carla · Mejora 09 (Mayor orden visual en tarjetas de premios) + saldo límite | 13, 14, 25, 28, 30 | `reward_card.dart` (nuevo), `connected_pages.dart` |
| `OBS-13` | Carla · Mejora 10 (Indicador de scroll horizontal en filtros) | 14, 16, 20, 21, 25 | `category_filter_bar.dart` (nuevo), `connected_pages.dart`, `rewards_view.dart` |
| `OBS-14` | Carla · Mejora 02 (Mayor variedad / extensibilidad del catálogo) | 24 | `reward_category_icon.dart`, catálogo opcional documentado |
| `OBS-15` | Carla · I3-15 (Parcial) + Mejora 06 (Instrucciones/datos Recarga y Yape) | 14, 16, 18, 24, 29 | `redemption_confirm_sheet.dart` (nuevo), `redemption_code_sheet.dart` (nuevo), `docs/CONTRATOS.md` |
| `OBS-16` | Carla · I3-16 (Pendiente: protección frente a confirmaciones duplicadas) | 18 | `redemption_confirm_sheet.dart`, `connected_pages.dart`, tests de multi-tap |
| `OBS-17` | Carla · Mejora 07 (Estado de conexión en botón final del modal) | 25, 29 | `redemption_confirm_sheet.dart`, `connected_pages.dart` |
| `OBS-18` | Carla · Mejora 08 (Ventana «Canje registrado» clara + contraste oscuro) | 25 | `redemption_code_sheet.dart` (nuevo), `connected_pages.dart` (reemplaza `palette.brandStrong` sobre `palette.notice`) |
| `OBS-19` | Carla · Mejora 03 (Ocultar código largo + «Ver código») + Mejora 04 / I3-17 (Fecha y hora) | 19, 24, 30 | `redemption_history_card.dart` (nuevo), `redemption_code_sheet.dart`, `connected_pages.dart` |
| `OBS-20` | Carla · Mejora 05 (Advertencia y regla explícita antes de cancelar canje) | 24, 30 | `redemption_history_card.dart`, `connected_pages.dart`, `cancel_mobile_redemption` (si aplica Política B) |
| `OBS-21` | Carla · I3-19 (Parcial) + Incidencia de seguimiento (Autosync canje pendiente) | 20–21, 26, 29–30 | `connected_account_view_model.dart`, `connected_pages.dart`, `supabase_account_repository.dart` |

---

## 7. Cierre de Turno y Entrega

1. Si el Integrante 1 ya integró su PR en `main`, actualizar la rama con `git fetch origin && git merge origin/main` (sin `push --force` ni `reset --hard`) y repetir todas las pruebas de la Sección 5.
2. Actualizar `docs/ESTADO.md` registrando el cierre de `OBS-11` a `OBS-21`, los resultados reales de `flutter test`, `flutter analyze` y cualquier decisión de producto confirmada con el owner (`OBS-15` y `OBS-20`).
3. Verificar identidad Git propia (`git config user.name` y `git config user.email`).
4. Añadir explícitamente solo los archivos de este flujo (`git add ...`, revisar `git diff --cached --stat`).
5. Hacer commit con mensaje descriptivo:
   ```bash
   git commit -m "fix(mobile): mejorar módulo premios, canjes, contraste y autosync pendiente (OBS-11..OBS-21)"
   git push -u origin codex/obs-i2-premios-canjes-autosync
   ```
6. Abrir PR hacia `main` y coordinar verificación manual final en dispositivo Android (incluyendo cierre de evidencias `I3-15`, `I3-16`, `I3-19` y temas claro/oscuro).

---

## 8. Mensaje Listo para Usar con la IA (Integrante 2)

> Estoy ejecutando el flujo del **Integrante 2** de levantamiento de observaciones de Q'UPA WASI. Lee `AGENTS.md`, `docs/CONTRATOS.md`, `design-system/qupawasi/MASTER.md`, `.agents/skills/ui-ux-pro-max/SKILL.md`, `docs/ESTADO.md` y `prps/OBS-INTEGRANTE-2.md`. Verifica que partimos de la rama `main` actualizada y crea la rama `codex/obs-i2-premios-canjes-autosync`. Implementa únicamente los bloques `OBS-11` a `OBS-21`, extrayendo los nuevos componentes de Premios y Canjes en `apps/mobile/lib/presentation/account/widgets/` para respetar la frontera de archivos con el Integrante 1 (no tocar `_signOut`, banner offline, `_scan`, `_map`, `_recycling` ni `_OutboxBanner`). Antes de modificar `OBS-15` y `OBS-20`, confirma si el owner definió alguna excepción de política de entrega/cancelación. Ejecuta `dart format`, `flutter analyze`, `flutter test` y `python3 scripts/validar_contexto.py`, y reporta únicamente resultados reales verificados.
