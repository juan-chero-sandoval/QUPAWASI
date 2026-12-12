# Pipeline Técnico y Auditoría Visual Obligatoria

Procedimiento reproducible en Linux/macOS para generar `.pptx` de alta calidad
y auditar visualmente cada diapositiva antes de entregar.

## 1. Stack recomendado (aislado en carpeta scratch)

Usar Node.js con `pptxgenjs` + `@resvg/resvg-js` dentro de un directorio
temporal o scratch (sin agregar dependencias al proyecto del usuario):

```bash
mkdir -p <scratch>/pptx-gen
npm --prefix <scratch>/pptx-gen init -y
npm --prefix <scratch>/pptx-gen install pptxgenjs @resvg/resvg-js
```

### Arquitectura modular en 2 scripts
1. **`assets.js`**:
   - Localiza fuentes reales del sistema (`LiberationSans-Regular.ttf`,
     `LiberationSans-Bold.ttf`, `DejaVuSansMono.ttf`).
   - Recolorea y rasteriza íconos SVG oficiales del repositorio en `160×160 px`.
   - Rasteriza diagramas arquitectónicos, gráficos y mockups SVG a PNG de
     `1100–2200 px` con `Resvg`:
     ```js
     new Resvg(svg, {
       fitTo: { mode: 'width', value: widthPx },
       font: {
         fontFiles: FONT_FILES,
         loadSystemFonts: false,
         defaultFontFamily: 'Liberation Sans',
       },
     });
     ```
2. **`build_deck.js`**:
   - Define paleta centralizada `C`, constantes `BLOCKS` (expositores + tiempos)
     y helpers reutilizables (`addCard`, `addPill`, `addTrackingChrome`).
   - Construye cada diapositiva 16:9 (`LAYOUT_WIDE`) combinando elementos
     editables nativos y los PNG de `assets.js`.
   - Agrega `slide.addNotes(...)` a cada lámina y exporta el `.pptx` final.

---

## 2. Conversión a PNG y auditoría visual (obligatoria)

Nunca asumir que el `.pptx` quedó bien solo porque el script terminó sin
errores. Renderizar siempre todas las láminas a PNG:

```bash
mkdir -p <scratch>/pptx-gen/preview
libreoffice -env:UserInstallation=file:///tmp/lo_profile \
  --headless --convert-to pdf \
  --outdir <scratch>/pptx-gen/preview \
  <ruta_archivo>.pptx

pdftoppm -png -r 120 \
  <scratch>/pptx-gen/preview/<nombre>.pdf \
  <scratch>/pptx-gen/preview/slide
```

> **Nota técnica:** `-env:UserInstallation=file:///tmp/lo_profile` evita fallos
> de permisos de LibreOffice cuando se ejecuta dentro de entornos aislados.

---

## 3. Checklist de auditoría visual (inspeccionar TODOS los PNG)

Abrir cada `slide-NN.png` con el lector de imágenes y verificar estos 10 puntos:

1. **Cero solapamientos:** ningún texto toca otra caja, flecha, curva o borde.
2. **Sin cortes huérfanos:** ninguna ruta o identificador técnico deja `1–3`
   caracteres solos en una segunda línea.
3. **Títulos en 1 línea:** todos los títulos de láminas de contenido caben en
   una sola línea sin invadir el subtítulo.
4. **Seguimiento consistente:** el *stepper* superior marca `✓` en bloques
   previos, resalta el bloque activo y la barra inferior progresa de forma
   continua hasta `NN / TT`.
5. **Flechas bien orientadas:** todas las puntas de flecha en diagramas SVG
   apuntan exactamente hacia su destino (vertical y horizontal).
6. **Gráficos limpios:** líneas de tendencia o ejes nunca tapan cifras o
   etiquetas de barras.
7. **Contraste legible:** todo texto sobre fondos oscuros, lima o semánticos
   mantiene contraste alto (`≥ 4.5:1`).
8. **Densidad equilibrada:** se percibe espacio en blanco cómodo (`≥ 25 %`);
   no hay muros de texto ni tarjetas sobrecargadas.
9. **Variedad visual:** dos láminas consecutivas no repiten el mismo layout.
10. **Veracidad técnica:** cifras, commits, pruebas y estados pendientes
    reflejan exactamente lo verificado en el proyecto.

Si se detecta cualquier defecto en la auditoría, aplicar los ajustes en
`assets.js` o `build_deck.js`, regenerar el `.pptx`, volver a renderizar y
re-inspeccionar visualmente las láminas corregidas antes de dar la entrega por
terminada.
