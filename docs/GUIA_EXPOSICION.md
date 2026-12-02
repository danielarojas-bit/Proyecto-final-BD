# Guía de la exposición — paso a paso

Esta guía acompaña a la presentación (20 diapositivas). Explica cómo preparar el proyecto **en GitHub Codespaces**, sin instalar nada en tu computadora, y qué mostrar y qué correr en cada sección.

**Lo que necesitas abierto el día de la exposición (tres pestañas del navegador):**

1. La presentación en modo *Presentar*.
2. El repositorio en GitHub (para mostrar el README, el código y las gráficas).
3. El Codespace del repositorio (terminal con PostgreSQL y Python ya funcionando).

---

## Parte A · Preparación (hazla días antes, una sola vez)

### A1. Sube los archivos nuevos al repositorio

Además de lo que ya tienes, el repositorio debe contener:

```
.devcontainer/devcontainer.json      ← configura el Codespace (Python + PostgreSQL)
.devcontainer/docker-compose.yml
.devcontainer/post-create.sh
scripts/preparar_base.sh             ← construye toda la base con un comando
demo/fase1_dataset.sql               ← demostraciones cortas para proyectar
demo/fase2_staging.sql
demo/fase3_normalizacion.sql
demo/fase4_analisis.sql
demo/fase5_api.sh
docs/GUIA_EXPOSICION.md              ← esta guía
data/raw/*.csv                       ← los 5 CSV (indispensables)
```

Desde la web de GitHub: **Add file → Upload files** y arrastra las carpetas. La carpeta `.devcontainer` empieza con punto y en macOS y Windows suele estar oculta, así que el arrastre puede saltársela. Si después de subir no la ves en el repositorio, créala a mano: **Add file → Create new file**, escribe como nombre `.devcontainer/devcontainer.json`, pega el contenido y repite con los otros dos archivos.

### A2. Crea el Codespace

1. En la página del repositorio: botón verde **Code → pestaña Codespaces → Create codespace on main**.
2. La primera vez tarda unos minutos: descarga PostgreSQL 16 y Python 3.12, instala `psql` y las dependencias de `requirements.txt`. Termina cuando la terminal muestra `>> Listo. Siguiente paso: bash scripts/preparar_base.sh`.

> **Costo:** las cuentas personales de GitHub incluyen cada mes 120 horas-núcleo de Codespaces, unas 60 horas en una máquina de 2 núcleos; es más que suficiente. Pero **los planes de organización no incluyen esa cuota gratuita**, y la rúbrica pide que el repositorio esté en una organización. Si el botón no aparece o pide configurar facturación de la organización, haz un **Fork** del repositorio a tu cuenta personal (botón *Fork*, arriba a la derecha) y crea el Codespace desde el fork.

### A3. Construye la base de datos

En la terminal del Codespace (abajo; si no la ves: menú ☰ → *Terminal* → *New Terminal*):

```bash
bash scripts/preparar_base.sh
```

Tarda alrededor de un minuto. Ejecuta las fases 2, 3 y 4, regenera las gráficas y termina así:

```
   tabla   | filas
-----------+--------
 victimas  | 158077
 hechos    | 134079
 vehiculos | 215079
>> Base lista.
```

La salida completa de cada fase queda en `logs/fase2.txt`, `logs/fase3.txt` y `logs/fase4.txt`.

### A4. Ensaya todos los comandos de la Parte C

Corre una vez cada demostración para ver qué sale y cuánto tarda. Las cuatro de SQL tardan unos segundos.

### A5. Guarda las salidas como respaldo (plan B)

Si el día de la exposición el Codespace no arranca, necesitas las salidas ya guardadas en GitHub:

```bash
mkdir -p docs/demo_salidas
for f in demo/fase*.sql; do psql -f "$f" > "docs/demo_salidas/$(basename "$f" .sql).txt"; done
git add docs/demo_salidas && git commit -m "Salidas de las demostraciones" && git push
```

### A6. Detén el Codespace

Menú ☰ → *Codespaces: Stop Current Codespace*, o en github.com/codespaces → ⋯ → *Stop codespace*. **La base de datos se conserva** al detenerlo y volverlo a abrir; solo se pierde si el Codespace se borra o se reconstruye (*Rebuild*). En ese caso, vuelve a correr `bash scripts/preparar_base.sh`.

---

## Parte B · El día de la exposición (15 minutos antes)

1. Abre github.com/codespaces y entra a tu Codespace (se reanuda en menos de un minuto).
2. Verifica que la base responde:
   ```bash
   psql -c "SELECT COUNT(*) AS hechos FROM vial.hecho;"
   ```
   Debe decir `134079`. Si dice que la tabla no existe, corre `bash scripts/preparar_base.sh`.
3. **Haz la terminal legible para el proyector:**
   - Maximiza el panel de la terminal (doble clic en la pestaña *TERMINAL*, o arrastra su borde hacia arriba).
   - Agranda la letra con `Ctrl` + `+` (`Cmd` + `+` en Mac), o en *Settings* busca `terminal.integrated.fontSize` y ponle 18.
   - Las tablas anchas se ven mejor si cierras la barra lateral izquierda (`Ctrl` + `B`).
4. **Deja la API corriendo desde antes.** Abre una segunda terminal (botón **+** del panel) y ejecuta:
   ```bash
   uvicorn api.main:app --host 0.0.0.0 --port 8000
   ```
   Codespaces mostrará un aviso del puerto 8000. En la pestaña **PORTS** (*Puertos*), pasa el cursor sobre el puerto 8000 y abre el ícono del globo. Agrega `/docs` al final de la dirección: es Swagger. Déjalo abierto en otra pestaña.
5. Vuelve a la primera terminal para las demostraciones de SQL.
6. Abre la presentación en modo *Presentar* y el README del repositorio en otra pestaña.

---

## Parte C · Guion por diapositiva

**Duración total sugerida:** unos 22 minutos (17 de exposición y 5 de demostraciones). Las notas del orador de cada diapositiva tienen, en primera persona, qué decir (**DI**) y qué hacer en pantalla (**HAZ**).

| # | Diapositiva | Tiempo | Pantalla | Comando |
|---:|---|---:|---|---|
| 1 | Portada | 0:30 | Presentación | — |
| 2 | La pregunta | 0:45 | Presentación | — |
| 3 | El recorrido | 0:45 | Presentación | — |
| 4 | Conjunto de datos | 1:00 | GitHub: README §1 | `psql -f demo/fase1_dataset.sql` |
| 5 | Ética | 1:00 | GitHub: README §1.14 | — |
| 6 | Staging | 1:15 | Codespace | `psql -f demo/fase2_staging.sql` (bloques 1–2) |
| 7 | EDA | 1:30 | Codespace (misma salida) | bloques 3–6 |
| 8 | Limpieza | 1:00 | Codespace (misma salida) | bloque 7 |
| 9 | Entidades | 1:00 | GitHub: README §3.3 (diagrama ER) | — |
| 10 | Dependencias | 1:15 | Codespace | `psql -f demo/fase3_normalizacion.sql` (bloque 1) |
| 11 | De 1FN a FNBC | 1:30 | Codespace (misma salida) | bloque 2 |
| 12 | 4FN | 1:30 | Codespace (misma salida) | bloques 3–4 |
| 13 | Validación | 1:00 | Codespace (misma salida) | bloques 5–7 |
| 14 | Funciones de ventana | 1:30 | Codespace | `psql -f demo/fase4_analisis.sql` (bloque P1b) |
| 15 | Territorio | 1:00 | Codespace (misma salida) | bloque P1 |
| 16 | Personas usuarias | 1:00 | Codespace (misma salida) | bloques P2, P2b |
| 17 | Cuatro patrones | 1:15 | Codespace (misma salida) | bloques P3, P4, P4b, P5 |
| 18 | API | 2:00 | Swagger + Codespace | `bash demo/fase5_api.sh` |
| 19 | Conclusiones | 1:00 | Presentación | — |
| 20 | Preguntas | — | Presentación | — |

> **Truco para no perderse en la terminal:** cada demostración imprime encabezados `=== 1. … ===`. Después de correr el archivo, sube con la rueda del ratón hasta el bloque del que vas a hablar. Si prefieres verlo por partes, agrega `| less` al final del comando, avanza con la barra espaciadora y sal con `q`.

### Diapositivas 1–3 · Introducción

Solo presentación. Plantea la pregunta (¿quién paga el costo de moverse?) y presenta la letalidad como métrica central. En la diapositiva 3, menciona que todo corre en GitHub Codespaces y que lo van a ver en vivo.

### Diapositiva 4 · Fase 1: conjunto de datos

**En GitHub** (pestaña del repositorio): abre `README.md` y baja a **1.1 Enlaces directos** (los 5 recursos) y **1.8 Diccionario de datos**.

**En el Codespace:**

```bash
psql -f demo/fase1_dataset.sql
```

**Qué señalar:**
- Bloque 1: los cinco archivos con sus filas; `personas_tipo` empieza en 2020.
- Bloque 3: **el mismo hecho repetido tres veces** en `vehiculos.csv`, con fecha, colonia y alcaldía copiadas en cada fila. Eso es la desnormalización.

### Diapositiva 5 · Ética

**En GitHub:** README **1.14 Consideraciones éticas**. Menciona que la advertencia de la ADIP está en `docs/nota_informativa_ADIP.pdf`. Sin comando.

### Diapositivas 6–8 · Fase 2: staging, EDA y limpieza

**En GitHub** (opcional, 15 s): muestra `sql/01_staging_ddl.sql` (todas las columnas `TEXT`) y `sql/04_limpieza.sql` (las reglas comentadas).

**En el Codespace:**

```bash
psql -f demo/fase2_staging.sql
```

| Bloque | Diapositiva | Qué señalar |
|---|---|---|
| 1. En staging TODO es texto | 6 | La columna `tipo` dice `text` en las cinco tablas |
| 2. El folio NO sirve como llave | 6 | 126,473 folios distintos y 7,288 sin dato, contra **134,079 huellas distintas** |
| 3. Un folio repetido | 7 | El folio `2404440`: un derrape en Miguel Hidalgo y un atropellamiento en Tlalpan |
| 4. Los nulos NO son aleatorios | 7 | 2018 y 2019 tienen **todos** los hechos con vialidad `NA`; desde 2020, ninguno |
| 5. La columna dia contiene calles | 7 | “Taxqueña”, “Coruña”, “Ruben leñero” frente al día real calculado |
| 6. Duplicados categóricos | 7 | `BOTON` / `BOTÓN`, `911 CDMX` / `911CDMX`, `CAMARA` / `CÁMARA` |
| 7. Después de limpiar | 8 | Mismas 134,079 filas; 30 → 7 canales; 18 → 16 alcaldías; latitud `text` → `numeric` |

### Diapositivas 9–13 · Fase 3: normalización

**En GitHub:** README **3.3 Diagrama entidad-relación**. GitHub dibuja el diagrama Mermaid automáticamente; es buen momento para mostrarlo en grande (diapositiva 9).

**En el Codespace:**

```bash
psql -f demo/fase3_normalizacion.sql
```

| Bloque | Diapositiva | Qué señalar |
|---|---|---|
| 1. Probar una DF con SQL | 10 | `unidad_medica → institucion`: 0 violaciones, se sostiene. `sector → alcaldia`: 129; `colonia → alcaldia`: 786, refutadas |
| 2. 1FN: valores no atómicos | 11 | `PM/ERUM` en 2,486 hechos: dos servicios en una celda |
| 3. 4FN: una tabla vs. separadas | 12 | Iztapalapa, 2023-12-11: **540 filas** en una tabla contra **25** en cuatro |
| 4. Tuplas espurias | 12 | Dos víctimas (31 y 42 años) y dos sexos dan 4 filas: dos no existen |
| 5. El esquema normalizado | 9 o 13 | Las 10 tablas con su papel: catálogo, entidad central, entidad débil |
| 6. Reconstrucción con JOIN | 13 | Los conteos por alcaldía salen de `hecho ⋈ colonia ⋈ alcaldia` |
| 7. Redundancia eliminada | 13 | 18,758,015 celdas contra 5,666,534 (−70 %) |

**Si el profesor pide ver el DDL:** en GitHub abre `sql/06_esquema_normalizado.sql`. O en el Codespace:

```bash
psql -c "\d vial.vehiculo_involucrado"
```

Muestra la llave compuesta `(id_hecho, no_vehiculo)`, las llaves foráneas y el `ON DELETE CASCADE`.

### Diapositivas 14–17 · Fase 4: análisis

**En GitHub:** README **sección 4**. Las seis gráficas se ven ahí, y `resultados/*.csv` se muestra como tabla si haces clic en cualquier archivo.

**En el Codespace:**

```bash
psql -f demo/fase4_analisis.sql
```

| Bloque | Diapositiva | Qué señalar |
|---|---|---|
| P1b. Ventana del Pareto | 14 | Es la **misma consulta** de la diapositiva, corriendo en vivo: tres alcaldías suman el 40 % |
| P1. Tres rankings | 15 | Cuauhtémoc: 1.ª en conteo, 16.ª en letalidad. Milpa Alta: 16.ª en conteo, 1.ª en letalidad |
| P2 / P2b | 16 | Peatón: 14.1 % de víctimas, 30.9 % de muertes, 3.2× la letalidad de quien maneja |
| P3 | 17 | Con transporte público: 6.0 % de hechos con 3+ víctimas contra 2.3 %; misma letalidad |
| P4 | 17 | Motocicleta de 37.6 % a 58.7 %; la columna `cambio_pp` es `LAG()` |
| P4b | 17 | A las 4 h: rank 1 en letalidad y 24 en hechos; a las 8 h, al revés |
| P5 | 17 | Accesos carreteros 5.46 % contra vías secundarias 0.89 % |

**Si piden escribir una consulta en vivo** (por ejemplo, la letalidad de una alcaldía):

```bash
psql -c "SELECT alcaldia, SUM(personas_fallecidas) AS fallecidas, SUM(personas_lesionadas + personas_fallecidas) AS victimas, ROUND(100.0 * SUM(personas_fallecidas) / SUM(personas_lesionadas + personas_fallecidas), 2) AS letalidad FROM vial.v_hecho WHERE alcaldia = 'Tlalpan' GROUP BY alcaldia;"
```

### Diapositiva 18 · Fase 5: API

1. Cambia a la pestaña de **Swagger** (`…/docs`) que abriste en la Parte B y muestra la lista de endpoints agrupados por tabla. Opcional: abre `GET /hechos/{id_hecho}`, *Try it out*, escribe `1`, *Execute*: el hecho llega con sus vehículos, víctimas y servicios médicos anidados.
2. Cambia a la primera terminal del Codespace (la API sigue corriendo en la segunda) y ejecuta:

```bash
bash demo/fase5_api.sh
```

El script se detiene después de cada paso; avanza con `Enter`:

| Paso | Qué demuestra |
|---|---|
| 1 | La API está conectada a la base (134,079 hechos) |
| 2 | **READ** con filtros: atropellos con fallecidos en Iztapalapa |
| 3 | **CREATE**: se registra un hecho; `dia_semana` y `alcaldia` los calcula la vista |
| 4 | **CREATE** en entidades débiles: vehículo, víctima y desglose; las lesionadas se recalculan |
| 5 | **UPDATE** parcial (`PATCH`): solo cambia la prioridad |
| 6 | Validación de Pydantic: `tipo_evento` inválido → **422** |
| 7 | Integridad referencial: borrar Cuauhtémoc, que tiene colonias → **409** |
| 8 | **DELETE** en cascada: el hecho y sus vehículos y víctimas desaparecen → 404 |
| 9 | Los resultados de la Fase 4 también se consultan desde la API |

**En GitHub:** carpeta `api/`. Abre `api/routers/alcaldias.py` para mostrar que cada endpoint es una consulta SQL visible (`SQL_LISTAR`, `SQL_CREAR`…).

### Diapositivas 19–20 · Cierre

Solo presentación. Lee las limitaciones tú mismo: demuestra rigor. Durante las preguntas deja el Codespace abierto por si piden correr algo.

---

## Parte D · Plan B (si algo falla en vivo)

| Problema | Solución |
|---|---|
| El Codespace no abre o tarda demasiado | Muestra las salidas guardadas en `docs/demo_salidas/` (Parte A5) desde GitHub. El README tiene todos los resultados y gráficas |
| `relation "vial.hecho" does not exist` | La base se perdió (el Codespace se reconstruyó). Corre `bash scripts/preparar_base.sh` (1 minuto) y mientras tanto sigue con la presentación |
| `could not connect to server` | El contenedor de PostgreSQL aún arranca. Espera 10 segundos y repite. Si persiste: ☰ → *Codespaces: Rebuild Container* y luego `bash scripts/preparar_base.sh` |
| `La API no responde` en `fase5_api.sh` | La segunda terminal con `uvicorn` se cerró. Vuelve a ejecutar `uvicorn api.main:app --host 0.0.0.0 --port 8000` |
| Swagger no abre | Pestaña **PORTS** → clic derecho en 8000 → *Open in Browser* y agrega `/docs` |
| La terminal queda “atrapada” en una salida larga | Presiona `q` |

---

## Parte E · Preguntas probables y cómo responderlas

**¿Por qué no usaron el folio como llave primaria?**
Porque el EDA demostró que no identifica un hecho: 7,288 folios sin dato y 218 folios asignados a hechos distintos (el `2404440` aparece en Miguel Hidalgo y en Tlalpan). Usamos una llave sustituta, `id_hecho`, y conservamos el folio como atributo.

**¿Para qué sirve la huella MD5?**
Los cinco archivos describen los mismos hechos pero no comparten un identificador confiable. La huella es el hash de las 21 columnas descriptivas: si dos filas de distintos archivos describen exactamente lo mismo, tienen la misma huella. Comprobamos que es única en los 134,079 hechos y que no deja filas huérfanas. Se usa solo durante la migración.

**¿Por qué todo `TEXT` en staging?**
Para que la carga nunca falle y ningún dato se pierda en silencio. Si la columna fuera numérica, el primer `NA` abortaría `\copy`. Los errores se miden con SQL y se corrigen en un esquema aparte.

**¿Por qué no borraron los registros con errores?**
Porque no sabemos si los errores se concentran en ciertos años o alcaldías; borrarlos podría sesgar el análisis. Los valores inválidos pasan a `NULL` con una bandera, y se conserva el 100 % de las filas.

**¿Cómo saben que una dependencia funcional es verdadera?**
La probamos con `GROUP BY X HAVING COUNT(DISTINCT Y) > 1`: si devuelve grupos, la DF es falsa. Los datos pueden refutar una DF, pero no demostrarla, por eso cada DF aceptada se justifica también por su significado (por ejemplo, que un servicio médico pertenece a una sola institución).

**¿Por qué el sector no es un catálogo con su alcaldía?**
Porque la DF `sector → alcaldía` es falsa en los datos (129 sectores aparecen en más de una alcaldía; algunos, como POLICÍA AUXILIAR, cubren toda la ciudad). Crear esa tabla habría impuesto una regla que la realidad no cumple.

**¿Cómo saben que está en 4FN y no solo en FNBC?**
Porque eliminamos las dependencias multivaluadas: `hecho →→ vehículos`, `hecho →→ víctimas`, `hecho →→ desglose por sexo`, `hecho →→ desglose por tipo`. Juntas, esas listas producen un producto cartesiano (540 filas contra 25 en un hecho real) y tuplas espurias. Separadas, cada tabla tiene como única dependencia la de su llave.

**¿Por qué la base tiene una persona lesionada más que el CSV?**
El CSV de hechos suma 155,989 y la base 155,990. Es un hecho cuyo conteo oficial no cuadra con su desglose por sexo, detectado ya en el EDA. Eliminamos el conteo duplicado y ahora el total se calcula desde una sola fuente de verdad (`victimas_por_sexo`).

**¿Por qué la tasa de Cuauhtémoc es tan alta?**
Se calcula con su población residente, pero ahí transitan cada día millones de personas que no viven en la alcaldía. Por eso la tasa sobreestima el riesgo por residente; lo advertimos en el README.

**¿Por qué SQL directo y no un ORM en la API?**
Porque el curso es de bases de datos: cada endpoint ejecuta una consulta visible que se puede correr en `psql`. La inyección SQL se evita con parámetros (`%(nombre)s`); donde el SQL es dinámico, las columnas salen de una lista blanca.

**¿El semáforo reduce la letalidad?**
Los cruces sin semáforo son 1.7 veces más letales, pero es una asociación, no una causa: incluyen tramos de vías rápidas. Para aislar el efecto habría que comparar dentro del mismo tipo de vialidad.

---

## Parte F · Referencia rápida de comandos

```bash
# Una sola vez (o si el Codespace se reconstruye)
bash scripts/preparar_base.sh

# Verificación rápida
psql -c "SELECT COUNT(*) FROM vial.hecho;"

# Demostraciones por fase
psql -f demo/fase1_dataset.sql
psql -f demo/fase2_staging.sql
psql -f demo/fase3_normalizacion.sql
psql -f demo/fase4_analisis.sql

# API (terminal 2, dejarla corriendo)
uvicorn api.main:app --host 0.0.0.0 --port 8000
# Recorrido de la API (terminal 1)
bash demo/fase5_api.sh
# Pruebas automáticas de la API
pytest -v

# Explorar libremente
psql                      # consola interactiva; \dt vial.* lista tablas, \q sale
psql -c "\d vial.hecho"   # estructura de una tabla
```
