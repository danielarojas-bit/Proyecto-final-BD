# ¿Quién paga el costo de moverse?
### Desigualdad territorial y vulnerabilidad en los hechos de tránsito de la Ciudad de México (2018–2023)

**Proyecto final — Bases de Datos (COM-12101), ITAM, Primavera 2026**

| | |
|---|---|
| **Equipo** | _Nombre 1 (clave única)_ · _Nombre 2_ · _Nombre 3_ |
| **Profesor** | _Nombre del profesor_ |
| **Organización GitHub** | `_nombre-de-la-organizacion_` |
| **Gestor de base de datos** | PostgreSQL |

---

## Inicio rápido: reproducir todo el proyecto

**Sin instalar nada:** abre el repositorio en **GitHub Codespaces** (*Code → Codespaces → Create codespace on main*). El entorno trae PostgreSQL 16 y Python listos; en la terminal ejecuta `bash scripts/preparar_base.sh` y en un minuto la base está construida. La guía completa para la exposición está en [`docs/GUIA_EXPOSICION.md`](docs/GUIA_EXPOSICION.md).

**En tu computadora:**

```bash
# Requisitos: PostgreSQL 15+, Python 3.10+. Ejecutar desde la raíz del repositorio.
createdb hechos_transito
psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase2.sql   # staging + EDA + limpieza   (~30 s)
psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase3.sql   # normalización 4FN          (~15 s)
psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase4.sql   # análisis + CSV de resultados

python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python scripts/graficas.py                                    # gráficas de la Fase 4
export DATABASE_URL="postgresql://postgres:TU_CONTRASEÑA@localhost:5432/hechos_transito"
uvicorn api.main:app --reload                                 # API en http://127.0.0.1:8000/docs
pytest -v                                                     # pruebas de la API (no requieren tener uvicorn corriendo)
```

## Índice
0. [Inicio rápido](#inicio-rápido-reproducir-todo-el-proyecto)
1. [Conjunto de datos](#1-conjunto-de-datos)
2. [Limpieza y carga preliminar (staging)](#2-limpieza-y-carga-preliminar)
3. [Normalización hasta 4FN](#3-normalización)
4. [Análisis de resultados](#4-análisis-de-resultados)
5. [API REST con FastAPI](#5-api-rest-con-fastapi)

---

## 1. Conjunto de datos

### 1.1 Enlaces directos al conjunto de datos original

**Ficha del conjunto de datos:** [Hechos de tránsito registrados por la SSC (serie de datos ampliada, no comparativa)](https://datos.cdmx.gob.mx/dataset/a9afdb1b-80ed-4f6c-a34a-0200211e527e) — Portal de Datos Abiertos de la Ciudad de México.

El conjunto de datos se publica como **cinco recursos CSV** que comparten las mismas 21 columnas descriptivas del hecho de tránsito. Cada recurso agrega columnas propias:

| # | Recurso | Archivo en el repo | Enlace directo de descarga |
|---|---|---|---|
| 1 | Vehículos involucrados | `data/raw/vehiculos.csv` | [fe77ac06…csv](https://datos.cdmx.gob.mx/dataset/a9afdb1b-80ed-4f6c-a34a-0200211e527e/resource/fe77ac06-b592-435a-8ef9-f233ba59aa5d/download/fe77ac06-b592-435a-8ef9-f233ba59aa5d.csv) |
| 2 | Personas lesionadas o fallecidas (por edad) | `data/raw/personas_edad.csv` | [0555dd20…csv](https://datos.cdmx.gob.mx/dataset/a9afdb1b-80ed-4f6c-a34a-0200211e527e/resource/0555dd20-d921-4f76-aa8c-1a0689f48bce/download/0555dd20-d921-4f76-aa8c-1a0689f48bce.csv) |
| 3 | Personas lesionadas o fallecidas (por sexo) | `data/raw/personas_sexo.csv` | [1c8eaccc…csv](https://datos.cdmx.gob.mx/dataset/a9afdb1b-80ed-4f6c-a34a-0200211e527e/resource/1c8eaccc-b2f3-4146-9a7d-b5f7300b2fa8/download/1c8eaccc-b2f3-4146-9a7d-b5f7300b2fa8.csv) |
| 4 | Hechos de tránsito (un registro por hecho) | `data/raw/hechos.csv` | [547696f4…csv](https://datos.cdmx.gob.mx/dataset/a9afdb1b-80ed-4f6c-a34a-0200211e527e/resource/547696f4-feee-4da9-9392-ac03f67fe869/download/547696f4-feee-4da9-9392-ac03f67fe869.csv) |
| 5 | Personas lesionadas o fallecidas (por tipo de persona usuaria) | `data/raw/personas_tipo.csv` | [13e41d24…csv](https://datos.cdmx.gob.mx/dataset/a9afdb1b-80ed-4f6c-a34a-0200211e527e/resource/13e41d24-3844-4eb3-9550-f77fa5149a12/download/13e41d24-3844-4eb3-9550-f77fa5149a12.csv) |

Documento de apoyo publicado junto con el conjunto de datos: *Nota informativa: diferencias entre distintas fuentes de información sobre seguridad vial* (ADIP, 29 de enero de 2020), en `docs/nota_informativa_ADIP.pdf`.

> **Para reproducir:** descarga los cinco CSV desde los enlaces anteriores, renómbralos como indica la columna *Archivo en el repo* y colócalos en `data/raw/`. Ningún archivo se modifica a mano: toda la limpieza ocurre en SQL (sección 2).

---

### 1.2 Resumen
**¿Cuál es la información general contenida en el conjunto de datos?**

Cada registro corresponde a un **hecho de tránsito con al menos una persona lesionada o fallecida** que la Secretaría de Seguridad Ciudadana (SSC) atendió en la Ciudad de México entre el **1 de enero de 2018 y el 31 de diciembre de 2023**. De cada hecho se conoce:

- **Qué pasó:** tipo de evento (choque, atropellamiento, derrape, volcadura, caída de ciclista, caída de pasajero) y la prioridad de atención asignada.
- **Cuándo:** fecha, hora, día de la semana y fecha de captura del registro.
- **Dónde:** coordenadas, calles de referencia, colonia, alcaldía, zona vial y sector policial; tipo de intersección, si tiene semáforo, clasificación de la vialidad y sentido de circulación.
- **Cómo se atendió:** canal de reporte, unidad policial a cargo, unidad médica que atendió y si hubo traslado de lesionados.
- **Quiénes participaron:** los vehículos involucrados (hasta 3 por hecho), y las personas lesionadas o fallecidas, desagregadas por edad, por sexo y por tipo de persona usuaria de la vía (peatón, ciclista, motociclista, persona conductora o pasajera).

En total se registran **134,079 hechos**, **155,989 personas lesionadas** y **2,608 personas fallecidas**.

### 1.3 Origen y autoría
**¿Qué entidad u organismo es responsable de la recolección de la información?**

- **Responsable de la recolección:** Secretaría de Seguridad Ciudadana de la Ciudad de México (SSC), a partir de los reportes de los elementos de policía que acuden al lugar del hecho. La SSC depura y valida esos reportes antes de integrarlos a su base.
- **Responsable de la publicación:** Agencia Digital de Innovación Pública (ADIP), a través del Portal de Datos Abiertos de la CDMX.

### 1.4 Justificación
**¿Qué necesidad o problema motivó la obtención de estos datos?**

Los hechos de tránsito son un problema de salud pública y de seguridad vial. Las autoridades de movilidad (SEMOVI) y de seguridad (SSC) necesitan saber dónde, cuándo y entre qué tipos de personas usuarias ocurren los siniestros con víctimas para diseñar intervenciones: cambios de infraestructura en intersecciones peligrosas, operativos, campañas, regulación del transporte público y de carga. Esta base alimenta, entre otros productos, los reportes trimestrales de hechos de tránsito de SEMOVI.

La publicación como datos abiertos responde además a obligaciones de transparencia: permite que academia, periodistas y sociedad civil evalúen las políticas de seguridad vial con la misma información que usa el gobierno.

### 1.5 Disponibilidad y acceso
**¿Cuál es la fuente o repositorio donde se aloja el archivo?**

Portal de Datos Abiertos de la CDMX (`datos.cdmx.gob.mx`), plataforma CKAN administrada por la ADIP. Los recursos se descargan libremente en formato CSV (codificación UTF-8, separador coma, primera fila con encabezados), sin registro ni autenticación.

### 1.6 Periodicidad de actualización
**¿Con qué frecuencia se actualizan los registros?**

Esta serie cubre **2018–2023** y funciona como un acervo histórico. En el portal, los años posteriores se publican como conjuntos de datos anuales independientes (por ejemplo, *Hechos de tránsito registrados por la SSC 2024*). En la práctica la actualización es **anual por conjunto de datos**, con correcciones ocasionales a recursos ya publicados.

La columna `fecha_captura` muestra que cada registro se captura días o semanas después del hecho. Por eso los meses más recientes de cualquier corte pueden estar incompletos.

> _Confirmar en la ficha del portal el campo de frecuencia de actualización y la fecha de última modificación, y anotarlos aquí._

### 1.7 Dimensiones
**¿Cuál es el volumen total de registros (filas) y variables (columnas)?**

| Recurso | Filas | Columnas | Unidad de observación | Cobertura |
|---|---:|---:|---|---|
| `hechos.csv` | 134,079 | 26 | Un hecho de tránsito | 2018–2023 |
| `vehiculos.csv` | 215,079 | 26 | Un vehículo dentro de un hecho | 2018–2023 |
| `personas_edad.csv` | 158,077 | 23 | Una persona víctima (con su edad) | 2018–2023 |
| `personas_sexo.csv` | 144,044 | 24 | Conteo de víctimas por sexo y condición dentro de un hecho | 2018–2023 |
| `personas_tipo.csv` | 107,795 | 24 | Conteo de víctimas por tipo de persona usuaria y condición dentro de un hecho | **2020–2023** |
| **Total** | **759,074** | **33 atributos distintos** | | |

Los cinco recursos repiten las **mismas 21 columnas descriptivas** del hecho. Por eso el conjunto está **fuertemente desnormalizado**: los datos de un mismo hecho aparecen copiados en promedio 1.6 veces en `vehiculos.csv` y 1.2 veces en `personas_edad.csv`. Esa redundancia es el punto de partida de la normalización (sección 3).

### 1.8 Diccionario de datos
**¿Cuál es la definición técnica y el significado de cada campo?**

Convenciones del archivo original: `NA` = no aplica o no capturado; `SD` = sin dato. Ambos se tratan como nulos en la limpieza.
Las descripciones marcadas con † se infirieron a partir de los valores observados y deben contrastarse con la documentación oficial de la SSC.

#### a) Columnas comunes a los cinco recursos (descripción del hecho)

| # | Campo | Tipo en el CSV | Tipo propuesto (SQL) | Descripción | Ejemplo | Observaciones del perfilado |
|---|---|---|---|---|---|---|
| 1 | `fecha_evento` | texto `AAAA-MM-DD` | `DATE` | Fecha en que ocurrió el hecho | `2020-04-06` | Sin nulos; 2,191 fechas distintas |
| 2 | `hora_evento` | texto `HH:MM:SS` | `TIME` | Hora en que ocurrió el hecho | `18:31:00` | 5,009 `NA`, de los cuales 4,997 son de 2023 |
| 3 | `tipo_evento` | texto | `VARCHAR` | Clase de hecho de tránsito | `ATROPELLADO` | 6 categorías: CHOQUE, DERRAPADO, ATROPELLADO, CAIDA DE CICLISTA, VOLCADURA, CAIDA DE PASAJERO |
| 4 | `fecha_captura` | texto | `DATE` | Fecha en que el registro se capturó en el sistema | `2020-04-17` | 38,200 `NA`; 9,221 casos con captura **anterior** al evento (inconsistencia) |
| 5 | `folio` | texto | `VARCHAR` | Folio administrativo del hecho. En 2018 es numérico; desde 2020 tiene la forma `ALCALDÍA/AAMMDD/consecutivo` | `C5/200406/05748` | **No es identificador único:** 7,288 `SD` (casi todos de 2018) y 218 folios repetidos en hechos distintos |
| 6 | `latitud` | texto numérico | `NUMERIC(9,6)` | Latitud WGS84 del lugar del hecho | `19.301142` | Valores imposibles (p. ej. `19454066`, latitudes negativas): coordenadas mal capturadas |
| 7 | `longitud` | texto numérico | `NUMERIC(9,6)` | Longitud WGS84 del lugar del hecho | `-99.115521` | 95 valores fuera del rango de la CDMX, incluidos signos invertidos |
| 8 | `punto_1` | texto libre | `VARCHAR` | Primera calle de referencia | `CALZ DEL HUESO` | 9,250 valores; abreviaturas no estandarizadas (`AV`, `CALZ`, `GRAL`) |
| 9 | `punto_2` | texto libre | `VARCHAR` | Segunda calle de referencia (cruce) | `RANCHO COLORADO` | 16,350 valores |
| 10 | `colonia` | texto | `VARCHAR` | Colonia donde ocurrió el hecho | `COAPA STA CECILIA` | 4,250 valores; **786 nombres de colonia existen en más de una alcaldía** |
| 11 | `alcaldia` | texto | `VARCHAR` | Alcaldía (demarcación territorial) | `COYOACAN` | 16 alcaldías válidas más 2 errores (`GUSTAVO A. MADERO`, `AV INSURGENTES`) |
| 12 | `zona_vial` | texto numérico | `SMALLINT` | Zona operativa de tránsito de la SSC† | `4` | Valores 1–5; 4 registros con zona `6` (anómalos) |
| 13 | `sector` | texto | `VARCHAR` | Sector policial de la SSC responsable del territorio | `CULHUACAN` | 236 sectores; 7,560 `SD`, casi todos de 2018 |
| 14 | `unidad_a_cargo` | texto | `VARCHAR` | Clave de la patrulla o unidad policial que atendió† | `MX337S2` | 7,668 valores; 65,746 `NA`; valores `PT` / `PIE TIERRA` (policía a pie) |
| 15 | `tipo_de_interseccion` | texto | `VARCHAR` | Geometría del lugar | `CRUZ` | 9 categorías válidas más errores (`CRUZO`, `AJUSCO`) |
| 16 | `interseccion_semaforizada` | texto | `BOOLEAN` | ¿El cruce tiene semáforo? | `NO` | `SI`/`NO`; 35,042 `NA` (2018–2019); 1 valor `N` |
| 17 | `clasificacion_de_la_vialidad` | texto | `VARCHAR` | Jerarquía vial: eje vial, vía primaria, vía secundaria, vía de acceso controlado (anular, radial, viaducto), acceso carretero | `VIA PRIMARIA` | 35,042 `NA` (2018–2019); `EJEVIAL` duplicado de `EJE VIAL` |
| 18 | `sentido_de_circulacion` | texto | `VARCHAR` | Sentido del flujo vehicular (N=norte, S=sur, O=oriente, P=poniente) | `O-P` | 8 sentidos válidos más 10 variantes mal capturadas |
| 19 | `dia` | texto | `VARCHAR` | Día de la semana del hecho | `Lunes` | **Redundante** (se deriva de `fecha_evento`); 32 valores no válidos: 11 sin acento (`Sabado`) y 21 corruptos (`Miérco`, `Taxqueña`, `Coruña`…) |
| 20 | `prioridad` | texto | `VARCHAR` | Prioridad de atención asignada al reporte† | `BAJA` | BAJA, MEDIA, ALTA |
| 21 | `origen` | texto | `VARCHAR` | Canal por el que se reportó el hecho | `LLAMADA DEL 911` | 30 valores con duplicados semánticos (`BOTON DE AUXILIO` / `BOTÓN DE AUXILIO`, `911 CDMX` / `911CDMX`); 35,043 `NA` |

#### b) Columnas de atención médica (en `hechos.csv` y `vehiculos.csv`)

| # | Campo | Tipo en el CSV | Tipo propuesto | Descripción | Ejemplo | Observaciones |
|---|---|---|---|---|---|---|
| 22 | `unidad_medica_de_apoyo` | texto semilibre | `VARCHAR` | Servicio de emergencia que atendió (ERUM, Cruz Roja, Protección Civil, SAMU, etc.) | `ERUM` | 2,435 variantes escritas a mano (`PM/ERUM`, `MOTO ERUM`, `ERUM MOTO`…) |
| 23 | `matricula_unidad_medica` | texto | `VARCHAR` | Número o clave de la ambulancia | `03` | 82,187 `NA` |
| 24 | `trasladado_lesionados` | texto | `BOOLEAN` | ¿Se trasladó a lesionados a un hospital? | `NO` | `SI` / `NO`; 3 `NA` |

#### c) Columnas exclusivas de cada recurso

| # | Campo | Recurso | Tipo en el CSV | Tipo propuesto | Descripción | Valores observados |
|---|---|---|---|---|---|---|
| 25 | `personas_fallecidas` | hechos | entero | `SMALLINT` | Número de personas fallecidas en el hecho | 0–5+ |
| 26 | `personas_lesionadas` | hechos | entero | `SMALLINT` | Número de personas lesionadas en el hecho | 0 a más de 20 |
| 27 | `no_vehiculo` | vehículos | texto | `SMALLINT` | Número de orden del vehículo dentro del hecho | `Vehículo 1`, `Vehículo 2`, `Vehículo 3` |
| 28 | `tipo_vehiculo` | vehículos | texto | `VARCHAR` | Tipo de vehículo involucrado | 19 categorías: AUTOMOVIL, MOTOCICLETA, TAXI, MICROBUS, AUTOBUS DE PASAJEROS, METROBUS, TROLEBUS, BICICLETA, OBJETO FIJO, `SIN DATO`… |
| 29 | `condicion_persona` | edad, sexo, tipo | texto | `VARCHAR` | Desenlace de la persona | `lesionada`, `fallecida` |
| 30 | `edad` | edad | entero | `SMALLINT` | Edad de la persona víctima | 0–523; 13,918 `NA`; 14 valores > 100 (errores) |
| 31 | `sexo` | sexo | texto | `VARCHAR` | Sexo registrado de las víctimas contadas en la fila | `Hombre`, `Mujer`, `Desconocido` |
| 32 | `tipo_persona` | tipo | texto | `VARCHAR` | Rol de la persona en la vía | Peatón, Ciclista, Motociclista, Conductora, Pasajera |
| 33 | `total` | sexo, tipo | entero | `SMALLINT` | Número de víctimas con esa combinación de atributos en el hecho | 1–12+ |

> **Observación clave para el diseño:** `personas_edad` tiene **una fila por persona**, mientras que `personas_sexo` y `personas_tipo` tienen **una fila por grupo** con un conteo (`total`). Las tres tablas no comparten identificador de persona, así que **no es posible saber la edad, el sexo y el tipo de usuario de una misma víctima**. Son tres desagregaciones independientes del mismo hecho. Esto es justamente una dependencia multivaluada y se aborda en la normalización a 4FN (sección 3).

### 1.9 Variables cuantitativas
**¿Qué atributos son de naturaleza numérica?**

| Variable | Escala | Uso analítico |
|---|---|---|
| `personas_lesionadas`, `personas_fallecidas` | Discreta (conteo) | Severidad del hecho; tasa de letalidad |
| `total` | Discreta (conteo) | Víctimas por sexo o tipo de persona usuaria |
| `edad` | Discreta (razón) | Perfil etario de las víctimas |
| `latitud`, `longitud` | Continua (intervalo) | Ubicación; detección de puntos críticos |

Los campos `zona_vial`, `no_vehiculo` y `folio` se escriben con números, pero son **identificadores o categorías, no cantidades**: no tiene sentido promediarlos.

### 1.10 Variables cualitativas
**¿Qué campos representan categorías o etiquetas?**

- **Nominales:** `tipo_evento`, `alcaldia`, `colonia`, `sector`, `zona_vial`, `tipo_de_interseccion`, `clasificacion_de_la_vialidad`, `sentido_de_circulacion`, `origen`, `unidad_medica_de_apoyo`, `tipo_vehiculo`, `condicion_persona`, `sexo`, `tipo_persona`.
- **Ordinales:** `prioridad` (BAJA < MEDIA < ALTA), `dia` (orden semanal), `no_vehiculo`.
- **Binarias:** `interseccion_semaforizada`, `trasladado_lesionados`.

### 1.11 Texto no estructurado
**¿Existen columnas con descripciones o texto libre?**

No hay narrativas largas, pero sí campos **capturados a mano sin catálogo**, que se comportan como texto libre:

- `punto_1`, `punto_2`: nombres de calles con abreviaturas inconsistentes.
- `unidad_medica_de_apoyo`: 2,435 variantes para unas pocas instituciones reales.
- `colonia`: nombres abreviados (`STA`, `NTE`, `AMPL`) y homónimos entre alcaldías.
- `unidad_a_cargo`: claves de patrulla mezcladas con descripciones (`PIE TIERRA`).

Estos campos requieren estandarización con SQL (`UPPER`, `TRIM`, `REGEXP_REPLACE`, tablas de equivalencias) antes de usarlos como categorías.

### 1.12 Series temporales
**¿Qué atributos representan marcas de tiempo, fechas o periodos?**

| Campo | Granularidad | Notas |
|---|---|---|
| `fecha_evento` | Día | Eje temporal principal (2018-01-01 a 2023-12-31) |
| `hora_evento` | Minuto | Permite analizar patrones por franja horaria |
| `fecha_captura` | Día | Mide el rezago administrativo de captura |
| `dia` | Día de la semana | Derivable de `fecha_evento`; se eliminará como columna almacenada |

A partir de estos campos se generarán atributos enriquecidos: año, mes, trimestre, franja horaria (madrugada, mañana, tarde, noche), fin de semana o entre semana, y días de rezago de captura.

---

### 1.13 Visión estratégica
**¿Cuál es el objetivo principal de este análisis y cómo se implementará?**

**Objetivo principal.** Identificar **qué territorios y qué personas usuarias de la vía cargan de forma desproporcionada con el costo humano de la movilidad** en la Ciudad de México, y qué papel juega el **transporte público** (microbús, autobús, Metrobús, trolebús, taxi) en esos hechos.

**Preguntas de investigación:**

1. **Desigualdad territorial.** ¿Qué alcaldías y colonias concentran más víctimas? ¿Dónde es mayor la **letalidad** (fallecidas / víctimas totales)? ¿El ranking cambia al pasar de conteos absolutos a medidas relativas?
2. **Vulnerabilidad de las personas usuarias.** ¿Qué proporción de las víctimas son peatones, ciclistas y motociclistas frente a personas en automóvil? ¿Cómo cambia esa composición entre 2020 y 2023?
3. **Transporte público.** ¿En qué tipos de hecho, alcaldías y horarios participan los vehículos de transporte público? ¿Los hechos con transporte público tienen más víctimas por hecho?
4. **Patrones temporales.** ¿En qué franjas horarias y días se concentran los hechos más graves (fallecidos o prioridad ALTA)?
5. **Infraestructura.** ¿Las intersecciones semaforizadas y el tipo de vialidad se asocian con distinta severidad?

**Implementación (fases del proyecto):**

| Fase | Qué se hace | Resultado |
|---|---|---|
| 2. Staging | Carga cruda de los 5 CSV en PostgreSQL con `COPY`; análisis exploratorio en SQL | Diagnóstico de calidad de datos |
| 3. Normalización | Identificación del hecho con llave sustituta; descomposición en entidades (hecho, ubicación, alcaldía, sector, vialidad, unidad médica, vehículo, víctimas por edad, sexo y tipo) hasta 4FN | Esquema relacional limpio + diagrama ER |
| 4. Análisis | Consultas con `JOIN`, `GROUP BY`, CTE y funciones de ventana (`RANK`, `LAG`, `SUM() OVER`, promedios móviles) | Tablas y gráficas que responden las 5 preguntas |
| 5. API | Servicio REST con FastAPI para operaciones CRUD sobre las tablas normalizadas | Acceso programático a la base |

---

### 1.14 Consideraciones éticas
**¿Existen riesgos de sesgo, manejo de datos sensibles o dilemas éticos asociados con el procesamiento de estos datos?**

**1. Sesgo de registro: esto no es "todos los accidentes".**
La SSC solo registra los hechos en los que **intervino la policía y hubo personas lesionadas o fallecidas**. Quedan fuera los choques sin víctimas, los hechos que nadie reportó y los atendidos solo por otras instancias. Las zonas con menos presencia policial o menos cultura de denuncia pueden aparecer artificialmente "seguras". Nuestras conclusiones se refieren a **hechos registrados**, no a la siniestralidad real.

**2. La serie no es comparable entre años.**
La propia nota informativa de la ADIP advierte que esta serie ampliada **no debe utilizarse para hacer comparaciones interanuales**. Los registros pasan de cerca de 16,000 hechos en 2020 a más de 30,000 en 2022. Ese salto puede deberse a cambios en la captura y no a que haya más siniestros. Además, varias columnas no existen en 2018–2019 y la desagregación por tipo de persona solo cubre 2020–2023. Por eso privilegiaremos **comparaciones de composición** (proporciones dentro de cada año) sobre comparaciones de niveles absolutos, y lo advertiremos en cada resultado.

**3. Datos personales y riesgo de reidentificación.**
El conjunto no contiene nombres, pero combina **fecha, hora, coordenadas exactas, edad y sexo** de las víctimas. En un hecho poco común (por ejemplo, el atropellamiento de una persona de 82 años en una calle específica), esa combinación podría identificar a la víctima o a su familia con ayuda de notas periodísticas. Medidas:
- Los resultados publicados se presentan **agregados** (alcaldía, colonia, franjas de edad), nunca a nivel de hecho individual con coordenadas.
- La API no expondrá consultas que crucen ubicación exacta con edad y sexo.
- Las coordenadas solo se usan para validar la consistencia de la ubicación.

**4. Estigmatización territorial.**
Iztapalapa y Cuauhtémoc encabezan los conteos absolutos, pero también son alcaldías con mucha población o mucha población flotante. Presentar solo conteos puede reforzar estigmas sobre ciertos territorios. Usaremos **medidas relativas** (letalidad, participación porcentual) y, si se agrega como catálogo complementario, población por alcaldía para calcular tasas.

**5. Sesgos en las categorías.**
- `sexo` es binario más `Desconocido`; no refleja identidad de género y lo registra un tercero (el policía), no la persona.
- La edad tiene valores imposibles (hasta 523 años), señal de errores de captura que deben tratarse como nulos, no corregirse arbitrariamente.
- `tipo_persona` es una clasificación policial que puede invisibilizar matices (por ejemplo, una persona usuaria de monopatín).

**6. Riesgo de culpabilizar a las víctimas.**
Que los motociclistas y peatones sean la mayoría de las víctimas **no significa que sean responsables** de los hechos. Los datos no registran la causa ni la responsabilidad. Las conclusiones se formularán en términos de **vulnerabilidad y exposición**, no de culpa.

**7. Calidad de los datos.**
La captura es manual: hay folios duplicados, coordenadas invertidas, columnas desplazadas (calles en la columna `dia`) y categorías escritas de varias formas. Documentamos cada decisión de limpieza y **nunca borramos registros sin dejar evidencia**: los registros problemáticos se marcan y se reportan, para que cualquier persona pueda auditar nuestras decisiones.

---

## 2. Limpieza y carga preliminar

### 2.1 Estructura del repositorio

```
.
├── README.md
├── data/raw/                  # los 5 CSV originales, sin modificar
│   ├── hechos.csv
│   ├── vehiculos.csv
│   ├── personas_edad.csv
│   ├── personas_sexo.csv
│   └── personas_tipo.csv
├── docs/
│   ├── nota_informativa_ADIP.pdf
│   └── img/                   # gráficas de la Fase 4 (versión clara y oscura)
└── sql/
    ├── fase2.sql              # ejecuta 01 → 04 en orden
    ├── 01_staging_ddl.sql     # crea el esquema staging (todo TEXT)
    ├── 02_staging_carga.sql   # carga los CSV con \copy
    ├── 03_eda.sql             # análisis exploratorio
    ├── 04_limpieza.sql        # crea el esquema limpio (tipado y homologado)
    ├── fase3.sql              # ejecuta 05 → 08 (sección 3)
    ├── 05_dependencias.sql    # verifica DF y DMV
    ├── 06_esquema_normalizado.sql
    ├── 07_migracion.sql
    ├── 08_validacion.sql
    ├── fase4.sql              # ejecuta 09 → 10 (sección 4)
    ├── 09_analisis.sql        # vistas analíticas (esquema analisis)
    └── 10_exportar_resultados.sql
resultados/                    # CSV con el resultado de cada consulta de la Fase 4
scripts/graficas.py            # dibuja docs/img/ a partir de resultados/
.devcontainer/                 # entorno de GitHub Codespaces (PostgreSQL 16 + Python 3.12)
scripts/preparar_base.sh       # construye la base completa (fases 2–4) con un comando
demo/                          # demostraciones cortas por fase para la exposición
docs/GUIA_EXPOSICION.md        # guía paso a paso de la exposición
api/                           # API REST con FastAPI (sección 5)
tests/test_api.py              # pruebas de la API
requirements.txt               # dependencias de Python
```

### 2.2 Cómo ejecutarlo

Requisitos: PostgreSQL 15 o superior (se usa `HEADER MATCH`, disponible desde la versión 15) y el cliente `psql`.

```bash
# 1. Desde la raíz del repositorio
createdb hechos_transito

# 2. Fase 2 completa (≈ 30 segundos)
psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase2.sql
```

Los scripts deben ejecutarse **desde la raíz del repositorio**, porque `\copy` resuelve las rutas `data/raw/...` respecto al directorio actual.

### 2.3 Descripción de cada script

| Script | Qué hace | Decisiones de diseño |
|---|---|---|
| `01_staging_ddl.sql` | Crea el esquema `staging` con una tabla por CSV y la función `fn_llave_hecho`. | **Todas las columnas son `TEXT`.** El staging es una copia fiel del archivo: si una columna "numérica" contiene `NA` o `19454066`, la carga no falla y el problema se diagnostica después con SQL. **Sin restricciones** (PK, `NOT NULL`): todavía no sabemos qué es único. Se agregan dos columnas técnicas: `id_fila` (línea del archivo, para rastrear cualquier dato hasta su origen) y `llave_hecho` (ver abajo). |
| `02_staging_carga.sql` | Carga los 5 CSV, crea índices sobre `llave_hecho` y verifica conteos. | `\copy` (cliente) en lugar de `COPY` (servidor): no requiere permisos de superusuario y lee el archivo desde la computadora de quien ejecuta. `HEADER MATCH` verifica que los nombres del encabezado coincidan con las columnas; si el portal cambia el orden de las columnas, la carga falla en vez de mezclar datos. `NULL ''`: solo el campo vacío es `NULL`, para que `NA` y `SD` lleguen intactos al EDA. |
| `03_eda.sql` | Análisis exploratorio (sección 2.5). | Solo lee `staging`; no modifica nada. |
| `04_limpieza.sql` | Crea el esquema `limpio` con tipos correctos, nulos unificados y categorías homologadas. | `CREATE TABLE … AS SELECT` sobre `staging`: el dato crudo nunca se toca y todo se puede reconstruir. **Ningún registro se borra**: los valores inválidos se vuelven `NULL` y se marcan con banderas `flag_*`. |

#### ¿Por qué una "huella" (`llave_hecho`) en lugar del folio?

Los cinco archivos describen los mismos hechos, pero el EDA demostró que **`folio` no identifica un hecho**: hay 7,288 folios `SD` y 218 folios asignados a hechos distintos (otra hora, otra alcaldía, otro tipo de evento). Sin una llave confiable no hay forma de saber qué vehículos y qué víctimas pertenecen a cada hecho.

La solución es calcular un **hash MD5 de las 21 columnas que describen el hecho**. Si dos filas, en cualquiera de los cinco archivos, tienen exactamente la misma descripción, tienen la misma huella. Comprobamos que la huella es **única en `hechos.csv` (134,079 de 134,079)** y que **toda fila de vehículos y personas encuentra su hecho**. Es una llave técnica para la migración; en la Fase 3 cada hecho recibirá una llave sustituta entera.

`fn_llave_hecho` se declara `IMMUTABLE` (misma entrada → misma salida, siempre) porque PostgreSQL lo exige para usarla en una columna generada (`GENERATED ALWAYS AS … STORED`). Así la huella se calcula sola durante la carga.

### 2.4 Pasos seguidos para la carga

1. Descarga manual de los 5 recursos del portal (enlaces en la sección 1.1) y renombrado según la tabla de la sección 1.1.
2. `01_staging_ddl.sql`: creación del esquema `staging`.
3. `02_staging_carga.sql`: carga con `\copy … HEADER MATCH`.
4. Verificación de conteos contra el número de líneas de cada archivo (menos el encabezado):

| Tabla | Filas cargadas | Coincide con el CSV |
|---|---:|:---:|
| `staging.hechos` | 134,079 | ✅ |
| `staging.vehiculos` | 215,079 | ✅ |
| `staging.personas_edad` | 158,077 | ✅ |
| `staging.personas_sexo` | 144,044 | ✅ |
| `staging.personas_tipo` | 107,795 | ✅ |

5. `03_eda.sql`: diagnóstico. 6. `04_limpieza.sql`: construcción del esquema `limpio`.

### 2.5 Resultados del análisis exploratorio

> **Técnica usada en varias consultas.** `to_jsonb(fila)` convierte un registro en un objeto JSON y `jsonb_each_text()` lo parte en pares *(columna, valor)*. Así, **una sola consulta con `GROUP BY columna` mide las 26 columnas a la vez** (cardinalidad, nulos), en lugar de escribir 26 expresiones a mano.

#### 2.5.1 Atributos con valores únicos

| Columna | Valores distintos | % sobre 134,079 filas |
|---|---:|---:|
| `folio` | 126,473 | 94.33 % |
| `latitud` | 79,095 | 58.99 % |
| `longitud` | 76,158 | 56.80 % |
| `punto_2` | 16,350 | 12.19 % |
| … | … | … |
| `prioridad`, `trasladado_lesionados` | 3 | 0.00 % |

**Interpretación.** **Ninguna columna es única**, así que el archivo no trae una llave primaria natural. El candidato obvio, `folio`, se queda en 94 %: tiene 7,288 valores `SD` y 218 folios repetidos. Una muestra de los repetidos (consulta 3.4d) muestra que son **hechos distintos**: el folio `2404440` aparece en un atropellamiento en Tlalpan y en un derrape en Miguel Hidalgo. Esto justifica usar una llave sustituta. La combinación de las 21 columnas descriptivas sí es única (huella: 134,079 de 134,079).

#### 2.5.2 Rango de fechas

| Archivo | Evento mínimo | Evento máximo | Captura mínima | Captura máxima |
|---|---|---|---|---|
| hechos, vehículos, edad, sexo | 2018-01-01 | 2023-12-31 | 2018-01-01 | 2024-02-21 |
| personas_tipo | **2020-01-01** | 2023-12-31 | 2020-01-02 | 2024-02-21 |

| Año | 2018 | 2019 | 2020 | 2021 | 2022 | 2023 |
|---|---:|---:|---:|---:|---:|---:|
| Hechos | 17,028 | 18,014 | 16,440 | 22,860 | 30,704 | 29,033 |
| Cambio vs. año previo (`LAG`) | — | +986 | −1,574 | **+6,420** | **+7,844** | −1,671 |

**Interpretación.** Seis años completos. Dos alertas: (1) **la desagregación por tipo de persona solo existe desde 2020**, así que cualquier análisis de peatones, ciclistas o motociclistas se limita a 2020–2023; (2) el salto de 2021–2022 es demasiado brusco para atribuirlo solo a más siniestros, y coincide con la advertencia de la ADIP de que la serie no es comparable entre años (sección 1.14). La baja de 2020 es consistente con la reducción de movilidad por la pandemia. La captura llega hasta febrero de 2024: el corte de 2023 se cerró con casi dos meses de rezago.

#### 2.5.3 Estadísticas numéricas

| Variable | n | Mín | Máx | Promedio | Desv. est. | Mediana | P99 |
|---|---:|---:|---:|---:|---:|---:|---:|
| `personas_lesionadas` | 134,079 | 0 | 25 | 1.163 | 0.625 | 1 | 3 |
| `personas_fallecidas` | 134,079 | 0 | 10 | 0.019 | 0.150 | 0 | 1 |
| `edad` | 144,159 | 0 | **523** | 33.4 | 15.1 | 30 | 78 |
| `total` (por sexo) | 144,044 | 1 | 22 | 1.101 | 0.435 | 1 | 3 |
| `latitud` | 134,072 | **−19.33** | **19,454,066** | **164.5** | 53,130 | 19.394 | 19.523 |
| `longitud` | 134,075 | −99.99 | **99.22** | −99.129 | 1.045 | −99.138 | −98.998 |

**Interpretación.**
- **El hecho típico tiene una sola víctima** (mediana 1, P99 = 3). Los hechos con 10 o más víctimas son casos extremos, posiblemente con transporte colectivo, y vale la pena revisarlos en el análisis.
- Hay **0.019 personas fallecidas por hecho** en promedio (una por cada 51 hechos). 2,458 hechos (1.8 %) tuvieron al menos una víctima mortal.
- **La latitud muestra por qué no basta con el promedio:** una sola coordenada mal capturada (`19454066`) lleva el promedio a 164.5, cuando la mediana es 19.39, donde realmente está la CDMX. Por eso reportamos mediana y percentiles junto al promedio.
- La **edad máxima de 523** y la mínima de 0 marcan los límites que validaremos (0 es plausible: un bebé; 523 no).

#### 2.5.4 Duplicados

**Registros duplicados.**

| Archivo | Filas idénticas | ¿Es un error? |
|---|---:|---|
| hechos, vehículos, sexo, tipo | 0 | — |
| personas_edad | 3,498 | **No.** Dos personas lesionadas de la misma edad en el mismo hecho generan dos filas idénticas legítimas. Por eso esta tabla no tiene llave natural y se usa `id_fila`. |

Las llaves lógicas esperadas tampoco se repiten: `(hecho, no_vehiculo)`, `(hecho, sexo, condición)` y `(hecho, tipo_persona, condición)` tienen 0 duplicados.

**Duplicados categóricos** (misma categoría escrita de formas distintas; se detectan comparando una "forma canónica" sin acentos, espacios ni signos):

| Columna | Variantes detectadas |
|---|---|
| `origen` | `BOTON DE AUXILIO` (4,628) / `BOTÓN DE AUXILIO` (1,057) · `911 CDMX` (10,769) / `911CDMX` (23) · `CAMARA` (736) / `CÁMARA` (29) |
| `alcaldia` | `GUSTAVO A MADERO` (14,762) / `GUSTAVO A. MADERO` (1) |
| `clasificacion_de_la_vialidad` | `EJE VIAL` (30,104) / `EJEVIAL` (1) |
| `dia` | `Sábado` / `Sabado` (9) · `Miércoles` / `Miercoles` (2) |
| `sentido_de_circulacion` | `P-O` (13,778) / `P O` (1) / `PO` (1) |

**Interpretación.** El problema más grave está en `origen`: sin homologar, `BOTÓN DE AUXILIO` subestimaría su propio canal en un 19 %. Además, el campo de texto libre `unidad_medica_de_apoyo` tiene **2,435 variantes** para unas pocas instituciones (`ERUM`, `MOTO ERUM`, `ERUM MOTO`, `PM/ERUM`, `erum`…).

#### 2.5.5 Columnas redundantes

| Hallazgo | Evidencia | Decisión |
|---|---|---|
| `dia` se deriva de `fecha_evento` | Coincide en 134,031 filas; en 48 no (32 valores corruptos y 16 con el día equivocado) | **Eliminar.** Guardar un dato derivable solo crea oportunidades de contradicción, como las 48 encontradas. |
| Las columnas médicas de `vehiculos.csv` repiten las de `hechos.csv` | 215,079 de 215,079 filas idénticas | **Eliminar de vehículos.** |
| Las 21 columnas del hecho se copian en los 5 archivos | 1.60 copias por hecho en vehículos, 1.18 en edad, 1.07 en sexo, 1.09 en tipo | **Eliminar con la normalización** (Fase 3): cada hecho se guardará una sola vez. |
| `personas_lesionadas` / `personas_fallecidas` equivalen a la suma de `personas_sexo` | Coinciden en 134,078 de 134,079 hechos | **Se conservan en el staging limpio**; en la Fase 3 se discutirá si se almacenan o se calculan. |
| `matricula_unidad_medica` | 61.9 % faltante | Se conserva, con advertencia de baja cobertura. |

#### 2.5.6 Distribución categórica

**Tipo de evento:** choque 57.4 %, derrape 18.6 %, atropellamiento 18.5 %, caída de ciclista 2.4 %, volcadura 1.7 %, caída de pasajero 1.5 %.

**Víctimas por tipo de persona usuaria (2020–2023):**

| Tipo | Lesionadas | Fallecidas | % de víctimas |
|---|---:|---:|---:|
| Motociclista | 50,356 | 683 | **43.6 %** |
| Pasajera | 22,032 | 280 | 19.1 % |
| Conductora | 18,780 | 204 | 16.2 % |
| Peatón | 15,912 | 562 | 14.1 % |
| Ciclista | 8,070 | 88 | 7.0 % |

**Víctimas por sexo:** hombres 69.0 %, mujeres 30.1 %, desconocido 0.9 %.

**Vehículos involucrados:** automóvil 36.4 %, **motocicleta 34.2 %**, camioneta 5.5 %, taxi 4.8 %, bicicleta 4.7 %, sin dato 4.4 %. **Transporte público:** autobús de pasajeros 2.1 %, microbús 1.4 %, Metrobús 0.7 %, trolebús 0.1 %, tren ligero, tren y tren suburbano 24 vehículos en total.

**Alcaldía:** Cuauhtémoc (14.7 %) e Iztapalapa (14.4 %) concentran casi 3 de cada 10 hechos. Milpa Alta tiene el 0.7 %.

**Interpretación.** Tres hallazgos orientan la Fase 4:
1. **La motocicleta es el centro del problema:** está en un tercio de los vehículos y en el 44 % de las víctimas.
2. **Los peatones mueren de forma desproporcionada:** son el 14 % de las víctimas pero el **31 % de las muertes** (562 de 1,817 en 2020–2023). Su letalidad es de 3.4 %, contra 1.3 % de los motociclistas. Es la evidencia más fuerte de vulnerabilidad.
3. La concentración en Cuauhtémoc e Iztapalapa es **en conteos absolutos**; falta normalizar por población o tamaño antes de hablar de "alcaldías peligrosas" (sección 1.14).

#### 2.5.7 Valores nulos

En estos archivos el nulo se disfraza de tres formas: campo vacío, `NA` y `SD`. **No hay ningún campo vacío**: todos los faltantes vienen codificados como texto.

| Columna | `NA` | `SD` | % faltante |
|---|---:|---:|---:|
| `matricula_unidad_medica` | 82,187 | 840 | 61.9 % |
| `unidad_a_cargo` | 65,746 | 1,547 | 50.2 % |
| `fecha_captura` | 38,200 | 0 | 28.5 % |
| `clasificacion_de_la_vialidad`, `interseccion_semaforizada`, `sentido_de_circulacion`, `origen` | 35,042 | 0–4 | 26.1 % |
| `sector` | 0 | 7,560 | 5.6 % |
| `folio` | 1 | 7,288 | 5.4 % |
| `hora_evento` | 5,009 | 0 | 3.7 % |
| `edad` (personas_edad) | 13,918 | — | 8.8 % |

**¿Los nulos son aleatorios?** **No:**

| Año | Hechos | Clasificación vial `NA` | Folio `SD` | Sector `SD` | Hora `NA` |
|---|---:|---:|---:|---:|---:|
| 2018 | 17,028 | **17,028 (100 %)** | 7,274 | 7,544 | 8 |
| 2019 | 18,014 | **18,014 (100 %)** | 0 | 15 | 0 |
| 2020–2022 | 70,004 | 0 | 14 | 0 | 4 |
| 2023 | 29,033 | 0 | 0 | 1 | **4,997** |

**Interpretación.** Los 35,042 faltantes en vialidad, semáforo, sentido y origen son **exactamente todos los hechos de 2018 y 2019**: esas variables no se capturaban. No son datos perdidos al azar, sino un **cambio de formulario**. Por eso cualquier análisis de infraestructura (pregunta 5) se limita a 2020–2023. De forma parecida, la hora falta en el 17 % de 2023, lo que afectará los análisis por franja horaria de ese año.

#### 2.5.8 Inconsistencias

| Regla de negocio | Filas que la violan |
|---|---:|
| Fecha de captura **anterior** a la fecha del evento | 9,221 |
| Personas en `personas_edad` ≠ víctimas del hecho | 109 hechos |
| Longitud fuera de la CDMX | 99 |
| Día de la semana inválido | 32 |
| Latitud fuera de la CDMX | 22 |
| Edad mayor a 100 años | 14 |
| Zona vial fuera de 1–5 (valor `6`) | 4 |
| Alcaldía que no es de las 16 oficiales | 2 |
| Hecho sin víctimas · vehículo 2 sin vehículo 1 · filas huérfanas entre archivos | **0** |

**Interpretación.**
- **Integridad entre archivos: perfecta.** Toda fila de vehículos y personas encuentra su hecho y todo hecho tiene al menos un vehículo. Esto confirma que los 5 recursos son vistas del mismo conjunto y valida la huella como llave de unión.
- **Errores de captura manual:** la columna `dia` contiene nombres de calles (`Taxqueña`, `Ruben leñero`, `Coruña`) y palabras truncadas (`Miérco`, `Siérco`). Los demás campos de esas filas son correctos, así que el error parece de un reemplazo de texto defectuoso, no de filas desplazadas.
- **Coordenadas:** la mayoría de las longitudes inválidas tienen la forma `-99.9xxxx` en alcaldías del oriente (Tláhuac, Iztapalapa), donde el valor real ronda `-99.0x`: probablemente un dígito mal tecleado. Solo 4 casos son un signo invertido y se pueden corregir con certeza.
- **Captura antes del evento (9,221):** no se puede capturar un hecho que no ha ocurrido; probablemente se invirtieron los campos de fecha o se capturó una fecha de corte administrativa. Se conservan con bandera.

### 2.6 Reglas de limpieza aplicadas (`04_limpieza.sql`)

| Regla | Problema detectado | Decisión | Filas afectadas |
|---|---|---|---:|
| N1 | Nulos codificados como `NA`, `SD`, `SIN DATO` | Unificar en `NULL` (`fn_nulo`) | todas las columnas |
| T1 | Todo es `TEXT` | Convertir a `DATE`, `TIME`, `NUMERIC(9,6)`, `SMALLINT`, `BOOLEAN` | todas |
| C1 | Coordenada con signo invertido | Corregir el signo | 4 |
| C2 | Coordenada fuera de la CDMX por otra causa | `NULL` + `flag_coordenada_invalida` (no se "adivina" el dígito) | 115 |
| A1 | Alcaldía `AV INSURGENTES` | Inferir con la **moda** de alcaldía para la misma colonia y sector (`mode() WITHIN GROUP`) → Cuauhtémoc | 1 |
| A2 | `GUSTAVO A. MADERO` | Homologar a `GUSTAVO A MADERO` | 1 |
| D1 | `dia` redundante y con 48 errores | Eliminar la columna (se recalcula desde la fecha) | 134,079 |
| O1 | 30 variantes de `origen` | Homologar a 7 canales: SISTEMA 911, RADIO, BOTÓN DE AUXILIO, PM, VIDEOVIGILANCIA, REDES SOCIALES Y WEB, OTROS | 134,079 |
| M1 | 2,435 variantes de unidad médica | Nueva columna `institucion_medica` con 7 categorías: ERUM, PROTECCIÓN CIVIL, CRUZ ROJA, SAMU, CRUM, PARTICULAR, OTRA (se conserva el texto original) | 134,079 |
| U1 | `PT`, `PIE TIERRA`, `CCO/PT` | Homologar a `PIE TIERRA` | 2,524 |
| I1 | `CRUZO`, `AJUSCO` en tipo de intersección | `CRUZ` y `NULL` | 2 |
| I2 | Semáforo `SI`/`NO`/`N` | Booleano (`N` → `FALSE`) | 99,037 |
| S1 | 18 sentidos de circulación | Solo los 8 válidos; `P O`/`PO` → `P-O`; el resto `NULL` | 15 |
| E1 | Edad mayor a 100 | `NULL` + `flag_edad_invalida` | 14 |
| F1 | Captura anterior al evento | Se conserva + `flag_captura_previa` | 9,221 |
| V1 | `Vehículo 1/2/3` como texto | Número de orden (`SMALLINT`) | 215,079 |

**Resultado:** el esquema `limpio` conserva **el 100 % de las filas** de cada archivo (verificado al final del script), con tipos correctos, 16 alcaldías válidas, 7 canales de origen, 8 sentidos de circulación y banderas que documentan cada anomalía. `limpio.vehiculos` y las tres tablas de personas ya no repiten la descripción del hecho: la referencian con `llave_hecho`. Este esquema es el punto de partida de la normalización.

> **Lo que la limpieza NO hace a propósito:** no elimina los 9,221 registros con captura previa ni los 109 hechos con conteos de edad inconsistentes. Borrarlos sesgaría los resultados (no sabemos si esos errores se concentran en ciertos años o alcaldías). Se conservan marcados para poder **medir** su efecto en el análisis.


## 3. Normalización

### 3.1 Scripts de la fase

| Script | Qué hace |
|---|---|
| `05_dependencias.sql` | Prueba con SQL cada dependencia funcional candidata (cuáles se sostienen y cuáles se refutan) y demuestra las dependencias multivaluadas |
| `06_esquema_normalizado.sql` | DDL del esquema `vial`: 10 tablas, llaves, restricciones y la vista `v_hecho` |
| `07_migracion.sql` | Carga `vial` desde `limpio` en una sola transacción |
| `08_validacion.sql` | Verifica que la descomposición es sin pérdida (conteos, sumas de control, reconstrucción con `JOIN`) |
| `fase3.sql` | Ejecuta 05 → 08 en orden |

```bash
psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase3.sql   # requiere haber corrido fase2.sql
```

### 3.2 Descomposición intuitiva en entidades

Antes de la teoría, conviene preguntarse **de qué "cosas" habla el conjunto de datos**:

| Entidad | ¿Qué representa? | ¿Cómo se identifica? |
|---|---|---|
| **Hecho** | Un siniestro de tránsito con víctimas | Llave sustituta (`id_hecho`); el folio no sirve |
| **Alcaldía** | Demarcación territorial | Clave INEGI |
| **Colonia** | Barrio dentro de una alcaldía | (nombre, alcaldía): el nombre solo se repite entre alcaldías |
| **Tipo de vehículo** | Clase de vehículo y su categoría (particular, transporte público, carga...) | Nombre |
| **Servicio médico** | Servicio de emergencia (ERUM, Cruz Roja, ambulancias privadas) y su institución | Nombre |
| **Vehículo involucrado** | Un vehículo concreto dentro de un hecho | (hecho, número de vehículo) |
| **Víctima** | Una persona lesionada o fallecida, con su edad | (hecho, número de víctima) |
| **Víctimas por sexo** | Cuántas víctimas de cada sexo y condición hubo en un hecho | (hecho, sexo, condición) |
| **Víctimas por tipo** | Cuántas víctimas de cada tipo de persona usuaria hubo en un hecho | (hecho, tipo, condición) |
| **Atención médica** | Qué servicios atendieron qué hecho (relación N:M) | (hecho, servicio) |

Las últimas cinco son **entidades débiles**: no existen sin el hecho al que pertenecen y su llave incluye la llave del hecho.

### 3.3 Diagrama entidad-relación

```mermaid
erDiagram
    ALCALDIA ||--o{ COLONIA : "contiene"
    COLONIA  ||--o{ HECHO : "ubica"
    HECHO    ||--|{ VEHICULO_INVOLUCRADO : "involucra"
    TIPO_VEHICULO ||--o{ VEHICULO_INVOLUCRADO : "clasifica"
    HECHO    ||--o{ VICTIMA : "deja"
    HECHO    ||--|{ VICTIMAS_POR_SEXO : "desglosa"
    HECHO    ||--o{ VICTIMAS_POR_TIPO : "desglosa"
    HECHO    ||--o{ ATENCION_MEDICA : "recibe"
    SERVICIO_MEDICO ||--o{ ATENCION_MEDICA : "presta"

    ALCALDIA {
        smallint id_alcaldia PK "clave INEGI"
        varchar  nombre UK
        varchar  nombre_oficial UK
        int      poblacion_2020 "Censo INEGI"
    }
    COLONIA {
        int      id_colonia PK
        varchar  nombre "UK con id_alcaldia"
        smallint id_alcaldia FK
    }
    HECHO {
        int      id_hecho PK
        int      id_fila_origen UK "NULL si se creó vía API"
        date     fecha_evento
        time     hora_evento
        varchar  tipo_evento
        date     fecha_captura
        varchar  folio
        numeric  latitud
        numeric  longitud
        varchar  punto_1
        varchar  punto_2
        int      id_colonia FK
        smallint zona_vial
        varchar  sector
        varchar  unidad_a_cargo
        varchar  tipo_interseccion
        boolean  interseccion_semaforizada
        varchar  clasificacion_vialidad
        varchar  sentido_circulacion
        varchar  prioridad
        varchar  canal_reporte
        varchar  matricula_unidad_medica
        boolean  trasladado_lesionados
    }
    TIPO_VEHICULO {
        smallint id_tipo_vehiculo PK
        varchar  nombre UK
        varchar  categoria
    }
    VEHICULO_INVOLUCRADO {
        int      id_hecho PK, FK
        smallint no_vehiculo PK
        smallint id_tipo_vehiculo FK
    }
    VICTIMA {
        int      id_hecho PK, FK
        smallint no_victima PK
        varchar  condicion
        smallint edad
    }
    VICTIMAS_POR_SEXO {
        int      id_hecho PK, FK
        varchar  sexo PK
        varchar  condicion PK
        smallint total
    }
    VICTIMAS_POR_TIPO {
        int      id_hecho PK, FK
        varchar  tipo_persona PK
        varchar  condicion PK
        smallint total
    }
    SERVICIO_MEDICO {
        int      id_servicio_medico PK
        varchar  nombre UK
        varchar  institucion
    }
    ATENCION_MEDICA {
        int      id_hecho PK, FK
        int      id_servicio_medico PK, FK
    }
```

**Cardinalidades:** todo hecho tiene **al menos un** vehículo y un desglose por sexo (`||--|{`, verificado: 0 hechos sin ellos). Puede no tener desglose por tipo (los hechos de 2018–2019), ni filas de edad (252 hechos), ni servicio médico (3,336 hechos), de ahí el `||--o{`.

### 3.4 Dependencias funcionales y multivaluadas

#### Punto de partida: la relación universal

Imaginemos los cinco archivos unidos en **una sola tabla** `R`, que es lo que obtendría alguien que hiciera un `JOIN` de todo por hecho. Con esta notación:

- **H** = atributos del hecho: `fecha_evento, hora_evento, tipo_evento, fecha_captura, folio, latitud, longitud, punto_1, punto_2, colonia, alcaldia, zona_vial, sector, unidad_a_cargo, tipo_interseccion, semaforizada, clasificacion, sentido, dia, prioridad, origen, unidad_medica, matricula, trasladado, lesionadas, fallecidas`
- **V** = `{no_vehiculo, tipo_vehiculo}` · **E** = `{no_victima, condicion_e, edad}` · **S** = `{sexo, condicion_s, total_s}` · **T** = `{tipo_persona, condicion_t, total_t}`

`R(id_hecho, H, V, E, S, T)` tiene **una fila por cada combinación** de vehículo × víctima × grupo de sexo × grupo de tipo de un mismo hecho. Su llave es `{id_hecho, no_vehiculo, no_victima, sexo, condicion_s, tipo_persona, condicion_t}`.

#### Dependencias funcionales no triviales (se sostienen)

Una DF `X → Y` significa que *a cada valor de X le corresponde un solo valor de Y*. Se prueba en SQL con `GROUP BY X HAVING COUNT(DISTINCT Y) > 1`: si no devuelve grupos, los datos son consistentes con la DF.

| ID | Dependencia funcional | Justificación semántica | Violaciones en los datos |
|---|---|---|---:|
| DF1 | `id_hecho → H` | Cada hecho tiene una sola fecha, ubicación, tipo, etc. | 0 |
| DF2 | `unidad_medica → institucion` | ERUM pertenece a la SSC; TRITON es una ambulancia privada. Lo determina el servicio, no el hecho. | 0 |
| DF3 | `(id_hecho, no_vehiculo) → tipo_vehiculo` | El vehículo 2 del hecho 500 es de un solo tipo | 0 |
| DF4 | `tipo_vehiculo → categoria` | Un microbús siempre es transporte público colectivo (atributo enriquecido) | por definición |
| DF5 | `(id_hecho, no_victima) → {condicion, edad}` | Cada persona tiene una edad y un desenlace | por construcción |
| DF6 | `(id_hecho, sexo, condicion) → total` | Un solo conteo por grupo | 0 |
| DF7 | `(id_hecho, tipo_persona, condicion) → total` | Un solo conteo por grupo | 0 |
| DF8 | `alcaldia → {id_inegi, nombre_oficial, poblacion_2020}` | Atributos del catálogo de alcaldías (la población viene del Censo INEGI 2020) | por definición |
| DF9 | `(colonia, alcaldia) → id_colonia` | Una colonia se identifica por su nombre **dentro** de su alcaldía | por construcción |
| DF10 | `fecha_evento → dia` | El calendario: una fecha cae en un solo día de la semana | 48 (errores de captura) |
| DF11 | `id_hecho → {lesionadas, fallecidas}` = Σ `total_s` | Dato **derivado** de S | 1 hecho no cuadra |

#### Dependencias funcionales plausibles que los datos refutan

Esta tabla importa tanto como la anterior: **una DF es una restricción del mundo real y los datos pueden refutarla con un solo contraejemplo**. Si hubiéramos descompuesto con base en estas DF (por ejemplo, creando una tabla `sector(sector, alcaldia)`), habríamos impuesto una regla falsa y perdido información.

| ID | Dependencia que "parecería" lógica | Grupos que la violan | Por qué no se cumple |
|---|---|---:|---|
| R1 | `colonia → alcaldia` | 786 | Hay colonias homónimas (`CENTRO`, `SAN JOSE`...) en distintas alcaldías |
| R2 | `sector → alcaldia` | 129 | Algunos "sectores" son agrupaciones operativas que cubren toda la ciudad (`POLICIA AUXILIAR`, `C5`, `PBI`) |
| R3 | `sector → zona_vial` | 120 | Las zonas viales y los sectores son divisiones independientes |
| R4 | `(colonia, alcaldia) → sector` | 2,138 | Las fronteras de los sectores no coinciden con las colonias |
| R5 | `(colonia, alcaldia) → zona_vial` | 74 | Ídem |
| R6–R7 | `(punto_1, punto_2, colonia, alcaldia) → {tipo_interseccion, semaforizada}` | 10,155 / 3,373 | El mismo par de calles se registra con geometrías distintas: a lo largo de una avenida hay varios puntos, y la captura no es uniforme |
| R8 | `unidad_a_cargo → sector` | 3,692 | Las patrullas atienden fuera de su sector |
| R9 | `matricula → unidad_medica` | 798 | Matrículas como `01` o `2` se repiten entre instituciones |
| R10 | `(latitud, longitud) → colonia` | 4,802 | Coordenadas idénticas registradas con distinta colonia (errores de georreferencia) |
| R11 | `folio → H` | 218 | Folios reutilizados en hechos distintos |
| R12 | `tipo_evento → prioridad` | 6 | La prioridad se asigna caso por caso |

**Consecuencia para el diseño:** `sector`, `zona_vial`, la geometría de la intersección y la matrícula se quedan como atributos del **hecho**, porque solo dependen del hecho.

#### Dependencias multivaluadas no triviales

Una dependencia multivaluada (DMV) `X →→ Y` significa que *para un valor de X, el conjunto de valores de Y es independiente del resto de los atributos*. En `R`:

| ID | Dependencia multivaluada | Significado |
|---|---|---|
| DMV1 | `id_hecho →→ V` | Los vehículos de un hecho no dependen de quiénes fueron las víctimas |
| DMV2 | `id_hecho →→ E` | La lista de víctimas con su edad es independiente de los vehículos y de los desgloses |
| DMV3 | `id_hecho →→ S` | El desglose por sexo es independiente de la lista de edades |
| DMV4 | `id_hecho →→ T` | El desglose por tipo de persona es independiente de los anteriores |
| DMV5 | `id_hecho →→ unidad_medica` | Los servicios que atendieron un hecho (`PM/ERUM`) son independientes de los vehículos y de las víctimas |

**¿Por qué son independientes?** Porque la fuente **no vincula** a la víctima de 31 años con su sexo ni con su vehículo: son cuatro listas separadas del mismo hecho. La consulta C2 de `05_dependencias.sql` lo muestra con un hecho real que tiene dos víctimas (31 y 42 años; un hombre y una mujer). Al combinarlas aparecen **4 filas**: `(31, H)`, `(31, M)`, `(42, H)`, `(42, M)`. Dos de ellas son **tuplas espurias**: afirman algo que el dato no dice.

### 3.5 Normalización paso a paso

#### Primera Forma Normal (1FN)
> *Todos los atributos son atómicos (un solo valor por celda), no hay grupos repetitivos y existe una llave primaria.*

| Problema en los datos | Solución |
|---|---|
| `unidad_medica_de_apoyo` contiene **varios valores en una celda**: `PM/ERUM`, `CCO/CRUZ ROJA` (6,529 hechos) | Se separan con `regexp_split_to_table(..., '/')` → la DMV5 da lugar a la tabla N:M `atencion_medica` |
| `no_vehiculo` llega como texto `'Vehículo 2'` (número codificado dentro de un texto) | Se extrae el número: `2` |
| No hay llave primaria: el folio no es único | Llave sustituta `id_hecho` |
| `punto_1`, `punto_2`: ¿grupo repetitivo? | **No.** Cada uno tiene un rol distinto (vía principal y vía de cruce) y su cardinalidad es fija, así que se conservan como dos atributos |

Resultado: `R1(id_hecho, H, V, E, S, T)` en 1FN, y `atencion_medica(id_hecho, unidad_medica)`.

#### Segunda Forma Normal (2FN)
> *1FN + ningún atributo no primo depende de **una parte** de una llave compuesta (no hay dependencias parciales).*

La llave de `R1` es compuesta, pero **todo H depende solo de `id_hecho`** (DF1), que es una parte de la llave: es una dependencia parcial. Lo mismo ocurre con `tipo_vehiculo`, que depende solo de `(id_hecho, no_vehiculo)` (DF3); con `edad`, que depende de `(id_hecho, no_victima)` (DF5); y con los `total`, que dependen de su grupo (DF6, DF7). Se separa cada grupo con el **determinante como llave**:

| Tabla | Llave | Atributos |
|---|---|---|
| `hecho` | `id_hecho` | H |
| `vehiculo_involucrado` | `(id_hecho, no_vehiculo)` | `tipo_vehiculo`, `categoria` |
| `victima` | `(id_hecho, no_victima)` | `condicion`, `edad` |
| `victimas_por_sexo` | `(id_hecho, sexo, condicion)` | `total` |
| `victimas_por_tipo` | `(id_hecho, tipo_persona, condicion)` | `total` |
| `R_enlace` | `(id_hecho, no_vehiculo, no_victima, sexo, condicion_s, tipo_persona, condicion_t)` | *(ninguno: toda la tabla es llave)* |

`R_enlace` es lo que queda de `R1`: solo las combinaciones. Como no tiene atributos fuera de la llave, **cumple 2FN, 3FN y BCNF**. Su problema aparecerá en la 4FN.

#### Tercera Forma Normal (3FN)
> *2FN + ningún atributo no primo depende transitivamente de la llave (A → B → C, con B no llave).*

| Dependencia transitiva | Solución |
|---|---|
| `(id_hecho, no_vehiculo) → tipo_vehiculo → categoria` | Catálogo `tipo_vehiculo(id, nombre, categoria)` |
| `(id_hecho, servicio) → servicio → institucion` (DF2) | Catálogo `servicio_medico(id, nombre, institucion)` |
| `id_hecho → alcaldia → {id_inegi, nombre_oficial, poblacion_2020}` (DF8) | Catálogo `alcaldia` |
| `id_hecho → (colonia, alcaldia) → id_colonia` (DF9) | Catálogo `colonia(id, nombre, id_alcaldia)`; el hecho guarda **solo** `id_colonia` y la alcaldía se obtiene a través de la colonia. Guardar `id_alcaldia` también en `hecho` sería una dependencia transitiva `id_hecho → id_colonia → id_alcaldia`. |
| `id_hecho → fecha_evento → dia` (DF10) | Se **elimina** `dia`: se calcula en la vista `v_hecho`. Los 48 errores de la fuente son justamente la anomalía de guardar un dato derivado. |
| `lesionadas`, `fallecidas` = Σ `victimas_por_sexo.total` (DF11) | Se **eliminan** de `hecho` y se calculan en `v_hecho`. El EDA encontró un hecho donde el conteo y la suma ya se contradicen. Con una sola fuente de verdad, esa contradicción no puede volver a ocurrir. |

#### Forma Normal de Boyce-Codd (FNBC)
> *Para toda DF no trivial `X → Y`, X es superllave.*

Se revisa cada tabla:

- **`hecho`**: sus determinantes son `id_hecho` e `id_fila_origen`, ambos llaves candidatas. La sección 3.4 demostró que **ninguna** DF entre atributos no llave se sostiene (R2–R12). ✔
- **`colonia`**: tiene dos llaves candidatas, `id_colonia` y `(nombre, id_alcaldia)`. Ambos determinantes son llaves. ✔
- **`alcaldia`, `tipo_vehiculo`, `servicio_medico`**: el único determinante es la llave (o un nombre `UNIQUE`, que también es llave candidata). ✔
- **Entidades débiles**: el único determinante es la llave compuesta completa. ✔

Todas las tablas están en FNBC.

#### Cuarta Forma Normal (4FN)
> *FNBC + para toda DMV no trivial `X →→ Y`, X es superllave.*

`R_enlace(id_hecho, no_vehiculo, no_victima, sexo, condicion_s, tipo_persona, condicion_t)` está en FNBC, pero tiene las DMV1–DMV4 con `id_hecho`, que **no es superllave** de `R_enlace`. **Viola la 4FN.**

**El costo de no descomponer** (consulta C1 de `05_dependencias.sql`): el hecho con `id_fila` 132408 (Iztapalapa, 2023-12-11) tiene 3 vehículos, 15 víctimas, 3 grupos por sexo y 4 por tipo. En una sola tabla ocupa **3 × 15 × 3 × 4 = 540 filas**; en tablas separadas, **3 + 15 + 3 + 4 = 25**. Además:

- **Anomalía de inserción:** registrar un cuarto vehículo obliga a insertar 15 × 3 × 4 = 180 filas nuevas.
- **Anomalía de borrado:** si se borra un vehículo mal capturado sin cuidado, se pierden las combinaciones donde aparecían las víctimas.
- **Tuplas espurias:** la tabla afirmaría combinaciones (edad, sexo) que la fuente no contiene.

**Descomposición:** por el teorema de Fagin, si `X →→ Y` se cumple, la descomposición de `R` en `(X ∪ Y)` y `(X ∪ resto)` es **sin pérdida**. Aplicándolo a cada DMV, `R_enlace` se proyecta en `(id_hecho, no_vehiculo)`, `(id_hecho, no_victima)`, `(id_hecho, sexo, condicion_s)` y `(id_hecho, tipo_persona, condicion_t)`. Esas proyecciones **ya son las llaves** de las tablas obtenidas en la 2FN, así que `R_enlace` desaparece por completo. Lo mismo pasa con DMV5 y `atencion_medica`.

#### Esquema final en 4FN

```
alcaldia             (id_alcaldia, nombre, nombre_oficial, poblacion_2020)
colonia              (id_colonia, nombre, id_alcaldia → alcaldia)
tipo_vehiculo        (id_tipo_vehiculo, nombre, categoria)
servicio_medico      (id_servicio_medico, nombre, institucion)
hecho                (id_hecho, id_fila_origen, fecha_evento, hora_evento, tipo_evento,
                      fecha_captura, folio, latitud, longitud, punto_1, punto_2,
                      id_colonia → colonia, zona_vial, sector, unidad_a_cargo,
                      tipo_interseccion, interseccion_semaforizada, clasificacion_vialidad,
                      sentido_circulacion, prioridad, canal_reporte,
                      matricula_unidad_medica, trasladado_lesionados)
atencion_medica      (id_hecho → hecho, id_servicio_medico → servicio_medico)
vehiculo_involucrado (id_hecho → hecho, no_vehiculo, id_tipo_vehiculo → tipo_vehiculo)
victima              (id_hecho → hecho, no_victima, condicion, edad)
victimas_por_sexo    (id_hecho → hecho, sexo, condicion, total)
victimas_por_tipo    (id_hecho → hecho, tipo_persona, condicion, total)
```
Llaves primarias: `alcaldia(id_alcaldia)`, `colonia(id_colonia)`, `tipo_vehiculo(id_tipo_vehiculo)`, `servicio_medico(id_servicio_medico)`, `hecho(id_hecho)`, `atencion_medica(id_hecho, id_servicio_medico)`, `vehiculo_involucrado(id_hecho, no_vehiculo)`, `victima(id_hecho, no_victima)`, `victimas_por_sexo(id_hecho, sexo, condicion)`, `victimas_por_tipo(id_hecho, tipo_persona, condicion)`.

### 3.6 DDL: decisiones de diseño (`06_esquema_normalizado.sql`)

| Decisión | Por qué |
|---|---|
| Llaves sustitutas `GENERATED ALWAYS AS IDENTITY` en `hecho` y los catálogos | El folio no es confiable y las llaves naturales de texto (`nombre` de colonia) son largas y pueden cambiar. La llave natural se protege con `UNIQUE`, así que la llave artificial no permite duplicados. |
| PK de `alcaldia` = clave INEGI | Es una llave natural **estable y oficial**. Permite agregar la población del Censo 2020 (`poblacion_2020`) para calcular tasas por habitante. |
| Llaves compuestas en entidades débiles | Un "vehículo 2" o una "víctima 3" solo tienen sentido dentro de su hecho. |
| `ON DELETE CASCADE` en entidades débiles; `RESTRICT` en catálogos | Borrar un hecho borra sus vehículos y víctimas; no se puede borrar una alcaldía que tiene colonias. |
| `CHECK` para dominios cerrados (`tipo_evento`, `prioridad`, `sexo`, `condicion`, coordenadas dentro de la CDMX, `edad` 0–100) | Son pocos valores fijos sin atributos propios: una tabla catálogo no agregaría información y el `CHECK` garantiza lo mismo. Cuando el valor **sí tiene atributos** (`tipo_vehiculo` → `categoria`), se usa catálogo. |
| `edad`, `id_tipo_vehiculo`, `hora_evento` y coordenadas admiten `NULL` | "Sin dato" es información legítima; inventar un valor sería peor. |
| Vista `v_hecho` | Reconstruye la vista plana para el análisis (alcaldía, año, día de la semana, víctimas) **sin almacenar datos derivados**. Una vista se recalcula en cada consulta y nunca contradice a las tablas. |
| Índices en llaves foráneas y `fecha_evento` | PostgreSQL **no** indexa las FK automáticamente; sin índice, cada `JOIN` y cada `ON DELETE CASCADE` recorrería la tabla completa. |

### 3.7 Migración (`07_migracion.sql`)

1. **Una sola transacción** (`BEGIN … COMMIT`): si algún paso falla, no queda ninguna tabla a medias.
2. **Orden según las FK**: catálogos → `colonia` → `hecho` → entidades débiles.
3. **Catálogos con `INSERT … SELECT DISTINCT`**. `alcaldia` se carga con `VALUES` porque sus atributos (clave INEGI, nombre oficial, población del Censo 2020, que suma 9,209,944 habitantes) no vienen en la fuente.
4. **Traducción de texto a llave con `JOIN`**: la colonia se busca por `(nombre, alcaldía)`; el tipo de vehículo, por nombre (con `LEFT JOIN`, para conservar los vehículos sin dato).
5. **Tabla puente temporal `mapa_hecho`** (`llave_hecho → id_hecho`): conecta las filas de vehículos y personas de `limpio` con el nuevo `id_hecho`.
6. **`ROW_NUMBER() OVER (PARTITION BY id_hecho ORDER BY id_fila)`** numera las víctimas 1, 2, 3… dentro de cada hecho.

### 3.8 Validación: la descomposición es sin pérdida (`08_validacion.sql`)

| Tabla | Filas |
|---|---:|
| `alcaldia` | 16 |
| `tipo_vehiculo` | 17 |
| `servicio_medico` | 2,319 |
| `colonia` | 5,416 |
| `hecho` | 134,079 |
| `atencion_medica` | 137,248 |
| `vehiculo_involucrado` | 215,079 |
| `victima` | 158,077 |
| `victimas_por_sexo` | 144,044 |
| `victimas_por_tipo` | 107,795 |

- **Conservación:** hechos, vehículos, víctimas y grupos coinciden **uno a uno** con el staging.
- **Reconstrucción con `JOIN`:** los hechos por alcaldía obtenidos con `hecho ⋈ colonia ⋈ alcaldia` coinciden en las 16 alcaldías.
- **Sumas de control:** fallecidas 2,608 = 2,608. Lesionadas 155,990 contra 155,989: la diferencia de 1 es el hecho inconsistente detectado en el EDA (DF11). Ahora el sistema tiene **una sola fuente de verdad**.
- **Redundancia eliminada:** de **18.8 millones** de celdas en los 5 archivos a **5.7 millones** en el esquema normalizado (**−70 %**) con la misma información.


## 4. Análisis de resultados

### 4.1 Scripts y cómo ejecutarlos

| Archivo | Qué hace |
|---|---|
| `sql/09_analisis.sql` | Crea la vista `vial.v_hecho_analitico` (atributos enriquecidos) y **una vista por consulta** en el esquema `analisis` (`a1_alcaldias` … `e2_vialidad`) |
| `sql/10_exportar_resultados.sql` | Exporta cada vista a `resultados/*.csv` con `\copy` |
| `scripts/graficas.py` | Dibuja las gráficas a partir de los CSV. **No calcula nada**: todo el análisis ocurre en SQL |
| `sql/fase4.sql` | Ejecuta 09 → 10 |

```bash
psql -d hechos_transito -v ON_ERROR_STOP=1 -f sql/fase4.sql
pip install matplotlib && python scripts/graficas.py      # opcional: regenera docs/img/
```

**¿Por qué cada consulta es una vista?** Así el mismo resultado se muestra en pantalla, se exporta a CSV, se grafica y se puede consultar desde la API sin copiar la lógica en cuatro lugares.

### 4.2 Atributos enriquecidos

La consigna pide "aprovechar los atributos naturales para generar atributos enriquecidos". Estos son los que construimos:

| Atributo enriquecido | Se deriva de | Cómo |
|---|---|---|
| `letalidad_pct` | `victimas_por_sexo.total`, `condicion` | `fallecidas / (lesionadas + fallecidas) × 100` |
| `victimas_100k_anual` | víctimas + `alcaldia.poblacion_2020` | `víctimas × 100 000 / población / 6 años` |
| `franja_horaria` | `hora_evento` | `CASE` sobre `EXTRACT(HOUR …)` |
| `fin_de_semana` | `fecha_evento` | `EXTRACT(ISODOW …) IN (6, 7)` |
| `grupo_edad` | `victima.edad` | `CASE` en rangos de 15 años |
| `con_transporte_publico`, `con_motocicleta` | `vehiculo_involucrado` + `tipo_vehiculo.categoria` | `EXISTS (subconsulta correlacionada)` |
| `pct_acumulado` (Pareto) | hechos por alcaldía | `SUM() OVER (ORDER BY hechos DESC) / SUM() OVER ()` |
| `rk_*` (rankings) | cualquier métrica | `RANK() / DENSE_RANK() OVER (…)` |
| `cambio_pp` | participación anual | `pct − LAG(pct) OVER (PARTITION BY … ORDER BY anio)` |
| `media_movil_3m` | hechos mensuales | `AVG() OVER (ORDER BY mes ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)` |
| `veces_vs_conductora` | letalidad por tipo | `letalidad / MAX(letalidad) FILTER (WHERE tipo = 'CONDUCTORA') OVER ()` |

> **¿Por qué la letalidad es la métrica central?** La ADIP advierte que esta serie no es comparable entre años en **volumen** (sección 1.14). La letalidad es una **proporción** dentro de cada grupo: mide qué tan grave es un hecho cuando ocurre, y no depende de cuántos hechos se registraron. Por la misma razón, las tendencias se analizan como **participaciones** (por ejemplo, el porcentaje de hechos con motocicleta), nunca como conteos absolutos año contra año.

### 4.3 Guía de funciones de ventana (para explicar en el pizarrón)

Una función de ventana **calcula sobre un grupo de filas sin colapsarlas**. `GROUP BY` convierte 16 alcaldías en un solo total; `SUM(...) OVER ()` deja las 16 filas y le pone a cada una el total al lado. Sus tres piezas:

```sql
FUNCION(...) OVER (
    PARTITION BY columna     -- ¿en qué grupos se reinicia el cálculo? (opcional)
    ORDER BY columna         -- ¿en qué orden se recorren las filas?   (opcional)
    ROWS BETWEEN ...         -- ¿qué filas vecinas entran en el cálculo? (opcional)
)
```

| Uso en el proyecto | Ventana | Qué hace |
|---|---|---|
| `% del total` | `SUM(x) OVER ()` | Ventana = todas las filas → total general en cada fila |
| `% dentro del año` | `SUM(x) OVER (PARTITION BY anio)` | Un total distinto para cada año |
| `Pareto acumulado` | `SUM(x) OVER (ORDER BY x DESC)` | Suma corrida: esta fila más todas las anteriores |
| `Ranking dentro de la alcaldía` | `DENSE_RANK() OVER (PARTITION BY alcaldia ORDER BY victimas DESC)` | El ranking se reinicia en cada alcaldía |
| `Cambio vs. año anterior` | `LAG(pct) OVER (PARTITION BY tipo ORDER BY anio)` | Trae el valor de la fila anterior del mismo grupo |
| `Promedio móvil` | `AVG(x) OVER (ORDER BY mes ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)` | Promedio de este mes y los dos anteriores |

**Orden de evaluación** (la pregunta típica de examen): `FROM/JOIN → WHERE → GROUP BY → HAVING → funciones de ventana → SELECT → ORDER BY`. Las ventanas se calculan **después** del `GROUP BY`. Por eso `SUM(COUNT(*)) OVER ()` es válido: primero se cuentan los hechos por grupo y luego se suman esos conteos.

### 4.4 Pregunta 1 — Desigualdad territorial

**Consulta `a1_alcaldias`.** Lógica: (1) una CTE agrupa por alcaldía, con un `JOIN` a `alcaldia` para traer la población; (2) en el `SELECT` externo se calculan tres métricas y tres `RANK()` independientes; (3) el Pareto usa una suma corrida.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/fig1_alcaldias_dark.png">
  <img alt="Tres paneles por alcaldía: porcentaje de hechos, víctimas por 100 mil habitantes al año y letalidad" src="docs/img/fig1_alcaldias_light.png">
</picture>

| Alcaldía | % hechos | % acumulado | Víctimas/100k/año | Letalidad | Rank conteo | Rank tasa | Rank letalidad |
|---|---:|---:|---:|---:|:---:|:---:|:---:|
| Cuauhtémoc | 14.7 | 14.7 | **695.1** | 0.85 % | 1 | **1** | 16 |
| Iztapalapa | 14.4 | 29.0 | 207.7 | 2.30 % | 2 | 11 | 4 |
| Gustavo A. Madero | 11.0 | 40.0 | 253.9 | 1.84 % | 3 | 8 | 7 |
| Benito Juárez | 8.0 | 48.1 | 477.5 | 0.85 % | 4 | 2 | 15 |
| Tlalpan | 5.6 | 81.3 | 223.0 | 2.41 % | 9 | 9 | 3 |
| Cuajimalpa de Morelos | 1.3 | 98.1 | 162.1 | 2.74 % | 14 | 14 | 2 |
| Milpa Alta | 0.7 | 100.0 | 130.0 | **5.29 %** | 16 | 15 | **1** |

*(las 16 alcaldías en `resultados/a1_alcaldias.csv`)*

**Hallazgos.**
- **Hay dos geografías del riesgo.** El centro (Cuauhtémoc, Benito Juárez, Miguel Hidalgo) concentra **muchos hechos poco letales**: alto tránsito, velocidades bajas y atención médica cercana. La periferia sur y oriente (Milpa Alta, Cuajimalpa, Tlalpan, Iztapalapa, Xochimilco) registra **menos hechos, pero mucho más graves**. En Milpa Alta muere el 5.3 % de las víctimas, **6 veces más que en Cuauhtémoc** (0.85 %).
- **Iztapalapa pasa del 2.º lugar en conteo al 11.º en tasa por habitante**: su volumen se explica por su población (1.8 millones). Pero es **4.ª en letalidad**, así que el problema ahí no es la cantidad sino la gravedad.
- **Cuidado al interpretar la tasa de Cuauhtémoc:** se calcula con su población **residente**, pero recibe a millones de personas que trabajan o transitan ahí cada día. La tasa sobreestima el riesgo por residente, y aun así confirma que el centro concentra el volumen.
- Concentración: **3 alcaldías suman el 40 %** de los hechos y 6 suman el 63 %.

**Consulta `a2_colonias_criticas`** (`DENSE_RANK() OVER (PARTITION BY alcaldia …)`): la colonia **Centro** concentra el **17.8 %** de todas las víctimas de Cuauhtémoc (4,050). En Iztapalapa, en cambio, la colonia con más víctimas apenas reúne el 3.2 %: el riesgo está **disperso** por todo el territorio, lo que exige intervenciones distintas (corredores frente a puntos críticos).

### 4.5 Pregunta 2 — Vulnerabilidad de las personas usuarias

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/fig2_tipo_persona_dark.png">
  <img alt="Porcentaje de víctimas y de muertes por tipo de persona usuaria" src="docs/img/fig2_tipo_persona_light.png">
</picture>

| Tipo de persona (2020–2023) | Víctimas | Fallecidas | % víctimas | % muertes | Letalidad | Veces vs. conductora |
|---|---:|---:|---:|---:|---:|---:|
| Peatón | 16,474 | 562 | 14.1 | **30.9** | **3.41 %** | **3.2×** |
| Motociclista | 51,039 | 683 | **43.6** | 37.6 | 1.34 % | 1.2× |
| Pasajera | 22,312 | 280 | 19.1 | 15.4 | 1.25 % | 1.2× |
| Ciclista | 8,158 | 88 | 7.0 | 4.8 | 1.08 % | 1.0× |
| Conductora | 18,984 | 204 | 16.2 | 11.2 | 1.07 % | 1.0× |

**Lógica de `b1_tipo_persona`:** `veces_vs_conductora` divide la letalidad de cada fila entre la de la fila `CONDUCTORA`. `MAX(letalidad) FILTER (WHERE tipo_persona = 'CONDUCTORA') OVER ()` "busca" ese valor de referencia en otra fila y lo pone en todas, sin `JOIN` ni subconsulta.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/fig3_edad_dark.png">
  <img alt="Letalidad por grupo de edad" src="docs/img/fig3_edad_light.png">
</picture>

**Hallazgos.**
- **Peatones: el grupo más vulnerable.** Por cada víctima que muere, la probabilidad es **3.2 veces mayor** para un peatón que para una persona dentro de un auto. Sin carrocería ni casco, el cuerpo absorbe el impacto completo.
- **Motociclistas: el grupo más numeroso.** 44 de cada 100 víctimas y 38 de cada 100 muertes. Su letalidad individual es moderada; su peso viene del volumen (pregunta 4).
- **Edad (`b3_grupo_edad`):** la letalidad crece con la edad, de **1.04 %** entre los 15 y 29 años a **3.32 %** después de los 75 (**3.2×**). Las personas mayores son pocas entre las víctimas (1.4 %), pero cuando sufren un hecho tienen la mayor probabilidad de morir.
- **Sexo (`b4_sexo`):** los hombres son el 69 % de las víctimas y tienen casi el doble de letalidad (1.91 % contra 0.99 % en mujeres).
- **Composición en el tiempo (`b2`, con `LAG`):** la participación de las **personas pasajeras** subió de 16.1 % (2020) a 20.4 % (2023), +4.3 puntos. Es la única que crece de forma sostenida y conecta con la pregunta 3.
- **Sesgo a vigilar:** las víctimas *sin dato* de edad tienen una letalidad de 0.24 %, muy inferior al resto. La edad falta sobre todo en lesionados leves, así que los porcentajes de víctimas por edad subrepresentan a los lesionados.

### 4.6 Pregunta 3 — Transporte público

| Grupo (`c1`) | Hechos | Víctimas por hecho | % hechos con 3+ víctimas | % atropellos | Letalidad |
|---|---:|---:|---:|---:|---:|
| Con transporte público | 18,896 | **1.32** | **6.0 %** | 19.8 % | 1.63 % |
| Sin transporte público | 115,183 | 1.16 | 2.3 % | 18.3 % | 1.65 % |

| Vehículo involucrado (`c2`) | Hechos | Víctimas por hecho | % atropellos | % caída de pasajero | Letalidad |
|---|---:|---:|---:|---:|---:|
| Metrobús | 1,473 | **1.60** | **25.5 %** | 19.9 % | 1.44 % |
| Microbús | 3,007 | 1.52 | 21.8 % | 13.8 % | 1.72 % |
| Trolebús | 249 | 1.46 | 23.7 % | 15.7 % | 1.10 % |
| Autobús de pasajeros | 4,382 | 1.41 | 22.2 % | 19.3 % | **3.16 %** |
| Camión de carga *(ref.)* | 7,031 | 1.27 | 16.2 % | 1.4 % | **5.24 %** |
| Automóvil *(ref.)* | 65,652 | 1.22 | 16.0 % | 0.1 % | 1.27 % |
| Taxi | 10,064 | 1.20 | 16.5 % | 0.4 % | 0.79 % |
| Motocicleta *(ref.)* | 71,487 | 1.12 | 5.5 % | 0.1 % | 1.32 % |

**Lógica de `c2_tipo_vehiculo`:** la CTE `hecho_tipo` usa `SELECT DISTINCT id_hecho, tipo` para que un choque entre dos microbuses cuente **una vez** como "hecho con microbús". `HAVING COUNT(*) >= 100` excluye los tipos con muy pocos casos (tren ligero, tren suburbano), porque una letalidad calculada con 7 hechos no es confiable.

**Hallazgos.**
- **El transporte público no hace los hechos más letales, pero sí más masivos.** Su letalidad es igual a la del resto (1.63 % contra 1.65 %), pero un hecho con transporte público tiene **2.6 veces más probabilidad** de dejar 3 o más víctimas, porque lleva más personas.
- **El riesgo recae en quien está fuera y en quien va dentro.** En los hechos con Metrobús, 1 de cada 4 es un atropellamiento y 1 de cada 5 una caída de pasajero, sin choque con otro vehículo. Esto conecta con el aumento de víctimas pasajeras de la pregunta 2.
- **Autobús de pasajeros y camión de carga son los vehículos más letales** (3.2 % y 5.2 %): por su masa, cuando hieren, matan con más frecuencia.
- **Por territorio (`c3`):** en Magdalena Contreras el 18.8 % de los hechos involucra transporte público, el doble que en Miguel Hidalgo (9.6 %). Las alcaldías periféricas, con menos alternativas de movilidad, dependen más del microbús y del autobús.

### 4.7 Pregunta 4 — Patrones temporales

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/fig4_hora_dark.png">
  <img alt="Hechos y letalidad por hora del día" src="docs/img/fig4_hora_light.png">
</picture>

| Franja (`d1`) | Entre semana: % hechos | Entre semana: letalidad | Fin de semana: % hechos | Fin de semana: letalidad |
|---|---:|---:|---:|---:|
| Madrugada (00–05) | 6.1 | 4.05 % | 6.5 | **4.67 %** |
| Mañana (06–11) | 21.6 | 0.89 % | 6.9 | 1.64 % |
| Tarde (12–17) | 23.0 | 0.89 % | 8.7 | 1.12 % |
| Noche (18–23) | 19.1 | 1.50 % | 8.1 | 2.00 % |

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/fig5_motocicleta_dark.png">
  <img alt="Porcentaje mensual de hechos con motocicleta" src="docs/img/fig5_motocicleta_light.png">
</picture>

| Año (`d3b`) | 2018 | 2019 | 2020 | 2021 | 2022 | 2023 |
|---|---:|---:|---:|---:|---:|---:|
| % de hechos con motocicleta | 37.6 | 47.5 | 54.2 | 55.8 | 58.1 | 58.7 |
| Cambio (`LAG`), puntos | — | +9.8 | +6.8 | +1.5 | +2.3 | +0.6 |

**Hallazgos.**
- **La hora con más hechos no es la más peligrosa.** A las 8 h ocurren más hechos (hora pico) con 0.8 % de letalidad. A las 4 h ocurren menos de un tercio de esos hechos, pero la letalidad llega a **5.1 %**: **casi 7 veces más** que a las 9 h (0.74 %). De noche hay calles vacías, más velocidad, menos visibilidad y posible consumo de alcohol, aunque la base no registra la causa.
- **El fin de semana agrava todas las franjas.** La letalidad sube en todas, y la madrugada del fin de semana es la combinación más mortal (4.67 %).
- **La motocicleta es el cambio estructural del periodo.** Su presencia en los hechos pasó de **37.6 % a 58.7 %** (+21 puntos). Casi todo el aumento ocurre entre 2018 y 2020 (+16.6 puntos). En abril de 2020, con el confinamiento, la serie mensual salta a 58.5 % y ya no regresa: se estabiliza entre 55 % y 61 %. Coincide con el auge de las entregas a domicilio por aplicación, pero es una hipótesis de contexto que estos datos no demuestran. Como es una **proporción**, este cambio no se explica por el aumento de registros que advierte la ADIP.

### 4.8 Pregunta 5 — Infraestructura (2020–2023)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/fig6_vialidad_dark.png">
  <img alt="Letalidad por clasificación de la vialidad" src="docs/img/fig6_vialidad_light.png">
</picture>

| Intersección (`e1`) | Hechos | % atropellos | Víctimas por hecho | Letalidad |
|---|---:|---:|---:|---:|
| Con semáforo | 34,358 | 15.9 % | 1.18 | **1.07 %** |
| Sin semáforo | 64,679 | 15.4 % | 1.18 | **1.81 %** |

| Vialidad (`e2`) | % hechos | % atropellos | Letalidad |
|---|---:|---:|---:|
| Acceso carretero | 2.5 | 9.7 % | **5.46 %** |
| Acceso controlado radial | 3.8 | 9.9 % | 2.94 % |
| Acceso controlado anular (Periférico, Circuito) | 7.9 | 8.4 % | 2.77 % |
| Acceso controlado viaducto | 1.4 | 8.2 % | 1.99 % |
| Eje vial | 30.4 | 15.3 % | 1.46 % |
| Vía primaria | 23.8 | 15.3 % | 1.33 % |
| Vía secundaria | 30.1 | **19.6 %** | **0.89 %** |

**Hallazgos.**
- **La velocidad es el factor que ordena la letalidad.** Accesos carreteros y vías de acceso controlado tienen entre 2 y 6 veces la letalidad de una calle secundaria. En las calles secundarias ocurren **más atropellamientos** (19.6 %), pero a menor velocidad y con menos muertes.
- **Los cruces sin semáforo son 1.7 veces más letales** (1.81 % contra 1.07 %). Es una **asociación, no una causa**: los cruces sin semáforo incluyen tramos de vías rápidas. Para aislar el efecto habría que comparar dentro del mismo tipo de vialidad, lo que queda como extensión del análisis.

### 4.9 Síntesis: respuesta al objetivo del proyecto

> **¿Quién paga el costo de moverse en la CDMX?** Los **peatones** (3.2 veces más letalidad que las personas conductoras) y las **personas mayores**. Los **motociclistas**, que pasaron de estar en 1 de cada 3 hechos a 6 de cada 10. Y la **periferia sur y oriente**, donde los hechos son menos frecuentes pero hasta 6 veces más letales que en el centro. El **transporte público** no eleva la letalidad, pero multiplica el número de víctimas por hecho y expone a pasajeros y peatones. El momento más peligroso es la **madrugada del fin de semana**, y el lugar más peligroso las **vías rápidas**.

**Implicaciones de política pública que sugieren los datos** (para discutir, no conclusiones causales):
1. Pacificación del tránsito y control de velocidad nocturna en vías de acceso controlado y en las alcaldías periféricas.
2. Infraestructura peatonal y semaforización priorizada por **letalidad**, no solo por número de hechos.
3. Regulación y capacitación de motociclistas, en particular repartidores.
4. Protocolos de ascenso y descenso seguro en Metrobús y autobuses, para atender las caídas de pasajeros.

**Limitaciones:** solo hechos registrados por la SSC con víctimas; la serie no es comparable en volumen entre años; las variables de infraestructura solo existen desde 2020; la base no registra causas ni responsabilidades; las tasas por alcaldía usan población residente.


## 5. API REST con FastAPI

### 5.1 Arquitectura

```
api/
├── main.py                 # crea la app, abre/cierra el pool (lifespan), registra routers
├── config.py               # lee DATABASE_URL de las variables de entorno
├── db.py                   # pool de conexiones psycopg 3 + dependencia get_conn()
├── errores.py              # traduce errores de PostgreSQL a códigos HTTP (409, 422)
├── comun.py                # utilidades: uno(), todos(), borrar(), Paginacion
├── schemas.py              # modelos Pydantic de entrada y salida
└── routers/
    ├── alcaldias.py        # /alcaldias
    ├── colonias.py         # /colonias
    ├── tipos_vehiculo.py   # /tipos-vehiculo
    ├── servicios_medicos.py# /servicios-medicos
    ├── hechos.py           # /hechos
    ├── detalle_hecho.py    # /hechos/{id}/vehiculos, /victimas, /victimas-por-sexo, ...
    └── analisis.py         # /analisis (vistas de la Fase 4, solo lectura)
tests/test_api.py           # pruebas de punta a punta (pytest)
requirements.txt
```

**Decisiones de diseño:**

| Decisión | Por qué |
|---|---|
| **SQL directo con psycopg 3, sin ORM** | Es un curso de bases de datos: cada endpoint ejecuta una consulta visible, la misma que se podría correr en `psql`. Las consultas están como constantes `SQL_*` al inicio de cada router. |
| **Pool de conexiones** (`psycopg_pool`) | Abrir una conexión cuesta decenas de milisegundos. El pool abre algunas al arrancar y las presta a cada petición. |
| **Una transacción por petición** | `with pool.connection()` hace `COMMIT` si el endpoint termina bien y `ROLLBACK` si falla. Por ejemplo, `POST /hechos` ejecuta dos sentencias (insertar y leer la vista) que se confirman juntas o no se confirman. |
| **Parámetros `%(nombre)s`, nunca concatenación** | Previene la **inyección SQL**: el valor viaja separado de la consulta y PostgreSQL nunca lo interpreta como código. |
| **SQL dinámico solo con lista blanca** | En `PATCH /hechos` las columnas a actualizar salen del modelo Pydantic y se escapan con `sql.Identifier`. En `/analisis/{nombre}`, el nombre se valida contra un diccionario de vistas permitidas. |
| **Validación en dos capas** | Pydantic rechaza la entrada inválida con **422** antes de tocar la base (por ejemplo, un `tipo_evento` inexistente o una edad de 523). Los `CHECK`, `UNIQUE` y `FK` de PostgreSQL son la última defensa, y `errores.py` convierte sus violaciones en **409/422** en lugar de un error 500. |
| **Rutas anidadas para entidades débiles** | `/hechos/{id}/vehiculos/{no}` refleja la llave compuesta `(id_hecho, no_vehiculo)`: un vehículo solo existe dentro de su hecho. |
| **Lecturas desde `vial.v_hecho`** | La API devuelve alcaldía, día de la semana y víctimas totales **calculados**, sin almacenarlos (coherente con la 3FN). |
| **`PUT` con UPSERT en los conteos** | `INSERT … ON CONFLICT (llave) DO UPDATE` hace el `PUT` idempotente: crea el conteo si no existe y lo reemplaza si existe. |

### 5.2 Configurar el entorno de Python

Requisitos: **Python 3.10+** y la base `hechos_transito` ya cargada (fases 2 y 3).

```bash
# 1. Desde la raíz del repositorio, crear y activar un entorno virtual
python -m venv .venv
source .venv/bin/activate          # macOS / Linux
# .venv\Scripts\Activate.ps1       # Windows (PowerShell)

# 2. Instalar dependencias
pip install -r requirements.txt

# 3. Indicar cómo conectarse a PostgreSQL (ajusta usuario y contraseña)
export DATABASE_URL="postgresql://postgres:TU_CONTRASEÑA@localhost:5432/hechos_transito"
# $env:DATABASE_URL="postgresql://postgres:TU_CONTRASEÑA@localhost:5432/hechos_transito"   # Windows
```

> La contraseña nunca se escribe en el código: `config.py` la lee de la variable de entorno. El archivo `.env` está en `.gitignore`.

### 5.3 Ejecutar el servicio

```bash
uvicorn api.main:app --reload
```

- API: <http://127.0.0.1:8000>
- **Documentación interactiva (Swagger UI):** <http://127.0.0.1:8000/docs>. Ahí se puede probar cada endpoint desde el navegador con el botón *Try it out*.
- Documentación alternativa (ReDoc): <http://127.0.0.1:8000/redoc>

`--reload` reinicia el servidor cada vez que se guarda un archivo (solo para desarrollo). Si `DATABASE_URL` es incorrecta, la API falla **al arrancar** con un mensaje claro, no en la primera petición.

### 5.4 Endpoints

| Recurso (tabla) | `GET` lista | `GET` uno | `POST` | `PUT` / `PATCH` | `DELETE` |
|---|---|---|---|---|---|
| `alcaldia` | `/alcaldias` | `/alcaldias/{id}` | `/alcaldias` | `PUT /alcaldias/{id}` | `/alcaldias/{id}` |
| `colonia` | `/colonias?id_alcaldia=&buscar=` | `/colonias/{id}` | `/colonias` | `PUT /colonias/{id}` | `/colonias/{id}` |
| `tipo_vehiculo` | `/tipos-vehiculo` | `/tipos-vehiculo/{id}` | `/tipos-vehiculo` | `PUT /tipos-vehiculo/{id}` | `/tipos-vehiculo/{id}` |
| `servicio_medico` | `/servicios-medicos?institucion=` | `/servicios-medicos/{id}` | `/servicios-medicos` | `PUT /servicios-medicos/{id}` | `/servicios-medicos/{id}` |
| `hecho` | `/hechos?desde=&hasta=&id_alcaldia=&tipo_evento=&con_fallecidos=` | `/hechos/{id}` *(con todo su detalle)* | `/hechos` | `PATCH /hechos/{id}` | `/hechos/{id}` *(cascada)* |
| `vehiculo_involucrado` | `/hechos/{id}/vehiculos` | — | `/hechos/{id}/vehiculos` | `PUT …/vehiculos/{no}` | `…/vehiculos/{no}` |
| `victima` | `/hechos/{id}/victimas` | — | `/hechos/{id}/victimas` | `PUT …/victimas/{no}` | `…/victimas/{no}` |
| `victimas_por_sexo` | `/hechos/{id}/victimas-por-sexo` | — | *(vía PUT)* | `PUT …/victimas-por-sexo/{sexo}/{condicion}` | `…/{sexo}/{condicion}` |
| `victimas_por_tipo` | `/hechos/{id}/victimas-por-tipo` | — | *(vía PUT)* | `PUT …/victimas-por-tipo/{tipo}/{condicion}` | `…/{tipo}/{condicion}` |
| `atencion_medica` | `/hechos/{id}/atencion-medica` | — | `/hechos/{id}/atencion-medica` | — *(N:M: se vincula o desvincula)* | `…/atencion-medica/{id_servicio}` |
| Vistas de la Fase 4 | `/analisis` | `/analisis/{nombre}` | — | — | — |

Las listas aceptan `?limit=` (1–500, por defecto 50) y `?offset=` para paginar.

**Códigos de respuesta:**

| Código | Cuándo |
|---|---|
| `200 OK` / `201 Created` / `204 No Content` | Lectura, creación y borrado exitosos |
| `404 Not Found` | El recurso no existe (incluido un hecho inexistente en rutas anidadas) |
| `409 Conflict` | Llave duplicada, FK que apunta a algo inexistente, o borrado restringido (por ejemplo, borrar una alcaldía que tiene colonias) |
| `422 Unprocessable Entity` | Datos inválidos: tipo incorrecto, valor fuera de dominio o de rango |

### 5.5 Consumir la API (ejemplos con `curl`)

```bash
# Estado de la API y de la base
curl http://127.0.0.1:8000/

# Atropellamientos con personas fallecidas en Iztapalapa (clave INEGI 7) en diciembre de 2023
curl "http://127.0.0.1:8000/hechos?id_alcaldia=7&tipo_evento=ATROPELLADO&con_fallecidos=true&desde=2023-12-01&hasta=2023-12-31"

# Un hecho con todos sus vehículos, víctimas, desgloses y servicios médicos
curl http://127.0.0.1:8000/hechos/1

# Registrar un hecho nuevo
curl -X POST http://127.0.0.1:8000/hechos -H "Content-Type: application/json" -d '{
  "fecha_evento": "2026-11-30", "hora_evento": "07:45:00", "tipo_evento": "ATROPELLADO",
  "id_colonia": 1, "prioridad": "MEDIA", "canal_reporte": "SISTEMA 911",
  "latitud": 19.4326, "longitud": -99.1332, "interseccion_semaforizada": true }'

# Agregar un vehículo (tipo 9) y una víctima al hecho 134080
curl -X POST http://127.0.0.1:8000/hechos/134080/vehiculos -H "Content-Type: application/json" \
     -d '{"no_vehiculo": 1, "id_tipo_vehiculo": 9}'
curl -X POST http://127.0.0.1:8000/hechos/134080/victimas -H "Content-Type: application/json" \
     -d '{"no_victima": 1, "condicion": "LESIONADA", "edad": 67}'

# Registrar el desglose por sexo (upsert)
curl -X PUT http://127.0.0.1:8000/hechos/134080/victimas-por-sexo/MUJER/LESIONADA \
     -H "Content-Type: application/json" -d '{"total": 1}'

# Corregir solo la prioridad
curl -X PATCH http://127.0.0.1:8000/hechos/134080 -H "Content-Type: application/json" \
     -d '{"prioridad": "ALTA"}'

# Borrar el hecho (sus vehículos y víctimas se borran en cascada)
curl -X DELETE http://127.0.0.1:8000/hechos/134080

# Integridad referencial en acción: no se puede borrar Cuauhtémoc → 409
curl -X DELETE http://127.0.0.1:8000/alcaldias/15

# Resultados de la Fase 4
curl http://127.0.0.1:8000/analisis/b1_tipo_persona
```

> Los `id` de los ejemplos son ilustrativos: usa el `id_hecho` que devuelva tu `POST`. Los catálogos se consultan con `GET /tipos-vehiculo` y `GET /colonias?buscar=centro`.

### 5.6 Pruebas automáticas

```bash
pytest -v
```

`tests/test_api.py` ejecuta un ciclo CRUD completo contra la base real: crea una alcaldía y una colonia de prueba, registra un hecho con vehículo, víctima y desglose, lo consulta, lo actualiza parcialmente y lo borra. Verifica además los códigos **422** (validación), **409** (llave duplicada y borrado restringido) y **404**, la cascada y la lista blanca de `/analisis`. Al terminar, borra todo lo que creó.
