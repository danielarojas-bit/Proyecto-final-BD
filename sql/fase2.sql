/* =============================================================================
   fase2.sql — Ejecuta toda la Fase 2 en orden.
   Desde la raíz del repositorio:
       createdb hechos_transito
       psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase2.sql
   ON_ERROR_STOP=1 detiene la ejecución en el primer error (en lugar de
   seguir corriendo scripts sobre tablas incompletas).
============================================================================= */
\ir 01_staging_ddl.sql
\ir 02_staging_carga.sql
\ir 03_eda.sql
\ir 04_limpieza.sql
