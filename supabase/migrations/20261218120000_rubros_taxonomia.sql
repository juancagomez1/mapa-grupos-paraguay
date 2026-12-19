-- =========================================================================
-- Taxonomía de rubros (2026-12-18) — PENDIENTE de aplicar en producción
--
-- Antes, el HTML tenía escrito a mano qué zona y qué color le tocaba a cada
-- rubro (zoneMap y rubroColors). Todo rubro que no estaba en esa lista caía
-- callado en "Otros" (pasaba con "Retail — cadenas de farmacias" y
-- "Salud — medicina prepaga independiente"). Y variantes del mismo mercado
-- ("Agro" / "Agroindustria", "Banca" / "Financiero") salían como rubros
-- distintos, así que en Competencia no se veían entre sí.
--
-- Ahora la base manda:
--   market_zonas  → zona amplia de mercado + color.
--   market_rubros → cada texto de rubro que aparece en los datos, su nombre
--                   unificado (rubro_canonico) y su zona.
-- No se toca ningún dato existente: los rubros originales quedan igual, la
-- unificación es solo para mostrar y comparar.
--
-- Un rubro nuevo que no esté en market_rubros aparece en el mapa marcado
-- como "⚠ Sin clasificar" (y en v_rubros_sin_clasificar), nunca escondido.
-- Para clasificarlo: agregar una fila en market_rubros desde el Table Editor.
--
-- Pegar entero en el SQL Editor de Supabase y darle Run. Se puede correr
-- más de una vez sin romper nada.
-- =========================================================================

create table if not exists market_zonas (
  zona       text primary key,
  color      text not null check (color ~ '^#[0-9A-Fa-f]{6}$'),
  sort_order int  not null
);

create table if not exists market_rubros (
  rubro          text primary key,                       -- texto exacto como está en los datos
  rubro_canonico text not null,                          -- nombre unificado del mercado
  zona           text references market_zonas(zona) on update cascade,
  color          text check (color ~ '^#[0-9A-Fa-f]{6}$'), -- color propio (burbujas de grupo); si es null se usa el de la zona
  nota           text,
  -- un rubro sin zona (p. ej. "Diversificado", que es de nivel grupo y
  -- mezcla mercados) tiene que tener color propio
  constraint market_rubros_zona_o_color check (zona is not null or color is not null)
);

insert into market_zonas (zona, color, sort_order) values
  ('Combustibles/Energía',   '#B08D2E', 1),
  ('Financiero/Seguros',     '#3E7C7C', 2),
  ('Retail/Consumo',         '#C4874A', 3),
  ('Medios/Telecom',         '#5B8FB0', 4),
  ('Salud/Farma',            '#9C7EBF', 5),
  ('Agroindustria',          '#7FA65A', 6),
  ('Automotor',              '#6B9E82', 7),
  ('Construcción/Industria', '#A9714A', 8),
  ('Logística',              '#7C8FA6', 9),
  ('Inmobiliario',           '#C0524F', 10),
  ('Servicios',              '#6C7A9C', 11),
  ('Turismo/Hotelería',      '#D4A24C', 12)
on conflict (zona) do update set color = excluded.color, sort_order = excluded.sort_order;

insert into market_rubros (rubro, rubro_canonico, zona, color, nota) values
  -- Nivel grupo (rubro principal de cada grupo familiar → color de burbuja)
  ('Diversificado',              'Diversificado',              null,                     '#C4874A', 'Rubro de nivel grupo: conglomerado multisector'),
  ('Salud/Medios',               'Salud/Medios',               null,                     '#3E7C7C', 'Rubro de nivel grupo'),
  ('Industria/Construcción',     'Industria/Construcción',     'Construcción/Industria', '#9C7EBF', 'Rubro de nivel grupo'),
  ('Agroindustria/Construcción', 'Agroindustria/Construcción', 'Agroindustria',          '#7FA65A', 'Rubro de nivel grupo'),
  ('Combustibles/Energía',       'Combustibles/Energía',       'Combustibles/Energía',   '#B08D2E', 'Rubro de nivel grupo'),
  ('Consumo Masivo',             'Consumo masivo',             'Retail/Consumo',         '#8FAF5E', 'Rubro de nivel grupo'),
  ('Automotor',                  'Automotor',                  'Automotor',              '#5B8FB0', null),
  ('Retail',                     'Retail',                     'Retail/Consumo',         '#B5615A', null),

  -- Combustibles / energía
  ('Combustibles',                         'Combustibles',       'Combustibles/Energía', null, null),
  ('Combustibles — emblemas adicionales',  'Combustibles',       'Combustibles/Energía', null, 'Unificado con Combustibles'),
  ('Energía',                              'Energía',            'Combustibles/Energía', null, null),
  ('Forestal/Industria',                   'Forestal/Industria', 'Combustibles/Energía', null, 'Paracel (celulosa)'),

  -- Financiero / seguros
  ('Financiero',                             'Banca / Financiero', 'Financiero/Seguros', null, 'Unificado con Banca'),
  ('Banca',                                  'Banca / Financiero', 'Financiero/Seguros', null, 'Unificado con Financiero'),
  ('Financieras',                            'Financieras',        'Financiero/Seguros', null, null),
  ('Fintech',                                'Fintech',            'Financiero/Seguros', null, null),
  ('Seguros',                                'Seguros',            'Financiero/Seguros', null, null),
  ('Casas de crédito / crédito de consumo',  'Casas de crédito',   'Financiero/Seguros', null, null),
  ('Casas de cambio',                        'Casas de cambio',    'Financiero/Seguros', null, null),
  ('Cooperativas de ahorro y crédito',       'Cooperativas',       'Financiero/Seguros', null, null),

  -- Retail / consumo
  ('Retail / supermercados',      'Retail',                  'Retail/Consumo', null, 'Unificado con Retail'),
  ('Retail internacional',        'Retail internacional',    'Retail/Consumo', null, null),
  ('Retail/Inmobiliario',         'Retail/Inmobiliario',     'Retail/Consumo', null, null),
  ('Gastronomía',                 'Gastronomía',             'Retail/Consumo', null, null),
  ('Alimentos',                   'Alimentos',               'Retail/Consumo', null, null),
  ('Industria/Alimentos',         'Alimentos',               'Retail/Consumo', null, 'Unificado con Alimentos'),
  ('Alimentos y condimentos',     'Alimentos',               'Retail/Consumo', null, 'Unificado con Alimentos'),
  ('Bebidas',                     'Bebidas',                 'Retail/Consumo', null, null),
  ('Bebidas / consumo masivo',    'Bebidas',                 'Retail/Consumo', null, 'Unificado con Bebidas'),
  ('Bebidas alcohólicas importadas', 'Bebidas alcohólicas importadas', 'Retail/Consumo', null, null),
  ('Tabaco',                      'Tabaco',                  'Retail/Consumo', null, null),
  ('Café e infusiones',           'Café e infusiones',       'Retail/Consumo', null, null),
  ('Chocolates, golosinas y snacks', 'Chocolates, golosinas y snacks', 'Retail/Consumo', null, null),
  ('Lácteos y postres',           'Lácteos y postres',       'Retail/Consumo', null, null),
  ('Helados',                     'Helados',                 'Retail/Consumo', null, null),
  ('Alimento para mascotas',      'Alimento para mascotas',  'Retail/Consumo', null, null),
  ('Cuidado personal e higiene',  'Cuidado personal e higiene', 'Retail/Consumo', null, null),
  ('Limpieza del hogar',          'Limpieza del hogar',      'Retail/Consumo', null, null),
  ('Consumo masivo — alimentos envasados y golosinas', 'Alimentos envasados y golosinas', 'Retail/Consumo', null, null),
  ('Consumo masivo — cuidado personal y del hogar',    'Cuidado personal y del hogar',    'Retail/Consumo', null, null),
  ('Consumo masivo — motos, bicicletas y equipamiento','Motos, bicicletas y equipamiento','Retail/Consumo', null, null),
  ('Electrodomésticos y tecnología (retail a crédito)','Electrodomésticos (retail a crédito)','Retail/Consumo', null, null),

  -- Medios / telecom / tecnología
  ('Medios',                          'Medios',                  'Medios/Telecom', null, null),
  ('Medios digitales',                'Medios',                  'Medios/Telecom', null, 'Unificado con Medios'),
  ('Telecom',                         'Telecom',                 'Medios/Telecom', null, null),
  ('Telecomunicaciones / logística',  'Telecom',                 'Medios/Telecom', null, 'Sección mixta; las logísticas ya tienen rubro propio'),
  ('Entretenimiento digital',         'Entretenimiento digital', 'Medios/Telecom', null, null),
  ('Tecnología',                      'Tecnología',              'Medios/Telecom', null, null),

  -- Salud / farma
  ('Salud',                                     'Salud',               'Salud/Farma', null, null),
  ('Salud — medicina prepaga independiente',    'Salud',               'Salud/Farma', null, 'Antes caía en "Otros"; unificado con Salud (sanatorios y prepagas compiten)'),
  ('Farma',                                     'Farma',               'Salud/Farma', null, null),
  ('Farmacéutica — laboratorios e insumos médicos', 'Farma',           'Salud/Farma', null, 'Unificado con Farma'),
  ('Farma/Retail',                              'Farmacias (cadenas)', 'Salud/Farma', null, null),
  ('Retail — cadenas de farmacias',             'Farmacias (cadenas)', 'Salud/Farma', null, 'Antes caía en "Otros"'),

  -- Agroindustria
  ('Agroindustria',                                       'Agroindustria', 'Agroindustria', null, null),
  ('Agro',                                                'Agroindustria', 'Agroindustria', null, 'Unificado con Agroindustria'),
  ('Agroindustria — insumos, acopio y trading de granos', 'Agroindustria', 'Agroindustria', null, 'Unificado con Agroindustria'),
  ('Industria / agroindustria',                           'Agroindustria', 'Agroindustria', null, 'Unificado con Agroindustria'),

  -- Construcción / industria
  ('Construcción',                          'Construcción',    'Construcción/Industria', null, null),
  ('Construcción — grandes contratistas',   'Construcción',    'Construcción/Industria', null, 'Unificado con Construcción'),
  ('Cemento',                               'Cemento',         'Construcción/Industria', null, null),
  ('Industria',                             'Industria',       'Construcción/Industria', null, null),
  ('Industria/Retail',                      'Industria/Retail','Construcción/Industria', null, null),
  ('Industria/Farma',                       'Industria/Farma', 'Construcción/Industria', null, null),

  -- Automotor / logística / inmobiliario / otros
  ('Automotor (concesionarios adicionales)','Automotor',  'Automotor', null, 'Unificado con Automotor'),
  ('Logística',                             'Logística',  'Logística', null, null),
  ('Logística fluvial / hidrovía',          'Logística fluvial / hidrovía', 'Logística', null, null),
  ('Inmobiliario',                          'Inmobiliario', 'Inmobiliario', null, null),
  ('Inmobiliario — desarrolladoras (top y media)',          'Inmobiliario', 'Inmobiliario', null, 'Unificado con Inmobiliario'),
  ('Loteadoras',                                            'Loteadoras',   'Inmobiliario', null, null),
  ('Inmobiliario — loteadoras (venta de terrenos en cuotas)','Loteadoras',  'Inmobiliario', null, 'Unificado con Loteadoras'),
  ('Hotelería',                             'Hotelería',  'Turismo/Hotelería', null, null),
  ('Servicios corporativos',                'Servicios corporativos', 'Servicios', null, null)
on conflict (rubro) do update set
  rubro_canonico = excluded.rubro_canonico,
  zona  = excluded.zona,
  color = excluded.color,
  nota  = excluded.nota;

-- Rubros que aparecen en los datos y no están clasificados todavía
create or replace view v_rubros_sin_clasificar
with (security_invoker = true) as
with usados as (
  select rubro, 'grupo'::text as donde from market_groups
  union all select rubro, 'empresa de grupo' from market_companies
  union all select rubro, 'sección de independientes' from market_independent_sections
  union all select coalesce(i.rubro, s.rubro), 'independiente'
    from market_independent_items i join market_independent_sections s on s.id = i.section_id
)
select u.rubro, string_agg(distinct u.donde, ', ') as donde, count(*) as apariciones
from usados u
left join market_rubros r on r.rubro = u.rubro
where r.rubro is null and u.rubro is not null
group by u.rubro
order by apariciones desc, u.rubro;

-- Solo lectura para la anon key (está en el HTML público)
alter table market_zonas  enable row level security;
alter table market_rubros enable row level security;
drop policy if exists "public read" on market_zonas;
drop policy if exists "public read" on market_rubros;
create policy "public read" on market_zonas  for select using (true);
create policy "public read" on market_rubros for select using (true);
revoke insert, update, delete, truncate, references, trigger on market_zonas, market_rubros, v_rubros_sin_clasificar from anon, authenticated;
grant select on market_zonas, market_rubros, v_rubros_sin_clasificar to anon, authenticated;

-- Verificación: "sin_clasificar" tiene que decir 0. Si no, la columna
-- "cuales" dice qué rubros faltan (el mapa los muestra como "⚠ Sin clasificar").
select
  (select count(*) from market_zonas)  as zonas,
  (select count(*) from market_rubros) as rubros,
  (select count(distinct rubro_canonico) from market_rubros) as rubros_unificados,
  (select count(*) from v_rubros_sin_clasificar) as sin_clasificar,
  (select string_agg(rubro, ' · ') from v_rubros_sin_clasificar) as cuales;
