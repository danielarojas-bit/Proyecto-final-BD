/* =============================================================================
   08_validacion.sql
   Fase 3 · Validación de la migración: ¿la descomposición perdió información?

   Una descomposición es correcta si es SIN PÉRDIDA (lossless join): al volver
   a unir las tablas con JOIN se obtiene exactamente la información original,
   ni una fila de más ni una de menos. Aquí se verifica con conteos y sumas.

   Ejecutar:  psql -d hechos_transito -f sql/08_validacion.sql
============================================================================= */

\pset footer off

\echo '\n=== 1. Filas por tabla del esquema normalizado ==='
SELECT 'alcaldia' AS tabla, COUNT(*) AS filas FROM vial.alcaldia
UNION ALL SELECT 'colonia',              COUNT(*) FROM vial.colonia
UNION ALL SELECT 'tipo_vehiculo',        COUNT(*) FROM vial.tipo_vehiculo
UNION ALL SELECT 'servicio_medico',      COUNT(*) FROM vial.servicio_medico
UNION ALL SELECT 'hecho',                COUNT(*) FROM vial.hecho
UNION ALL SELECT 'atencion_medica',      COUNT(*) FROM vial.atencion_medica
UNION ALL SELECT 'vehiculo_involucrado', COUNT(*) FROM vial.vehiculo_involucrado
UNION ALL SELECT 'victima',              COUNT(*) FROM vial.victima
UNION ALL SELECT 'victimas_por_sexo',    COUNT(*) FROM vial.victimas_por_sexo
UNION ALL SELECT 'victimas_por_tipo',    COUNT(*) FROM vial.victimas_por_tipo;

\echo '\n=== 2. Conservación: staging vs. esquema normalizado ==='
SELECT 'hechos'        AS entidad, (SELECT COUNT(*) FROM staging.hechos)        AS staging, (SELECT COUNT(*) FROM vial.hecho)                AS normalizado
UNION ALL SELECT 'vehículos',      (SELECT COUNT(*) FROM staging.vehiculos),      (SELECT COUNT(*) FROM vial.vehiculo_involucrado)
UNION ALL SELECT 'víctimas (edad)',(SELECT COUNT(*) FROM staging.personas_edad),  (SELECT COUNT(*) FROM vial.victima)
UNION ALL SELECT 'grupos por sexo',(SELECT COUNT(*) FROM staging.personas_sexo),  (SELECT COUNT(*) FROM vial.victimas_por_sexo)
UNION ALL SELECT 'grupos por tipo',(SELECT COUNT(*) FROM staging.personas_tipo),  (SELECT COUNT(*) FROM vial.victimas_por_tipo);

\echo '\n=== 3. Sumas de control: total de víctimas ==='
SELECT 'lesionadas (hechos.csv)'       AS medida, SUM(personas_lesionadas::int) AS valor FROM staging.hechos
UNION ALL SELECT 'lesionadas (v_hecho)',   SUM(personas_lesionadas) FROM vial.v_hecho
UNION ALL SELECT 'fallecidas (hechos.csv)',SUM(personas_fallecidas::int) FROM staging.hechos
UNION ALL SELECT 'fallecidas (v_hecho)',   SUM(personas_fallecidas) FROM vial.v_hecho;

\echo '\n=== 4. Reconstrucción sin pérdida: hechos por alcaldía (staging vs. JOIN) ==='
SELECT  l.alcaldia,
        l.hechos                                   AS en_limpio,
        n.hechos                                   AS reconstruido_con_join,
        (l.hechos = n.hechos)                      AS coincide
FROM   (SELECT alcaldia, COUNT(*) AS hechos FROM limpio.hechos GROUP BY alcaldia) l
JOIN   (SELECT a.nombre AS alcaldia, COUNT(*) AS hechos
        FROM   vial.hecho h
        JOIN   vial.colonia  c USING (id_colonia)
        JOIN   vial.alcaldia a USING (id_alcaldia)
        GROUP  BY a.nombre) n USING (alcaldia)
ORDER BY l.hechos DESC;

\echo '\n=== 5. Integridad: todo hecho tiene vehículos y desglose por sexo ==='
SELECT  COUNT(*) FILTER (WHERE NOT EXISTS (SELECT 1 FROM vial.vehiculo_involucrado v WHERE v.id_hecho = h.id_hecho)) AS sin_vehiculos,
        COUNT(*) FILTER (WHERE NOT EXISTS (SELECT 1 FROM vial.victimas_por_sexo    s WHERE s.id_hecho = h.id_hecho)) AS sin_desglose_sexo,
        COUNT(*) FILTER (WHERE NOT EXISTS (SELECT 1 FROM vial.atencion_medica      m WHERE m.id_hecho = h.id_hecho)) AS sin_servicio_medico
FROM    vial.hecho h;

\echo '\n=== 6. Reducción de redundancia: celdas almacenadas ==='
-- Celdas = filas × columnas de datos. Mide cuánta información repetida se eliminó.
SELECT 'staging (5 archivos)' AS esquema,
       (SELECT COUNT(*) FROM staging.hechos)        * 26 +
       (SELECT COUNT(*) FROM staging.vehiculos)     * 26 +
       (SELECT COUNT(*) FROM staging.personas_edad) * 23 +
       (SELECT COUNT(*) FROM staging.personas_sexo) * 24 +
       (SELECT COUNT(*) FROM staging.personas_tipo) * 24 AS celdas
UNION ALL
SELECT 'vial (normalizado)',
       (SELECT COUNT(*) FROM vial.alcaldia) * 4 + (SELECT COUNT(*) FROM vial.colonia) * 3 +
       (SELECT COUNT(*) FROM vial.tipo_vehiculo) * 3 + (SELECT COUNT(*) FROM vial.servicio_medico) * 3 +
       (SELECT COUNT(*) FROM vial.hecho) * 23 + (SELECT COUNT(*) FROM vial.atencion_medica) * 2 +
       (SELECT COUNT(*) FROM vial.vehiculo_involucrado) * 3 + (SELECT COUNT(*) FROM vial.victima) * 4 +
       (SELECT COUNT(*) FROM vial.victimas_por_sexo) * 4 + (SELECT COUNT(*) FROM vial.victimas_por_tipo) * 4;

\echo '\n=== 7. Catálogo tipo_vehiculo con su categoría ==='
SELECT  t.nombre, t.categoria, COUNT(v.id_hecho) AS vehiculos
FROM    vial.tipo_vehiculo t
LEFT JOIN vial.vehiculo_involucrado v USING (id_tipo_vehiculo)
GROUP BY t.id_tipo_vehiculo, t.nombre, t.categoria
ORDER BY vehiculos DESC;

\echo '\n=== 8. Servicios médicos por institución ==='
SELECT  s.institucion, COUNT(DISTINCT s.id_servicio_medico) AS servicios_distintos,
        COUNT(a.id_hecho) AS atenciones
FROM    vial.servicio_medico s
LEFT JOIN vial.atencion_medica a USING (id_servicio_medico)
GROUP BY s.institucion
ORDER BY atenciones DESC;
