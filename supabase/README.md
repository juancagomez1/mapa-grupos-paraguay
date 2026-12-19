# Cambios a la base de datos (Supabase)

Cada archivo de `migrations/` es un cambio a la base, en el orden en que se
aplicaron. El número del principio es la fecha y hora (`AAAAMMDDhhmmss`), así
el orden queda claro solo con mirar la lista. Es el formato que usa la
herramienta oficial de Supabase (`supabase db push`), por si algún día se usa.

## Reglas

- **Nunca editar un archivo que ya se aplicó.** Si hay que corregir algo, se
  agrega un archivo nuevo con fecha posterior.
- Cada archivo tiene que poder pegarse **entero** en el SQL Editor de Supabase
  y correr de una vez (el editor corre cada sentencia por separado: no usar
  tablas temporales entre sentencias).
- Cada archivo termina con un `SELECT` que confirma que salió bien (los
  `RAISE NOTICE` no se ven en el editor).
- Mejor si se puede correr dos veces sin romper nada (`if not exists`,
  `on conflict`, `drop … if exists`).
- Tablas nuevas: activar RLS, policy de solo lectura y `grant select` para
  `anon`. La anon key está en el HTML público.

## Estado

Todos los archivos hasta `20261217224825_fuentes_cifras_personas.sql` ya están
aplicados en producción. Los posteriores dicen en su encabezado si falta
aplicarlos.

Para reconstruir una base desde cero (por ejemplo, para probar en local), se
corren todos en orden.
