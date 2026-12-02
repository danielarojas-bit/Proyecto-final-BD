/* =============================================================================
   01_staging_ddl.sql
   Fase 2 · Creación de las tablas de staging (datos crudos)

   Idea central: el staging es una "fotocopia fiel" de los CSV.
     - Todas las columnas de datos son TEXT: así COPY nunca falla por un valor
       como 'NA', 'SD' o '19454066' en una columna que "debería" ser numérica.
       Los errores se diagnostican después con SQL, no se pierden en la carga.
     - No hay llaves primarias de negocio ni restricciones: todavía no sabemos
       qué es único (spoiler: el folio NO lo es).
     - Se agregan solo dos columnas técnicas, que no alteran el dato original:
         id_fila      -> número de fila del archivo, para rastrear cualquier
                         registro hasta su origen.
         llave_hecho  -> "huella digital" (hash MD5) de las 21 columnas que
                         describen el hecho. Como el folio no es confiable,
                         esta huella es lo que permite saber que una fila de
                         vehiculos.csv y una de hechos.csv hablan del mismo hecho.

   Ejecutar desde la raíz del repositorio:
     psql -d hechos_transito -f sql/01_staging_ddl.sql
============================================================================= */

DROP SCHEMA IF EXISTS staging CASCADE;
CREATE SCHEMA staging;
COMMENT ON SCHEMA staging IS
  'Datos crudos tal como vienen en los CSV del Portal de Datos Abiertos CDMX (todo TEXT).';

/* -----------------------------------------------------------------------------
   Función auxiliar: huella digital del hecho.
   Recibe las 21 columnas comunes y devuelve su MD5. Los nulos se representan
   con '∅' para que (NULL, 'A') y ('', 'A') no produzcan la misma huella.
   Se declara IMMUTABLE (mismo input -> mismo output, siempre) porque es un
   requisito para usarla en una columna generada.
----------------------------------------------------------------------------- */
CREATE FUNCTION staging.fn_llave_hecho(VARIADIC campos TEXT[])
RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE
AS $$ SELECT md5(array_to_string(campos, '|', '∅')) $$;

/* -----------------------------------------------------------------------------
   1) hechos.csv — un registro por hecho de tránsito
----------------------------------------------------------------------------- */
CREATE TABLE staging.hechos (
    id_fila                       BIGINT GENERATED ALWAYS AS IDENTITY,
    fecha_evento                  TEXT,
    hora_evento                   TEXT,
    tipo_evento                   TEXT,
    fecha_captura                 TEXT,
    folio                         TEXT,
    latitud                       TEXT,
    longitud                      TEXT,
    punto_1                       TEXT,
    punto_2                       TEXT,
    colonia                       TEXT,
    alcaldia                      TEXT,
    zona_vial                     TEXT,
    sector                        TEXT,
    unidad_a_cargo                TEXT,
    tipo_de_interseccion          TEXT,
    interseccion_semaforizada     TEXT,
    clasificacion_de_la_vialidad  TEXT,
    sentido_de_circulacion        TEXT,
    dia                           TEXT,
    prioridad                     TEXT,
    origen                        TEXT,
    unidad_medica_de_apoyo        TEXT,
    matricula_unidad_medica       TEXT,
    trasladado_lesionados         TEXT,
    personas_fallecidas           TEXT,
    personas_lesionadas           TEXT,
    llave_hecho TEXT GENERATED ALWAYS AS (staging.fn_llave_hecho(
        fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud,
        longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector,
        unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada,
        clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad,
        origen)) STORED
);

/* -----------------------------------------------------------------------------
   2) vehiculos.csv — un registro por vehículo involucrado en un hecho
----------------------------------------------------------------------------- */
CREATE TABLE staging.vehiculos (
    id_fila                       BIGINT GENERATED ALWAYS AS IDENTITY,
    fecha_evento                  TEXT,
    hora_evento                   TEXT,
    tipo_evento                   TEXT,
    fecha_captura                 TEXT,
    folio                         TEXT,
    latitud                       TEXT,
    longitud                      TEXT,
    punto_1                       TEXT,
    punto_2                       TEXT,
    colonia                       TEXT,
    alcaldia                      TEXT,
    zona_vial                     TEXT,
    sector                        TEXT,
    unidad_a_cargo                TEXT,
    tipo_de_interseccion          TEXT,
    interseccion_semaforizada     TEXT,
    clasificacion_de_la_vialidad  TEXT,
    sentido_de_circulacion        TEXT,
    dia                           TEXT,
    prioridad                     TEXT,
    origen                        TEXT,
    unidad_medica_de_apoyo        TEXT,
    matricula_unidad_medica       TEXT,
    trasladado_lesionados         TEXT,
    no_vehiculo                   TEXT,
    tipo_vehiculo                 TEXT,
    llave_hecho TEXT GENERATED ALWAYS AS (staging.fn_llave_hecho(
        fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud,
        longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector,
        unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada,
        clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad,
        origen)) STORED
);

/* -----------------------------------------------------------------------------
   3) personas_edad.csv — un registro por persona lesionada o fallecida
----------------------------------------------------------------------------- */
CREATE TABLE staging.personas_edad (
    id_fila                       BIGINT GENERATED ALWAYS AS IDENTITY,
    fecha_evento                  TEXT,
    hora_evento                   TEXT,
    tipo_evento                   TEXT,
    fecha_captura                 TEXT,
    folio                         TEXT,
    latitud                       TEXT,
    longitud                      TEXT,
    punto_1                       TEXT,
    punto_2                       TEXT,
    colonia                       TEXT,
    alcaldia                      TEXT,
    zona_vial                     TEXT,
    sector                        TEXT,
    unidad_a_cargo                TEXT,
    tipo_de_interseccion          TEXT,
    interseccion_semaforizada     TEXT,
    clasificacion_de_la_vialidad  TEXT,
    sentido_de_circulacion        TEXT,
    dia                           TEXT,
    prioridad                     TEXT,
    origen                        TEXT,
    condicion_persona             TEXT,
    edad                          TEXT,
    llave_hecho TEXT GENERATED ALWAYS AS (staging.fn_llave_hecho(
        fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud,
        longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector,
        unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada,
        clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad,
        origen)) STORED
);

/* -----------------------------------------------------------------------------
   4) personas_sexo.csv — conteo de víctimas por (sexo, condición) en un hecho
----------------------------------------------------------------------------- */
CREATE TABLE staging.personas_sexo (
    id_fila                       BIGINT GENERATED ALWAYS AS IDENTITY,
    fecha_evento                  TEXT,
    hora_evento                   TEXT,
    tipo_evento                   TEXT,
    fecha_captura                 TEXT,
    folio                         TEXT,
    latitud                       TEXT,
    longitud                      TEXT,
    punto_1                       TEXT,
    punto_2                       TEXT,
    colonia                       TEXT,
    alcaldia                      TEXT,
    zona_vial                     TEXT,
    sector                        TEXT,
    unidad_a_cargo                TEXT,
    tipo_de_interseccion          TEXT,
    interseccion_semaforizada     TEXT,
    clasificacion_de_la_vialidad  TEXT,
    sentido_de_circulacion        TEXT,
    dia                           TEXT,
    prioridad                     TEXT,
    origen                        TEXT,
    sexo                          TEXT,
    condicion_persona             TEXT,
    total                         TEXT,
    llave_hecho TEXT GENERATED ALWAYS AS (staging.fn_llave_hecho(
        fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud,
        longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector,
        unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada,
        clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad,
        origen)) STORED
);

/* -----------------------------------------------------------------------------
   5) personas_tipo.csv — conteo de víctimas por (tipo de persona, condición)
----------------------------------------------------------------------------- */
CREATE TABLE staging.personas_tipo (
    id_fila                       BIGINT GENERATED ALWAYS AS IDENTITY,
    fecha_evento                  TEXT,
    hora_evento                   TEXT,
    tipo_evento                   TEXT,
    fecha_captura                 TEXT,
    folio                         TEXT,
    latitud                       TEXT,
    longitud                      TEXT,
    punto_1                       TEXT,
    punto_2                       TEXT,
    colonia                       TEXT,
    alcaldia                      TEXT,
    zona_vial                     TEXT,
    sector                        TEXT,
    unidad_a_cargo                TEXT,
    tipo_de_interseccion          TEXT,
    interseccion_semaforizada     TEXT,
    clasificacion_de_la_vialidad  TEXT,
    sentido_de_circulacion        TEXT,
    dia                           TEXT,
    prioridad                     TEXT,
    origen                        TEXT,
    tipo_persona                  TEXT,
    condicion_persona             TEXT,
    total                         TEXT,
    llave_hecho TEXT GENERATED ALWAYS AS (staging.fn_llave_hecho(
        fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud,
        longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector,
        unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada,
        clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad,
        origen)) STORED
);
