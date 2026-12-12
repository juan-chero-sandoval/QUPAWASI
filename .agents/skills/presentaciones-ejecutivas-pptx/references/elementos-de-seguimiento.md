# Elementos de Seguimiento, Ritmo y Notas del Orador

El seguimiento visual permite que la audiencia y el jurado sepan en todo
momento **en qué bloque está la exposición, quién expone y cuánto falta**.

## 1. Componentes de seguimiento en cada lámina de contenido

### A. Insignia de expositor y tiempo (esquina superior izquierda)
- Posición: `x = 0.45"`, `y = 0.22"`, `w = 2.95"`, `h = 0.34"`.
- Estilo: cápsula en color oscuro hero (`#064B38`), punto indicador en color
  acento (`#C2EB63`, `0.12" × 0.12"`), texto blanco negrita `9.5 pt`:
  `INTEGRANTE 3  ·  06:30 – 09:30`.
- Si la presentación es individual, reemplazar `INTEGRANTE N` por el número de
  sección o fase (`SECCIÓN 3 · 06:30 – 09:30`).

### B. Stepper superior de bloques temáticos (esquina superior derecha)
- Posición: `x = 3.60"` a `x = 12.88"` (`w total = 9.28"`), distribuido en
  `N` cápsulas iguales con separación `0.09"`.
- Tres estados visuales inequívocos:
  1. **Completado (`i < bloqueActual`):** fondo verde suave (`#E8F5EE`), borde
     suave (`#B8DEC8`), texto verde marca (`#087554`) precedido por `✓`.
  2. **Activo (`i == bloqueActual`):** fondo oscuro hero (`#064B38`), borde
     acento (`#C2EB63`, `1.2 pt`), texto negrita acento (`#C2EB63`).
  3. **Pendiente (`i > bloqueActual`):** fondo gris verdoso suave (`#EDF2EF`),
     borde sutil (`#D8E2DC`), texto atenuado (`#6B7F73`).
- Mantener las etiquetas cortas (`1–2` palabras: `1. Fundamentos`,
  `2. Arquitectura`, `3. Sincronización`, `4. Seguridad y UX`, `5. Calidad`).

### C. Barra de progreso continua inferior
- Posición: `x = 0"`, `y = 6.94"`, ancho total `13.333"`, alto `0.055"`.
- Riel de fondo neutro (`#DCE7E0`) + barra completada de ancho
  `13.333 * (slideNum / totalSlides)` en color marca (`#087554`) + remate de
  `0.35"` en el extremo derecho en color acento (`#C2EB63`).

### D. Pie institucional y contador de diapositiva
- Posición: `y = 7.06"`, `h = 0.28"`.
- Izquierda: logo mini (`0.28" × 0.28"`) + nombre del proyecto y tema.
- Derecha: etiqueta `Bloque X de N · Nombre del bloque` + cápsula de
  paginación `08 / 16` (`fill: #E8F5EE`, texto `#064B38` negrita).

---

## 2. Presupuesto de diapositivas y tiempos

Regla de calibración para exposiciones técnicas claras (sin correr ni aburrir):

| Duración total | Diapositivas recomendadas | Ritmo promedio | Portada + Cierre |
| --- | --- | --- | --- |
| `5 min` | `6 – 7` láminas | `45 – 50 s` / lámina | `25 s` + `25 s` |
| `10 min` | `10 – 12` láminas | `50 – 55 s` / lámina | `35 s` + `30 s` |
| `15 min` (5 integrantes) | `15 – 16` láminas | `55 – 60 s` / lámina | `45 s` + `35 s` |
| `20 min` | `18 – 20` láminas | `60 s` / lámina | `45 s` + `45 s` |

### Distribución para múltiples expositores
- Asignar **bloques temáticos contiguos** (2–3 láminas por expositor) para
  evitar cambios constantes de micrófono.
- Mostrar el mapa completo de bloques, expositores y tiempos en la **Portada**
  (Slide 01) para dar visibilidad inmediata del recorrido.

---

## 3. Notas del orador y guión sincronizado

Cada diapositiva debe incluir `slide.addNotes(...)` con:
1. Expositor, rango horario y duración exacta de la lámina (`ej. 55 s`).
2. Qué señalar en pantalla (diagrama, columna, gráfico o mockup).
3. `2–3` ideas habladas (nunca copiar el texto literal de la lámina).
4. En la última lámina de cada bloque, la **frase exacta de pase** que conecta
   el tema recién cerrado con el siguiente expositor.

Cuando el equipo solicite un guión en Markdown adicional, incluir:
- Tabla cronograma con tiempos acumulados.
- Guión estructurado por integrante y número de lámina.
- Banco breve de `4–6` preguntas probables del jurado con respuestas de `15–20 s`
  asignadas al integrante dueño de cada bloque.
