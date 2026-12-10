-- OBS-14 (Mejora 02 - Carla): Catalogo opcional sugerido de convenios universitarios.
-- NO ejecutar automaticamente en pruebas de regresion de catalogo base (I3-01..I3-06).
-- Aplicar solo tras aprobacion del owner o dar de alta manualmente desde /admin.

insert into public.categories (id, name) values
  ('libreria', 'Librería y útiles'),
  ('merch', 'Merchandising UNP')
on conflict (id) do nothing;

insert into public.rewards (id, title, detail, partner, cost, stock, category_id, enabled) values
  (
    'rew-cuaderno-eco',
    'Cuaderno ecológico UNP',
    'Cuaderno A5 de papel reciclado reclamable en el módulo Q’UPA WASI.',
    'Módulo Q’UPA WASI',
    180,
    25,
    'libreria',
    true
  ),
  (
    'rew-lapiceros-reciclados',
    'Pack de lapiceros reciclados',
    'Set de 2 lapiceros ecológicos en librería universitaria.',
    'Librería Universitaria',
    120,
    40,
    'libreria',
    true
  ),
  (
    'rew-anillado-biblioteca',
    'Anillado gratuito en biblioteca',
    'Válido para 1 trabajo académico hasta 80 hojas en el módulo de biblioteca.',
    'Biblioteca Central',
    140,
    30,
    'fotocopias',
    true
  ),
  (
    'rew-tomatodo-qupawasi',
    'Tomatodo reutilizable Q’UPA WASI',
    'Botella reutilizable oficial del programa de reciclaje UNP.',
    'Módulo Q’UPA WASI',
    350,
    15,
    'merch',
    true
  )
on conflict (id) do nothing;
