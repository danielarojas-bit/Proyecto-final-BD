/* =============================================================================
   06_esquema_normalizado.sql
   Fase 3 · DDL del esquema relacional normalizado (4FN)

   Esquema `vial`: 10 tablas.
     Catálogos ........ alcaldia, colonia, tipo_vehiculo, servicio_medico
     Entidad central .. hecho
     Entidades débiles  vehiculo_involucrado, victima, victimas_por_sexo,
     (dependen de un    victimas_por_tipo, atencion_medica
      hecho)

   Convenciones:
     - Llaves sustitutas enteras (GENERATED ALWAYS AS IDENTITY) en catálogos y
       en hecho. El identificador natural se conserva con UNIQUE, que impide
       duplicados aunque la PK sea artificial.
     - Las entidades débiles usan llave compuesta (id_hecho, ...): un vehículo
       o una víctima solo se identifican DENTRO de su hecho.
     - ON DELETE CASCADE en las entidades débiles: si se borra un hecho, sus
       vehículos y víctimas dejan de tener sentido. ON DELETE RESTRICT en los
       catálogos: no se puede borrar una alcaldía que tiene colonias.
     - Dominios cerrados (tipo_evento, prioridad, sexo, ...) con CHECK: son
       pocos valores fijos sin atributos propios, así que una tabla catálogo
       no aportaría nada que un CHECK no garantice.

   Ejecutar:  psql -d hechos_transito -f sql/06_esquema_normalizado.sql
============================================================================= */

DROP SCHEMA IF EXISTS vial CASCADE;
CREATE SCHEMA vial;
COMMENT ON SCHEMA vial IS 'Esquema normalizado (4FN) de hechos de tránsito SSC-CDMX 2018–2023.';


/* -----------------------------------------------------------------------------
   CATÁLOGO: alcaldia
   PK = clave geoestadística municipal del INEGI (llave natural estable).
   nombre es el texto tal como aparece en los datos; nombre_oficial lleva
   acentos y es el que se muestra en reportes. poblacion_2020 es un atributo
   de la alcaldía (depende solo de ella), así que vive aquí (3FN).
----------------------------------------------------------------------------- */
CREATE TABLE vial.alcaldia (
    id_alcaldia     SMALLINT     PRIMARY KEY,                -- clave INEGI (CVE_MUN)
    nombre          VARCHAR(40)  NOT NULL UNIQUE,
    nombre_oficial  VARCHAR(40)  NOT NULL UNIQUE,
    poblacion_2020  INTEGER      NOT NULL CHECK (poblacion_2020 > 0)  -- Censo INEGI 2020
);
COMMENT ON TABLE vial.alcaldia IS 'Las 16 demarcaciones territoriales de la CDMX.';
COMMENT ON COLUMN vial.alcaldia.poblacion_2020 IS
  'Población residente, Censo de Población y Vivienda 2020 (INEGI). Permite calcular tasas.';

/* -----------------------------------------------------------------------------
   CATÁLOGO: colonia
   Una colonia se identifica por (nombre, alcaldía): 786 nombres se repiten en
   más de una alcaldía (DF refutada R1: colonia ↛ alcaldia).
----------------------------------------------------------------------------- */
CREATE TABLE vial.colonia (
    id_colonia      INTEGER      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre          VARCHAR(80)  NOT NULL,
    id_alcaldia     SMALLINT     NOT NULL REFERENCES vial.alcaldia ON DELETE RESTRICT,
    CONSTRAINT uq_colonia UNIQUE (nombre, id_alcaldia)
);
CREATE INDEX ix_colonia_alcaldia ON vial.colonia (id_alcaldia);

/* -----------------------------------------------------------------------------
   CATÁLOGO: tipo_vehiculo
   categoria es un atributo enriquecido que agrupa los tipos para el análisis
   (p. ej. transporte público colectivo). Depende SOLO del tipo de vehículo,
   por eso vive aquí y no en vehiculo_involucrado (3FN).
----------------------------------------------------------------------------- */
CREATE TABLE vial.tipo_vehiculo (
    id_tipo_vehiculo SMALLINT    GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre           VARCHAR(40) NOT NULL UNIQUE,
    categoria        VARCHAR(40) NOT NULL CHECK (categoria IN (
                        'PARTICULAR MOTORIZADO', 'MOTOCICLETA',
                        'TRANSPORTE PUBLICO COLECTIVO', 'TRANSPORTE PUBLICO INDIVIDUAL',
                        'CARGA', 'NO MOTORIZADO', 'OTRO'))
);

/* -----------------------------------------------------------------------------
   CATÁLOGO: servicio_medico
   Cada servicio de emergencia que aparece en los datos (ERUM, MOTO ERUM,
   CRUZ ROJA, TRITON, ...) y la institución a la que pertenece.
   DF2: servicio → institucion (3FN: por eso no se guarda en hecho).
----------------------------------------------------------------------------- */
CREATE TABLE vial.servicio_medico (
    id_servicio_medico INTEGER     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre             VARCHAR(80) NOT NULL UNIQUE,
    institucion        VARCHAR(20) NOT NULL CHECK (institucion IN (
                          'ERUM', 'CRUZ ROJA', 'PROTECCION CIVIL', 'SAMU',
                          'CRUM', 'PARTICULAR', 'OTRA'))
);


/* -----------------------------------------------------------------------------
   ENTIDAD CENTRAL: hecho
   Solo atributos que dependen del hecho, de todo el hecho y nada más que del
   hecho. NO se guardan:
     - alcaldia ........ se obtiene vía colonia (evita dependencia transitiva)
     - dia ............. se deriva de fecha_evento
     - personas_lesionadas / personas_fallecidas ... se derivan de
                         victimas_por_sexo (vista vial.v_hecho)
     - servicio médico . es multivaluado (PM/ERUM) -> tabla atencion_medica
----------------------------------------------------------------------------- */
CREATE TABLE vial.hecho (
    id_hecho                   INTEGER      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_fila_origen             INTEGER      UNIQUE,            -- trazabilidad a staging.hechos (NULL si se creó vía API)
    fecha_evento               DATE         NOT NULL,
    hora_evento                TIME,
    tipo_evento                VARCHAR(20)  NOT NULL CHECK (tipo_evento IN (
                                  'CHOQUE', 'DERRAPADO', 'ATROPELLADO', 'CAIDA DE CICLISTA',
                                  'VOLCADURA', 'CAIDA DE PASAJERO')),
    fecha_captura              DATE,
    folio                      VARCHAR(30),                    -- NO es único (ver EDA)
    latitud                    NUMERIC(9,6) CHECK (latitud  BETWEEN 19.0  AND 19.6),
    longitud                   NUMERIC(9,6) CHECK (longitud BETWEEN -99.4 AND -98.9),
    punto_1                    VARCHAR(120),
    punto_2                    VARCHAR(120),
    id_colonia                 INTEGER      NOT NULL REFERENCES vial.colonia ON DELETE RESTRICT,
    zona_vial                  SMALLINT     CHECK (zona_vial BETWEEN 1 AND 6),
    sector                     VARCHAR(60),
    unidad_a_cargo             VARCHAR(100),
    tipo_interseccion          VARCHAR(20)  CHECK (tipo_interseccion IN (
                                  'CRUZ', 'T', 'RECTA', 'Y', 'RAMAS MULTIPLES', 'CURVA', 'GLORIETA',
                                  'DESNIVEL', 'GAZA', 'RECTA DESNIVEL', 'CARRILES LATERALES')),
    interseccion_semaforizada  BOOLEAN,
    clasificacion_vialidad     VARCHAR(20)  CHECK (clasificacion_vialidad IN (
                                  'EJE VIAL', 'VIA PRIMARIA', 'VIA SECUNDARIA', 'VAC ANULAR',
                                  'VAC RADIAL', 'VAC VIADUCTO', 'ACCESO CARRETERO')),
    sentido_circulacion        VARCHAR(5)   CHECK (sentido_circulacion IN (
                                  'N-S', 'S-N', 'O-P', 'P-O', 'NP-SO', 'SO-NP', 'SP-NO', 'NO-SP')),
    prioridad                  VARCHAR(5)   NOT NULL CHECK (prioridad IN ('BAJA', 'MEDIA', 'ALTA')),
    canal_reporte              VARCHAR(25)  CHECK (canal_reporte IN (
                                  'SISTEMA 911', 'RADIO', 'BOTON DE AUXILIO', 'PM',
                                  'VIDEOVIGILANCIA', 'REDES SOCIALES Y WEB', 'OTROS')),
    matricula_unidad_medica    VARCHAR(40),
    trasladado_lesionados      BOOLEAN
);
CREATE INDEX ix_hecho_fecha   ON vial.hecho (fecha_evento);
CREATE INDEX ix_hecho_colonia ON vial.hecho (id_colonia);
COMMENT ON COLUMN vial.hecho.matricula_unidad_medica IS
  'Matrícula reportada. Si el hecho tuvo varios servicios médicos, la fuente no indica a cuál corresponde.';


/* -----------------------------------------------------------------------------
   ENTIDADES DÉBILES (dependen de hecho)
----------------------------------------------------------------------------- */

-- Servicios médicos que atendieron cada hecho (N:M). Nace de la 1FN:
-- 'PM/ERUM' son DOS servicios en una sola celda (valor no atómico).
CREATE TABLE vial.atencion_medica (
    id_hecho            INTEGER NOT NULL REFERENCES vial.hecho ON DELETE CASCADE,
    id_servicio_medico  INTEGER NOT NULL REFERENCES vial.servicio_medico ON DELETE RESTRICT,
    PRIMARY KEY (id_hecho, id_servicio_medico)
);
CREATE INDEX ix_atencion_servicio ON vial.atencion_medica (id_servicio_medico);

-- Vehículos involucrados en cada hecho (4FN: hecho →→ vehículos)
CREATE TABLE vial.vehiculo_involucrado (
    id_hecho          INTEGER  NOT NULL REFERENCES vial.hecho ON DELETE CASCADE,
    no_vehiculo       SMALLINT NOT NULL CHECK (no_vehiculo >= 1),
    id_tipo_vehiculo  SMALLINT REFERENCES vial.tipo_vehiculo ON DELETE RESTRICT,  -- NULL = sin dato
    PRIMARY KEY (id_hecho, no_vehiculo)
);
CREATE INDEX ix_vehiculo_tipo ON vial.vehiculo_involucrado (id_tipo_vehiculo);

-- Una fila por persona lesionada o fallecida, con su edad (4FN: hecho →→ víctimas)
CREATE TABLE vial.victima (
    id_hecho    INTEGER     NOT NULL REFERENCES vial.hecho ON DELETE CASCADE,
    no_victima  SMALLINT    NOT NULL CHECK (no_victima >= 1),
    condicion   VARCHAR(10) NOT NULL CHECK (condicion IN ('LESIONADA', 'FALLECIDA')),
    edad        SMALLINT    CHECK (edad BETWEEN 0 AND 100),             -- NULL = sin dato
    PRIMARY KEY (id_hecho, no_victima)
);

-- Desglose de víctimas por sexo (4FN: hecho →→ desglose por sexo)
CREATE TABLE vial.victimas_por_sexo (
    id_hecho   INTEGER     NOT NULL REFERENCES vial.hecho ON DELETE CASCADE,
    sexo       VARCHAR(11) NOT NULL CHECK (sexo IN ('HOMBRE', 'MUJER', 'DESCONOCIDO')),
    condicion  VARCHAR(10) NOT NULL CHECK (condicion IN ('LESIONADA', 'FALLECIDA')),
    total      SMALLINT    NOT NULL CHECK (total > 0),
    PRIMARY KEY (id_hecho, sexo, condicion)
);

-- Desglose de víctimas por tipo de persona usuaria (solo 2020–2023)
CREATE TABLE vial.victimas_por_tipo (
    id_hecho      INTEGER     NOT NULL REFERENCES vial.hecho ON DELETE CASCADE,
    tipo_persona  VARCHAR(12) NOT NULL CHECK (tipo_persona IN (
                     'PEATÓN', 'CICLISTA', 'MOTOCICLISTA', 'CONDUCTORA', 'PASAJERA')),
    condicion     VARCHAR(10) NOT NULL CHECK (condicion IN ('LESIONADA', 'FALLECIDA')),
    total         SMALLINT    NOT NULL CHECK (total > 0),
    PRIMARY KEY (id_hecho, tipo_persona, condicion)
);


/* -----------------------------------------------------------------------------
   VISTA: v_hecho
   Reconstruye la "vista plana" del hecho para el análisis, calculando los
   datos derivados que NO se almacenan (alcaldía, día, año, víctimas, etc.).
   Una vista no guarda datos: se recalcula en cada consulta, así que nunca
   puede contradecir a las tablas.
----------------------------------------------------------------------------- */
CREATE VIEW vial.v_hecho AS
SELECT  h.*,
        c.nombre                                    AS colonia,
        a.id_alcaldia,
        a.nombre_oficial                            AS alcaldia,
        EXTRACT(YEAR FROM h.fecha_evento)::int      AS anio,
        EXTRACT(MONTH FROM h.fecha_evento)::int     AS mes,
        (ARRAY['Domingo','Lunes','Martes','Miércoles','Jueves','Viernes','Sábado'])
            [EXTRACT(DOW FROM h.fecha_evento)::int + 1] AS dia_semana,
        COALESCE(s.lesionadas, 0)                   AS personas_lesionadas,
        COALESCE(s.fallecidas, 0)                   AS personas_fallecidas
FROM    vial.hecho h
JOIN    vial.colonia  c USING (id_colonia)
JOIN    vial.alcaldia a USING (id_alcaldia)
LEFT JOIN LATERAL (
        SELECT SUM(total) FILTER (WHERE condicion = 'LESIONADA') AS lesionadas,
               SUM(total) FILTER (WHERE condicion = 'FALLECIDA') AS fallecidas
        FROM   vial.victimas_por_sexo vs
        WHERE  vs.id_hecho = h.id_hecho
) s ON TRUE;
