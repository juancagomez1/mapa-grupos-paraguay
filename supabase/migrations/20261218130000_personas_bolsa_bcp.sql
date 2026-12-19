-- =========================================================================
-- Personas y cargos desde documentos oficiales de la Bolsa / Banco Central
-- (prospectos, informes de gobierno corporativo, nóminas de accionistas y
-- fichas de emisores del BCP). Una sola pegada en el SQL Editor de Supabase.
--
-- Reglas:
--   * Nada inventado: cada fila sale de un documento con link (fuente_url).
--   * verificado_at = fecha del documento fuente (o de la consulta, si la
--     fuente es una ficha web en vivo). Así la vista v_registros_sin_verificar
--     marca sola lo que tiene más de 6 meses y hay que volver a revisar.
--   * Si la persona ya está en el mapa con un nombre más corto (ej. "Antonio
--     J. Vierci"), el cargo se agrega a esa misma persona; no se duplica.
--   * Se puede correr más de una vez: no duplica personas ni cargos.
--   * Sin tablas temporales (el editor de Supabase las pierde entre sentencias).
--
-- Requiere: 20261217224825_fuentes_cifras_personas.sql (ya aplicado).
-- Estado: FALTA APLICAR en producción.
-- =========================================================================

do $$
declare
  r          record;
  v_person   bigint;
  v_group    bigint;
  v_company  bigint;
  v_matches  int;
  v_fuente_ref text;
begin
  if to_regclass('market_people') is null or to_regclass('market_positions') is null then
    raise exception 'Falta aplicar primero 20261217224825_fuentes_cifras_personas.sql';
  end if;

  for r in
    select * from (values
    -- (nombre según fuente, nombre ya existente en el mapa o null, familia propietaria,
    --  cargo, nivel, grupo, empresa (patrón), nota, fuente, fuente_url, fecha del documento)

    -- ---------------------------------------------------------------- ueno bank
    -- Directorio al 31/12/2024 — Informe Anual de Gobierno Corporativo 2024 (aprobado 23/06/2025)
    ($t$Juan Manuel Gustale Cardoni$t$, null, false, $t$Presidente del Directorio (independiente)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Federico Miguel Vázquez Villasanti$t$, $t$Miguel Vázquez Villasanti$t$, true, $t$Vicepresidente 1° del Directorio (patrimonial)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Alejandro Gómez Abente$t$, null, false, $t$Director Titular (independiente)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Diana Leticia Mongelós González$t$, null, false, $t$Directora Titular (independiente)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Mariana Torres Rubiani$t$, null, false, $t$Directora Titular (independiente)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Diego Duarte Schussmuller$t$, null, false, $t$Director Titular (independiente)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Carolina Galeano de Bestard$t$, null, false, $t$Directora Suplente (independiente)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Guillermo Vázquez Muniagurria$t$, null, true, $t$Director Suplente$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Eduardo Javier Gross Brown Costa$t$, null, false, $t$Director Suplente (independiente)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Silvia Rosa Susana Murto de Méndez$t$, null, false, $t$Directora Suplente (independiente)$t$, 'directorio', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    -- Plana ejecutiva al 31/12/2024 (solo cargos que coinciden con el prospecto de jun. 2024)
    ($t$Luis Aníbal Linares Bernal$t$, null, false, $t$Gerente General$t$, 'c_level', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Néstor Fidel Benítez Almada$t$, null, false, $t$Gerente de Operaciones y Procesos Centralizados$t$, 'gerencia', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Víctor Javier Morel Miranda$t$, null, false, $t$Gerente de Operaciones Transaccional$t$, 'gerencia', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Waldo Emilio Roberto$t$, null, false, $t$Gerente de Auditoría Interna y Control Interno$t$, 'gerencia', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$José María Franco Burgos$t$, null, false, $t$Gerente de TI$t$, 'gerencia', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Letizia Carolina Vargas Ayala$t$, null, false, $t$Gerente de Experiencia de Clientes Digitales$t$, 'gerencia', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Luis Ricardo Rodríguez Duarte$t$, null, false, $t$Subgerente de Seguridad de la Información$t$, 'jefatura', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),
    ($t$Sonia Elizabeth Jara Román$t$, null, false, $t$Gerente de Negocios Fiduciarios$t$, 'gerencia', $t$Grupo Vázquez$t$, $t$ueno bank$t$, null,
     $t$ueno bank — Informe Anual de Gobierno Corporativo 2024$t$, $t$https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf$t$, date '2025-06-23'),

    -- Accionistas de Grupo Vázquez S.A.E. (dueño del 89,76% de ueno bank) — prospecto jun. 2024, datos al 31/03/2024
    ($t$Federico Miguel Vázquez Villasanti$t$, $t$Miguel Vázquez Villasanti$t$, true, $t$Accionista de Grupo Vázquez S.A.E. (76,03% del capital, 94,03% de los votos)$t$, 'accionista', $t$Grupo Vázquez$t$, null, null,
     $t$ueno bank — Prospecto Programa de Emisión Global G2 (jun. 2024)$t$, $t$https://ueno.com.py/wp-content/uploads/2024/11/Programa-de-Emision-Global-de-Bonos-Financieros-G2.pdf$t$, date '2024-06-06'),
    ($t$Guillermo Vázquez Muniagurria$t$, null, true, $t$Accionista de Grupo Vázquez S.A.E. (5,99%)$t$, 'accionista', $t$Grupo Vázquez$t$, null, null,
     $t$ueno bank — Prospecto Programa de Emisión Global G2 (jun. 2024)$t$, $t$https://ueno.com.py/wp-content/uploads/2024/11/Programa-de-Emision-Global-de-Bonos-Financieros-G2.pdf$t$, date '2024-06-06'),
    ($t$Adriana Vázquez Muniagurria$t$, null, true, $t$Accionista de Grupo Vázquez S.A.E. (5,99%)$t$, 'accionista', $t$Grupo Vázquez$t$, null, null,
     $t$ueno bank — Prospecto Programa de Emisión Global G2 (jun. 2024)$t$, $t$https://ueno.com.py/wp-content/uploads/2024/11/Programa-de-Emision-Global-de-Bonos-Financieros-G2.pdf$t$, date '2024-06-06'),
    ($t$Verónica Vázquez Muniagurria$t$, null, true, $t$Accionista de Grupo Vázquez S.A.E. (5,99%)$t$, 'accionista', $t$Grupo Vázquez$t$, null, null,
     $t$ueno bank — Prospecto Programa de Emisión Global G2 (jun. 2024)$t$, $t$https://ueno.com.py/wp-content/uploads/2024/11/Programa-de-Emision-Global-de-Bonos-Financieros-G2.pdf$t$, date '2024-06-06'),
    ($t$Rebeca Elizabeth Villasanti Farinha$t$, null, true, $t$Accionista de Grupo Vázquez S.A.E. (5,99%)$t$, 'accionista', $t$Grupo Vázquez$t$, null, $t$Apellido escrito "Fariha" en el prospecto 2024 y "Farinha" en la nómina de accionistas de dic. 2025$t$,
     $t$ueno bank — Prospecto Programa de Emisión Global G2 (jun. 2024)$t$, $t$https://ueno.com.py/wp-content/uploads/2024/11/Programa-de-Emision-Global-de-Bonos-Financieros-G2.pdf$t$, date '2024-06-06'),

    -- ---------------------------------------------------------------- Banco Atlas (Grupo Azeta)
    -- Informe de Gobierno Corporativo 2025 (aprobado por el Directorio el 09/06/2026). Directorio nombrado el 18/03/2025.
    ($t$Miguel Angel Zaldivar Silvera$t$, null, false, $t$Presidente del Directorio$t$, 'directorio', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Santiago Llano Cavina$t$, null, false, $t$Vicepresidente Primero del Directorio$t$, 'directorio', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Jorge Mendelzon Libster$t$, null, false, $t$Vicepresidente Segundo del Directorio$t$, 'directorio', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Juan Carlos Maria Martin Colman$t$, null, false, $t$Director Titular$t$, 'directorio', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Jorge Enrique Vera Trinidad$t$, null, false, $t$Director Titular$t$, 'directorio', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Eduardo Monteiro Gomes$t$, null, false, $t$Director Titular$t$, 'directorio', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Maria E. Gonzalez de Rodriguez$t$, null, false, $t$Directora Titular$t$, 'directorio', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Hernando Lesme Romero$t$, null, false, $t$Gerente General$t$, 'c_level', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Eduardo Añazco Barudi$t$, null, false, $t$Gerente Comercial Empresas$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Ariadna Yasmín María Lombardo Fischer$t$, null, false, $t$Gerente Comercial Personas$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Diego Enrique Fleitas Villamayor$t$, null, false, $t$Gerente de Tecnología$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Victor Manuel Sosa Martinez$t$, null, false, $t$Gerente de Operaciones$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Mirtha Estela Gill Galvan$t$, null, false, $t$Gerente de Desarrollo Organizacional$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$David Pachioni Faraco$t$, null, false, $t$Oficial de Cumplimiento$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Jorge Antonio Ortega Benitez$t$, null, false, $t$Gerente de Auditoría Interna$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Felipe Martin Brun$t$, null, false, $t$Gerente de Servicios Digitales$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Maria Veronica Fariña Martinez$t$, null, false, $t$Gerente de Banca Empresas$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),
    ($t$Sonia Rios de Coronel$t$, null, false, $t$Gerente de Administración y Contabilidad$t$, 'gerencia', $t$Grupo Azeta (Zuccolillo)$t$, $t$Banco Atlas%$t$, null,
     $t$Banco Atlas — Informe de Gobierno Corporativo 2025$t$, $t$https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf$t$, date '2026-06-09'),

    -- ---------------------------------------------------------------- Banco GNB (Grupo Vierci, 44%)
    -- Nómina de accionistas al 03/11/2025: FVD Paraguay S.A. tiene el 44% del banco.
    ($t$Antonio Juan Vierci Mendoza$t$, $t$Antonio J. Vierci$t$, true, $t$Accionista indirecto vía FVD Paraguay S.A. (42,40% de FVD, que tiene el 44% del banco)$t$, 'accionista', $t$Grupo Vierci (A.J. Vierci)$t$, $t$Banco GNB%$t$, null,
     $t$Banco GNB Paraguay — Nómina de Accionistas (03/11/2025)$t$, $t$https://www.bancognb.com.py/public/media/nomina_accionistas/GNB-NominadeAccionistas-03-11-2025.pdf$t$, date '2025-11-03'),
    ($t$Ana María Yakisich de Vierci$t$, null, true, $t$Accionista indirecta vía FVD Paraguay S.A. (41,60% de FVD, que tiene el 44% del banco)$t$, 'accionista', $t$Grupo Vierci (A.J. Vierci)$t$, $t$Banco GNB%$t$, null,
     $t$Banco GNB Paraguay — Nómina de Accionistas (03/11/2025)$t$, $t$https://www.bancognb.com.py/public/media/nomina_accionistas/GNB-NominadeAccionistas-03-11-2025.pdf$t$, date '2025-11-03'),

    -- Gerencia y directorio (La Nación, 13/03/2026)
    ($t$Lilian Villalba$t$, null, false, $t$Gerente General$t$, 'c_level', $t$Grupo Vierci (A.J. Vierci)$t$, $t$Banco GNB%$t$, $t$Antes Gerente de Desarrollo de Negocios e Innovación del mismo banco; pasó por Citibank y HSBC.$t$,
     $t$La Nación, 13/03/2026$t$, $t$https://www.lanacion.com.py/negocios_edicion_impresa/2026/03/13/banco-gnb-paraguay-presento-a-su-nueva-gerente-general/$t$, date '2026-03-13'),
    ($t$Osvaldo Serafini$t$, null, false, $t$Vicepresidente del Directorio$t$, 'directorio', $t$Grupo Vierci (A.J. Vierci)$t$, $t$Banco GNB%$t$, null,
     $t$La Nación, 13/03/2026$t$, $t$https://www.lanacion.com.py/negocios_edicion_impresa/2026/03/13/banco-gnb-paraguay-presento-a-su-nueva-gerente-general/$t$, date '2026-03-13'),

    -- ---------------------------------------------------------------- Banco Basa (Grupo Cartes)
    ($t$Fernando Paciello$t$, null, false, $t$Gerente General$t$, 'c_level', $t$Grupo Cartes / Cartes Montaña$t$, $t$Banco Basa%$t$, null,
     $t$InfoNegocios, 24/11/2026$t$, $t$https://infonegocios.com.py/y-ademas/banco-basa-enfoca-su-nueva-estrategia-en-el-apoyo-a-empresas-impulsoras-del-crecimiento-economico-y-la-generacion-de-empleo$t$, date '2026-11-24'),
    ($t$Germán Rojas$t$, null, false, $t$Presidente del Directorio$t$, 'directorio', $t$Grupo Cartes / Cartes Montaña$t$, $t$Banco Basa%$t$, null,
     $t$La Nación, 11/06/2026 (presentación de la Memoria de Sostenibilidad 2025)$t$, $t$https://www.lanacion.com.py/negocios/2026/06/10/banco-basa-presenta-su-memoria-de-sostenibilidad-con-foco-en-la-digitalizacion-y-las-mipymes/$t$, date '2026-06-11'),
    ($t$Claudio Laterza$t$, null, false, $t$Gerente General$t$, 'c_level', $t$Grupo Cartes / Cartes Montaña$t$, $t$Banco Basa%$t$, $t$Gerente General desde ago. 2023 (antes Gerente de Desarrollo de Negocios, Procesos y Productos). En nov. 2026 el Gerente General ya es Fernando Paciello: se guarda como historial.$t$,
     $t$InfoNegocios, 08/08/2023$t$, $t$https://infonegocios.com.py/y-ademas/claudio-laterza-basa-casi-triplico-sus-clientes-nos-da-la-pauta-de-que-estamos-en-el-camino-correcto$t$, date '2023-08-08'),

    -- ---------------------------------------------------------------- Cementos Concepción (CECON, Grupo Cartes)
    -- Ficha del emisor en la web del BCP (consultada el 18/12/2026)
    ($t$Sofía Cartes Montaña$t$, null, true, $t$Presidenta$t$, 'directorio', $t$Grupo Cartes / Cartes Montaña$t$, $t$Cementos Concepción%$t$, null,
     $t$BCP — Ficha de emisor CECON S.A.E. (consultada 18/12/2026)$t$, $t$https://www.bcp.gov.py/web/institucional/emisores$t$, date '2026-12-18'),
    ($t$Marco Antonio Laterra Uliambre$t$, null, false, $t$Encargado ante el mercado de valores$t$, 'otro', $t$Grupo Cartes / Cartes Montaña$t$, $t$Cementos Concepción%$t$, null,
     $t$BCP — Ficha de emisor CECON S.A.E. (consultada 18/12/2026)$t$, $t$https://www.bcp.gov.py/web/institucional/emisores$t$, date '2026-12-18'),

    -- ---------------------------------------------------------------- INDEL S.A.E. (Grupo Riquelme)
    ($t$Jorge Riquelme Yanes$t$, $t$Jorge Riquelme$t$, true, $t$Presidente$t$, 'directorio', $t$Grupo Riquelme$t$, $t$Indel%$t$, null,
     $t$BCP — Ficha de emisor INDEL S.A.E. (consultada 18/12/2026)$t$, $t$https://www.bcp.gov.py/web/institucional/emisores$t$, date '2026-12-18'),
    ($t$Jorge Adrián Riquelme Boettner$t$, null, false, $t$Representante Legal$t$, 'representante_legal', $t$Grupo Riquelme$t$, $t$Indel%$t$, null,
     $t$BCP — Ficha de emisor INDEL S.A.E. (consultada 18/12/2026)$t$, $t$https://www.bcp.gov.py/web/institucional/emisores$t$, date '2026-12-18')

    ) as t(nombre, nombre_mapa, familia, cargo, nivel, grupo, empresa_like, nota, fuente, fuente_url, fecha)
  loop
    -- Grupo (obligatorio): si no existe, se frena todo y se avisa.
    select id into v_group from market_groups where name = r.grupo;
    if v_group is null then
      raise exception 'No existe el grupo "%" en market_groups', r.grupo;
    end if;

    -- Empresa (opcional): tiene que haber exactamente una que coincida.
    v_company := null;
    if r.empresa_like is not null then
      select count(*), min(id) into v_matches, v_company
        from market_companies where group_id = v_group and nombre ilike r.empresa_like;
      if v_matches <> 1 then
        v_company := null;   -- se guarda igual, con la empresa como texto (ver empresa_texto)
      end if;
    end if;

    -- Persona: reusar la que ya existe (por nombre del mapa o nombre completo).
    select id into v_person from market_people
     where lower(nombre) = lower(coalesce(r.nombre_mapa, r.nombre))
        or lower(nombre) = lower(r.nombre)
     order by (lower(nombre) = lower(coalesce(r.nombre_mapa, r.nombre))) desc
     limit 1;

    if v_person is null then
      insert into market_people (nombre, es_familia_propietaria, nota, fuente, fuente_url, verificado_at, verificado_por)
      values (r.nombre, r.familia, null, r.fuente, r.fuente_url, r.fecha, 'Claude (lectura del documento fuente)')
      returning id into v_person;
    else
      -- Persona ya existente: si estaba sin fuente, se le pone esta; y se anota el nombre completo.
      update market_people
         set fuente        = coalesce(fuente, r.fuente),
             fuente_url    = coalesce(fuente_url, r.fuente_url),
             verificado_at = greatest(coalesce(verificado_at, r.fecha), r.fecha),
             verificado_por = coalesce(verificado_por, 'Claude (lectura del documento fuente)'),
             nota = case
                      when r.nombre_mapa is null or lower(nombre) = lower(r.nombre) then nota
                      when coalesce(nota, '') ilike '%' || r.nombre || '%' then nota
                      else concat_ws(' · ', nota, 'Nombre completo según documentos oficiales: ' || r.nombre)
                    end
       where id = v_person;
    end if;

    -- Cargo: no duplicar (misma persona, mismo cargo, misma fuente).
    if not exists (
      select 1 from market_positions
       where person_id = v_person and cargo = r.cargo and fuente_url = r.fuente_url
    ) then
      insert into market_positions
        (person_id, cargo, cargo_nivel, group_id, company_id, empresa_texto, actual, nota, fuente, fuente_url, verificado_at)
      values
        (v_person, r.cargo, r.nivel,
         case when v_company is null then v_group end,
         v_company,
         case when v_company is null and r.empresa_like is not null
              then replace(r.empresa_like, '%', '') end,
         true, r.nota, r.fuente, r.fuente_url, r.fecha);
    end if;
  end loop;

  -- Claudio Laterza ya no es Gerente General de Basa (InfoNegocios, 24/11/2026): historial.
  update market_positions set actual = false
   where actual and fuente_url = 'https://infonegocios.com.py/y-ademas/claudio-laterza-basa-casi-triplico-sus-clientes-nos-da-la-pauta-de-que-estamos-en-el-camino-correcto';

  -- ------------------------------------------------------------ Escala: empleados
  -- Banco Basa: 452 colaboradores según su Memoria de Sostenibilidad 2025.
  if not exists (select 1 from market_scale where empresa = 'Banco Basa' and dato ilike '%452 colaboradores%') then
    insert into market_scale (rubro, grupo_label, empresa, dato, fuente, fuente_url, verificado_at, sort_order)
    values ('Banca', 'Grupo Cartes', 'Banco Basa',
            '452 colaboradores (Memoria de Sostenibilidad 2025)',
            'La Nación, 11/06/2026, citando la Memoria de Sostenibilidad 2025 de Banco Basa',
            'https://www.lanacion.com.py/negocios/2026/06/10/banco-basa-presenta-su-memoria-de-sostenibilidad-con-foco-en-la-digitalizacion-y-las-mipymes/',
            date '2026-06-11',
            (select coalesce(max(sort_order), 0) + 1 from market_scale));
  end if;
end $$;

-- =========================================================================
-- Verificación (es lo que se ve al terminar de correr): una fila por empresa.
-- Esperado en la primera corrida: ueno bank 18 · Grupo Vázquez (accionistas) 5
-- · Banco Atlas 18 · Banco GNB 4 · Banco Basa 3 · Cementos Concepción 2
-- · Indel 2. "sin_empresa_en_mapa" debería ser 0 en todas.
-- Total en la base tras la primera corrida (partiendo de 42 personas / 43 cargos):
-- 88 personas y 95 cargos. Si se corre de nuevo, los números no cambian.
-- =========================================================================
select coalesce(mc.nombre, mg.name || ' (a nivel grupo)') as empresa,
       count(*)                                           as cargos_cargados,
       count(*) filter (where pos.company_id is null and pos.empresa_texto is not null) as sin_empresa_en_mapa,
       min(pos.verificado_at)                             as documento_mas_viejo
  from market_positions pos
  left join market_companies mc on mc.id = pos.company_id
  left join market_groups mg    on mg.id = pos.group_id
 where pos.fuente_url in (
   'https://www.ueno.com.py/wp-content/uploads/2025/06/Informe-Anual-de-Gobierno-Corporativo-UENO-ejercicio-2024-VF.pdf',
   'https://ueno.com.py/wp-content/uploads/2024/11/Programa-de-Emision-Global-de-Bonos-Financieros-G2.pdf',
   'https://www.bancoatlas.com.py/web/Informe%20de%20Gobierno%20Corporativo%202025.pdf',
   'https://www.bancognb.com.py/public/media/nomina_accionistas/GNB-NominadeAccionistas-03-11-2025.pdf',
   'https://www.lanacion.com.py/negocios_edicion_impresa/2026/03/13/banco-gnb-paraguay-presento-a-su-nueva-gerente-general/',
   'https://infonegocios.com.py/y-ademas/banco-basa-enfoca-su-nueva-estrategia-en-el-apoyo-a-empresas-impulsoras-del-crecimiento-economico-y-la-generacion-de-empleo',
   'https://www.lanacion.com.py/negocios/2026/06/10/banco-basa-presenta-su-memoria-de-sostenibilidad-con-foco-en-la-digitalizacion-y-las-mipymes/',
   'https://infonegocios.com.py/y-ademas/claudio-laterza-basa-casi-triplico-sus-clientes-nos-da-la-pauta-de-que-estamos-en-el-camino-correcto',
   'https://www.bcp.gov.py/web/institucional/emisores')
 group by 1
 order by 1;
