/* =============================================================================
   fase4.sql — Ejecuta la Fase 4 (requiere fase2.sql y fase3.sql).
   Desde la raíz del repositorio:
       psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase4.sql
       python scripts/graficas.py        # opcional: regenera las gráficas
============================================================================= */
\ir 09_analisis.sql
\ir 10_exportar_resultados.sql
