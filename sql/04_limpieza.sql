/* =============================================================================
   04_limpieza.sql
   Fase 2 · Limpieza: de staging (TEXT crudo) a limpio (tipado y homologado)

   Principios:
     1. NUNCA se modifica staging. El esquema `limpio` se construye con
        CREATE TABLE ... AS SELECT; si una regla está mal, se corrige la
        consulta y se vuelve a ejecutar. Todo es reproducible.
     2. No se borra ningún registro. Un valor inválido se convierte en NULL
        y se marca con una bandera (flag_*), para poder auditarlo y medirlo.
     3. Trazabilidad: cada fila conserva id_fila (su línea en el CSV) y
        llave_hecho (la huella que la une con los otros archivos).
     4. Cada regla se justifica con un hallazgo del EDA (03_eda.sql).

   Ejecutar:  psql -d hechos_transito -f sql/04_limpieza.sql
============================================================================= */

DROP SCHEMA IF EXISTS limpio CASCADE;
CREATE SCHEMA limpio;
COMMENT ON SCHEMA limpio IS
  'Datos tipados, con nulos unificados y categorías homologadas. Insumo de la normalización.';

/* -----------------------------------------------------------------------------
   Función auxiliar: unifica los tres "disfraces" del nulo.
   'NA', 'SD', '' y espacios -> NULL. Además recorta y colapsa espacios.
----------------------------------------------------------------------------- */
CREATE FUNCTION limpio.fn_nulo(valor TEXT)
RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE
AS $$
    SELECT CASE
             WHEN btrim(valor) IN ('', 'NA', 'SD', 'SIN DATO') THEN NULL
             ELSE regexp_replace(btrim(valor), '\s+', ' ', 'g')
           END
$$;

/* -----------------------------------------------------------------------------
   Función auxiliar: convierte texto a número solo si tiene forma numérica.
   Evita que un valor basura aborte la consulta completa.
----------------------------------------------------------------------------- */
CREATE FUNCTION limpio.fn_numero(valor TEXT)
RETURNS NUMERIC
LANGUAGE sql IMMUTABLE PARALLEL SAFE
AS $$
    SELECT CASE WHEN valor ~ '^-?\d+(\.\d+)?$' THEN valor::numeric END
$$;


/* -----------------------------------------------------------------------------
   Función auxiliar: clasifica el nombre de un servicio médico en su institución.
   Se usa aquí y en la Fase 3 (donde se aplica a cada servicio por separado).
----------------------------------------------------------------------------- */
CREATE FUNCTION limpio.fn_institucion(servicio TEXT)
RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE
AS $$
    SELECT CASE
             WHEN servicio IS NULL                                THEN NULL
             WHEN servicio LIKE '%ERUM%'                          THEN 'ERUM'
             WHEN servicio ~ '(CRUZ ROJA|^CR$)'                   THEN 'CRUZ ROJA'
             WHEN servicio ~ '(PROTECCION CIVIL|(^|/)PC$)'        THEN 'PROTECCION CIVIL'
             WHEN servicio LIKE '%SAMU%'                          THEN 'SAMU'
             WHEN servicio LIKE '%CRUM%'                          THEN 'CRUM'
             WHEN servicio LIKE '%PARTICULAR%'                    THEN 'PARTICULAR'
             ELSE 'OTRA'
           END
$$;


/* =============================================================================
   1) limpio.hechos
============================================================================= */
CREATE TABLE limpio.hechos AS
WITH base AS (
    SELECT  h.*,
            limpio.fn_numero(h.latitud)  AS lat_num,
            limpio.fn_numero(h.longitud) AS lon_num
    FROM    staging.hechos h
),
coordenadas AS (
    SELECT  b.*,
            -- Regla C1: si la coordenada solo tiene el SIGNO invertido
            -- (p. ej. latitud -19.3 o longitud 99.1), se corrige el signo.
            -- Cualquier otro valor fuera de la CDMX se vuelve NULL: corregir
            -- un dígito "a ojo" sería inventar datos.
            CASE
              WHEN lat_num BETWEEN  19.0  AND  19.6  THEN lat_num
              WHEN lat_num BETWEEN -19.6  AND -19.0  THEN -lat_num
            END AS lat_ok,
            CASE
              WHEN lon_num BETWEEN -99.4  AND -98.9  THEN lon_num
              WHEN lon_num BETWEEN  98.9  AND  99.4  THEN -lon_num
            END AS lon_ok
    FROM    base b
),
alcaldia_moda AS (
    -- Regla A1: para alcaldías inválidas, se infiere la alcaldía más frecuente
    -- (moda) de los hechos con la misma colonia y el mismo sector.
    SELECT  colonia, sector, mode() WITHIN GROUP (ORDER BY alcaldia) AS alcaldia_inferida
    FROM    staging.hechos
    WHERE   alcaldia NOT IN ('AV INSURGENTES', 'GUSTAVO A. MADERO')
    GROUP BY colonia, sector
)
SELECT
    c.llave_hecho,
    c.id_fila,
    c.fecha_evento::date                                         AS fecha_evento,
    limpio.fn_nulo(c.hora_evento)::time                          AS hora_evento,
    upper(c.tipo_evento)                                         AS tipo_evento,
    limpio.fn_nulo(c.fecha_captura)::date                        AS fecha_captura,
    limpio.fn_nulo(c.folio)                                      AS folio,
    ROUND(c.lat_ok, 6)::numeric(9,6)                             AS latitud,
    ROUND(c.lon_ok, 6)::numeric(9,6)                             AS longitud,
    upper(limpio.fn_nulo(c.punto_1))                             AS punto_1,
    upper(limpio.fn_nulo(c.punto_2))                             AS punto_2,
    upper(limpio.fn_nulo(c.colonia))                             AS colonia,
    CASE c.alcaldia
         WHEN 'GUSTAVO A. MADERO' THEN 'GUSTAVO A MADERO'        -- Regla A2: punto sobrante
         WHEN 'AV INSURGENTES'    THEN am.alcaldia_inferida      -- Regla A1
         ELSE c.alcaldia
    END                                                          AS alcaldia,
    c.zona_vial::smallint                                        AS zona_vial,
    upper(limpio.fn_nulo(c.sector))                              AS sector,
    CASE                                                         -- Regla U1: policía a pie
         WHEN upper(c.unidad_a_cargo) IN ('PT', 'PIE TIERRA', 'CCO/PT') THEN 'PIE TIERRA'
         ELSE upper(limpio.fn_nulo(c.unidad_a_cargo))
    END                                                          AS unidad_a_cargo,
    CASE c.tipo_de_interseccion                                  -- Regla I1
         WHEN 'CRUZO'  THEN 'CRUZ'
         WHEN 'AJUSCO' THEN NULL                                 -- nombre de calle en campo equivocado
         ELSE c.tipo_de_interseccion
    END                                                          AS tipo_de_interseccion,
    CASE c.interseccion_semaforizada                             -- Regla I2: a booleano
         WHEN 'SI' THEN TRUE
         WHEN 'NO' THEN FALSE
         WHEN 'N'  THEN FALSE
    END                                                          AS interseccion_semaforizada,
    CASE WHEN c.clasificacion_de_la_vialidad = 'EJEVIAL' THEN 'EJE VIAL'
         ELSE limpio.fn_nulo(c.clasificacion_de_la_vialidad)
    END                                                          AS clasificacion_de_la_vialidad,
    CASE                                                         -- Regla S1: solo los 8 sentidos válidos
         WHEN c.sentido_de_circulacion IN ('P O', 'PO') THEN 'P-O'
         WHEN c.sentido_de_circulacion IN ('S-N','N-S','NP-SO','SO-NP',
                                           'P-O','O-P','SP-NO','NO-SP')
              THEN c.sentido_de_circulacion
    END                                                          AS sentido_de_circulacion,
    -- La columna `dia` se ELIMINA: es redundante (se deriva de fecha_evento)
    -- y tiene 48 valores incorrectos. Se puede recalcular cuando se necesite.
    c.prioridad,
    CASE                                                         -- Regla O1: homologar canal de reporte
         WHEN limpio.fn_nulo(c.origen) IS NULL OR c.origen = 'sábado' THEN NULL
         WHEN c.origen IN ('LLAMADA DEL 911','911 CDMX','911CDMX','911 CDMX CHAT',
                           'APP 911CDMX','MI C911E')            THEN 'SISTEMA 911'
         WHEN c.origen IN ('BOTON DE AUXILIO','BOTÓN DE AUXILIO','MI CALLE(BOTON)')
                                                                THEN 'BOTON DE AUXILIO'
         WHEN c.origen IN ('CAMARA','CÁMARA','VIDEO ANALISIS','LECTOR DE PLACAS')
                                                                THEN 'VIDEOVIGILANCIA'
         WHEN c.origen IN ('REDES SOCIALES','REDES','CIUDADANO Y WEB')
                                                                THEN 'REDES SOCIALES Y WEB'
         WHEN c.origen IN ('RADIO','PM')                        THEN c.origen
         ELSE 'OTROS'
    END                                                          AS origen,
    upper(limpio.fn_nulo(c.unidad_medica_de_apoyo))              AS unidad_medica_de_apoyo,
    -- Regla M1: institución médica (se clasifica el valor YA limpio, para que
    -- el mismo texto siempre reciba la misma institución)
    limpio.fn_institucion(upper(limpio.fn_nulo(c.unidad_medica_de_apoyo)))
                                                                 AS institucion_medica,
    limpio.fn_nulo(c.matricula_unidad_medica)                    AS matricula_unidad_medica,
    CASE c.trasladado_lesionados WHEN 'SI' THEN TRUE WHEN 'NO' THEN FALSE END
                                                                 AS trasladado_lesionados,
    c.personas_lesionadas::smallint                              AS personas_lesionadas,
    c.personas_fallecidas::smallint                              AS personas_fallecidas,
    -- Banderas de calidad: el dato se conserva, la anomalía queda documentada
    (limpio.fn_nulo(c.fecha_captura)::date < c.fecha_evento::date) IS TRUE
                                                                 AS flag_captura_previa,
    (c.lat_ok IS NULL OR c.lon_ok IS NULL)                       AS flag_coordenada_invalida,
    (c.lat_ok IS DISTINCT FROM c.lat_num
       OR c.lon_ok IS DISTINCT FROM c.lon_num)                   AS flag_coordenada_corregida
FROM    coordenadas c
LEFT JOIN alcaldia_moda am
       ON am.colonia = c.colonia AND am.sector = c.sector;

ALTER TABLE limpio.hechos ADD PRIMARY KEY (llave_hecho);


/* =============================================================================
   2) limpio.vehiculos — solo las columnas propias (las del hecho ya están
      en limpio.hechos; repetirlas sería volver a desnormalizar)
============================================================================= */
CREATE TABLE limpio.vehiculos AS
SELECT  llave_hecho,
        id_fila,
        substring(no_vehiculo FROM '\d+')::smallint   AS no_vehiculo,   -- 'Vehículo 2' -> 2
        limpio.fn_nulo(tipo_vehiculo)                 AS tipo_vehiculo  -- 'SIN DATO','NA' -> NULL
FROM    staging.vehiculos;

ALTER TABLE limpio.vehiculos ADD PRIMARY KEY (llave_hecho, no_vehiculo);


/* =============================================================================
   3) limpio.personas_edad — una fila por persona. No existe llave natural
      (dos personas de 30 años en el mismo hecho son filas idénticas), por eso
      la llave es id_fila.
============================================================================= */
CREATE TABLE limpio.personas_edad AS
SELECT  id_fila,
        llave_hecho,
        upper(condicion_persona)                            AS condicion_persona,
        CASE WHEN edad ~ '^\d+$' AND edad::int <= 100
             THEN edad::smallint END                        AS edad,        -- Regla E1
        (edad ~ '^\d+$' AND edad::int > 100)                AS flag_edad_invalida
FROM    staging.personas_edad;

ALTER TABLE limpio.personas_edad ADD PRIMARY KEY (id_fila);


/* =============================================================================
   4) limpio.personas_sexo y 5) limpio.personas_tipo — conteos por grupo
============================================================================= */
CREATE TABLE limpio.personas_sexo AS
SELECT  llave_hecho,
        upper(sexo)                 AS sexo,
        upper(condicion_persona)    AS condicion_persona,
        total::smallint             AS total
FROM    staging.personas_sexo;

ALTER TABLE limpio.personas_sexo ADD PRIMARY KEY (llave_hecho, sexo, condicion_persona);

CREATE TABLE limpio.personas_tipo AS
SELECT  llave_hecho,
        upper(tipo_persona)         AS tipo_persona,
        upper(condicion_persona)    AS condicion_persona,
        total::smallint             AS total
FROM    staging.personas_tipo;

ALTER TABLE limpio.personas_tipo ADD PRIMARY KEY (llave_hecho, tipo_persona, condicion_persona);


/* =============================================================================
   VERIFICACIÓN
   a) Ninguna fila se perdió entre staging y limpio.
   b) Cuántas filas tocó cada regla.
============================================================================= */
\echo '\n=== Conservación de filas: staging vs. limpio ==='
SELECT 'hechos' AS tabla,
       (SELECT COUNT(*) FROM staging.hechos) AS staging, (SELECT COUNT(*) FROM limpio.hechos) AS limpio
UNION ALL SELECT 'vehiculos',
       (SELECT COUNT(*) FROM staging.vehiculos), (SELECT COUNT(*) FROM limpio.vehiculos)
UNION ALL SELECT 'personas_edad',
       (SELECT COUNT(*) FROM staging.personas_edad), (SELECT COUNT(*) FROM limpio.personas_edad)
UNION ALL SELECT 'personas_sexo',
       (SELECT COUNT(*) FROM staging.personas_sexo), (SELECT COUNT(*) FROM limpio.personas_sexo)
UNION ALL SELECT 'personas_tipo',
       (SELECT COUNT(*) FROM staging.personas_tipo), (SELECT COUNT(*) FROM limpio.personas_tipo);

\echo '\n=== Banderas de calidad ==='
SELECT  COUNT(*) FILTER (WHERE flag_captura_previa)       AS captura_previa,
        COUNT(*) FILTER (WHERE flag_coordenada_invalida)  AS coordenada_invalida,
        COUNT(*) FILTER (WHERE flag_coordenada_corregida
                           AND NOT flag_coordenada_invalida) AS signo_corregido,
        (SELECT COUNT(*) FROM limpio.personas_edad WHERE flag_edad_invalida) AS edad_invalida
FROM    limpio.hechos;

\echo '\n=== Categorías resultantes ==='
SELECT 'alcaldia' AS columna, COUNT(DISTINCT alcaldia) AS distintos FROM limpio.hechos
UNION ALL SELECT 'origen',                 COUNT(DISTINCT origen)                 FROM limpio.hechos
UNION ALL SELECT 'institucion_medica',     COUNT(DISTINCT institucion_medica)     FROM limpio.hechos
UNION ALL SELECT 'tipo_de_interseccion',   COUNT(DISTINCT tipo_de_interseccion)   FROM limpio.hechos
UNION ALL SELECT 'sentido_de_circulacion', COUNT(DISTINCT sentido_de_circulacion) FROM limpio.hechos
UNION ALL SELECT 'clasificacion_vialidad', COUNT(DISTINCT clasificacion_de_la_vialidad) FROM limpio.hechos;

\echo '\n=== Origen homologado ==='
SELECT origen, COUNT(*) AS hechos,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM   limpio.hechos GROUP BY origen ORDER BY hechos DESC;

\echo '\n=== Institución médica homologada ==='
SELECT institucion_medica, COUNT(*) AS hechos,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM   limpio.hechos GROUP BY institucion_medica ORDER BY hechos DESC;
