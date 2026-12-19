-- =========================================================================
-- Alertas: empresas en problemas (2026-12-19) — PENDIENTE de aplicar en producción
--
-- Pedido de juan: las empresas que dejan de pagar, bajan de calificación,
-- cierran, quiebran o son intervenidas tienen que verse en gris y en una
-- sección aparte pero integrada. No se borran: quedan como registro.
--
--   * market_alertas   → un registro por hecho (impago, baja de calificación,
--                        intervención, quiebra, etc.), con fecha y fuente.
--   * situacion        → columna nueva en grupos, empresas e independientes.
--                        Vacía = normal. Con valor = se dibuja en gris.
--   * v_registros_sin_verificar → ahora marca lo de más de 3 meses (antes 6),
--                        porque juan quiere datos de no más de 3 meses.
--   * Los cargos de dirección y gerencia de ueno bank pasan a historial
--     (actual = false): el BCP intervino el banco el 03/11/2026.
--
-- Una sola pegada en el SQL Editor. Se puede correr más de una vez.
-- Requiere: 20261217224825_fuentes_cifras_personas.sql (ya aplicado).
-- Conviene correr antes 20261218130000_personas_bolsa_bcp.sql (si no, el
-- paso de ueno bank simplemente no encuentra cargos para pasar a historial).
-- =========================================================================

begin;

-- ------------------------------------------------------------ situacion
alter table market_groups            add column if not exists situacion text;
alter table market_companies         add column if not exists situacion text;
alter table market_independent_items add column if not exists situacion text;

do $$
declare t text;
begin
  foreach t in array array['market_groups','market_companies','market_independent_items'] loop
    if not exists (select 1 from pg_constraint where conname = t || '_situacion_chk') then
      execute format(
        'alter table %I add constraint %I check (situacion is null or situacion in '
        '(''en_alerta'',''en_default'',''en_convocatoria'',''intervenida'',''en_quiebra'',''cerrada''))',
        t, t || '_situacion_chk');
    end if;
  end loop;
end $$;

comment on column market_companies.situacion is
  'Vacío = normal. en_alerta (bajó de calificación) · en_default (dejó de pagar) · en_convocatoria (convocatoria de acreedores) · intervenida (por el BCP) · en_quiebra · cerrada. Detalle en market_alertas.';

-- ------------------------------------------------------------ market_alertas
create table if not exists market_alertas (
  id                  bigint generated always as identity primary key,
  tipo                text not null check (tipo in
                        ('impago','baja_calificacion','suspension','convocatoria_acreedores',
                         'reestructuracion','intervencion','quiebra','cierre','otro')),
  fecha               date not null,   -- fecha del hecho; si la fuente no la da exacta, la de la publicación
  group_id            bigint references market_groups(id) on delete set null,
  company_id          bigint references market_companies(id) on delete set null,
  independent_item_id bigint references market_independent_items(id) on delete set null,
  empresa_texto       text,            -- empresa que no está en el mapa (ej. emisoras de bonos)
  titulo              text not null,
  detalle             text,
  calificacion_antes  text,
  calificacion_despues text,
  fuente              text not null,
  fuente_url          text not null,
  fuente_2            text,            -- segunda fuente, para contrastar
  fuente_url_2        text,
  verificado_at       date,
  created_at          timestamptz not null default now(),
  constraint market_alertas_entidad_chk check (
    group_id is not null or company_id is not null
    or independent_item_id is not null or empresa_texto is not null)
);
alter table market_alertas add column if not exists fuente_2 text;
alter table market_alertas add column if not exists fuente_url_2 text;
create unique index if not exists uq_market_alertas_hecho
  on market_alertas (tipo, fecha, coalesce(empresa_texto, ''), coalesce(company_id, 0), coalesce(group_id, 0), titulo);
create index if not exists idx_market_alertas_fecha on market_alertas (fecha desc);

alter table market_alertas enable row level security;
drop policy if exists "public read" on market_alertas;
create policy "public read" on market_alertas for select using (true);
grant select on market_alertas to anon, authenticated;

-- ------------------------------------------------------------ 3 meses, no 6
create or replace view v_registros_sin_verificar with (security_invoker = true) as
select 'group'::text as entity_type, id, name as nombre, fuente, verificado_at
  from market_groups
 where fuente is null or verificado_at is null or verificado_at < current_date - 90
union all
select 'company', id, nombre, fuente, verificado_at
  from market_companies
 where fuente is null or verificado_at is null or verificado_at < current_date - 90
union all
select 'independent_item', id, nombre, fuente, verificado_at
  from market_independent_items
 where fuente is null or verificado_at is null or verificado_at < current_date - 90
union all
select 'person', id, nombre, fuente, verificado_at
  from market_people
 where fuente is null or verificado_at is null or verificado_at < current_date - 90;
grant select on v_registros_sin_verificar to anon, authenticated;

-- ------------------------------------------------------------ hechos (con fuente)
-- Cada hecho con al menos una fuente; cuando hubo, una segunda para contrastar.
with g as (select id from market_groups where name = 'Grupo Vázquez'),
     ueno as (select c.id from market_companies c join g on c.group_id = g.id where c.nombre = 'ueno bank'),
     itti as (select c.id from market_companies c join g on c.group_id = g.id where c.nombre ilike 'Itti%'),
     src(tipo, fecha, grupo, empresa, empresa_texto, titulo, detalle, antes, despues, fuente, fuente_url, fuente_2, fuente_url_2) as (values
  ('intervencion', date '2026-11-03', false, 'ueno', null,
   'El BCP intervino ueno bank',
   'El Banco Central anunció el inicio del procedimiento de resolución de ueno bank. El colapso del banco cortó el financiamiento del grupo y buena parte de los ingresos de Itti (ueno le daba el 59%).',
   null, null,
   'EFE (en El Heraldo), 15/12/2026', 'https://www.elheraldo.co/mundo/2026/12/15/caso-ueno-bank-el-grupo-vazquez-reconoce-su-insolvencia-ante-la-justicia-paraguaya/', 'ABC Color, 07/12/2026', 'https://www.abc.com.py/economia/2026/12/07/caso-ueno-grupo-vazquez-registra-impagos-de-bonos-y-advierten-sobre-riesgo-de-pagos-preferenciales/'),
  ('baja_calificacion', date '2026-11-03', true, null, null,
   'Grupo Vázquez baja de A+py a Cpy',
   'FIX SCR bajó la calificación del emisor de A+py a Cpy y la de todos sus programas de bonos a pyC.',
   'A+py', 'Cpy',
   'ABC Color, 07/12/2026', 'https://www.abc.com.py/economia/2026/12/07/caso-ueno-grupo-vazquez-registra-impagos-de-bonos-y-advierten-sobre-riesgo-de-pagos-preferenciales/', null, null),
  ('baja_calificacion', date '2026-11-03', false, 'itti', null,
   'Itti baja de A+py a Cpy',
   'FIX SCR bajó la calificación del emisor de A+py a Cpy y la de sus programas de bonos de pyA+ a pyC. Advirtió que puede caer a Dpy si no paga su próximo vencimiento.',
   'A+py', 'Cpy',
   'ABC Color, 07/12/2026', 'https://www.abc.com.py/economia/2026/12/07/caso-ueno-grupo-vazquez-registra-impagos-de-bonos-y-advierten-sobre-riesgo-de-pagos-preferenciales/', null, null),
  ('impago', date '2026-11-23', true, null, null,
   'Grupo Vázquez no paga intereses de sus bonos',
   'Tres pagos de intereses impagos en noviembre de 2026 (9, 10 y 23 de noviembre): G. 149.589.040 y US$ 12.315,27 en total, de los programas USD3 y G4.',
   null, null,
   'ABC Color, 07/12/2026', 'https://www.abc.com.py/economia/2026/12/07/caso-ueno-grupo-vazquez-registra-impagos-de-bonos-y-advierten-sobre-riesgo-de-pagos-preferenciales/', null, null),
  ('quiebra', date '2026-12-15', true, null, null,
   'Grupo Vázquez reconoce su insolvencia ante la justicia',
   'Dentro del pedido de quiebra presentado por acreedores, retiró su oposición y propuso una liquidación ordenada de sus bienes.',
   null, null,
   'Infobae, 15/12/2026', 'https://www.infobae.com/america/america-latina/2026/12/15/crisis-por-el-ueno-bank-el-grupo-vazquez-reconocio-su-insolvencia/', 'EFE (en El Heraldo), 15/12/2026', 'https://www.elheraldo.co/mundo/2026/12/15/caso-ueno-bank-el-grupo-vazquez-reconoce-su-insolvencia-ante-la-justicia-paraguaya/'),
  ('impago', date '2026-11-13', false, null, 'Frigorífico Concepción S.A.',
   'Frigorífico Concepción no paga intereses de sus bonos y cae a Dpy',
   'No pagó los intereses de bonos que vencían en octubre de 2026. FIX bajó al emisor de Cpy a Dpy y a sus programas de pyC a pyD. En junio de 2026 ya había dejado de pagar US$ 16 millones a un grupo de bancos liderado por Bank of America. Su deuda financiera era de US$ 815 millones a junio.',
   'Cpy', 'Dpy',
   '5Días, 17/11/2026', 'https://5dias.com.py/article/frigorfico-concepcin-cae-en-categora-de-incumplimiento-por-impago-de-sus-bonos', 'Perspectivas, 20/11/2026', 'https://perspectivas.com.py/noticias/empresas-descalifican-para-operar-en-el-mercado-bursatil-paraguayo'),
  ('reestructuracion', date '2026-11-18', false, null, 'Frigorífico Concepción S.A.',
   'Los tenedores de bonos aprueban reestructurar la deuda de Frigorífico Concepción',
   'Sin quita de capital: pueden pasar a acciones preferidas o mantener los bonos con 24 meses de gracia. Falta la aprobación de la Superintendencia de Valores.',
   null, null,
   'Perspectivas, 20/11/2026', 'https://perspectivas.com.py/noticias/empresas-descalifican-para-operar-en-el-mercado-bursatil-paraguayo', null, null),
  ('convocatoria_acreedores', date '2026-08-18', false, null, 'CIDESA (Consultora Integral para el Desarrollo Empresarial S.A.)',
   'CIDESA pide convocatoria de acreedores',
   'Presentada ante un Juzgado Civil y Comercial de Asunción. Su programa de bonos G1 es de G. 22.000 millones.',
   null, null,
   'Revista Plus, 19/11/2026', 'https://revistaplus.com.py/2026/11/19/cidesa-cae-a-calificacion-pyd-tras-incumplir-pagos-de-bonos-por-g-22-000-millones/', 'Perspectivas, 20/11/2026', 'https://perspectivas.com.py/noticias/empresas-descalifican-para-operar-en-el-mercado-bursatil-paraguayo'),
  ('baja_calificacion', date '2026-11-17', false, null, 'CIDESA (Consultora Integral para el Desarrollo Empresarial S.A.)',
   'CIDESA cae a pyD por no pagar sus bonos',
   'Solventa & Riskmétrica bajó su programa G1 de pyC a pyD: no pagó los intereses de las cinco series.',
   'pyC', 'pyD',
   'Revista Plus, 19/11/2026', 'https://revistaplus.com.py/2026/11/19/cidesa-cae-a-calificacion-pyd-tras-incumplir-pagos-de-bonos-por-g-22-000-millones/', 'Perspectivas, 20/11/2026', 'https://perspectivas.com.py/noticias/empresas-descalifican-para-operar-en-el-mercado-bursatil-paraguayo'),
  ('impago', date '2026-10-22', false, null, 'Asia Parts S.A.',
   'Asia Parts en default y suspendida por la Superintendencia de Valores',
   'Su último balance publicado es el de 2023 (presentado en julio de 2024). Está suspendida por no presentar información a tiempo.',
   null, null,
   'Prensa Mercosur, 22/10/2026', 'https://prensamercosur.org/2026/10/22/cuatro-impagos-en-dos-anos-que-dicen-los-datos-sobre-la-seguridad-del-inversor-en-la-bolsa-paraguaya/', null, null),
  ('impago', date '2026-03-26', false, null, 'Sanitarios Matersan S.A.',
   'Matersan paga sus bonos con 33 días de atraso',
   'Segundo pago atrasado (el primero fue el 24/07/2024). Tiene suspensiones de la Superintendencia de Valores desde 2024 y no publica balance desde 2022.',
   null, null,
   'Prensa Mercosur, 22/10/2026', 'https://prensamercosur.org/2026/10/22/cuatro-impagos-en-dos-anos-que-dicen-los-datos-sobre-la-seguridad-del-inversor-en-la-bolsa-paraguaya/', null, null)
)
insert into market_alertas (tipo, fecha, group_id, company_id, empresa_texto, titulo, detalle,
                            calificacion_antes, calificacion_despues, fuente, fuente_url, fuente_2, fuente_url_2, verificado_at)
select s.tipo, s.fecha,
       case when s.grupo then (select id from g) end,
       case s.empresa when 'ueno' then (select id from ueno) when 'itti' then (select id from itti) end,
       s.empresa_texto, s.titulo, s.detalle, s.antes, s.despues, s.fuente, s.fuente_url, s.fuente_2, s.fuente_url_2, date '2026-12-19'
  from src s
on conflict do nothing;

-- ------------------------------------------------------------ corrección: Atlas ya no se fusiona
-- Atlas y Familiar cancelaron la fusión el 02/12/2025 (La Política Online).
update market_companies
   set nombre = 'Banco Atlas',
       fuente = 'La Política Online, 02/12/2025 (fusión con Banco Familiar cancelada)',
       fuente_url = 'https://www.lapoliticaonline.com/paraguay/economia-py/atlas-y-familiar-cancelan-fusion-y-culpan-a-juez-del-proceso-por-core-bancario-6274/',
       verificado_at = date '2025-12-02'
 where nombre = 'Banco Atlas (en fusión con Familiar)'
   and group_id = (select id from market_groups where name = 'Grupo Azeta (Zuccolillo)');

-- ------------------------------------------------------------ situación actual
update market_groups    set situacion = 'en_quiebra' where name = 'Grupo Vázquez';
update market_companies set situacion = 'intervenida'
 where nombre = 'ueno bank' and group_id = (select id from market_groups where name = 'Grupo Vázquez');
update market_companies set situacion = 'en_alerta'
 where nombre ilike 'Itti%' and group_id = (select id from market_groups where name = 'Grupo Vázquez');

-- ------------------------------------------------------------ ueno bank: cargos a historial
update market_positions pos
   set actual = false,
       nota = concat_ws(' · ', nullif(pos.nota, ''),
              'Cargo anterior a la intervención del BCP del 03/11/2026; se guarda como historial')
  from market_companies c
 where pos.company_id = c.id
   and c.nombre = 'ueno bank'
   and pos.actual
   and pos.cargo_nivel in ('directorio','c_level','gerencia','jefatura');

commit;

-- ------------------------------------------------------------ verificación
-- Esperado: 11 alertas · 1 grupo y 2 empresas con situación · 0 cargos
-- actuales de dirección o gerencia en ueno bank.
select (select count(*) from market_alertas)                                     as alertas,
       (select count(*) from market_groups where situacion is not null)           as grupos_en_problemas,
       (select count(*) from market_companies where situacion is not null)        as empresas_en_problemas,
       (select count(*) from market_alertas a where a.empresa_texto is null
           and a.group_id is null and a.company_id is null)                       as alertas_sin_empresa,
       (select count(*) from market_positions p join market_companies c on c.id = p.company_id
         where c.nombre = 'ueno bank' and p.actual
           and p.cargo_nivel in ('directorio','c_level','gerencia','jefatura'))    as cargos_ueno_actuales;
