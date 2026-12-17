-- =========================================================================
-- Cerrar el acceso público de escritura (2026-12-17)
--
-- Problema: la anon key está en el HTML público (y el repo es público), así
-- que cualquiera podía:
--   1. Editar o borrar cualquier propuesta (policies "public update/delete
--      proposals" con using (true)), incluso marcarlas como "aprobado".
--   2. Insertar propuestas ya marcadas como "aprobado" o con textos enormes.
--   3. Editar market_groups a través de la vista v_group_alerts: es una vista
--      simple (auto-actualizable), corre con permisos de su dueño (que se salta
--      RLS) y Supabase le da ALL a anon por defecto.
--
-- Qué queda después de esto:
--   - El mapa sigue igual: solo hace SELECT sobre las tablas market_* (no se
--     toca ninguna policy de lectura).
--   - El cron/copiloto puede seguir INSERTANDO propuestas, pero solo como
--     "pendiente" y con textos de tamaño razonable.
--   - Nadie con la anon key puede editar ni borrar propuestas. Aprobar,
--     rechazar o limpiar se hace desde el Table Editor / SQL Editor de
--     Supabase (usan el rol postgres, que no pasa por RLS).
--   - Las vistas y la función de IA quedan de solo lectura.
--
-- Ejecutar completo en el SQL Editor de Supabase. Es idempotente.
-- =========================================================================

begin;

-- 1. Propuestas: fuera update/delete públicos --------------------------------
drop policy if exists "public update proposals" on market_update_proposals;
drop policy if exists "public update proposals" on product_improvement_proposals;
drop policy if exists "public delete proposals" on market_update_proposals;
drop policy if exists "public delete proposals" on product_improvement_proposals;

revoke update, delete, truncate, references, trigger
  on market_update_proposals, product_improvement_proposals
  from anon, authenticated;

-- 2. Propuestas: insert solo como 'pendiente' ---------------------------------
drop policy if exists "public insert proposals" on market_update_proposals;
drop policy if exists "public insert proposals" on product_improvement_proposals;
drop policy if exists "public insert pending proposals" on market_update_proposals;
drop policy if exists "public insert pending proposals" on product_improvement_proposals;

create policy "public insert pending proposals" on market_update_proposals
  for insert to anon, authenticated
  with check (status = 'pendiente');
create policy "public insert pending proposals" on product_improvement_proposals
  for insert to anon, authenticated
  with check (status = 'pendiente');

-- Que el cliente no pueda fijar id ni created_at: solo las columnas de contenido.
revoke insert on market_update_proposals, product_improvement_proposals from anon, authenticated;
grant insert (entity_type, entity_ref, campo, valor_actual, valor_propuesto, motivo, fuente, status)
  on market_update_proposals to anon, authenticated;
grant insert (categoria, descripcion, justificacion, esfuerzo_estimado, status)
  on product_improvement_proposals to anon, authenticated;

-- Límites de tamaño contra spam. "not valid" = no revisa filas viejas,
-- solo las nuevas (así no falla si ya hay alguna fila larga).
alter table market_update_proposals drop constraint if exists mup_text_lengths;
alter table market_update_proposals add constraint mup_text_lengths check (
  length(entity_ref) <= 300 and length(campo) <= 100
  and coalesce(length(valor_actual), 0) <= 4000 and length(valor_propuesto) <= 4000
  and length(motivo) <= 4000 and length(fuente) <= 2000
) not valid;

alter table product_improvement_proposals drop constraint if exists pip_text_lengths;
alter table product_improvement_proposals add constraint pip_text_lengths check (
  length(descripcion) <= 4000 and length(justificacion) <= 4000
  and coalesce(length(esfuerzo_estimado), 0) <= 200
) not valid;

-- 3. Vistas: solo lectura y respetando RLS de las tablas base -----------------
alter view v_all_companies set (security_invoker = true);
alter view v_group_alerts set (security_invoker = true);

revoke insert, update, delete, truncate, references, trigger
  on v_all_companies, v_group_alerts
  from anon, authenticated;
grant select on v_all_companies, v_group_alerts to anon, authenticated;

-- 4. Tablas del mapa: defensa extra, sin permisos de escritura ----------------
-- (RLS ya las bloquea porque solo tienen policy de select; esto cierra
-- también el permiso de base que Supabase da por defecto.)
revoke insert, update, delete, truncate, references, trigger
  on market_groups, market_companies, market_independent_sections,
     market_independent_items, market_share, market_scale
  from anon, authenticated;

commit;

-- =========================================================================
-- Verificación (correr después; como postgres en el SQL Editor):
--
-- select tablename, policyname, cmd, roles, with_check
-- from pg_policies
-- where tablename in ('market_update_proposals','product_improvement_proposals');
--   -> solo "public read" (SELECT) y "public insert pending proposals" (INSERT)
--
-- select table_name, privilege_type from information_schema.role_table_grants
-- where grantee = 'anon' and table_name like 'market%' or grantee = 'anon' and table_name like 'v_%'
-- order by 1, 2;
--   -> solo SELECT (y nada de UPDATE/DELETE)
--
-- Prueba rápida del mapa: abrir el HTML y confirmar que carga los 18 grupos.
-- =========================================================================

-- =========================================================================
-- Vuelta atrás (solo si algo se rompe): volver a correr
-- supabase_proposals_insert_grant.sql y supabase_proposals_update_delete_grant.sql
-- después de borrar las policies "public insert pending proposals".
-- =========================================================================
