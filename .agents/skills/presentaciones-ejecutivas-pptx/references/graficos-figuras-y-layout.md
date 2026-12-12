# Gráficos, Figuras, Íconos, Tablas y Catálogo de Layouts

Reglas prácticas para sustituir texto denso por comunicación visual de alto
impacto sin caer en decoración gratuita.

## 1. Reglas estrictas anti-muro-de-texto

- **Una lámina = un mensaje:** si el título necesita dos "y", dividir la lámina.
- **Límite por elemento:**
  - Título: `≤ 10` palabras (1 línea).
  - Bullet: `≤ 8–12` palabras (máx. 2 líneas).
  - Tarjeta: título + `2–3` líneas de apoyo o `2` bullets breves.
  - Tabla: máximo `5` columnas y `5–6` filas de datos.
- **Estilo telegráfico:** eliminar conectores largos y frases de relleno en la
  diapositiva; las explicaciones fluidas van en las notas del orador y el guión.
- **Cero decoración sin significado:** evitar fotos genéricas de stock, emojis
  estructurales y sombras pesadas. Cada forma, flecha, ícono o badge debe
  representar un estado, flujo, jerarquía o métrica real.

---

## 2. Catálogo de 10 arquetipos visuales (rotar sin repetir)

Nunca usar el mismo arquetipo en dos láminas seguidas. Elegir según la idea:

1. **Portada / Cierre Hero Oscuro:** fondo oscuro primario, círculos geométricos
   sutiles en el fondo, título grande, 3 métricas KPI y tarjetas de ruta o
   conclusiones abajo.
2. **Comparativa Antes vs. Después + Banda KPI:** 2 paneles grandes lado a lado
   (izquierda borde/badges en rojo-ámbar, derecha en verde-lima) unidos por una
   flecha central + 3 tarjetas numéricas en la base.
3. **Diagrama Hero Full-Width + 3 Píldoras:** diagrama arquitectónico SVG→PNG
   ocupando el 80 % del área útil + 3 píldoras síntesis en la parte inferior.
4. **Pipeline Horizontal de Pasos (`01`..`05`):** 4 o 5 columnas numeradas con
   flechas conectoras, alternando tarjetas claras y oscuras, ícono arriba, 2
   bullets al centro y caja de entregable monospace abajo.
5. **Capas + Panel de Aislamiento:** pila vertical de capas (izquierda, 68 %)
   junto a caja punteada de frontera/restricción (derecha, 30 %) + 3 chips abajo.
6. **Tabla Maestra con Badges Semánticos:** tabla limpia de 4–5 columnas con
   encabezado oscuro, filas alternadas suaves (`#E8F5EE` / `#FFFFFF`), columna de
   prioridad/estado con color semántico y código monospace en columnas técnicas.
7. **Cuadrícula Modular 2×2:** 4 tarjetas equilibradas con cápsula de categoría,
   ícono en la esquina superior derecha, lista breve monospace y pie de función.
8. **Diagrama de Secuencia + 3 Invariantes:** líneas de vida numeradas (`1..7`)
   arriba + 3 tarjetas horizontales de garantías técnicas abajo.
9. **Matriz de Decisión 2×2 + Gráfico + Destacado:** 4 casos de error/decisión
   a la izquierda + gráfico de barras/tendencia arriba a la derecha + tarjeta
   oscura de complemento abajo a la derecha.
10. **Mockups UI + Notificaciones / Callouts:** marco fiel de dispositivo
    móvil/web a la izquierda, tarjetas de eventos/notificaciones al centro y 3
    callouts compactos a la derecha (o gráfico donut/barras a la izquierda +
    desglose de bloques a la derecha).

---

## 3. Estándares para cada recurso gráfico

### Íconos
- Priorizar los **SVG oficiales del proyecto** (si existen en `assets/icons/`)
  para garantizar coherencia total con el producto.
- Mantener grosor uniforme (`stroke-width: 1.7–1.9`, extremos redondeados).
- Montar los íconos dentro de un **badge cuadrado redondeado** (`rx="14"` en
  `viewBox 48×48`) con fondo tintado suave (`#E4F3EA`, `#FEF3C7`, `#FEE2E2` o
  `#0D3B2C` en modo oscuro) para dar peso visual homogéneo.

### Diagramas vectoriales (SVG → PNG)
- Renderizar siempre a alta densidad (`width: 1500–2200 px`) usando `@resvg/resvg-js`
  y cargando explícitamente archivos `.ttf` locales (`loadSystemFonts: false`).
- **Flechas:** usar `orient="auto"` (no `auto-start-reverse`) para que las
  puntas verticales y horizontales apunten siempre en la dirección exacta del
  trazo.
- **Orden de capas (z-order):** dibujar primero contenedores, luego conectores
  y curvas de tendencia, y **al final las etiquetas de texto** con fondo limpio
  si cruzan una línea.
- Dejar al menos `14–18 px` de margen interior en cada caja del SVG para que el
  texto jamás toque un borde.

### Gráficos de datos
- Mostrar **valores directamente sobre barras o dentro del anillo donut** para
  eliminar leyendas redundantes.
- Limitar a 1 mensaje cuantitativo por gráfico (p. ej. curva de backoff,
  cobertura de pruebas o franja horaria circular de 24 h).

### Tablas
- Encabezado en color oscuro hero con texto blanco negrita (`10.5–11 pt`).
- Celdas con `valign: 'middle'`, bordes finos (`1 pt`, `#D8E4DC`) y relleno
  alterno muy sutil.
- Columna de estado o prioridad centrada y codificada por color + texto (nunca
  solo color, por accesibilidad).

### Mockups y capturas
- Usar capturas reales cuando estén disponibles; cuando se requiera ilustrar
  estados integrados o notificaciones del SO, renderizar **mockups vectoriales
  fieles** a los colores, tipografía y textos literales del código fuente.
- Anotar los elementos clave con callouts breves en vez de dejar una captura
  aislada sin contexto.
