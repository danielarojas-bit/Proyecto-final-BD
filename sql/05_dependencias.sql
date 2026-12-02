/* =============================================================================
   05_dependencias.sql
   Fase 3 · Verificación empírica de dependencias funcionales (DF) y
            multivaluadas (DMV) sobre el esquema `limpio`

   Cómo se prueba una DF  X → Y  con SQL:
       SELECT X FROM t GROUP BY X HAVING COUNT(DISTINCT Y) > 1;
   Si devuelve 0 grupos, ningún valor de X está asociado a dos valores de Y:
   los datos son CONSISTENTES con la DF. Si devuelve grupos, la DF queda
   REFUTADA (basta un contraejemplo).

   Advertencia teórica (importante para la exposición):
   una DF es una RESTRICCIÓN SEMÁNTICA del mundo real, no una propiedad de una
   instancia de datos. Los datos pueden REFUTAR una DF, pero nunca DEMOSTRARLA.
   Por eso cada DF aceptada se justifica también con el significado del dato.

   Ejecutar:  psql -d hechos_transito -f sql/05_dependencias.sql
============================================================================= */

\pset footer off

\echo '\n=== A. Dependencias funcionales candidatas: ¿se sostienen en los datos? ==='
SELECT * FROM (
  /* ---------------- DF que se sostienen (0 violaciones) ---------------- */
  SELECT 'DF1' AS id, 'llave_hecho → (todos los atributos del hecho)' AS dependencia,
         (SELECT COUNT(*) - COUNT(DISTINCT llave_hecho) FROM limpio.hechos) AS grupos_que_violan
  UNION ALL
  SELECT 'DF2', 'unidad_medica_de_apoyo → institucion_medica',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE unidad_medica_de_apoyo IS NOT NULL
                                GROUP BY unidad_medica_de_apoyo
                                HAVING COUNT(DISTINCT institucion_medica) > 1) x)
  UNION ALL
  SELECT 'DF3', '(llave_hecho, no_vehiculo) → tipo_vehiculo',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.vehiculos GROUP BY llave_hecho, no_vehiculo
                                HAVING COUNT(DISTINCT tipo_vehiculo) > 1) x)
  UNION ALL
  SELECT 'DF4', '(llave_hecho, sexo, condicion) → total',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.personas_sexo GROUP BY llave_hecho, sexo, condicion_persona
                                HAVING COUNT(DISTINCT total) > 1) x)
  UNION ALL
  SELECT 'DF5', '(llave_hecho, tipo_persona, condicion) → total',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.personas_tipo GROUP BY llave_hecho, tipo_persona, condicion_persona
                                HAVING COUNT(DISTINCT total) > 1) x)
  UNION ALL
  SELECT 'DF6', 'fecha_evento → dia  (staging: errores de captura)',
         (SELECT COUNT(*) FROM staging.hechos
          WHERE dia <> (ARRAY['Domingo','Lunes','Martes','Miércoles','Jueves','Viernes','Sábado'])
                       [EXTRACT(DOW FROM fecha_evento::date) + 1])
  /* ------------- DF plausibles que los datos REFUTAN ------------- */
  UNION ALL
  SELECT 'R1', 'colonia → alcaldia',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos GROUP BY colonia
                                HAVING COUNT(DISTINCT alcaldia) > 1) x)
  UNION ALL
  SELECT 'R2', 'sector → alcaldia',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE sector IS NOT NULL GROUP BY sector
                                HAVING COUNT(DISTINCT alcaldia) > 1) x)
  UNION ALL
  SELECT 'R3', 'sector → zona_vial',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE sector IS NOT NULL GROUP BY sector
                                HAVING COUNT(DISTINCT zona_vial) > 1) x)
  UNION ALL
  SELECT 'R4', '(colonia, alcaldia) → sector',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE sector IS NOT NULL GROUP BY colonia, alcaldia
                                HAVING COUNT(DISTINCT sector) > 1) x)
  UNION ALL
  SELECT 'R5', '(colonia, alcaldia) → zona_vial',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos GROUP BY colonia, alcaldia
                                HAVING COUNT(DISTINCT zona_vial) > 1) x)
  UNION ALL
  SELECT 'R6', '(punto_1, punto_2, colonia, alcaldia) → tipo_de_interseccion',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE tipo_de_interseccion IS NOT NULL
                                GROUP BY punto_1, punto_2, colonia, alcaldia
                                HAVING COUNT(DISTINCT tipo_de_interseccion) > 1) x)
  UNION ALL
  SELECT 'R7', '(punto_1, punto_2, colonia, alcaldia) → interseccion_semaforizada',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE interseccion_semaforizada IS NOT NULL
                                GROUP BY punto_1, punto_2, colonia, alcaldia
                                HAVING COUNT(DISTINCT interseccion_semaforizada) > 1) x)
  UNION ALL
  SELECT 'R8', 'unidad_a_cargo → sector',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE unidad_a_cargo LIKE 'MX%' AND sector IS NOT NULL
                                GROUP BY unidad_a_cargo HAVING COUNT(DISTINCT sector) > 1) x)
  UNION ALL
  SELECT 'R9', 'matricula_unidad_medica → unidad_medica_de_apoyo',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE matricula_unidad_medica IS NOT NULL
                                GROUP BY matricula_unidad_medica
                                HAVING COUNT(DISTINCT unidad_medica_de_apoyo) > 1) x)
  UNION ALL
  SELECT 'R10', '(latitud, longitud) → (colonia, alcaldia)',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE latitud IS NOT NULL
                                GROUP BY latitud, longitud
                                HAVING COUNT(DISTINCT (colonia, alcaldia)) > 1) x)
  UNION ALL
  SELECT 'R11', 'folio → (atributos del hecho)',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos WHERE folio IS NOT NULL
                                GROUP BY folio HAVING COUNT(*) > 1) x)
  UNION ALL
  SELECT 'R12', 'tipo_evento → prioridad',
         (SELECT COUNT(*) FROM (SELECT 1 FROM limpio.hechos GROUP BY tipo_evento
                                HAVING COUNT(DISTINCT prioridad) > 1) x)
) df
ORDER BY (id LIKE 'R%'), length(id), id;


\echo '\n=== B. Dependencia entre tablas: conteos del hecho vs. suma por sexo ==='
-- personas_lesionadas/fallecidas son DATOS DERIVADOS: se pueden calcular sumando
-- personas_sexo. Guardarlos dos veces permite que se contradigan (y ya pasa 1 vez).
WITH s AS (
    SELECT llave_hecho,
           SUM(total) FILTER (WHERE condicion_persona = 'LESIONADA') AS les,
           SUM(total) FILTER (WHERE condicion_persona = 'FALLECIDA') AS fal
    FROM   limpio.personas_sexo GROUP BY llave_hecho
)
SELECT  h.id_fila, h.personas_lesionadas, s.les AS suma_lesionadas_por_sexo,
        h.personas_fallecidas, s.fal AS suma_fallecidas_por_sexo
FROM    limpio.hechos h JOIN s USING (llave_hecho)
WHERE   h.personas_lesionadas <> COALESCE(s.les, 0)
   OR   h.personas_fallecidas <> COALESCE(s.fal, 0);


/* =============================================================================
   C. DEPENDENCIAS MULTIVALUADAS (4FN)
   Para un mismo hecho, el conjunto de vehículos, el conjunto de víctimas
   (con su edad), el desglose por sexo y el desglose por tipo de persona son
   INDEPENDIENTES entre sí:
       hecho →→ {no_vehiculo, tipo_vehiculo}
       hecho →→ {no_victima, edad, condicion}
       hecho →→ {sexo, condicion, total}
       hecho →→ {tipo_persona, condicion, total}
   Si se guardaran en una sola tabla, cada hecho necesitaría el PRODUCTO
   CARTESIANO de sus listas, con combinaciones que no significan nada.
============================================================================= */
\echo '\n=== C1. Filas por hecho: juntos (producto) vs. separados (suma) — top 5 ==='
WITH v AS (SELECT llave_hecho, COUNT(*) AS n FROM limpio.vehiculos     GROUP BY llave_hecho),
     e AS (SELECT llave_hecho, COUNT(*) AS n FROM limpio.personas_edad GROUP BY llave_hecho),
     s AS (SELECT llave_hecho, COUNT(*) AS n FROM limpio.personas_sexo GROUP BY llave_hecho),
     t AS (SELECT llave_hecho, COUNT(*) AS n FROM limpio.personas_tipo GROUP BY llave_hecho)
SELECT  h.id_fila, h.fecha_evento, h.alcaldia,
        v.n AS vehiculos, e.n AS victimas, s.n AS grupos_sexo, t.n AS grupos_tipo,
        GREATEST(v.n,1) * GREATEST(e.n,1) * GREATEST(s.n,1) * GREATEST(t.n,1)    AS filas_en_una_tabla,
        COALESCE(v.n,0) + COALESCE(e.n,0) + COALESCE(s.n,0) + COALESCE(t.n,0)   AS filas_en_4_tablas
FROM    limpio.hechos h
LEFT JOIN v USING (llave_hecho) LEFT JOIN e USING (llave_hecho)
LEFT JOIN s USING (llave_hecho) LEFT JOIN t USING (llave_hecho)
ORDER BY filas_en_una_tabla DESC
LIMIT 5;

\echo '\n=== C2. Tuplas espurias: un hecho con 2 víctimas de distinta edad y distinto sexo ==='
-- Al combinar edad y sexo en una sola tabla aparecen 4 filas, que "afirman"
-- combinaciones (edad, sexo) que el dato original NO contiene. Por eso no se
-- puede guardar edad y sexo en la misma tabla: la fuente no dice quién es quién.
WITH ejemplo AS (
    SELECT e.llave_hecho
    FROM   limpio.personas_edad e
    JOIN   limpio.personas_sexo s USING (llave_hecho)
    GROUP  BY e.llave_hecho
    HAVING COUNT(DISTINCT e.edad) = 2 AND COUNT(DISTINCT e.id_fila) = 2
       AND COUNT(DISTINCT s.sexo) = 2
    LIMIT  1
)
SELECT  e.llave_hecho, e.edad, s.sexo, s.total
FROM    ejemplo x
JOIN    limpio.personas_edad e USING (llave_hecho)
JOIN    limpio.personas_sexo s USING (llave_hecho)
ORDER BY e.edad, s.sexo;
