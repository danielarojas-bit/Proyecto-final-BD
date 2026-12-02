/* demo/fase4_analisis.sql — Fase 4: consultas avanzadas (vistas del esquema analisis)
   psql -f demo/fase4_analisis.sql                                             */
\pset footer off
\pset pager off
\echo '\n=== P1. Territorio: tres rankings distintos para la misma alcaldía ==='
SELECT alcaldia, hechos, victimas_100k_anual AS tasa_100k, letalidad_pct,
       rk_conteo, rk_tasa, rk_letalidad
FROM   analisis.a1_alcaldias
WHERE  alcaldia IN ('Cuauhtémoc','Iztapalapa','Benito Juárez','Tlalpan','Milpa Alta');

\echo '\n=== P1b. La función de ventana detrás del Pareto (en vivo) ==='
SELECT alcaldia, COUNT(*) AS hechos,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)                         AS pct,
       ROUND(100.0 * SUM(COUNT(*)) OVER (ORDER BY COUNT(*) DESC)
                   / SUM(COUNT(*)) OVER (), 1)                                   AS pct_acumulado
FROM   vial.v_hecho
GROUP  BY alcaldia
ORDER  BY hechos DESC
LIMIT  6;

\echo '\n=== P2. Vulnerabilidad: % de víctimas vs. % de muertes (2020–2023) ==='
SELECT tipo_persona, pct_victimas, pct_fallecidas, letalidad_pct, veces_vs_conductora
FROM   analisis.b1_tipo_persona;

\echo '\n=== P2b. Letalidad por edad ==='
SELECT grupo_edad, victimas, letalidad_pct FROM analisis.b3_grupo_edad;

\echo '\n=== P3. Transporte público: más víctimas por hecho, misma letalidad ==='
SELECT * FROM analisis.c1_con_sin_transporte_publico;

\echo '\n=== P4. La motocicleta en los hechos (LAG = cambio vs. año anterior) ==='
SELECT * FROM analisis.d3b_moto_anual;

\echo '\n=== P4b. Madrugada vs. hora pico ==='
SELECT hora, hechos, letalidad_pct, rk_letalidad, rk_hechos
FROM   analisis.d2_hora
WHERE  hora IN (4, 8, 9, 18);

\echo '\n=== P5. Infraestructura: letalidad por tipo de vialidad (2020–2023) ==='
SELECT clasificacion_vialidad, pct_hechos, pct_atropellos, letalidad_pct
FROM   analisis.e2_vialidad;
