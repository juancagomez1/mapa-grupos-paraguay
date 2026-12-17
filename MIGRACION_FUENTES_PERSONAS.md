# Migración: fuentes, cifras numéricas y personas

Primera versión. **Todavía no se ejecutó en Supabase.**

## Qué hay

| Archivo | Qué hace |
|---|---|
| `supabase_migration_fuentes_cifras_personas.sql` | Cambia el esquema. No borra ni renombra nada. |
| `supabase_backfill_cifras_personas.sql` | Carga cifras y personas desde el texto que ya está en la base. |

Orden: correr primero la migración y después el backfill, en el SQL Editor de Supabase. Los dos son idempotentes, así que se pueden correr dos veces sin duplicar nada. Cada uno va dentro de una transacción: si algo falla, no queda nada a medias.

## Cambios de esquema

1. **Fuente y verificación en cada registro.** Se agregan `fuente`, `fuente_url`, `verificado_at` y `verificado_por` a `market_groups`, `market_companies` y `market_independent_items`. `market_share` y `market_scale` ya tenían `fuente`, así que solo reciben `fuente_url` y `verificado_at`.
2. **Cifras numéricas en `market_groups`:**
   - Empleados: `empleados_num`, `_precision` (exacto/aproximado/minimo), `_alcance` (grupo/parcial), `_anio`, `_fuente`.
   - Facturación: `facturacion_usd`, con las mismas columnas acompañantes.
   - Un check impide cargar un número sin decir qué tan preciso es y a qué parte del grupo cubre.
3. **Personas, en dos tablas:**
   - `market_people` guarda a la persona.
   - `market_positions` guarda cada cargo: `cargo`, `cargo_nivel`, y el vínculo a un grupo, una empresa, un independiente o una empresa en texto libre. También `actual`, `desde` y `hasta`.
   - Se usan dos tablas porque una persona puede tener varios cargos y cambiar de empresa. Ese historial es lo que sirve para hunting.
4. **Vistas:**
   - `v_people_positions`: persona, cargo, empresa, grupo y rubro resueltos en una sola fila. Es la base para armar ternas.
   - `v_registros_sin_verificar`: la cola de revisión semanal, con todo lo que no tiene fuente o lleva más de 180 días sin verificar.
5. **`market_update_proposals`:** ahora acepta propuestas sobre `person` y `position`.
6. **Seguridad:** RLS con solo lectura para la anon key, el mismo modelo que el resto. Las vistas nuevas usan `security_invoker`.

Ejemplo de consulta para una terna:
```sql
select nombre, cargo, empresa, grupo
from v_people_positions
where rubro ilike '%combust%' and actual and cargo_nivel in ('c_level','gerencia','directorio');
```

## Qué carga el backfill

**Cifras:** 10 grupos con empleados y 2 con facturación. Todo sale del texto actual.

| Grupo | Empleados | Facturación USD |
|---|---|---|
| Cartes / Cartes Montaña | ~6.300 (2024, IPS) | — |
| Vierci | ~18.600 (sin contar los +5.000 del fast food) | — |
| Garden | 1.300+ (PLUS, oct. 2025) | — |
| Harrison | — | ~500M (Forbes Paraguay) |
| Riquelme | ~3.000 | — |
| Pettengill | 2.000+ | — |
| Luminotecnia | ~740 | — |
| Alkan (Hoeckle) | 1.000+ **parcial** (solo AZPA) | 250M+ **parcial** (solo combustibles) |
| Toyotoshi | 1.000+ | — |
| Cogorno | 8.000+ | — |
| Vázquez | 5.500+ | — |

**Personas:** 42 personas y 43 cargos, sacados del campo `liderazgo` de los 18 grupos. 7 cargos quedan vinculados a una empresa concreta: ABC Color, Barcos & Rodados ×2, Fuelpar ×2, Envapar y TOSA.

## Supuestos que hay que revisar

1. **Facturación:** impuestos pagados (Azeta, Vierci), inversión (Zapag/Paracel), precio de compra (Ortega/Raízen) y "facturación diaria > US$1M" (Vázquez) **no** se convierten en facturación anual. Quedan en NULL y el texto sigue en `facturacion`.
2. **Cifras de una sola empresa** (Bogarín/Yguazú, Martín/Fuelpar): no se cargan como cifra del grupo porque el propio texto dice "no oficial".
3. **Vierci:** se carga 18.600, sin sumar los 5.000 del fast food. Si preferís el total, serían 23.600.
4. **Fuente de las personas:** dice "Texto de liderazgo del mapa (migrado; fuente original sin registrar)". `verificado_at` queda vacío en todo, porque migrar no es verificar.
5. **Alberto Martín:** se lo vincula como vicepresidente **de Fuelpar**. El texto no lo dice explícitamente.
6. **Stephanie Hoeckle:** "proyecto TOSA" se vincula al plan maestro Chaco'i y no a la zona franca Terminal Occidental.
7. **Cargo no especificado:** quien aparece en liderazgo sin cargo queda con nivel `accionista` si es de la familia, o `otro` si no lo es.
8. **Estado de las personas:** solo José R. Bogarín figura como `fallecido`, porque es el único que el texto marca así. Hay que verificar a los fundadores históricos (por ejemplo Aldo Zuccolillo).
9. **Datos públicos:** personas y cargos quedan legibles con la anon key, igual que hoy el texto de liderazgo. **Las notas privadas del reclutador** (evaluaciones, salario, contacto personal, estado en una terna) **no van acá.** Necesitan una tabla aparte sin acceso anon.

## Próximos pasos sugeridos

- Que el HTML lea `empleados_num` y `facturacion_usd` para ordenar y filtrar, y `v_people_positions` en la pestaña Personas.
- Cargar gerentes y C-level reales con fuente. Hoy casi todo son dueños y familias, que no son candidatos para una terna.
- Tabla privada de ternas y candidatos con login, sin anon.
- Aviso aparte: la anon key hoy puede **borrar** filas de las tablas de propuestas (`supabase_proposals_update_delete_grant.sql`). Conviene limitarlo.
