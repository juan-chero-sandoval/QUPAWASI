# Sistema Visual, Paleta, Tipografía y Uso del Espacio

Guía de consistencia visual para presentaciones 16:9 (`13.333" × 7.5"`).

## 1. Arquitectura de color (6 roles fijos)

Toda presentación debe operar con **una paleta cerrada de 6 roles** (nunca hex
improvisados en láminas sueltas):

| Rol | Función en diapositivas | Contraste mínimo | Preset Q'UPA WASI (`MASTER.md`) |
| --- | --- | --- | --- |
| **Fondo claro** | Lienzo base de diapositivas de contenido (suave, evita blanco puro fatigoso) | — | `#F5F7F1` |
| **Superficie** | Tarjetas, tablas y contenedores de diagramas con borde sutil `#D8E4DC` | — | `#FFFFFF` |
| **Oscuro Hero** | Portada, cierre, encabezados de tabla, píldora activa y tarjetas destacadas | `≥ 7:1` con blanco | `#064B38` (`#0D3B2C` card) |
| **Marca primario** | Barra de progreso, subtítulos técnicos, bordes activos y pasos completados | `≥ 4.5:1` sobre blanco | `#087554` (`#0F766E` secundario) |
| **Acento vibrante** | Solo para énfasis de alta prioridad: badges activos, KPIs clave y puntos focales | `≥ 7:1` con texto oscuro | `#C2EB63` (texto `#193B24`) |
| **Texto / Neutros** | Títulos (`#17392D`), cuerpo/subtítulos (`#53675A`), etiquetas inactivas (`#6B7F73`) | `≥ 4.5:1` | `#17392D` / `#53675A` |

### Colores semánticos (solo para estado, nunca decoración)
- **Éxito / Verificado:** texto `#064B38`, fondo suave `#E8F5EE`.
- **Advertencia / Pendiente / Reintento:** texto `#B45309`, fondo suave `#FEF3C7`.
- **Error / Prohibido / Riesgo:** texto `#B91C1C`, fondo suave `#FEE2E2`.
- **Informativo / Secundario:** texto `#0F766E`, fondo suave `#E6F4F1`.

### Regla 60-30-10
- **60 %** fondo neutro + superficies limpias (aire visual).
- **30 %** verde oscuro/marca en jerarquía estructural (headers, diagramas, tablas).
- **10 %** acento lima y colores semánticos para guiar la mirada inmediatamente.

---

## 2. Tipografía y jerarquía

Usar máximo **2 familias tipográficas** instaladas localmente (evitar fuentes
web que cambien de ancho al abrir en otro equipo o al exportar en LibreOffice):
- **Sans principal:** `Liberation Sans` (métrica equivalente a Arial/Helvetica,
  nítida en proyectores y pantallas).
- **Monospace técnico:** `DejaVu Sans Mono` exclusivamente para rutas, clases,
  comandos, `PRAGMA`, permisos Android o payloads JSON.

| Elemento | Fuente | Tamaño | Peso | Regla de uso |
| --- | --- | --- | --- | --- |
| Título de portada | Sans | `38–42 pt` | Bold | Máx. 2 líneas, interlineado `1.08` |
| Título de cierre | Sans | `28–32 pt` | Bold | Idea conclusiva memorable |
| Título de lámina | Sans | `22–24 pt` | Bold | **Siempre 1 sola línea** (`≤ 62` caracteres) |
| Subtítulo de lámina | Sans | `11.5–12.5 pt` | Regular | 1 línea explicativa del valor de la lámina |
| Título de tarjeta | Sans | `13–15 pt` | Bold | Frase corta orientada a resultado |
| Cuerpo / bullet | Sans | `10.5–12 pt` | Regular | Máx. 2 líneas por punto |
| Celdas de tabla | Sans / Mono | `9.5–10.5 pt` | Regular / Bold | Padding horizontal/vertical cómodo |
| Código / archivo | Mono | `8.5–10 pt` | Regular / Bold | Ajustar tamaño para evitar cortes en 1–2 letras |
| Píldoras / stepper | Sans | `9–10 pt` | Bold | Siempre centradas vertical y horizontalmente |

---

## 3. Geometría del lienzo 16:9 (`13.333" × 7.5"`)

Dividir cada lámina de contenido en **4 bandas horizontales fijas** que nunca
se invaden entre sí:

```text
y = 0.00" ── Margen superior (0.22")
y = 0.22" ── BANDA 1 · Seguimiento: badge expositor (izq) + stepper bloques (der) [h = 0.34"]
y = 0.68" ── BANDA 2 · Encabezado: título 23pt (0.68") + subtítulo 12pt (1.11")  [h = 0.74"]
y = 1.54" ── BANDA 3 · Área útil de contenido (x = 0.45" .. 12.88", w = 12.43")  [h = 5.26"]
y = 6.94" ── BANDA 4 · Barra de progreso (0.055") + pie institucional y página    [h = 0.42"]
```

### Reglas de espacio y alineación
- **Márgenes laterales constantes:** `0.45"` izquierda y derecha (`0.65"` en
  portada y cierre).
- **Separación entre tarjetas (gutter):** mínimo `0.18"–0.28"` entre columnas
  y `0.14"–0.20"` entre filas.
- **Padding interno de tarjetas:** mínimo `0.16"–0.20"` desde el borde hasta
  cualquier texto o ícono.
- **Radios de esquina coherentes:** `0.14"–0.16"` en tarjetas principales,
  `0.12"` en sub-tarjetas y `0.5"` (cápsula total) en píldoras y badges.
- **Aire visual obligatorio:** dejar al menos `25–30 %` de espacio libre en
  cada diapositiva; si una lámina se siente apretada, **dividirla en dos** o
  reducir texto en lugar de encoger la fuente por debajo de `9.5 pt`.
- **Contraste alterno en portada y cierre:** usar fondo oscuro (`#064B38`) en
  la primera y última lámina y fondo claro (`#F5F7F1`) en todas las láminas de
  contenido para marcar psicológicamente inicio, desarrollo y cierre.
