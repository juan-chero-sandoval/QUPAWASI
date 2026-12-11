# Iconos de la web QUPAWASI

Ampliación local (10/12/2026): `graduation`, `meal`, `sports`, `shopping` y
`heart` son SVG dibujados para la app con el mismo viewBox y estilo de trazo;
no se atribuyen al bundle web original.

SVG originales extraídos, sin ejecutar JavaScript, de las funciones de iconos
del módulo público `https://eco-smart-eta.vercel.app/assets/index-C3u1suev.js`.
Se conserva geometría, viewBox 24 × 24, trazo 1.7 y terminaciones redondeadas.
El color se adapta al IconTheme de cada control Flutter.

Marca: `https://eco-smart-eta.vercel.app/pwa-icon.svg`, referenciada como icono
y apple-touch-icon por el HTML y como icono de la PWA por su manifiesto. Copia
sin cambios en `assets/branding/web-icon.svg`. Su geometría y colores también
se conservan en el vector Android para el launcher.

Importación reproducible desde la raíz:

```powershell
python scripts/importar_iconos_web.py artifacts/c06-ui-web/ecosmart-public.js artifacts/c06-ui-web/pwa-icon.svg
```

Bundle SHA-256: `f3016375d17d2bf0fdf452ac880d5a9e721a107c688f055461bf45c0c377e24b`.
Marca SHA-256: `823bb999f464c955f03248e64bbf4501233bc660212111daab7d57036e7b96a8`.
