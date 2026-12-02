/* =============================================================================
   09_analisis.sql
   Fase 4 · Consultas avanzadas para responder las preguntas de investigación

   Objetivo: ¿qué territorios y qué personas usuarias de la vía cargan de forma
   desproporcionada con el costo humano de la movilidad en la CDMX, y qué papel
   juega el transporte público?

   Estructura:
     0. Capa analítica: vista con atributos ENRIQUECIDOS (derivados de los
        atributos naturales) que reutilizan todas las consultas.
     Cada consulta se guarda como VISTA en el esquema `analisis` (a1_..., e2_...)
     y después se muestra con SELECT. Así el mismo resultado se puede exportar
     (10_exportar_resultados.sql), graficar o consultar desde la API sin
     copiar la lógica.
     A. Desigualdad territorial ............ (pregunta 1)
     B. Vulnerabilidad de personas usuarias  (pregunta 2)
     C. Transporte público ................. (pregunta 3)
     D. Patrones temporales ................ (pregunta 4)
     E. Infraestructura .................... (pregunta 5)

   Métrica central — LETALIDAD:
       letalidad (%) = fallecidas / (lesionadas + fallecidas) × 100
   Mide qué tan grave es un hecho cuando ocurre, y a diferencia de los conteos
   NO depende de cuántos hechos se registraron cada año (ver advertencia de la
   ADIP en la sección 1.14 del README).

   Ejecutar:  psql -d hechos_transito -f sql/09_analisis.sql
============================================================================= */

\pset footer off

DROP SCHEMA IF EXISTS analisis CASCADE;
CREATE SCHEMA analisis;
COMMENT ON SCHEMA analisis IS 'Una vista por consulta de la Fase 4.';


/* =============================================================================
   0. CAPA ANALÍTICA
   Una vista no almacena datos (no rompe la normalización): solo da nombre a
   cálculos que de otro modo repetiríamos en cada consulta.
============================================================================= */
CREATE OR REPLACE VIEW vial.v_hecho_analitico AS
SELECT  v.*,
        EXTRACT(HOUR FROM v.hora_evento)::int                        AS hora,
        CASE
          WHEN v.hora_evento IS NULL                  THEN 'Sin hora'
          WHEN EXTRACT(HOUR FROM v.hora_evento) <  6  THEN '1 Madrugada (00-05)'
          WHEN EXTRACT(HOUR FROM v.hora_evento) < 12  THEN '2 Mañana (06-11)'
          WHEN EXTRACT(HOUR FROM v.hora_evento) < 18  THEN '3 Tarde (12-17)'
          ELSE                                             '4 Noche (18-23)'
        END                                                          AS franja_horaria,
        EXTRACT(ISODOW FROM v.fecha_evento) IN (6, 7)                AS fin_de_semana,
        v.personas_lesionadas + v.personas_fallecidas                AS victimas,
        EXISTS (SELECT 1
                FROM   vial.vehiculo_involucrado vi
                JOIN   vial.tipo_vehiculo tv USING (id_tipo_vehiculo)
                WHERE  vi.id_hecho = v.id_hecho
                  AND  tv.categoria LIKE 'TRANSPORTE PUBLICO%')      AS con_transporte_publico,
        EXISTS (SELECT 1
                FROM   vial.vehiculo_involucrado vi
                JOIN   vial.tipo_vehiculo tv USING (id_tipo_vehiculo)
                WHERE  vi.id_hecho = v.id_hecho
                  AND  tv.categoria = 'MOTOCICLETA')                 AS con_motocicleta
FROM    vial.v_hecho v;

COMMENT ON VIEW vial.v_hecho_analitico IS
  'v_hecho + atributos enriquecidos: franja horaria, fin de semana, víctimas, presencia de transporte público y motocicleta.';


/* =============================================================================
   A. DESIGUALDAD TERRITORIAL
============================================================================= */

\echo '\n=== A1. Alcaldías: conteo absoluto vs. tasa por población vs. letalidad (2018–2023) ==='
-- Tres rankings con RANK() OVER: la misma alcaldía puede ser 1.ª en un
-- criterio y 10.ª en otro. Esa diferencia es el hallazgo.
-- Tasa anual por 100 mil habitantes = víctimas / población / 6 años × 100 000
CREATE VIEW analisis.a1_alcaldias AS
WITH por_alcaldia AS (
    SELECT  a.nombre_oficial                         AS alcaldia,
            a.poblacion_2020,
            COUNT(*)                                 AS hechos,
            SUM(h.victimas)                          AS victimas,
            SUM(h.personas_fallecidas)               AS fallecidas
    FROM    vial.v_hecho_analitico h
    JOIN    vial.alcaldia a USING (id_alcaldia)
    GROUP BY a.nombre_oficial, a.poblacion_2020
)
SELECT  alcaldia,
        hechos,
        victimas,
        fallecidas,
        ROUND(100.0 * hechos / SUM(hechos) OVER (), 1)                         AS pct_hechos,
        ROUND(100.0 * SUM(hechos) OVER (ORDER BY hechos DESC)
                    / SUM(hechos) OVER (), 1)                                  AS pct_acumulado,
        ROUND(victimas * 100000.0 / poblacion_2020 / 6, 1)                     AS victimas_100k_anual,
        ROUND(100.0 * fallecidas / victimas, 2)                                AS letalidad_pct,
        RANK() OVER (ORDER BY hechos DESC)                                     AS rk_conteo,
        RANK() OVER (ORDER BY victimas * 1.0 / poblacion_2020 DESC)            AS rk_tasa,
        RANK() OVER (ORDER BY fallecidas * 1.0 / victimas DESC)                AS rk_letalidad
FROM    por_alcaldia
ORDER BY hechos DESC;
SELECT * FROM analisis.a1_alcaldias;


\echo '\n=== A2. Colonias críticas: top 3 por víctimas dentro de las 5 alcaldías con más hechos ==='
-- DENSE_RANK() OVER (PARTITION BY alcaldía): el ranking se reinicia en cada
-- alcaldía. SUM() OVER (PARTITION BY alcaldía) da el total de la alcaldía
-- sin un segundo GROUP BY, para calcular qué parte concentra cada colonia.
CREATE VIEW analisis.a2_colonias_criticas AS
WITH por_colonia AS (
    SELECT  h.alcaldia, h.colonia,
            SUM(h.victimas)            AS victimas,
            SUM(h.personas_fallecidas) AS fallecidas
    FROM    vial.v_hecho_analitico h
    GROUP BY h.alcaldia, h.colonia
),
rankeada AS (
    SELECT  *,
            DENSE_RANK() OVER (PARTITION BY alcaldia ORDER BY victimas DESC) AS rk_en_alcaldia,
            ROUND(100.0 * victimas / SUM(victimas) OVER (PARTITION BY alcaldia), 1)
                                                                             AS pct_de_su_alcaldia,
            SUM(victimas) OVER (PARTITION BY alcaldia)                       AS victimas_alcaldia
    FROM    por_colonia
)
SELECT  alcaldia, rk_en_alcaldia, colonia, victimas, fallecidas, pct_de_su_alcaldia
FROM    rankeada
WHERE   rk_en_alcaldia <= 3
  AND   alcaldia IN (SELECT alcaldia FROM vial.v_hecho_analitico
                     GROUP BY alcaldia ORDER BY COUNT(*) DESC LIMIT 5)
ORDER BY victimas_alcaldia DESC, rk_en_alcaldia;
SELECT * FROM analisis.a2_colonias_criticas;


/* =============================================================================
   B. VULNERABILIDAD DE LAS PERSONAS USUARIAS
============================================================================= */

\echo '\n=== B1. Víctimas por tipo de persona usuaria (2020–2023): participación y letalidad ==='
-- La razón de letalidad compara cada grupo contra las personas conductoras
-- (las más protegidas). MAX(...) FILTER (...) OVER () "busca" el valor de
-- referencia en otra fila sin un JOIN adicional.
CREATE VIEW analisis.b1_tipo_persona AS
WITH por_tipo AS (
    SELECT  tipo_persona,
            SUM(total) FILTER (WHERE condicion = 'LESIONADA') AS lesionadas,
            SUM(total) FILTER (WHERE condicion = 'FALLECIDA') AS fallecidas,
            SUM(total)                                        AS victimas
    FROM    vial.victimas_por_tipo
    GROUP BY tipo_persona
),
con_letalidad AS (
    SELECT *, 100.0 * fallecidas / victimas AS letalidad FROM por_tipo
)
SELECT  tipo_persona,
        victimas,
        fallecidas,
        ROUND(100.0 * victimas   / SUM(victimas)   OVER (), 1)        AS pct_victimas,
        ROUND(100.0 * fallecidas / SUM(fallecidas) OVER (), 1)        AS pct_fallecidas,
        ROUND(letalidad, 2)                                           AS letalidad_pct,
        ROUND(letalidad / MAX(letalidad) FILTER (WHERE tipo_persona = 'CONDUCTORA') OVER (), 1)
                                                                      AS veces_vs_conductora
FROM    con_letalidad
ORDER BY letalidad DESC;
SELECT * FROM analisis.b1_tipo_persona;


\echo '\n=== B2. Evolución de la composición de víctimas por tipo (2020–2023) ==='
-- La participación dentro de cada año (PARTITION BY anio) SÍ es comparable
-- entre años aunque el volumen de registros cambie. LAG() trae el valor del
-- año anterior del MISMO tipo para medir el cambio en puntos porcentuales.
CREATE VIEW analisis.b2_tipo_persona_anual AS
WITH anual AS (
    SELECT  EXTRACT(YEAR FROM h.fecha_evento)::int AS anio,
            t.tipo_persona,
            SUM(t.total)                           AS victimas
    FROM    vial.victimas_por_tipo t
    JOIN    vial.hecho h USING (id_hecho)
    GROUP BY 1, 2
),
participacion AS (
    SELECT  *, 100.0 * victimas / SUM(victimas) OVER (PARTITION BY anio) AS pct
    FROM    anual
)
SELECT  tipo_persona, anio, victimas,
        ROUND(pct, 1)                                                          AS pct_del_anio,
        ROUND(pct - LAG(pct) OVER (PARTITION BY tipo_persona ORDER BY anio), 1) AS cambio_pp
FROM    participacion
ORDER BY tipo_persona, anio;
SELECT * FROM analisis.b2_tipo_persona_anual;


\echo '\n=== B3. Letalidad por grupo de edad (atributo enriquecido) ==='
CREATE VIEW analisis.b3_grupo_edad AS
WITH por_edad AS (
    SELECT  CASE
              WHEN edad IS NULL THEN '7 Sin dato'
              WHEN edad < 15    THEN '1 0-14'
              WHEN edad < 30    THEN '2 15-29'
              WHEN edad < 45    THEN '3 30-44'
              WHEN edad < 60    THEN '4 45-59'
              WHEN edad < 75    THEN '5 60-74'
              ELSE                   '6 75+'
            END                                         AS grupo_edad,
            COUNT(*)                                    AS victimas,
            COUNT(*) FILTER (WHERE condicion = 'FALLECIDA') AS fallecidas
    FROM    vial.victima
    GROUP BY 1
)
SELECT  substring(grupo_edad FROM 3)                       AS grupo_edad,
        victimas,
        fallecidas,
        ROUND(100.0 * victimas / SUM(victimas) OVER (), 1) AS pct_victimas,
        ROUND(100.0 * fallecidas / victimas, 2)            AS letalidad_pct
FROM    por_edad
ORDER BY grupo_edad;
SELECT * FROM analisis.b3_grupo_edad;


\echo '\n=== B4. Letalidad por sexo ==='
CREATE VIEW analisis.b4_sexo AS
SELECT  sexo,
        SUM(total)                                                         AS victimas,
        SUM(total) FILTER (WHERE condicion = 'FALLECIDA')                  AS fallecidas,
        ROUND(100.0 * SUM(total) / SUM(SUM(total)) OVER (), 1)             AS pct_victimas,
        ROUND(100.0 * SUM(total) FILTER (WHERE condicion = 'FALLECIDA') / SUM(total), 2)
                                                                           AS letalidad_pct
FROM    vial.victimas_por_sexo
GROUP BY sexo
ORDER BY victimas DESC;
SELECT * FROM analisis.b4_sexo;


/* =============================================================================
   C. TRANSPORTE PÚBLICO
============================================================================= */

\echo '\n=== C1. Hechos con y sin transporte público colectivo o taxi ==='
CREATE VIEW analisis.c1_con_sin_transporte_publico AS
SELECT  CASE WHEN con_transporte_publico THEN 'Con transporte público'
             ELSE 'Sin transporte público' END                         AS grupo,
        COUNT(*)                                                       AS hechos,
        ROUND(AVG(victimas), 2)                                        AS victimas_por_hecho,
        ROUND(100.0 * COUNT(*) FILTER (WHERE victimas >= 3) / COUNT(*), 1) AS pct_hechos_3mas_victimas,
        ROUND(100.0 * COUNT(*) FILTER (WHERE tipo_evento = 'ATROPELLADO') / COUNT(*), 1) AS pct_atropellos,
        ROUND(100.0 * SUM(personas_fallecidas) / SUM(victimas), 2)     AS letalidad_pct
FROM    vial.v_hecho_analitico
GROUP BY 1;
SELECT * FROM analisis.c1_con_sin_transporte_publico;


\echo '\n=== C2. Perfil por tipo de vehículo involucrado ==='
-- Un hecho cuenta una vez por cada TIPO de vehículo presente (DISTINCT), para
-- que un choque entre dos microbuses no se cuente doble.
CREATE VIEW analisis.c2_tipo_vehiculo AS
WITH hecho_tipo AS (
    SELECT DISTINCT vi.id_hecho, tv.nombre AS tipo_vehiculo, tv.categoria
    FROM   vial.vehiculo_involucrado vi
    JOIN   vial.tipo_vehiculo tv USING (id_tipo_vehiculo)
)
SELECT  ht.tipo_vehiculo,
        ht.categoria,
        COUNT(*)                                                            AS hechos,
        ROUND(AVG(h.victimas), 2)                                           AS victimas_por_hecho,
        ROUND(100.0 * COUNT(*) FILTER (WHERE h.tipo_evento = 'ATROPELLADO') / COUNT(*), 1)
                                                                            AS pct_atropellos,
        ROUND(100.0 * COUNT(*) FILTER (WHERE h.tipo_evento = 'CAIDA DE PASAJERO') / COUNT(*), 1)
                                                                            AS pct_caida_pasajero,
        ROUND(100.0 * SUM(h.personas_fallecidas) / SUM(h.victimas), 2)      AS letalidad_pct
FROM    hecho_tipo ht
JOIN    vial.v_hecho_analitico h USING (id_hecho)
WHERE   ht.categoria LIKE 'TRANSPORTE PUBLICO%'
   OR   ht.tipo_vehiculo IN ('AUTOMOVIL', 'MOTOCICLETA', 'CAMION DE CARGA', 'BICICLETA')
GROUP BY ht.tipo_vehiculo, ht.categoria
HAVING  COUNT(*) >= 100                     -- se excluyen tipos con muy pocos casos
ORDER BY victimas_por_hecho DESC;
SELECT * FROM analisis.c2_tipo_vehiculo;


\echo '\n=== C3. Peso del transporte público colectivo en cada alcaldía ==='
CREATE VIEW analisis.c3_transporte_publico_alcaldia AS
SELECT  alcaldia,
        COUNT(*)                                                       AS hechos,
        COUNT(*) FILTER (WHERE con_transporte_publico)                 AS con_tp,
        ROUND(100.0 * COUNT(*) FILTER (WHERE con_transporte_publico) / COUNT(*), 1) AS pct_con_tp,
        RANK() OVER (ORDER BY 1.0 * COUNT(*) FILTER (WHERE con_transporte_publico) / COUNT(*) DESC)
                                                                       AS rk
FROM    vial.v_hecho_analitico
GROUP BY alcaldia
ORDER BY rk;
SELECT * FROM analisis.c3_transporte_publico_alcaldia;


/* =============================================================================
   D. PATRONES TEMPORALES
============================================================================= */

\echo '\n=== D1. Franja horaria × tipo de día: volumen y letalidad ==='
CREATE VIEW analisis.d1_franja_dia AS
SELECT  substring(franja_horaria FROM 3)                               AS franja,
        CASE WHEN fin_de_semana THEN 'Fin de semana' ELSE 'Entre semana' END AS dia,
        COUNT(*)                                                       AS hechos,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)             AS pct_hechos,
        ROUND(100.0 * SUM(personas_fallecidas) / SUM(victimas), 2)     AS letalidad_pct
FROM    vial.v_hecho_analitico
WHERE   franja_horaria <> 'Sin hora'
GROUP BY franja_horaria, fin_de_semana
ORDER BY franja_horaria, fin_de_semana;
SELECT * FROM analisis.d1_franja_dia;


\echo '\n=== D2. Hechos y letalidad por hora del día (con rankings) ==='
CREATE VIEW analisis.d2_hora AS
WITH por_hora AS (
    SELECT  hora,
            COUNT(*)                                                   AS hechos,
            SUM(personas_fallecidas)                                   AS fallecidas,
            100.0 * SUM(personas_fallecidas) / SUM(victimas)           AS letalidad
    FROM    vial.v_hecho_analitico
    WHERE   hora IS NOT NULL
    GROUP BY hora
)
SELECT  hora, hechos, fallecidas, ROUND(letalidad, 2) AS letalidad_pct,
        RANK() OVER (ORDER BY letalidad DESC) AS rk_letalidad,
        RANK() OVER (ORDER BY hechos DESC)    AS rk_hechos
FROM    por_hora
ORDER BY hora;
SELECT * FROM analisis.d2_hora;


\echo '\n=== D3. Serie mensual: hechos, promedio móvil de 3 meses y % con motocicleta ==='
-- AVG() OVER (ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) suaviza la serie
-- promediando cada mes con los dos anteriores. La participación de la
-- motocicleta es una proporción: sí se puede comparar entre años.
CREATE VIEW analisis.d3_serie_mensual AS
WITH mensual AS (
    SELECT  date_trunc('month', fecha_evento)::date                    AS mes,
            COUNT(*)                                                   AS hechos,
            100.0 * COUNT(*) FILTER (WHERE con_motocicleta) / COUNT(*) AS pct_moto
    FROM    vial.v_hecho_analitico
    GROUP BY 1
)
SELECT  mes,
        hechos,
        ROUND(AVG(hechos) OVER (ORDER BY mes ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0) AS media_movil_3m,
        ROUND(pct_moto, 1)                                                                  AS pct_con_moto
FROM    mensual
ORDER BY mes;
SELECT * FROM analisis.d3_serie_mensual;

\echo '\n=== D3b. Resumen anual de la participación de la motocicleta ==='
CREATE VIEW analisis.d3b_moto_anual AS
SELECT  anio,
        COUNT(*)                                                         AS hechos,
        ROUND(100.0 * COUNT(*) FILTER (WHERE con_motocicleta) / COUNT(*), 1) AS pct_con_moto,
        ROUND(100.0 * COUNT(*) FILTER (WHERE con_motocicleta) / COUNT(*)
              - LAG(100.0 * COUNT(*) FILTER (WHERE con_motocicleta) / COUNT(*)) OVER (ORDER BY anio), 1)
                                                                         AS cambio_pp
FROM    vial.v_hecho_analitico
GROUP BY anio
ORDER BY anio;
SELECT * FROM analisis.d3b_moto_anual;


/* =============================================================================
   E. INFRAESTRUCTURA (solo 2020–2023: en 2018–2019 no se capturaba)
============================================================================= */

\echo '\n=== E1. Intersección con y sin semáforo (2020–2023) ==='
CREATE VIEW analisis.e1_semaforo AS
SELECT  CASE interseccion_semaforizada WHEN TRUE THEN 'Con semáforo' ELSE 'Sin semáforo' END AS interseccion,
        COUNT(*)                                                       AS hechos,
        ROUND(100.0 * COUNT(*) FILTER (WHERE tipo_evento = 'ATROPELLADO') / COUNT(*), 1) AS pct_atropellos,
        ROUND(AVG(victimas), 2)                                        AS victimas_por_hecho,
        ROUND(100.0 * SUM(personas_fallecidas) / SUM(victimas), 2)     AS letalidad_pct
FROM    vial.v_hecho_analitico
WHERE   anio >= 2020 AND interseccion_semaforizada IS NOT NULL
GROUP BY interseccion_semaforizada
ORDER BY interseccion;
SELECT * FROM analisis.e1_semaforo;


\echo '\n=== E2. Clasificación de la vialidad (2020–2023) ==='
CREATE VIEW analisis.e2_vialidad AS
SELECT  clasificacion_vialidad,
        COUNT(*)                                                       AS hechos,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)             AS pct_hechos,
        ROUND(100.0 * COUNT(*) FILTER (WHERE tipo_evento = 'ATROPELLADO') / COUNT(*), 1) AS pct_atropellos,
        ROUND(100.0 * SUM(personas_fallecidas) / SUM(victimas), 2)     AS letalidad_pct,
        RANK() OVER (ORDER BY 1.0 * SUM(personas_fallecidas) / SUM(victimas) DESC) AS rk_letalidad
FROM    vial.v_hecho_analitico
WHERE   anio >= 2020 AND clasificacion_vialidad IS NOT NULL
GROUP BY clasificacion_vialidad
ORDER BY rk_letalidad;
SELECT * FROM analisis.e2_vialidad;
