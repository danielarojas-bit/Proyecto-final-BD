/* demo/fase3_normalizacion.sql — Fase 3: dependencias, 4FN y esquema final
   psql -f demo/fase3_normalizacion.sql                                        */
\pset footer off
\pset pager off
\echo '\n=== 1. Probar una DF con SQL: si devuelve 0 grupos, se sostiene ==='
SELECT 'unidad_medica → institucion' AS dependencia,
       COUNT(*) AS grupos_que_violan, 'SE SOSTIENE → catálogo (3FN)' AS decision
FROM  (SELECT 1 FROM limpio.hechos WHERE unidad_medica_de_apoyo IS NOT NULL
       GROUP BY unidad_medica_de_apoyo HAVING COUNT(DISTINCT institucion_medica) > 1) x
UNION ALL
SELECT 'colonia → alcaldia', COUNT(*), 'REFUTADA → colonia = (nombre, alcaldía)'
FROM  (SELECT 1 FROM limpio.hechos GROUP BY colonia HAVING COUNT(DISTINCT alcaldia) > 1) x
UNION ALL
SELECT 'sector → alcaldia', COUNT(*), 'REFUTADA → sector se queda en hecho'
FROM  (SELECT 1 FROM limpio.hechos WHERE sector IS NOT NULL GROUP BY sector
       HAVING COUNT(DISTINCT alcaldia) > 1) x
ORDER BY grupos_que_violan;

\echo '\n=== 2. 1FN: valores NO atómicos en una celda ==='
SELECT unidad_medica_de_apoyo, COUNT(*) AS hechos
FROM   limpio.hechos
WHERE  unidad_medica_de_apoyo LIKE '%/%'
GROUP  BY 1 ORDER BY 2 DESC LIMIT 4;

\echo '\n=== 3. 4FN: un hecho real en UNA tabla vs. en tablas separadas ==='
WITH v AS (SELECT llave_hecho, COUNT(*) n FROM limpio.vehiculos     GROUP BY 1),
     e AS (SELECT llave_hecho, COUNT(*) n FROM limpio.personas_edad GROUP BY 1),
     s AS (SELECT llave_hecho, COUNT(*) n FROM limpio.personas_sexo GROUP BY 1),
     t AS (SELECT llave_hecho, COUNT(*) n FROM limpio.personas_tipo GROUP BY 1)
SELECT h.fecha_evento, h.alcaldia, v.n AS vehiculos, e.n AS victimas, s.n AS grupos_sexo, t.n AS grupos_tipo,
       v.n * e.n * s.n * t.n AS filas_en_1_tabla,
       v.n + e.n + s.n + t.n AS filas_en_4_tablas
FROM   limpio.hechos h
JOIN v USING (llave_hecho) JOIN e USING (llave_hecho) JOIN s USING (llave_hecho) JOIN t USING (llave_hecho)
ORDER  BY filas_en_1_tabla DESC LIMIT 1;

\echo '\n=== 4. 4FN: tuplas espurias al juntar edad y sexo (2 víctimas → 4 filas) ==='
WITH ejemplo AS (
    SELECT e.llave_hecho FROM limpio.personas_edad e JOIN limpio.personas_sexo s USING (llave_hecho)
    GROUP  BY e.llave_hecho
    HAVING COUNT(DISTINCT e.edad) = 2 AND COUNT(DISTINCT e.id_fila) = 2 AND COUNT(DISTINCT s.sexo) = 2
    LIMIT 1)
SELECT e.edad, s.sexo, '¿esta persona existe?' AS pregunta
FROM   ejemplo JOIN limpio.personas_edad e USING (llave_hecho) JOIN limpio.personas_sexo s USING (llave_hecho)
ORDER  BY e.edad, s.sexo;

\echo '\n=== 5. El esquema normalizado: 10 tablas ==='
SELECT c.relname AS tabla, c.reltuples::bigint AS filas_aprox,
       CASE WHEN c.relname IN ('alcaldia','colonia','tipo_vehiculo','servicio_medico') THEN 'catálogo'
            WHEN c.relname = 'hecho' THEN 'entidad central'
            ELSE 'entidad débil (depende de hecho)' END AS papel
FROM   pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE  n.nspname = 'vial' AND c.relkind = 'r'
ORDER  BY c.reltuples DESC;

\echo '\n=== 6. Reconstrucción sin pérdida con JOIN (hecho ⋈ colonia ⋈ alcaldía) ==='
SELECT a.nombre_oficial AS alcaldia, COUNT(*) AS hechos
FROM   vial.hecho h
JOIN   vial.colonia  c USING (id_colonia)
JOIN   vial.alcaldia a USING (id_alcaldia)
GROUP  BY a.nombre_oficial ORDER BY hechos DESC LIMIT 5;

\echo '\n=== 7. Redundancia eliminada ==='
SELECT 'staging (5 archivos)' AS esquema,
       (SELECT COUNT(*) FROM staging.hechos) * 26 + (SELECT COUNT(*) FROM staging.vehiculos) * 26 +
       (SELECT COUNT(*) FROM staging.personas_edad) * 23 + (SELECT COUNT(*) FROM staging.personas_sexo) * 24 +
       (SELECT COUNT(*) FROM staging.personas_tipo) * 24 AS celdas
UNION ALL
SELECT 'vial (normalizado)',
       (SELECT COUNT(*) FROM vial.alcaldia) * 4 + (SELECT COUNT(*) FROM vial.colonia) * 3 +
       (SELECT COUNT(*) FROM vial.tipo_vehiculo) * 3 + (SELECT COUNT(*) FROM vial.servicio_medico) * 3 +
       (SELECT COUNT(*) FROM vial.hecho) * 23 + (SELECT COUNT(*) FROM vial.atencion_medica) * 2 +
       (SELECT COUNT(*) FROM vial.vehiculo_involucrado) * 3 + (SELECT COUNT(*) FROM vial.victima) * 4 +
       (SELECT COUNT(*) FROM vial.victimas_por_sexo) * 4 + (SELECT COUNT(*) FROM vial.victimas_por_tipo) * 4;
