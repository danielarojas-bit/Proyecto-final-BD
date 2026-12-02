/* =============================================================================
   10_exportar_resultados.sql
   Fase 4 · Exporta cada vista del esquema `analisis` a un CSV en resultados/

   Los CSV son la evidencia versionada de los hallazgos del README y la
   entrada de scripts/graficas.py, que solo DIBUJA: todo cálculo ocurre en SQL.

   Ejecutar desde la raíz del repositorio:
       psql -d hechos_transito -f sql/10_exportar_resultados.sql
============================================================================= */
\copy (SELECT * FROM analisis.a1_alcaldias) TO 'resultados/a1_alcaldias.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.a2_colonias_criticas) TO 'resultados/a2_colonias_criticas.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.b1_tipo_persona) TO 'resultados/b1_tipo_persona.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.b2_tipo_persona_anual) TO 'resultados/b2_tipo_persona_anual.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.b3_grupo_edad) TO 'resultados/b3_grupo_edad.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.b4_sexo) TO 'resultados/b4_sexo.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.c1_con_sin_transporte_publico) TO 'resultados/c1_con_sin_transporte_publico.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.c2_tipo_vehiculo) TO 'resultados/c2_tipo_vehiculo.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.c3_transporte_publico_alcaldia) TO 'resultados/c3_transporte_publico_alcaldia.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.d1_franja_dia) TO 'resultados/d1_franja_dia.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.d2_hora) TO 'resultados/d2_hora.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.d3_serie_mensual) TO 'resultados/d3_serie_mensual.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.d3b_moto_anual) TO 'resultados/d3b_moto_anual.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.e1_semaforo) TO 'resultados/e1_semaforo.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analisis.e2_vialidad) TO 'resultados/e2_vialidad.csv' WITH (FORMAT csv, HEADER true)
