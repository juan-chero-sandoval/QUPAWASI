---
name: presentaciones-ejecutivas-pptx
description: >-
  Diseña, construye y audita visualmente presentaciones técnicas y ejecutivas en
  formato PowerPoint (.pptx) con diseño limpio, bajo texto, elementos de
  seguimiento por bloque/expositor, diagramas vectoriales, gráficos, tablas,
  íconos y mockups en alta resolución, más guión sincronizado de exposición.
  Usar siempre que el usuario pida crear, mejorar o estructurar una presentación
  (.pptx / slides / diapositivas) técnica, académica o de proyecto en equipo.
---

# Presentaciones Ejecutivas y Técnicas (`.pptx`)

Skill procedimental para construir presentaciones 16:9 de nivel profesional que
combinan rigor técnico, claridad visual, ritmo narrativo multi-expositor y
auditoría visual real lámina por lámina antes de la entrega.

## Principios no negociables

1. **Visual primero, cero muros de texto:** cada diapositiva comunica una sola
   idea central con diagramas, tablas, gráficos, íconos o mockups. Máximo
   `8–12` palabras por bullet y `3–4` ítems por tarjeta; nunca párrafos largos.
2. **Seguimiento continuo en cada lámina:** toda diapositiva de contenido
   incluye insignia de expositor/horario, *stepper* superior de bloques, barra
   de progreso inferior, paginación (`NN / TT`) y notas del orador.
3. **Consistencia visual estricta:** una sola paleta coherente con la marca del
   proyecto, tipografía unificada, márgenes fijos y aire visual (`≥ 25 %`).
4. **Variedad de composición:** nunca repetir el mismo arquetipo de layout en
   dos diapositivas consecutivas.
5. **Honestidad técnica:** mostrar solo métricas, comandos y pruebas realmente
   verificados; separar explícitamente lo validado de lo pendiente.
6. **Auditoría visual obligatoria:** nunca entregar un `.pptx` sin renderizar
   todas sus láminas a PNG (`LibreOffice` + `pdftoppm`) e inspeccionarlas una
   por una para corregir solapamientos, cortes de texto o flechas mal alineadas.

## Flujo de trabajo (7 pasos)

### Paso 1 · Relevar contexto, audiencia y marca
- Identificar **objetivo** (técnico, ejecutivo, defensa académica), **duración
  total** (p. ej. `15 min`) y **número de expositores** (p. ej. `5 integrantes`).
- Revisar si el repositorio ya cuenta con sistema visual (`MASTER.md`, paleta,
  logo SVG, íconos en `assets/`). Si existe, adoptar sus tokens exactos; si no,
  derivar una paleta coherente siguiendo [Sistema visual y espacio](./references/sistema-visual-y-espacio.md).

### Paso 2 · Diseñar arquitectura narrativa y presupuesto de tiempo
- Calcular el número de láminas: ~`50–65 s` por diapositiva de contenido,
  `30–45 s` para portada y `30–40 s` para cierre (`15 min ≈ 15–16 láminas`).
- Dividir en bloques equilibrados (1 bloque por expositor o fase temática) y
  asignar un arquetipo visual distinto a cada diapositiva.
- Consultar reglas de reparto y *chrome* de seguimiento en
  [Elementos de seguimiento](./references/elementos-de-seguimiento.md).

### Paso 3 · Preparar entorno generador aislado
- Instalar `pptxgenjs` y `@resvg/resvg-js` en una carpeta temporal/scratch
  fuera del código productivo para no contaminar el repositorio.
- Verificar fuentes `.ttf` instaladas (`Liberation Sans`, `DejaVu Sans Mono`)
  para que SVG→PNG, LibreOffice y PowerPoint coincidan en métricas tipográficas.
- Ver comandos y detalles técnicos en
  [Pipeline y auditoría visual](./references/pipeline-y-auditoria-visual.md).

### Paso 4 · Generar activos visuales en alta resolución (SVG → PNG)
- Reutilizar el logo y los íconos SVG oficiales del proyecto (recoloreándolos
  sobre badges redondeados) y diseñar diagramas propios en SVG rasterizados a
  `1500–2200 px` de ancho:
  - Diagramas de arquitectura, capas y secuencia.
  - Gráficos de datos (barras, donut, curvas, relojes horarios).
  - Mockups fieles de pantallas reales y notificaciones (o capturas reales).
- Seguir las pautas de legibilidad en
  [Gráficos, figuras y layouts](./references/graficos-figuras-y-layout.md).

### Paso 5 · Construir el `.pptx` editable
- Combinar **elementos nativos editables** (`pptxgenjs`: textos, tarjetas,
  tablas, píldoras, barra de seguimiento y progreso) con **diagramas/íconos PNG**
  de alta nitidez.
- Incluir **notas del orador** (`slide.addNotes`) en todas las láminas con
  tiempo objetivo, elementos a señalar y frase de pase al siguiente expositor.

### Paso 6 · Auditar visualmente TODAS las diapositivas
- Convertir `.pptx → .pdf → slide-*.png` con LibreOffice headless y `pdftoppm`.
- Inspeccionar visualmente **cada PNG** con la checklist de 10 puntos de
  [Pipeline y auditoría visual](./references/pipeline-y-auditoria-visual.md).
- Corregir cualquier corte de palabra, solapamiento de etiquetas/flechas,
  borde apretado o contraste insuficiente, regenerar y re-verificar las láminas
  modificadas.

### Paso 7 · Entregar `.pptx` y (si aplica) guión sincronizado
- Guardar el `.pptx` en la ruta solicitada del proyecto (p. ej.
  `docs/presentaciones/`).
- Si hay múltiples expositores o se solicita soporte de exposición, generar un
  guión Markdown sincronizado lámina por lámina con cronograma, transiciones
  encadenadas y banco de preguntas probables.

## Referencias detalladas (carga bajo demanda)

- [Sistema visual, color, tipografía y espacio](./references/sistema-visual-y-espacio.md)
- [Elementos de seguimiento, tiempos y notas del orador](./references/elementos-de-seguimiento.md)
- [Gráficos, figuras, íconos, tablas y catálogo de layouts](./references/graficos-figuras-y-layout.md)
- [Pipeline técnico (`pptxgenjs` + `resvg`), auditoría visual y checklist](./references/pipeline-y-auditoria-visual.md)
