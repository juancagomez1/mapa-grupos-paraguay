-- Flag curado de M&A reciente por grupo (reemplaza el conteo por palabras sueltas
-- en nota_rrhh, que sobrecontaba: p.ej. Bogarín por "comprador" de 2020 sin confirmar
-- y Ortega por "integración operativa" de un JV de 2021).
-- Criterio: adquisición, fusión o compra de participación documentada en prensa, 2023 en adelante.

alter table market_groups add column if not exists ma_reciente boolean not null default false;

update market_groups set ma_reciente = true where name in (
  $txt$Grupo Azeta (Zuccolillo)$txt$,  -- compró Biggie, Sueñolar, Canal PRO
  $txt$Grupo Vierci (A.J. Vierci)$txt$, -- 44% Banco GNB (2023), fusión BDP-CCU (2024)
  $txt$Grupo Harrison$txt$,             -- compró Grupo Migone (2024), Asepasa, Solbet
  $txt$Grupo Alkan (Hoeckle)$txt$,      -- recompra del 40% a Gunvor (2023)
  $txt$Grupo Cogorno$txt$,              -- compra de Río Seguros (2025)
  $txt$Grupo Vázquez$txt$               -- ueno absorbió Visión Banco (2024)
);

-- Verificación: debe devolver 6 filas
select name from market_groups where ma_reciente order by sort_order;
