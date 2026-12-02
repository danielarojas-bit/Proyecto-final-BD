/* demo/fase1_dataset.sql — Fase 1: ¿qué datos tenemos?
   psql -f demo/fase1_dataset.sql                                              */
\pset footer off
\pset pager off
\echo '\n=== 1. Los 5 recursos del conjunto de datos, ya cargados tal cual ==='
SELECT 'hechos.csv'        AS archivo, COUNT(*) AS filas, MIN(fecha_evento) AS desde, MAX(fecha_evento) AS hasta FROM staging.hechos
UNION ALL SELECT 'vehiculos.csv',     COUNT(*), MIN(fecha_evento), MAX(fecha_evento) FROM staging.vehiculos
UNION ALL SELECT 'personas_edad.csv', COUNT(*), MIN(fecha_evento), MAX(fecha_evento) FROM staging.personas_edad
UNION ALL SELECT 'personas_sexo.csv', COUNT(*), MIN(fecha_evento), MAX(fecha_evento) FROM staging.personas_sexo
UNION ALL SELECT 'personas_tipo.csv', COUNT(*), MIN(fecha_evento), MAX(fecha_evento) FROM staging.personas_tipo
ORDER BY filas DESC;

\echo '\n=== 2. Así se ve un hecho en el archivo original (algunas columnas) ==='
SELECT fecha_evento, hora_evento, tipo_evento, folio, colonia, alcaldia, dia,
       personas_lesionadas AS les, personas_fallecidas AS fal
FROM   staging.hechos
ORDER  BY id_fila
LIMIT  5;

\echo '\n=== 3. El MISMO hecho repetido en vehiculos.csv (desnormalización) ==='
SELECT v.no_vehiculo, v.tipo_vehiculo, v.fecha_evento, v.colonia, v.alcaldia
FROM   staging.vehiculos v
WHERE  v.llave_hecho = (SELECT llave_hecho FROM staging.vehiculos
                        GROUP BY llave_hecho HAVING COUNT(*) = 3 LIMIT 1)
ORDER  BY v.no_vehiculo;
