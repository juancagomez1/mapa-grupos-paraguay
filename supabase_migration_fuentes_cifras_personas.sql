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
