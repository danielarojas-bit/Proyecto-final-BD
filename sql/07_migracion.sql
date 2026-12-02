/* =============================================================================
   07_migracion.sql
   Fase 3 · Carga del esquema normalizado `vial` desde el esquema `limpio`

   Orden obligatorio (por las llaves foráneas):
     1. Catálogos sin dependencias: alcaldia, tipo_vehiculo, servicio_medico
     2. colonia (depende de alcaldia)
     3. hecho (depende de colonia)
     4. Entidades débiles (dependen de hecho y de los catálogos)

   Patrón usado en todo el script: INSERT ... SELECT DISTINCT para los
   catálogos y INSERT ... SELECT ... JOIN para traducir textos a llaves.
   La tabla puente temporal `mapa_hecho` traduce la huella (llave_hecho) al
   nuevo id_hecho entero.

   Todo corre en UNA transacción: si un paso falla, no queda nada a medias.

   Ejecutar:  psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/07_migracion.sql
============================================================================= */

BEGIN;

/* -----------------------------------------------------------------------------
   1a) alcaldia — catálogo fijo con la clave geoestadística del INEGI.
   nombre = texto tal como aparece en los datos (para el JOIN);
   nombre_oficial = nombre con acentos;
   poblacion_2020 = Censo de Población y Vivienda 2020, INEGI (suma: 9,209,944).
----------------------------------------------------------------------------- */
INSERT INTO vial.alcaldia (id_alcaldia, nombre, nombre_oficial, poblacion_2020) VALUES
    ( 2, 'AZCAPOTZALCO',         'Azcapotzalco',               432205),
    ( 3, 'COYOACAN',             'Coyoacán',                   614447),
    ( 4, 'CUAJIMALPA',           'Cuajimalpa de Morelos',      217686),
    ( 5, 'GUSTAVO A MADERO',     'Gustavo A. Madero',         1173351),
    ( 6, 'IZTACALCO',            'Iztacalco',                  404695),
    ( 7, 'IZTAPALAPA',           'Iztapalapa',                1835486),
    ( 8, 'MAGDALENA CONTRERAS',  'La Magdalena Contreras',     247622),
    ( 9, 'MILPA ALTA',           'Milpa Alta',                 152685),
    (10, 'ALVARO OBREGON',       'Álvaro Obregón',             759137),
    (11, 'TLAHUAC',              'Tláhuac',                    392313),
    (12, 'TLALPAN',              'Tlalpan',                    699928),
    (13, 'XOCHIMILCO',           'Xochimilco',                 442178),
    (14, 'BENITO JUAREZ',        'Benito Juárez',              434153),
    (15, 'CUAUHTEMOC',           'Cuauhtémoc',                 545884),
    (16, 'MIGUEL HIDALGO',       'Miguel Hidalgo',             414470),
    (17, 'VENUSTIANO CARRANZA',  'Venustiano Carranza',        443704);

/* -----------------------------------------------------------------------------
   1b) tipo_vehiculo — los tipos observados + su categoría analítica.
   El CASE es la "regla de negocio" de clasificación, escrita una sola vez.
----------------------------------------------------------------------------- */
INSERT INTO vial.tipo_vehiculo (nombre, categoria)
SELECT  tipo_vehiculo,
        CASE
          WHEN tipo_vehiculo IN ('AUTOMOVIL', 'CAMIONETA')                     THEN 'PARTICULAR MOTORIZADO'
          WHEN tipo_vehiculo = 'MOTOCICLETA'                                   THEN 'MOTOCICLETA'
          WHEN tipo_vehiculo IN ('AUTOBUS DE PASAJEROS', 'MICROBUS', 'METROBUS',
                                 'TROLEBUS', 'TREN LIGERO', 'TREN',
                                 'TREN SUBURBANO')                             THEN 'TRANSPORTE PUBLICO COLECTIVO'
          WHEN tipo_vehiculo = 'TAXI'                                          THEN 'TRANSPORTE PUBLICO INDIVIDUAL'
          WHEN tipo_vehiculo IN ('CAMION DE CARGA', 'TRAILER', 'FERROCARRIL')  THEN 'CARGA'
          WHEN tipo_vehiculo IN ('BICICLETA', 'MONOPATIN')                     THEN 'NO MOTORIZADO'
          ELSE 'OTRO'                                                          -- OBJETO FIJO
        END
FROM   (SELECT DISTINCT tipo_vehiculo FROM limpio.vehiculos
        WHERE  tipo_vehiculo IS NOT NULL) t
ORDER BY tipo_vehiculo;

/* -----------------------------------------------------------------------------
   1c) servicio_medico — 1FN: 'PM/ERUM' se separa en 'PM' y 'ERUM'.
   regexp_split_to_table() convierte un texto en varias filas, una por pieza.
----------------------------------------------------------------------------- */
CREATE TEMP TABLE tmp_atencion ON COMMIT DROP AS
SELECT DISTINCT
       h.llave_hecho,
       btrim(pieza) AS servicio
FROM   limpio.hechos h
CROSS JOIN LATERAL regexp_split_to_table(h.unidad_medica_de_apoyo, '/') AS pieza
WHERE  limpio.fn_nulo(pieza) IS NOT NULL;

INSERT INTO vial.servicio_medico (nombre, institucion)
SELECT  servicio, limpio.fn_institucion(servicio)
FROM   (SELECT DISTINCT servicio FROM tmp_atencion) s
ORDER BY servicio;

/* -----------------------------------------------------------------------------
   2) colonia — cada par distinto (nombre de colonia, alcaldía)
----------------------------------------------------------------------------- */
INSERT INTO vial.colonia (nombre, id_alcaldia)
SELECT DISTINCT h.colonia, a.id_alcaldia
FROM   limpio.hechos h
JOIN   vial.alcaldia a ON a.nombre = h.alcaldia
ORDER BY a.id_alcaldia, h.colonia;

/* -----------------------------------------------------------------------------
   3) hecho — se traduce (colonia, alcaldía) a id_colonia.
   Se inserta en el orden del archivo original (id_fila) para que id_hecho
   respete ese orden.
----------------------------------------------------------------------------- */
INSERT INTO vial.hecho (
    id_fila_origen, fecha_evento, hora_evento, tipo_evento, fecha_captura, folio,
    latitud, longitud, punto_1, punto_2, id_colonia, zona_vial, sector, unidad_a_cargo,
    tipo_interseccion, interseccion_semaforizada, clasificacion_vialidad,
    sentido_circulacion, prioridad, canal_reporte, matricula_unidad_medica,
    trasladado_lesionados)
SELECT  h.id_fila, h.fecha_evento, h.hora_evento, h.tipo_evento, h.fecha_captura, h.folio,
        h.latitud, h.longitud, h.punto_1, h.punto_2, c.id_colonia, h.zona_vial, h.sector,
        h.unidad_a_cargo, h.tipo_de_interseccion, h.interseccion_semaforizada,
        h.clasificacion_de_la_vialidad, h.sentido_de_circulacion, h.prioridad, h.origen,
        h.matricula_unidad_medica, h.trasladado_lesionados
FROM    limpio.hechos h
JOIN    vial.alcaldia a ON a.nombre = h.alcaldia
JOIN    vial.colonia  c ON c.nombre = h.colonia AND c.id_alcaldia = a.id_alcaldia
ORDER BY h.id_fila;

-- Tabla puente: huella del hecho → nuevo id_hecho
CREATE TEMP TABLE mapa_hecho ON COMMIT DROP AS
SELECT  l.llave_hecho, v.id_hecho
FROM    limpio.hechos l
JOIN    vial.hecho    v ON v.id_fila_origen = l.id_fila;
ALTER TABLE mapa_hecho ADD PRIMARY KEY (llave_hecho);

/* -----------------------------------------------------------------------------
   4) Entidades débiles
----------------------------------------------------------------------------- */
INSERT INTO vial.atencion_medica (id_hecho, id_servicio_medico)
SELECT  m.id_hecho, s.id_servicio_medico
FROM    tmp_atencion t
JOIN    mapa_hecho m          USING (llave_hecho)
JOIN    vial.servicio_medico s ON s.nombre = t.servicio;

INSERT INTO vial.vehiculo_involucrado (id_hecho, no_vehiculo, id_tipo_vehiculo)
SELECT  m.id_hecho, v.no_vehiculo, tv.id_tipo_vehiculo
FROM    limpio.vehiculos v
JOIN    mapa_hecho m USING (llave_hecho)
LEFT JOIN vial.tipo_vehiculo tv ON tv.nombre = v.tipo_vehiculo;   -- LEFT: conserva "sin dato"

-- no_victima: numeración 1, 2, 3... dentro de cada hecho (función de ventana)
INSERT INTO vial.victima (id_hecho, no_victima, condicion, edad)
SELECT  m.id_hecho,
        ROW_NUMBER() OVER (PARTITION BY m.id_hecho ORDER BY e.id_fila),
        e.condicion_persona,
        e.edad
FROM    limpio.personas_edad e
JOIN    mapa_hecho m USING (llave_hecho);

INSERT INTO vial.victimas_por_sexo (id_hecho, sexo, condicion, total)
SELECT  m.id_hecho, s.sexo, s.condicion_persona, s.total
FROM    limpio.personas_sexo s
JOIN    mapa_hecho m USING (llave_hecho);

INSERT INTO vial.victimas_por_tipo (id_hecho, tipo_persona, condicion, total)
SELECT  m.id_hecho, t.tipo_persona, t.condicion_persona, t.total
FROM    limpio.personas_tipo t
JOIN    mapa_hecho m USING (llave_hecho);

COMMIT;

ANALYZE vial.alcaldia, vial.colonia, vial.tipo_vehiculo, vial.servicio_medico, vial.hecho,
        vial.atencion_medica, vial.vehiculo_involucrado, vial.victima,
        vial.victimas_por_sexo, vial.victimas_por_tipo;
