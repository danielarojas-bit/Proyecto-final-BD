/* =============================================================================
   03_eda.sql
   Fase 2 · Análisis exploratorio de datos (EDA) sobre el staging

   Las secciones siguen el orden de la rúbrica:
     3.1 Atributos con valores únicos
     3.2 Rango de fechas
     3.3 Estadísticas numéricas
     3.4 Duplicados (registros y categorías)
     3.5 Columnas redundantes
     3.6 Distribución categórica
     3.7 Valores nulos
     3.8 Inconsistencias

   Técnica recurrente: "despivotear" una fila con to_jsonb() + jsonb_each_text().
     to_jsonb(h)           convierte la fila completa en un objeto JSON
                           {"folio": "123", "alcaldia": "COYOACAN", ...}
     jsonb_each_text(...)  lo parte en pares (key = columna, value = valor)
   Resultado: una fila por (registro, columna). Con eso, UNA sola consulta con
   GROUP BY key mide TODAS las columnas a la vez, en lugar de escribir 26
   COUNT(DISTINCT ...) a mano. Es idiomático en PostgreSQL y fácil de explicar.

   Ejecutar:  psql -d hechos_transito -f sql/03_eda.sql
============================================================================= */

\pset null '∅'
\pset footer off


/* =============================================================================
   3.1 ATRIBUTOS CON VALORES ÚNICOS
   Pregunta: ¿alguna columna identifica de forma única cada registro
   (candidata a llave primaria)?
   Lectura: si distintos = filas, la columna no repite valores. Si además no
   tiene nulos, es candidata a llave.
============================================================================= */
\echo '\n=== 3.1 Cardinalidad de cada columna de staging.hechos ==='
SELECT  c.key                                   AS columna,
        COUNT(*)                                AS filas,
        COUNT(DISTINCT c.value)                 AS distintos,
        ROUND(100.0 * COUNT(DISTINCT c.value) / COUNT(*), 2) AS pct_distintos,
        (COUNT(DISTINCT c.value) = COUNT(*))    AS es_unica
FROM    staging.hechos h
CROSS JOIN LATERAL jsonb_each_text(to_jsonb(h) - 'id_fila' - 'llave_hecho') AS c
GROUP BY c.key
ORDER BY distintos DESC;

\echo '\n=== 3.1b ¿Por qué el folio no es llave? ==='
SELECT  COUNT(*)                                          AS filas,
        COUNT(DISTINCT folio)                             AS folios_distintos,
        COUNT(*) FILTER (WHERE folio = 'SD')              AS folios_sd,
        (SELECT COUNT(*) FROM (
            SELECT folio FROM staging.hechos
            WHERE  folio <> 'SD'
            GROUP  BY folio HAVING COUNT(*) > 1) d)       AS folios_repetidos
FROM    staging.hechos;

\echo '\n=== 3.1c La huella del hecho (llave_hecho) sí es única en hechos ==='
SELECT  COUNT(*) AS filas, COUNT(DISTINCT llave_hecho) AS huellas_distintas
FROM    staging.hechos;


/* =============================================================================
   3.2 RANGO DE FECHAS
   Se valida el formato con una expresión regular ANTES de convertir a DATE:
   así un valor basura no rompe la consulta con un error de conversión.
============================================================================= */
\echo '\n=== 3.2 Rango de fechas por archivo ==='
WITH fechas AS (
    SELECT 'hechos' AS archivo, fecha_evento, fecha_captura FROM staging.hechos
    UNION ALL SELECT 'vehiculos',     fecha_evento, fecha_captura FROM staging.vehiculos
    UNION ALL SELECT 'personas_edad', fecha_evento, fecha_captura FROM staging.personas_edad
    UNION ALL SELECT 'personas_sexo', fecha_evento, fecha_captura FROM staging.personas_sexo
    UNION ALL SELECT 'personas_tipo', fecha_evento, fecha_captura FROM staging.personas_tipo
)
SELECT  archivo,
        MIN(fecha_evento::date)  FILTER (WHERE fecha_evento  ~ '^\d{4}-\d{2}-\d{2}$') AS evento_min,
        MAX(fecha_evento::date)  FILTER (WHERE fecha_evento  ~ '^\d{4}-\d{2}-\d{2}$') AS evento_max,
        MIN(fecha_captura::date) FILTER (WHERE fecha_captura ~ '^\d{4}-\d{2}-\d{2}$') AS captura_min,
        MAX(fecha_captura::date) FILTER (WHERE fecha_captura ~ '^\d{4}-\d{2}-\d{2}$') AS captura_max,
        COUNT(*) FILTER (WHERE fecha_evento !~ '^\d{4}-\d{2}-\d{2}$')                 AS evento_mal_formato
FROM    fechas
GROUP BY archivo
ORDER BY archivo;

\echo '\n=== 3.2b Hechos por año (¿la serie es pareja en el tiempo?) ==='
SELECT  LEFT(fecha_evento, 4)  AS anio,
        COUNT(*)               AS hechos,
        COUNT(*) - LAG(COUNT(*)) OVER (ORDER BY LEFT(fecha_evento, 4)) AS cambio_vs_anio_previo
FROM    staging.hechos
GROUP BY anio
ORDER BY anio;


/* =============================================================================
   3.3 ESTADÍSTICAS NUMÉRICAS
   Solo se convierten a número los valores que "parecen" número (regex).
   Se agregan desviación estándar y percentiles: el promedio solo puede
   engañar cuando hay valores extremos (p. ej. una edad de 523).
============================================================================= */
\echo '\n=== 3.3 Estadísticas de variables numéricas ==='
WITH num AS (
    SELECT 'personas_lesionadas' AS variable, personas_lesionadas::numeric AS v
    FROM   staging.hechos WHERE personas_lesionadas ~ '^-?\d+$'
    UNION ALL
    SELECT 'personas_fallecidas', personas_fallecidas::numeric
    FROM   staging.hechos WHERE personas_fallecidas ~ '^-?\d+$'
    UNION ALL
    SELECT 'edad', edad::numeric
    FROM   staging.personas_edad WHERE edad ~ '^-?\d+$'
    UNION ALL
    SELECT 'total (por sexo)', total::numeric
    FROM   staging.personas_sexo WHERE total ~ '^-?\d+$'
    UNION ALL
    SELECT 'total (por tipo)', total::numeric
    FROM   staging.personas_tipo WHERE total ~ '^-?\d+$'
    UNION ALL
    SELECT 'latitud', latitud::numeric
    FROM   staging.hechos WHERE latitud ~ '^-?\d+(\.\d+)?$'
    UNION ALL
    SELECT 'longitud', longitud::numeric
    FROM   staging.hechos WHERE longitud ~ '^-?\d+(\.\d+)?$'
)
SELECT  variable,
        COUNT(*)                                                    AS n,
        MIN(v)                                                      AS minimo,
        MAX(v)                                                      AS maximo,
        ROUND(AVG(v), 3)                                            AS promedio,
        ROUND(STDDEV_SAMP(v), 3)                                    AS desv_est,
        PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY v)             AS mediana,
        PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY v)             AS p99
FROM    num
GROUP BY variable
ORDER BY variable;


/* =============================================================================
   3.4 DUPLICADOS
   a) Registros duplicados: filas idénticas en todas sus columnas.
   b) Duplicados categóricos: la MISMA categoría escrita de formas distintas
      ('BOTON DE AUXILIO' vs 'BOTÓN DE AUXILIO'). Se construye una "forma
      canónica" (mayúsculas, sin acentos, sin espacios ni signos) y se buscan
      formas canónicas que agrupan más de una escritura original.
============================================================================= */
\echo '\n=== 3.4a Filas completamente duplicadas por archivo ==='
SELECT 'hechos' AS archivo, COUNT(*) - COUNT(DISTINCT (to_jsonb(t) - 'id_fila')) AS filas_duplicadas FROM staging.hechos t
UNION ALL SELECT 'vehiculos',     COUNT(*) - COUNT(DISTINCT (to_jsonb(t) - 'id_fila')) FROM staging.vehiculos t
UNION ALL SELECT 'personas_edad', COUNT(*) - COUNT(DISTINCT (to_jsonb(t) - 'id_fila')) FROM staging.personas_edad t
UNION ALL SELECT 'personas_sexo', COUNT(*) - COUNT(DISTINCT (to_jsonb(t) - 'id_fila')) FROM staging.personas_sexo t
UNION ALL SELECT 'personas_tipo', COUNT(*) - COUNT(DISTINCT (to_jsonb(t) - 'id_fila')) FROM staging.personas_tipo t;

\echo '\n=== 3.4b Duplicados en la llave lógica de cada archivo ==='
-- Llave lógica esperada: vehiculos (hecho, no_vehiculo); sexo (hecho, sexo, condición);
-- tipo (hecho, tipo_persona, condición). En edad NO hay llave lógica: dos personas
-- de 30 años lesionadas en el mismo hecho son filas idénticas y legítimas.
SELECT 'vehiculos (hecho, no_vehiculo)' AS llave, COUNT(*) AS grupos_repetidos
FROM  (SELECT 1 FROM staging.vehiculos GROUP BY llave_hecho, no_vehiculo HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'personas_sexo (hecho, sexo, condicion)', COUNT(*)
FROM  (SELECT 1 FROM staging.personas_sexo GROUP BY llave_hecho, sexo, condicion_persona HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'personas_tipo (hecho, tipo, condicion)', COUNT(*)
FROM  (SELECT 1 FROM staging.personas_tipo GROUP BY llave_hecho, tipo_persona, condicion_persona HAVING COUNT(*) > 1) x;

\echo '\n=== 3.4c Duplicados categóricos (misma categoría, distinta escritura) ==='
WITH valores AS (
    SELECT c.key AS columna, c.value AS valor, COUNT(*) AS n
    FROM   staging.hechos h
    CROSS JOIN LATERAL jsonb_each_text(to_jsonb(h)) AS c
    WHERE  c.key IN ('tipo_evento', 'alcaldia', 'tipo_de_interseccion',
                     'interseccion_semaforizada', 'clasificacion_de_la_vialidad',
                     'sentido_de_circulacion', 'dia', 'prioridad', 'origen',
                     'trasladado_lesionados')
    GROUP  BY c.key, c.value
),
canon AS (
    SELECT columna, valor, n,
           -- forma canónica: sin acentos, mayúsculas, solo letras y dígitos
           regexp_replace(
               upper(translate(valor, 'áéíóúÁÉÍÓÚüÜñÑ', 'aeiouAEIOUuUnN')),
               '[^A-Z0-9]', '', 'g') AS forma_canonica
    FROM   valores
)
SELECT  columna,
        forma_canonica,
        string_agg(format('%s (%s)', valor, n), ' | ' ORDER BY n DESC) AS variantes
FROM    canon
GROUP BY columna, forma_canonica
HAVING  COUNT(*) > 1
ORDER BY columna, forma_canonica;

\echo '\n=== 3.4d Folios repetidos: ¿el mismo hecho o hechos distintos? (muestra) ==='
SELECT  folio, fecha_evento, hora_evento, tipo_evento, colonia, alcaldia
FROM    staging.hechos
WHERE   folio IN (SELECT folio FROM staging.hechos
                  WHERE  folio <> 'SD'
                  GROUP  BY folio HAVING COUNT(*) > 1
                  ORDER  BY folio LIMIT 4)
ORDER BY folio, fecha_evento;


/* =============================================================================
   3.5 COLUMNAS REDUNDANTES
   Una columna es redundante si su valor se puede DERIVAR de otras.
   a) dia: ¿coincide siempre con el día de la semana de fecha_evento?
   b) personas_lesionadas/fallecidas: ¿coinciden con la suma de víctimas
      del archivo por sexo? Si sí, son un dato derivado.
   c) Las 21 columnas del hecho se repiten en los 5 archivos: ¿cuántas veces
      se copia cada hecho? (redundancia que eliminará la normalización)
   d) matricula_unidad_medica: ¿aporta información o está casi vacía?
============================================================================= */
\echo '\n=== 3.5a dia vs. día de la semana calculado desde fecha_evento ==='
SELECT  COUNT(*) AS filas,
        COUNT(*) FILTER (WHERE dia = (ARRAY['Domingo','Lunes','Martes','Miércoles',
                                            'Jueves','Viernes','Sábado'])
                                     [EXTRACT(DOW FROM fecha_evento::date) + 1])  AS coincide,
        COUNT(*) FILTER (WHERE dia <> (ARRAY['Domingo','Lunes','Martes','Miércoles',
                                             'Jueves','Viernes','Sábado'])
                                      [EXTRACT(DOW FROM fecha_evento::date) + 1]) AS no_coincide
FROM    staging.hechos;

\echo '\n=== 3.5b Conteos del hecho vs. suma de víctimas en personas_sexo ==='
WITH suma_sexo AS (
    SELECT llave_hecho,
           SUM(total::int) FILTER (WHERE condicion_persona = 'lesionada') AS les,
           SUM(total::int) FILTER (WHERE condicion_persona = 'fallecida') AS fal
    FROM   staging.personas_sexo
    GROUP  BY llave_hecho
)
SELECT  COUNT(*)                                                                  AS hechos,
        COUNT(*) FILTER (WHERE h.personas_lesionadas::int = COALESCE(s.les, 0)
                           AND h.personas_fallecidas::int = COALESCE(s.fal, 0))   AS coinciden,
        COUNT(*) FILTER (WHERE h.personas_lesionadas::int <> COALESCE(s.les, 0)
                            OR h.personas_fallecidas::int <> COALESCE(s.fal, 0))  AS difieren
FROM    staging.hechos h
LEFT JOIN suma_sexo s USING (llave_hecho);

\echo '\n=== 3.5c ¿Cuántas veces se copia la descripción de cada hecho? ==='
SELECT  archivo, filas, hechos_distintos,
        ROUND(filas::numeric / hechos_distintos, 2) AS copias_por_hecho
FROM (
    SELECT 'hechos' AS archivo, COUNT(*) AS filas, COUNT(DISTINCT llave_hecho) AS hechos_distintos FROM staging.hechos
    UNION ALL SELECT 'vehiculos',     COUNT(*), COUNT(DISTINCT llave_hecho) FROM staging.vehiculos
    UNION ALL SELECT 'personas_edad', COUNT(*), COUNT(DISTINCT llave_hecho) FROM staging.personas_edad
    UNION ALL SELECT 'personas_sexo', COUNT(*), COUNT(DISTINCT llave_hecho) FROM staging.personas_sexo
    UNION ALL SELECT 'personas_tipo', COUNT(*), COUNT(DISTINCT llave_hecho) FROM staging.personas_tipo
) t;

\echo '\n=== 3.5d Columnas de atención médica: ¿vehiculos.csv repite lo de hechos.csv? ==='
SELECT  COUNT(*)                                              AS filas_vehiculos,
        COUNT(*) FILTER (WHERE v.unidad_medica_de_apoyo  IS NOT DISTINCT FROM h.unidad_medica_de_apoyo
                           AND v.matricula_unidad_medica IS NOT DISTINCT FROM h.matricula_unidad_medica
                           AND v.trasladado_lesionados   IS NOT DISTINCT FROM h.trasladado_lesionados) AS identicas_a_hechos
FROM    staging.vehiculos v
JOIN    staging.hechos    h USING (llave_hecho);


/* =============================================================================
   3.6 DISTRIBUCIÓN CATEGÓRICA
   COUNT(*) por categoría + porcentaje con una función de ventana:
     SUM(COUNT(*)) OVER ()  -> total general calculado sobre el resultado
                               ya agrupado, sin una subconsulta extra.
============================================================================= */
\echo '\n=== 3.6a tipo_evento ==='
SELECT  tipo_evento, COUNT(*) AS hechos,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM    staging.hechos GROUP BY tipo_evento ORDER BY hechos DESC;

\echo '\n=== 3.6b alcaldia ==='
SELECT  alcaldia, COUNT(*) AS hechos,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM    staging.hechos GROUP BY alcaldia ORDER BY hechos DESC;

\echo '\n=== 3.6c tipo_vehiculo ==='
SELECT  tipo_vehiculo, COUNT(*) AS vehiculos,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM    staging.vehiculos GROUP BY tipo_vehiculo ORDER BY vehiculos DESC;

\echo '\n=== 3.6d Víctimas por tipo de persona usuaria y condición (2020–2023) ==='
SELECT  tipo_persona,
        SUM(total::int) FILTER (WHERE condicion_persona = 'lesionada') AS lesionadas,
        SUM(total::int) FILTER (WHERE condicion_persona = 'fallecida') AS fallecidas,
        ROUND(100.0 * SUM(total::int) / SUM(SUM(total::int)) OVER (), 2) AS pct_victimas
FROM    staging.personas_tipo GROUP BY tipo_persona ORDER BY pct_victimas DESC;

\echo '\n=== 3.6e Víctimas por sexo y condición ==='
SELECT  sexo,
        SUM(total::int) FILTER (WHERE condicion_persona = 'lesionada') AS lesionadas,
        SUM(total::int) FILTER (WHERE condicion_persona = 'fallecida') AS fallecidas,
        ROUND(100.0 * SUM(total::int) / SUM(SUM(total::int)) OVER (), 2) AS pct_victimas
FROM    staging.personas_sexo GROUP BY sexo ORDER BY pct_victimas DESC;

\echo '\n=== 3.6f prioridad, semaforización y clasificación de la vialidad ==='
SELECT 'prioridad' AS variable, prioridad AS categoria, COUNT(*) AS hechos,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY 'prioridad'), 2) AS pct
FROM   staging.hechos GROUP BY prioridad
UNION ALL
SELECT 'interseccion_semaforizada', interseccion_semaforizada, COUNT(*),
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)
FROM   staging.hechos GROUP BY interseccion_semaforizada
UNION ALL
SELECT 'clasificacion_de_la_vialidad', clasificacion_de_la_vialidad, COUNT(*),
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)
FROM   staging.hechos GROUP BY clasificacion_de_la_vialidad
ORDER BY variable, hechos DESC;


/* =============================================================================
   3.7 VALORES NULOS
   En este archivo el "nulo" tiene tres disfraces: NULL real (campo vacío),
   'NA' (no aplica / no capturado) y 'SD' (sin dato). Se cuentan por separado
   porque significan cosas distintas y la limpieza los unificará en NULL.
============================================================================= */
\echo '\n=== 3.7 Nulos por columna en staging.hechos (NULL, NA, SD) ==='
SELECT  c.key                                            AS columna,
        COUNT(*) FILTER (WHERE c.value IS NULL)          AS nulos_reales,
        COUNT(*) FILTER (WHERE c.value = 'NA')           AS valor_na,
        COUNT(*) FILTER (WHERE c.value = 'SD')           AS valor_sd,
        ROUND(100.0 * COUNT(*) FILTER (WHERE c.value IS NULL OR c.value IN ('NA', 'SD'))
              / COUNT(*), 2)                             AS pct_faltante
FROM    staging.hechos h
CROSS JOIN LATERAL jsonb_each_text(to_jsonb(h) - 'id_fila' - 'llave_hecho') AS c
GROUP BY c.key
HAVING  COUNT(*) FILTER (WHERE c.value IS NULL OR c.value IN ('NA', 'SD')) > 0
ORDER BY pct_faltante DESC;

\echo '\n=== 3.7b ¿Los faltantes se concentran en ciertos años? ==='
SELECT  LEFT(fecha_evento, 4) AS anio,
        COUNT(*) AS hechos,
        COUNT(*) FILTER (WHERE clasificacion_de_la_vialidad = 'NA') AS clasif_na,
        COUNT(*) FILTER (WHERE origen = 'NA')                       AS origen_na,
        COUNT(*) FILTER (WHERE folio  = 'SD')                       AS folio_sd,
        COUNT(*) FILTER (WHERE sector = 'SD')                       AS sector_sd,
        COUNT(*) FILTER (WHERE hora_evento = 'NA')                  AS hora_na
FROM    staging.hechos
GROUP BY anio ORDER BY anio;

\echo '\n=== 3.7c Nulos en columnas propias de los archivos de vehículos y personas ==='
SELECT 'vehiculos.tipo_vehiculo' AS columna,
       COUNT(*) FILTER (WHERE tipo_vehiculo IN ('NA','SD','SIN DATO') OR tipo_vehiculo IS NULL) AS faltantes,
       COUNT(*) AS filas FROM staging.vehiculos
UNION ALL
SELECT 'personas_edad.edad',
       COUNT(*) FILTER (WHERE edad IN ('NA','SD') OR edad IS NULL), COUNT(*) FROM staging.personas_edad
UNION ALL
SELECT 'personas_sexo.sexo (Desconocido)',
       COUNT(*) FILTER (WHERE sexo = 'Desconocido' OR sexo IS NULL), COUNT(*) FROM staging.personas_sexo;


/* =============================================================================
   3.8 INCONSISTENCIAS
   Reglas de negocio que los datos deberían cumplir y cuántas filas las violan.
   Se reúnen en una sola tabla de "reglas" para leerlas de un vistazo.
============================================================================= */
\echo '\n=== 3.8a Resumen de reglas de consistencia violadas ==='
SELECT * FROM (
    SELECT 'Captura anterior al evento' AS regla, COUNT(*) AS filas
    FROM   staging.hechos
    WHERE  fecha_captura ~ '^\d{4}-\d{2}-\d{2}$' AND fecha_captura::date < fecha_evento::date
  UNION ALL
    SELECT 'Latitud fuera de la CDMX (19.0–19.6)', COUNT(*)
    FROM   staging.hechos
    -- CASE garantiza que solo se convierte lo que parece número
    -- (en SQL, OR no garantiza evaluación en cortocircuito)
    WHERE  (CASE WHEN latitud ~ '^-?\d+(\.\d+)?$' THEN latitud::numeric END
            NOT BETWEEN 19.0 AND 19.6) IS NOT FALSE   -- NULL (no numérico) también cuenta
  UNION ALL
    SELECT 'Longitud fuera de la CDMX (-99.4 a -98.9)', COUNT(*)
    FROM   staging.hechos
    WHERE  (CASE WHEN longitud ~ '^-?\d+(\.\d+)?$' THEN longitud::numeric END
            NOT BETWEEN -99.4 AND -98.9) IS NOT FALSE
  UNION ALL
    SELECT 'Edad mayor a 100 años', COUNT(*)
    FROM   staging.personas_edad WHERE edad ~ '^\d+$' AND edad::int > 100
  UNION ALL
    SELECT 'Alcaldía que no es de las 16 oficiales', COUNT(*)
    FROM   staging.hechos
    WHERE  alcaldia NOT IN ('ALVARO OBREGON','AZCAPOTZALCO','BENITO JUAREZ','COYOACAN',
                            'CUAJIMALPA','CUAUHTEMOC','GUSTAVO A MADERO','IZTACALCO',
                            'IZTAPALAPA','MAGDALENA CONTRERAS','MIGUEL HIDALGO',
                            'MILPA ALTA','TLAHUAC','TLALPAN','VENUSTIANO CARRANZA','XOCHIMILCO')
  UNION ALL
    SELECT 'Día de la semana inválido', COUNT(*)
    FROM   staging.hechos
    WHERE  dia NOT IN ('Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo')
  UNION ALL
    SELECT 'Zona vial fuera de 1–5', COUNT(*)
    FROM   staging.hechos WHERE zona_vial NOT IN ('1','2','3','4','5')
  UNION ALL
    SELECT 'Hecho sin ninguna víctima registrada', COUNT(*)
    FROM   staging.hechos
    WHERE  personas_lesionadas = '0' AND personas_fallecidas = '0'
  UNION ALL
    SELECT 'Hecho en hechos.csv sin fila en vehiculos.csv', COUNT(*)
    FROM   staging.hechos h
    WHERE  NOT EXISTS (SELECT 1 FROM staging.vehiculos v WHERE v.llave_hecho = h.llave_hecho)
  UNION ALL
    SELECT 'Fila de vehículos/personas sin hecho en hechos.csv', COUNT(*)
    FROM  (SELECT llave_hecho FROM staging.vehiculos
           UNION ALL SELECT llave_hecho FROM staging.personas_edad
           UNION ALL SELECT llave_hecho FROM staging.personas_sexo
           UNION ALL SELECT llave_hecho FROM staging.personas_tipo) x
    WHERE  NOT EXISTS (SELECT 1 FROM staging.hechos h WHERE h.llave_hecho = x.llave_hecho)
  UNION ALL
    SELECT 'Hecho con "Vehículo 2" pero sin "Vehículo 1"', COUNT(*)
    FROM  (SELECT llave_hecho FROM staging.vehiculos
           GROUP BY llave_hecho
           HAVING bool_or(no_vehiculo = 'Vehículo 2') AND NOT bool_or(no_vehiculo = 'Vehículo 1')) x
  UNION ALL
    SELECT 'Personas en edad.csv ≠ víctimas del hecho', COUNT(*)
    FROM   staging.hechos h
    JOIN  (SELECT llave_hecho, COUNT(*) AS n FROM staging.personas_edad GROUP BY llave_hecho) e
           USING (llave_hecho)
    WHERE  e.n <> h.personas_lesionadas::int + h.personas_fallecidas::int
) reglas
ORDER BY filas DESC;

\echo '\n=== 3.8b Muestra: valores corruptos en la columna dia ==='
SELECT  id_fila, fecha_evento, dia,
        (ARRAY['Domingo','Lunes','Martes','Miércoles','Jueves','Viernes','Sábado'])
            [EXTRACT(DOW FROM fecha_evento::date) + 1] AS dia_correcto
FROM    staging.hechos
WHERE   dia NOT IN ('Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo')
ORDER BY fecha_evento
LIMIT 10;

\echo '\n=== 3.8c Muestra: coordenadas imposibles ==='
SELECT  id_fila, latitud, longitud, colonia, alcaldia
FROM    staging.hechos
WHERE   (CASE WHEN latitud  ~ '^-?\d+(\.\d+)?$' THEN latitud::numeric  END NOT BETWEEN 19.0  AND 19.6)  IS NOT FALSE
   OR   (CASE WHEN longitud ~ '^-?\d+(\.\d+)?$' THEN longitud::numeric END NOT BETWEEN -99.4 AND -98.9) IS NOT FALSE
ORDER BY id_fila
LIMIT 10;

\echo '\n=== 3.8d Variantes de unidad_medica_de_apoyo que contienen ERUM (texto libre) ==='
SELECT  unidad_medica_de_apoyo, COUNT(*) AS n
FROM    staging.hechos
WHERE   unidad_medica_de_apoyo ILIKE '%ERUM%'
GROUP BY unidad_medica_de_apoyo
ORDER BY n DESC
LIMIT 15;
