/* demo/fase2_staging.sql — Fase 2: staging, EDA y limpieza
   psql -f demo/fase2_staging.sql                                              */
\pset footer off
\pset pager off
\echo '\n=== 1. En staging TODO es texto (para que la carga nunca falle) ==='
SELECT table_name AS tabla, data_type AS tipo, COUNT(*) AS columnas
FROM   information_schema.columns
WHERE  table_schema = 'staging' AND column_name NOT IN ('id_fila')
GROUP  BY table_name, data_type
ORDER  BY table_name, data_type;

\echo '\n=== 2. El folio NO sirve como llave primaria ==='
SELECT COUNT(*)                                     AS filas,
       COUNT(DISTINCT folio)                        AS folios_distintos,
       COUNT(*) FILTER (WHERE folio = 'SD')         AS folios_sin_dato,
       COUNT(DISTINCT llave_hecho)                  AS huellas_distintas
FROM   staging.hechos;

\echo '\n=== 3. Un folio repetido = dos hechos distintos ==='
SELECT folio, fecha_evento, tipo_evento, alcaldia
FROM   staging.hechos
WHERE  folio = '2404440';

\echo '\n=== 4. Los nulos NO son aleatorios: cambio de formulario en 2020 ==='
SELECT LEFT(fecha_evento, 4)                                        AS anio,
       COUNT(*)                                                     AS hechos,
       COUNT(*) FILTER (WHERE clasificacion_de_la_vialidad = 'NA')  AS vialidad_na,
       COUNT(*) FILTER (WHERE hora_evento = 'NA')                   AS hora_na
FROM   staging.hechos
GROUP  BY 1 ORDER BY 1;

\echo '\n=== 5. Inconsistencias: la columna dia contiene calles ==='
SELECT DISTINCT ON (dia) fecha_evento, dia AS dia_capturado,
       (ARRAY['Domingo','Lunes','Martes','Miércoles','Jueves','Viernes','Sábado'])
           [EXTRACT(DOW FROM fecha_evento::date) + 1] AS dia_real
FROM   staging.hechos
WHERE  dia IN ('Taxqueña', 'Coruña', 'Ruben leñero', 'Miérco', 'Siérco')
ORDER  BY dia, fecha_evento;

\echo '\n=== 6. Duplicados categóricos: la misma categoría escrita distinto ==='
SELECT origen, COUNT(*) AS hechos
FROM   staging.hechos
WHERE  origen ILIKE 'bot%n de auxilio' OR origen ILIKE '911%cdmx' OR origen ILIKE 'c_mara'
GROUP  BY origen ORDER BY origen;

\echo '\n=== 7. Después de limpiar: mismo número de filas, menos categorías ==='
SELECT 'filas hechos'  AS medida, (SELECT COUNT(*) FROM staging.hechos)::text AS staging, (SELECT COUNT(*) FROM limpio.hechos)::text AS limpio
UNION ALL SELECT 'variantes de origen',  (SELECT COUNT(DISTINCT origen) FROM staging.hechos)::text, (SELECT COUNT(DISTINCT origen) FROM limpio.hechos)::text
UNION ALL SELECT 'alcaldías distintas',  (SELECT COUNT(DISTINCT alcaldia) FROM staging.hechos)::text, (SELECT COUNT(DISTINCT alcaldia) FROM limpio.hechos)::text
UNION ALL SELECT 'tipo de columna latitud',
       (SELECT data_type FROM information_schema.columns WHERE table_schema='staging' AND table_name='hechos' AND column_name='latitud'),
       (SELECT data_type FROM information_schema.columns WHERE table_schema='limpio'  AND table_name='hechos' AND column_name='latitud');
