/* =============================================================================
   02_staging_carga.sql
   Fase 2 · Carga de los 5 CSV en las tablas de staging

   Se usa \copy (meta-comando de psql), no COPY:
     - COPY lo ejecuta el SERVIDOR y lee archivos del disco del servidor
       (requiere permisos de superusuario).
     - \copy lo ejecuta el CLIENTE psql: lee el archivo de TU computadora y lo
       envía al servidor. Las rutas son relativas al directorio donde corres
       psql -> ejecutar SIEMPRE desde la raíz del repositorio.

   Opciones:
     FORMAT csv      -> respeta comillas y comas dentro de campos.
     HEADER MATCH    -> (PostgreSQL 15+) además de saltar la primera línea,
                        VERIFICA que los nombres del encabezado coincidan con
                        las columnas indicadas. Si el portal cambia el orden o
                        el nombre de una columna, la carga falla en lugar de
                        cargar datos en la columna equivocada.
     ENCODING 'UTF8' -> los archivos vienen en UTF-8 (acentos y ñ correctos).
     NULL ''         -> solo un campo vacío es NULL. Los textos 'NA' y 'SD'
                        se conservan tal cual para poder medirlos en el EDA.

   Ejecutar:  psql -d hechos_transito -f sql/02_staging_carga.sql
============================================================================= */

\echo '>> Cargando hechos.csv'
\copy staging.hechos (fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud, longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector, unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada, clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad, origen, unidad_medica_de_apoyo, matricula_unidad_medica, trasladado_lesionados, personas_fallecidas, personas_lesionadas) FROM 'data/raw/hechos.csv' WITH (FORMAT csv, HEADER MATCH, ENCODING 'UTF8', NULL '')

\echo '>> Cargando vehiculos.csv'
\copy staging.vehiculos (fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud, longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector, unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada, clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad, origen, unidad_medica_de_apoyo, matricula_unidad_medica, trasladado_lesionados, no_vehiculo, tipo_vehiculo) FROM 'data/raw/vehiculos.csv' WITH (FORMAT csv, HEADER MATCH, ENCODING 'UTF8', NULL '')

\echo '>> Cargando personas_edad.csv'
\copy staging.personas_edad (fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud, longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector, unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada, clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad, origen, condicion_persona, edad) FROM 'data/raw/personas_edad.csv' WITH (FORMAT csv, HEADER MATCH, ENCODING 'UTF8', NULL '')

\echo '>> Cargando personas_sexo.csv'
\copy staging.personas_sexo (fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud, longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector, unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada, clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad, origen, sexo, condicion_persona, total) FROM 'data/raw/personas_sexo.csv' WITH (FORMAT csv, HEADER MATCH, ENCODING 'UTF8', NULL '')

\echo '>> Cargando personas_tipo.csv'
\copy staging.personas_tipo (fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud, longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector, unidad_a_cargo, tipo_de_interseccion, interseccion_semaforizada, clasificacion_de_la_vialidad, sentido_de_circulacion, dia, prioridad, origen, tipo_persona, condicion_persona, total) FROM 'data/raw/personas_tipo.csv' WITH (FORMAT csv, HEADER MATCH, ENCODING 'UTF8', NULL '')

/* Índices sobre la huella del hecho: aceleran los JOIN entre archivos del EDA
   y de la migración. ANALYZE actualiza las estadísticas del planificador. */
CREATE INDEX ON staging.hechos        (llave_hecho);
CREATE INDEX ON staging.vehiculos     (llave_hecho);
CREATE INDEX ON staging.personas_edad (llave_hecho);
CREATE INDEX ON staging.personas_sexo (llave_hecho);
CREATE INDEX ON staging.personas_tipo (llave_hecho);
ANALYZE staging.hechos, staging.vehiculos, staging.personas_edad,
        staging.personas_sexo, staging.personas_tipo;

/* Verificación: el conteo debe coincidir con (líneas del archivo − 1). */
SELECT 'hechos'        AS tabla, COUNT(*) AS filas FROM staging.hechos
UNION ALL SELECT 'vehiculos',     COUNT(*) FROM staging.vehiculos
UNION ALL SELECT 'personas_edad', COUNT(*) FROM staging.personas_edad
UNION ALL SELECT 'personas_sexo', COUNT(*) FROM staging.personas_sexo
UNION ALL SELECT 'personas_tipo', COUNT(*) FROM staging.personas_tipo;
