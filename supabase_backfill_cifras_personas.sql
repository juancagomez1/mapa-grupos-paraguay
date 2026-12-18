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
