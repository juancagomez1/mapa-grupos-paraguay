-- Marca qué grupos tuvieron compras, fusiones o adquisiciones (M&A) desde 2023.
-- Reemplaza el conteo por palabras sueltas en nota_rrhh, que contaba de más
-- (Bogarín por un "comprador" de 2020 sin confirmar, Ortega por la "integración" de un JV de 2021).
-- Se puede pegar entero en el SQL Editor de Supabase y correr de una vez. Correrlo dos veces no rompe nada.

alter table market_groups add column if not exists ma_reciente boolean not null default false;

update market_groups set ma_reciente = (
     name ilike '%Azeta%'      -- compró Biggie, Sueñolar, Canal PRO
  or name ilike '%Vierci%'     -- 44% Banco GNB (2023), fusión BDP-CCU (2024)
  or name ilike '%Harrison%'   -- compró Grupo Migone (2024), Asepasa, Solbet
  or name ilike '%Alkan%'      -- recompra del 40% a Gunvor (2023)
  or name ilike '%Cogorno%'    -- compra de Río Seguros (2025)
  or name ilike '%V_zquez%'    -- ueno absorbió Visión Banco (2024)
);

-- Verificación: la columna "grupos_con_ma" tiene que decir 6
select count(*) filter (where ma_reciente) as grupos_con_ma,
       string_agg(name, ' · ' order by sort_order) filter (where ma_reciente) as cuales
from market_groups;
