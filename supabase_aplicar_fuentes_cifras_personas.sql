-- ARCHIVO ÚNICO para el SQL Editor de Supabase: pegar todo y Run.
-- = supabase_migration_fuentes_cifras_personas.sql + supabase_backfill_cifras_personas.sql
-- Se puede correr más de una vez sin duplicar nada.

-- =========================================================================
-- Migración: fuentes + fecha de verificación, cifras numéricas y personas
-- =========================================================================
-- Ejecutar en el SQL Editor de Supabase DESPUÉS de todos los scripts
-- anteriores (schema, seed, fixes, grupo Vázquez, ai_layer, grants).
-- Después correr supabase_backfill_cifras_personas.sql.
--
-- Es NO destructiva: no borra ni renombra columnas. Las columnas de texto
-- actuales (empleados, facturacion, liderazgo) se mantienen tal cual porque
-- el HTML las usa y porque conservan el matiz ("N/D a nivel grupo...").
-- Las columnas nuevas conviven al lado hasta que el HTML las adopte.
--
-- Idempotente: usa "if not exists" / "or replace", se puede correr dos veces.
-- =========================================================================

begin;

-- -------------------------------------------------------------------------
-- 1. Fuente y fecha de verificación en cada registro
-- -------------------------------------------------------------------------
-- Regla: verificado_at queda NULL hasta que alguien verifique de verdad.
-- No se rellena con la fecha de hoy (eso diría que está verificado cuando no).

alter table market_groups
  add column if not exists fuente        text,
  add column if not exists fuente_url    text,
  add column if not exists verificado_at date,
  add column if not exists verificado_por text;

alter table market_companies
  add column if not exists fuente        text,
  add column if not exists fuente_url    text,
  add column if not exists verificado_at date,
  add column if not exists verificado_por text;

alter table market_independent_items
  add column if not exists fuente        text,
  add column if not exists fuente_url    text,
  add column if not exists verificado_at date,
  add column if not exists verificado_por text;

-- market_share y market_scale ya tienen "fuente" (obligatoria); solo falta
-- la URL y la fecha.
alter table market_share
  add column if not exists fuente_url    text,
  add column if not exists verificado_at date;

alter table market_scale
  add column if not exists fuente_url    text,
  add column if not exists verificado_at date;

-- -------------------------------------------------------------------------
-- 2. Empleados y facturación como números (en market_groups)
-- -------------------------------------------------------------------------
-- Cada cifra lleva:
--   *_precision : exacto | aproximado | minimo   ("~3.000" = aproximado,
--                 "8.000+" / "más de 1.300" = minimo)
--   *_alcance   : grupo | parcial   (parcial = la cifra cubre solo una parte
--                 del grupo, ej. solo AZPA en Alkan; NO sumar como total)
--   *_anio      : año al que corresponde la cifra, si la fuente lo dice
--   *_fuente    : de dónde sale ESA cifra (puede diferir de la fuente general)
-- Si no hay cifra pública, todo queda NULL. Nunca estimar para rellenar.

alter table market_groups
  add column if not exists empleados_num        integer,
  add column if not exists empleados_precision  text,
  add column if not exists empleados_alcance    text,
  add column if not exists empleados_anio       smallint,
  add column if not exists empleados_fuente     text,
  add column if not exists facturacion_usd      numeric(16,0),
  add column if not exists facturacion_precision text,
  add column if not exists facturacion_alcance  text,
  add column if not exists facturacion_anio     smallint,
  add column if not exists facturacion_fuente   text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'market_groups_cifras_chk') then
    alter table market_groups add constraint market_groups_cifras_chk check (
          (empleados_num   is null or empleados_num   >= 0)
      and (facturacion_usd is null or facturacion_usd >= 0)
      and (empleados_precision   is null or empleados_precision   in ('exacto','aproximado','minimo'))
      and (facturacion_precision is null or facturacion_precision in ('exacto','aproximado','minimo'))
      and (empleados_alcance     is null or empleados_alcance     in ('grupo','parcial'))
      and (facturacion_alcance   is null or facturacion_alcance   in ('grupo','parcial'))
      and (empleados_anio   is null or empleados_anio   between 1990 and 2100)
      and (facturacion_anio is null or facturacion_anio between 1990 and 2100)
      -- si hay número, tiene que decir qué tan preciso es y a qué alcance aplica
      and (empleados_num   is null or (empleados_precision   is not null and empleados_alcance   is not null))
      and (facturacion_usd is null or (facturacion_precision is not null and facturacion_alcance is not null))
    );
  end if;
end $$;

-- -------------------------------------------------------------------------
-- 3. Personas + cargos (para armar ternas)
-- -------------------------------------------------------------------------
-- Dos tablas en vez de una: una persona puede tener varios cargos a la vez
-- (presidente de una empresa + director de otra) o cambiar de empresa.
-- Guardar el historial de cargos es lo que permite ver movimiento de
-- mercado ("ex gerente de X, hoy en Y").

create table if not exists market_people (
  id             bigint generated always as identity primary key,
  nombre         text not null,
  linkedin_url   text,
  estado         text check (estado in ('activo','fallecido','retirado')),
  es_familia_propietaria boolean not null default false,
  nota           text,
  fuente         text,
  fuente_url     text,
  verificado_at  date,
  verificado_por text,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create unique index if not exists uq_market_people_nombre
  on market_people (lower(nombre));

create table if not exists market_positions (
  id             bigint generated always as identity primary key,
  person_id      bigint not null references market_people(id) on delete cascade,
  cargo          text,                -- texto libre tal como lo da la fuente
  cargo_nivel    text check (cargo_nivel in
                   ('fundador','directorio','c_level','gerencia','jefatura',
                    'representante_legal','accionista','otro')),
  -- A qué entidad pertenece el cargo: al menos una de las cuatro.
  group_id            bigint references market_groups(id) on delete set null,
  company_id          bigint references market_companies(id) on delete set null,
  independent_item_id bigint references market_independent_items(id) on delete set null,
  empresa_texto  text,                -- empresa no mapeada todavía (ej. CIP)
  actual         boolean not null default true,
  desde          date,
  hasta          date,
  nota           text,
  fuente         text,
  fuente_url     text,
  verificado_at  date,
  created_at     timestamptz not null default now(),
  constraint market_positions_entidad_chk check (
    group_id is not null or company_id is not null
    or independent_item_id is not null or empresa_texto is not null
  ),
  constraint market_positions_fechas_chk check (hasta is null or desde is null or hasta >= desde),
  constraint market_positions_actual_chk check (not (actual and hasta is not null))
);

create index if not exists idx_market_positions_person  on market_positions(person_id);
create index if not exists idx_market_positions_group   on market_positions(group_id);
create index if not exists idx_market_positions_company on market_positions(company_id);
create index if not exists idx_market_positions_item    on market_positions(independent_item_id);

create or replace function market_touch_updated_at() returns trigger
language plpgsql as $$
begin new.updated_at := now(); return new; end $$;

drop trigger if exists trg_market_people_updated on market_people;
create trigger trg_market_people_updated before update on market_people
  for each row execute function market_touch_updated_at();

-- -------------------------------------------------------------------------
-- 4. Vistas de consulta
-- -------------------------------------------------------------------------

-- v_people_positions: una fila por persona-cargo, con empresa, grupo y rubro
-- resueltos. Es la vista base para armar ternas:
--   select * from v_people_positions
--   where rubro ilike '%financ%' and cargo_nivel in ('c_level','gerencia') and actual;
create or replace view v_people_positions with (security_invoker = true) as
select
  p.id                as person_id,
  p.nombre,
  p.estado,
  p.es_familia_propietaria,
  p.linkedin_url,
  pos.id              as position_id,
  pos.cargo,
  pos.cargo_nivel,
  pos.actual,
  pos.desde,
  pos.hasta,
  coalesce(mc.nombre, mii.nombre, pos.empresa_texto) as empresa,
  coalesce(mg_c.name, mg.name)                       as grupo,
  coalesce(mc.rubro, mii.rubro, mis.rubro, mg.rubro) as rubro,
  case when mii.id is not null then 'independiente'
       when coalesce(mg_c.id, mg.id) is not null then 'grupo'
       else 'otro' end                               as source,
  coalesce(pos.fuente, p.fuente)                     as fuente,
  coalesce(pos.fuente_url, p.fuente_url)             as fuente_url,
  coalesce(pos.verificado_at, p.verificado_at)       as verificado_at
from market_people p
join market_positions pos               on pos.person_id = p.id
left join market_companies mc           on mc.id  = pos.company_id
left join market_groups mg_c            on mg_c.id = mc.group_id
left join market_groups mg              on mg.id  = pos.group_id
left join market_independent_items mii  on mii.id = pos.independent_item_id
left join market_independent_sections mis on mis.id = mii.section_id;

-- v_registros_sin_verificar: cola de trabajo para la revisión semanal.
-- Lista todo registro sin fuente o sin verificar en los últimos 180 días.
create or replace view v_registros_sin_verificar with (security_invoker = true) as
select 'group'::text as entity_type, id, name as nombre, fuente, verificado_at
  from market_groups
 where fuente is null or verificado_at is null or verificado_at < current_date - 180
union all
select 'company', id, nombre, fuente, verificado_at
  from market_companies
 where fuente is null or verificado_at is null or verificado_at < current_date - 180
union all
select 'independent_item', id, nombre, fuente, verificado_at
  from market_independent_items
 where fuente is null or verificado_at is null or verificado_at < current_date - 180
union all
select 'person', id, nombre, fuente, verificado_at
  from market_people
 where fuente is null or verificado_at is null or verificado_at < current_date - 180;

-- -------------------------------------------------------------------------
-- 5. La cola de propuestas también puede proponer cambios sobre personas
-- -------------------------------------------------------------------------
alter table market_update_proposals
  drop constraint if exists market_update_proposals_entity_type_check;
alter table market_update_proposals
  add constraint market_update_proposals_entity_type_check
  check (entity_type in ('group','company','independent_item','person','position'));

-- -------------------------------------------------------------------------
-- 6. Seguridad: mismo modelo que el resto (RLS + solo lectura para anon)
-- -------------------------------------------------------------------------
-- SUPUESTO: personas y cargos son públicos igual que hoy lo es el texto de
-- "liderazgo". Por eso NO hay columna de notas privadas del reclutador acá:
-- evaluaciones de candidatos, salarios o contactos personales van en otra
-- tabla sin acceso anon (ver MIGRACION_FUENTES_PERSONAS.md).
alter table market_people    enable row level security;
alter table market_positions enable row level security;

drop policy if exists "public read" on market_people;
drop policy if exists "public read" on market_positions;
create policy "public read" on market_people    for select using (true);
create policy "public read" on market_positions for select using (true);

grant select on market_people, market_positions to anon, authenticated;
grant select on v_people_positions, v_registros_sin_verificar to anon, authenticated;

commit;

-- =========================================================================
-- Verificación rápida:
-- select column_name from information_schema.columns
--  where table_name='market_groups' and column_name like '%\_num' or column_name like 'facturacion_%';
-- select count(*) from market_people;            -- 0 antes del backfill
-- select count(*) from v_registros_sin_verificar; -- todo (nada verificado aún)
-- =========================================================================

-- =========================================================================
-- Backfill: cifras numéricas + personas, extraídas SOLO del texto que ya
-- está en la base (market_groups.empleados / facturacion / liderazgo).
-- =========================================================================
-- Ejecutar DESPUÉS de supabase_migration_fuentes_cifras_personas.sql.
--
-- Reglas que sigue este script:
--  * No se agrega ningún dato nuevo: todo sale del texto existente.
--  * Si el texto no da una cifra anual a nivel grupo, el número queda NULL
--    (impuestos pagados, inversiones o "facturación diaria" NO se convierten
--    en facturación anual).
--  * verificado_at queda NULL en todo: migrar texto no es verificar.
--  * Los grupos se buscan por nombre (no por id) para que funcione aunque
--    los ids de producción difieran del seed.
--  * Si un nombre de grupo no existe, el script FALLA (no se salta en silencio).
-- =========================================================================


-- IMPORTANTE (fix 2026-12-18): todo el backfill va dentro de UN solo bloque
-- "do". El SQL Editor de Supabase puede ejecutar cada sentencia por separado
-- (y en conexiones distintas), así que las tablas temporales creadas en una
-- sentencia no existían en la siguiente ("relation _cifras does not exist").
-- Un único bloque corre en una sola conexión y es todo-o-nada: si algo falla,
-- no queda nada cargado a medias.

do $backfill$
begin

if not exists (select 1 from information_schema.columns
                where table_name = 'market_groups' and column_name = 'empleados_num')
   or to_regclass('market_people') is null then
  raise exception 'Falta correr primero supabase_migration_fuentes_cifras_personas.sql';
end if;

-- -------------------------------------------------------------------------
-- 1. Cifras numéricas por grupo
-- -------------------------------------------------------------------------
drop table if exists _cifras;
create temp table _cifras (
  grupo text primary key,
  e_num int, e_prec text, e_alc text, e_anio smallint, e_fuente text,
  f_usd numeric, f_prec text, f_alc text, f_anio smallint, f_fuente text
);

insert into _cifras values
-- grupo                              emp    precisión     alcance    año   fuente emp                   fact USD     precisión   alcance    año   fuente fact
($t$Grupo Cartes / Cartes Montaña$t$,  6300, 'aproximado', 'grupo',   2024, $t$IPS$t$,                     null,        null,       null,      null, null),
($t$Grupo Vierci (A.J. Vierci)$t$,    18600, 'aproximado', 'grupo',   null, null,                          null,        null,       null,      null, null),
($t$Grupo Garden$t$,                   1300, 'minimo',     'grupo',   2025, $t$Revista PLUS, oct. 2025$t$, null,        null,       null,      null, null),
($t$Grupo Harrison$t$,                 null, null,         null,      null, null,                          500000000,   'aproximado','grupo',  null, $t$Forbes Paraguay$t$),
($t$Grupo Riquelme$t$,                 3000, 'aproximado', 'grupo',   null, null,                          null,        null,       null,      null, null),
($t$Grupo Pettengill$t$,               2000, 'minimo',     'grupo',   null, null,                          null,        null,       null,      null, null),
($t$Grupo Luminotecnia$t$,              740, 'aproximado', 'grupo',   null, null,                          null,        null,       null,      null, null),
($t$Grupo Alkan (Hoeckle)$t$,          1000, 'minimo',     'parcial', null, null,                          250000000,   'minimo',   'parcial', null, null),
($t$Grupo Toyotoshi$t$,                1000, 'minimo',     'grupo',   null, null,                          null,        null,       null,      null, null),
($t$Grupo Cogorno$t$,                  8000, 'minimo',     'grupo',   null, null,                          null,        null,       null,      null, null),
($t$Grupo Vázquez$t$,                  5500, 'minimo',     'grupo',   null, null,                          null,        null,       null,      null, null);

-- Falla si algún nombre no existe en producción.
declare faltan text;
begin
  select string_agg(c.grupo, ', ') into faltan
    from _cifras c left join market_groups g on g.name = c.grupo
   where g.id is null;
  if faltan is not null then
    raise exception 'Grupos no encontrados en market_groups: %', faltan;
  end if;
end;

update market_groups g set
  empleados_num         = c.e_num,
  empleados_precision   = c.e_prec,
  empleados_alcance     = c.e_alc,
  empleados_anio        = c.e_anio,
  empleados_fuente      = c.e_fuente,
  facturacion_usd       = c.f_usd,
  facturacion_precision = c.f_prec,
  facturacion_alcance   = c.f_alc,
  facturacion_anio      = c.f_anio,
  facturacion_fuente    = c.f_fuente
from _cifras c
where g.name = c.grupo;

-- -------------------------------------------------------------------------
-- 2. Personas y cargos (desde market_groups.liderazgo)
-- -------------------------------------------------------------------------
-- empresa_like: patrón para encontrar la empresa en market_companies del
-- mismo grupo. Si no matchea exactamente 1 empresa, el script FALLA.
drop table if exists _personas;
create temp table _personas (
  orden int primary key,
  nombre text, familia boolean, estado text, nota_persona text,
  grupo text, cargo text, nivel text, empresa_like text, empresa_texto text,
  actual boolean, nota_cargo text
);

insert into _personas values
-- Azeta
( 1,$t$Aldo Zuccolillo$t$, true, null, null, $t$Grupo Azeta (Zuccolillo)$t$, $t$Fundador$t$, 'fundador', $t$ABC Color%$t$, null, false, null),
( 2,$t$Pedro Zuccolillo$t$, true, null, null, $t$Grupo Azeta (Zuccolillo)$t$, null, 'accionista', null, null, true, $t$Cargo no especificado en la fuente$t$),
-- Cartes
( 3,$t$Horacio Cartes$t$, true, null, null, $t$Grupo Cartes / Cartes Montaña$t$, $t$Fundador$t$, 'fundador', null, null, false, $t$Tras sanciones OFAC y donación en vida, el control pasó a sus hijos y a su hermana$t$),
( 4,$t$Juan Pablo Cartes Montaña$t$, true, null, null, $t$Grupo Cartes / Cartes Montaña$t$, null, 'accionista', null, null, true, $t$Nueva generación; cargo no especificado$t$),
( 5,$t$Sofía Cartes Montaña$t$, true, null, null, $t$Grupo Cartes / Cartes Montaña$t$, null, 'accionista', null, null, true, $t$Nueva generación; cargo no especificado$t$),
( 6,$t$María Sol Cartes Montaña$t$, true, null, null, $t$Grupo Cartes / Cartes Montaña$t$, null, 'accionista', null, null, true, $t$Nueva generación; cargo no especificado$t$),
( 7,$t$Sarah Cartes$t$, true, null, $t$Hermana de Horacio Cartes$t$, $t$Grupo Cartes / Cartes Montaña$t$, null, 'accionista', null, null, true, $t$Sarah Cartes Holding; cargo no especificado$t$),
( 8,$t$José Ortiz$t$, false, null, null, $t$Grupo Cartes / Cartes Montaña$t$, $t$Reestructuración financiera$t$, 'otro', null, null, true, $t$La fuente no da el título exacto del cargo$t$),
-- Vierci
( 9,$t$Antonio J. Vierci$t$, true, null, $t$Forbes Selection y Personaje del Año 2025 (Revista PLUS)$t$, $t$Grupo Vierci (A.J. Vierci)$t$, $t$Fundador y presidente$t$, 'fundador', null, null, true, null),
-- Harrison
(10,$t$Robert Harrison$t$, true, null, $t$2da/3ra generación$t$, $t$Grupo Harrison$t$, null, 'accionista', null, null, true, $t$Cargo no especificado$t$),
(11,$t$Aldo Harrison$t$, true, null, $t$2da/3ra generación$t$, $t$Grupo Harrison$t$, null, 'accionista', null, null, true, $t$Cargo no especificado$t$),
(12,$t$Óscar Harrison$t$, true, null, null, $t$Grupo Harrison$t$, $t$Fundador$t$, 'fundador', null, null, false, null),
-- Bogarín
(13,$t$José R. Bogarín$t$, true, 'fallecido', null, $t$Grupo Bogarín$t$, $t$Fundador$t$, 'fundador', null, null, false, null),
-- Riquelme
(14,$t$Jorge Riquelme$t$, true, null, null, $t$Grupo Riquelme$t$, $t$Director$t$, 'directorio', null, null, true, null),
(15,$t$Marta Riquelme$t$, true, null, null, $t$Grupo Riquelme$t$, null, 'accionista', null, null, true, $t$Cargo no especificado$t$),
(16,$t$Stella Riquelme$t$, true, null, null, $t$Grupo Riquelme$t$, null, 'accionista', null, null, true, $t$Cargo no especificado$t$),
(17,$t$María Elena Riquelme$t$, true, null, null, $t$Grupo Riquelme$t$, null, 'accionista', null, null, true, $t$Cargo no especificado$t$),
(18,$t$Licy Yanes de Riquelme$t$, true, null, null, $t$Grupo Riquelme$t$, $t$Presidenta$t$, 'directorio', null, null, true, null),
(19,$t$Blas N. Riquelme$t$, true, null, null, $t$Grupo Riquelme$t$, $t$Fundador$t$, 'fundador', null, null, false, null),
-- Pettengill
(20,$t$Luis Alberto Pettengill Vacca$t$, true, null, $t$Senador$t$, $t$Grupo Pettengill$t$, $t$Fundador$t$, 'fundador', null, null, true, $t$Fundó el grupo junto a José R. Bogarín$t$),
(21,$t$Juan Carlos Pettengill$t$, true, null, null, $t$Grupo Pettengill$t$, null, 'accionista', null, null, true, $t$Cargo no especificado$t$),
(22,$t$Blanca María Pettengill$t$, true, null, null, $t$Grupo Pettengill$t$, null, 'accionista', null, null, true, $t$Cargo no especificado$t$),
-- Ortega
(23,$t$Luis Ortega Echeverría$t$, true, null, null, $t$Grupo Ortega$t$, $t$Miembro del directorio$t$, 'directorio', $t$Barcos & Rodados%$t$, null, true, $t$Continúa en el directorio tras la venta del 50% a Raízen$t$),
(24,$t$Miguel Ortega Echeverría$t$, true, null, null, $t$Grupo Ortega$t$, $t$Miembro del directorio$t$, 'directorio', $t$Barcos & Rodados%$t$, null, true, $t$Continúa en el directorio tras la venta del 50% a Raízen$t$),
-- Martín Martín
(25,$t$Adolfo Martín$t$, true, null, null, $t$Grupo Martín Martín$t$, $t$Presidente$t$, 'directorio', $t$Fuelpar%$t$, null, true, null),
(26,$t$Alberto Martín$t$, true, null, null, $t$Grupo Martín Martín$t$, $t$Vicepresidente$t$, 'directorio', $t$Fuelpar%$t$, null, true, $t$SUPUESTO: la fuente dice "vicepresidente" a continuación de "presidente de Fuelpar"; se asume que es de Fuelpar$t$),
(27,$t$Cristina Martín$t$, true, null, null, $t$Grupo Martín Martín$t$, null, 'accionista', null, null, true, $t$Cargo no especificado$t$),
(28,$t$Lilia Acevedo$t$, false, null, null, $t$Grupo Martín Martín$t$, null, 'otro', null, null, true, $t$Listada en liderazgo sin cargo; vínculo familiar no confirmado$t$),
-- Alkan (Hoeckle)
(29,$t$Conrado Hoeckle$t$, true, null, $t$Ex asesor económico de la Presidencia$t$, $t$Grupo Alkan (Hoeckle)$t$, null, 'accionista', null, null, true, $t$Cargo en el grupo no especificado$t$),
(30,$t$Emanuelle Hoeckle Alfaro$t$, true, null, $t$Nueva generación$t$, $t$Grupo Alkan (Hoeckle)$t$, $t$Presidenta$t$, 'directorio', null, null, true, $t$La fuente no aclara si preside el grupo o Alkan S.A.$t$),
(31,$t$Raúl Joaquín Hoeckle Ritter$t$, true, null, null, $t$Grupo Alkan (Hoeckle)$t$, $t$Representante legal$t$, 'representante_legal', $t$Envapar%$t$, null, true, null),
(32,$t$Stephanie Hoeckle$t$, true, null, null, $t$Grupo Alkan (Hoeckle)$t$, $t$Directora del proyecto TOSA$t$, 'directorio', $t$TOSA — plan maestro%$t$, null, true, $t$SUPUESTO: "proyecto TOSA" se vincula al plan maestro urbano Chaco'i, no a la zona franca Terminal Occidental$t$),
-- Toyotoshi
(33,$t$Marcelo Toyotoshi$t$, true, null, $t$2da generación$t$, $t$Grupo Toyotoshi$t$, $t$Presidente$t$, 'directorio', null, null, true, null),
(34,$t$Patricia Toyotoshi$t$, true, null, null, $t$Grupo Toyotoshi$t$, $t$Directora$t$, 'directorio', null, null, true, null),
(35,$t$Naoyuki Toyotoshi$t$, true, null, null, $t$Grupo Toyotoshi$t$, $t$Fundador (1969)$t$, 'fundador', null, null, false, null),
-- Distribuidora Gloria
(36,$t$Iván Dumot$t$, false, null, null, $t$Distribuidora Gloria$t$, $t$Director ejecutivo$t$, 'c_level', null, null, true, null),
-- Gorostiaga
(37,$t$Rodrigo Gorostiaga Jiménez Gaona$t$, true, null, null, $t$Grupo Gorostiaga$t$, $t$Representante legal$t$, 'representante_legal', null, null, true, $t$Según registro de contrataciones públicas$t$),
(38,$t$Paloma Gorostiaga Zavala$t$, true, null, null, $t$Grupo Gorostiaga$t$, $t$Representante legal$t$, 'representante_legal', null, null, true, $t$Según registro de contrataciones públicas$t$),
(39,$t$Catalina Gorostiaga$t$, true, null, null, $t$Grupo Gorostiaga$t$, $t$Representante legal$t$, 'representante_legal', null, null, true, $t$Según registro de contrataciones públicas$t$),
-- Cogorno
(40,$t$Felipe Cogorno$t$, true, null, $t$Inmigrante italiano$t$, $t$Grupo Cogorno$t$, $t$Fundador (1933)$t$, 'fundador', null, null, false, null),
-- Vázquez
(41,$t$Miguel Vázquez Villasanti$t$, true, null, $t$Une las ramas Villasanti (Cóndor SACI) y Vázquez (Credicentro/ueno)$t$, $t$Grupo Vázquez$t$, $t$Líder del grupo$t$, 'directorio', null, null, true, $t$La fuente dice "líder actual" sin título formal$t$),
(42,$t$Víctor Hugo Vázquez$t$, true, null, null, $t$Grupo Vázquez$t$, $t$Fundador de Credicentro (1984)$t$, 'fundador', null, $t$Credicentro$t$, false, null);

-- Cargos extra (misma persona, segunda posición)
drop table if exists _cargos_extra;
create temp table _cargos_extra (
  nombre text, cargo text, nivel text, empresa_texto text, actual boolean, nota text
);
insert into _cargos_extra values
($t$Iván Dumot$t$, $t$Presidente$t$, 'directorio', $t$Centro de Importadores del Paraguay (CIP)$t$, true, $t$Gremio, no es empresa del grupo$t$);

-- Validación: grupos existen y cada empresa_like matchea exactamente 1 empresa.
declare r record; n int;
begin
  for r in select * from _personas loop
    if not exists (select 1 from market_groups where name = r.grupo) then
      raise exception 'Grupo no encontrado: % (persona %)', r.grupo, r.nombre;
    end if;
    if r.empresa_like is not null then
      select count(*) into n from market_companies mc
        join market_groups g on g.id = mc.group_id
       where g.name = r.grupo and mc.nombre ilike r.empresa_like;
      if n <> 1 then
        raise exception 'Empresa "%" de % matchea % filas (se esperaba 1) — persona %',
          r.empresa_like, r.grupo, n, r.nombre;
      end if;
    end if;
  end loop;
end;

insert into market_people (nombre, es_familia_propietaria, estado, nota, fuente)
select nombre, familia, estado, nota_persona,
       $t$Texto de liderazgo del mapa (migrado; fuente original sin registrar)$t$
  from _personas
 order by orden
on conflict (lower(nombre)) do nothing;

insert into market_positions
  (person_id, cargo, cargo_nivel, group_id, company_id, empresa_texto, actual, nota, fuente)
select p.id, s.cargo, s.nivel,
       case when mc.id is null then g.id end,   -- si hay empresa, el grupo se deduce de ella
       mc.id, s.empresa_texto, s.actual, s.nota_cargo,
       $t$Texto de liderazgo del mapa (migrado; fuente original sin registrar)$t$
  from _personas s
  join market_people p   on lower(p.nombre) = lower(s.nombre)
  join market_groups g   on g.name = s.grupo
  left join market_companies mc on mc.group_id = g.id and mc.nombre ilike s.empresa_like
 where not exists (select 1 from market_positions x where x.person_id = p.id);

insert into market_positions (person_id, cargo, cargo_nivel, empresa_texto, actual, nota, fuente)
select p.id, e.cargo, e.nivel, e.empresa_texto, e.actual, e.nota,
       $t$Texto de liderazgo del mapa (migrado; fuente original sin registrar)$t$
  from _cargos_extra e
  join market_people p on lower(p.nombre) = lower(e.nombre)
 where not exists (select 1 from market_positions x
                    where x.person_id = p.id and x.empresa_texto = e.empresa_texto);


drop table if exists _cifras;
drop table if exists _personas;
drop table if exists _cargos_extra;

raise notice 'Backfill OK: % grupos con empleados, % con facturación, % personas, % cargos',
  (select count(*) from market_groups where empleados_num is not null),
  (select count(*) from market_groups where facturacion_usd is not null),
  (select count(*) from market_people),
  (select count(*) from market_positions);

end
$backfill$;

-- =========================================================================
-- Verificación:
-- select count(*) from market_groups where empleados_num is not null;   -- 10
-- select count(*) from market_groups where facturacion_usd is not null; -- 2
-- select count(*) from market_people;                                   -- 42
-- select count(*) from market_positions;                                -- 43
-- select nombre, cargo, empresa, grupo from v_people_positions where empresa is not null;
-- =========================================================================
