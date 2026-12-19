# Cazador de LinkedIn

Herramienta interna: `cazador-linkedin.html` (en producción: `/cazador-linkedin.html`).
Cruza la red de LinkedIn del equipo con el mapa y genera el SQL para sumar a
Personas solo lo que se aprueba a mano.

## Cómo funciona
1. Cada persona del equipo baja su export oficial de LinkedIn
   (Configuración → Privacidad de datos → Obtener una copia de tus datos → Contactos).
2. Carga `Connections.csv` en la herramienta e indica de quién es la red.
3. Pestañas:
   - **Tu red en el mapa**: contactos que trabajan en empresas/grupos mapeados, y quién los conoce. Solo local, no se publica.
   - **Para revisar**: ejecutivos (fundador, directorio, primera línea, gerencia) de empresas del mapa. Aprobar / descartar, corregir empresa, nivel y cargo.
   - **Empresas fuera del mapa**: empresas con 2+ contactos que no están mapeadas. Se pueden proponer.
   - **Pasar al mapa**: SQL para pegar en el SQL Editor de Supabase (idempotente).

## Reglas de datos
- El archivo se procesa en el navegador; no se sube a ningún servidor. La columna de email se ignora al leer.
- Lo pendiente queda en `localStorage` del navegador (botón "Borrar todo").
- Al mapa (público) solo van nombre, URL del perfil, cargo y empresa de ejecutivos aprobados.
- `fuente` = `LinkedIn (perfil propio; red de <dueño>; export <fecha>)`, `fuente_url` = perfil,
  `verificado_at` = NULL y nota "Falta contrastar con una segunda fuente" (LinkedIn es autodeclarado).
- Empresas propuestas van a `product_improvement_proposals` (pendiente), nunca directo al mapa.
- No toca el esquema: usa `market_people`, `market_positions` y `product_improvement_proposals` tal como están.

## Vías evaluadas (dic. 2026)
| Vía | Costo | Riesgo | Veredicto |
|---|---|---|---|
| Export oficial de datos propio (esta herramienta) | 0 | Bajo: datos que LinkedIn entrega al propio usuario | **Elegida** |
| Sales Navigator | ~US$ 90–160/mes por usuario; sin exportación a CSV salvo Advanced Plus con CRM (Salesforce/Dynamics) | Bajo | Útil para buscar, no para alimentar la base |
| Scraping / extensiones que leen perfiles / APIs no oficiales | variable | Alto: viola los términos de LinkedIn; LinkedIn demandó y cerró Proxycurl (jul. 2025); cuentas bloqueadas | Descartada |
| Proveedores de datos de contacto (enriquecimiento) | US$ 50–500/mes | Medio: origen del dato poco claro; ley 7593/2025 de datos personales (vigencia prevista fines 2027) | Descartada por ahora |
