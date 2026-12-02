/* =============================================================================
   fase3.sql — Ejecuta toda la Fase 3 en orden (requiere haber corrido fase2.sql).
   Desde la raíz del repositorio:
       psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase3.sql
============================================================================= */
\ir 05_dependencias.sql
\ir 06_esquema_normalizado.sql
\ir 07_migracion.sql
\ir 08_validacion.sql
