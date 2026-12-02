#!/usr/bin/env bash
# =============================================================================
# preparar_base.sh — Construye la base completa (fases 2, 3 y 4) desde cero.
#
# Uso (desde la raíz del repositorio, en el codespace):
#     bash scripts/preparar_base.sh
#
# Tarda 1–2 minutos. La salida completa de cada fase queda en logs/ para
# poder consultarla durante la exposición sin volver a correr nada.
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."
DB="${PGDATABASE:-hechos_transito}"
mkdir -p logs

echo ">> Esperando a que PostgreSQL responda..."
until pg_isready -q; do sleep 1; done

for f in data/raw/hechos.csv data/raw/vehiculos.csv data/raw/personas_edad.csv \
         data/raw/personas_sexo.csv data/raw/personas_tipo.csv; do
  [ -f "$f" ] || { echo "FALTA $f: sube los 5 CSV a data/raw/ (ver README 1.1)"; exit 1; }
done

echo ">> (Re)creando la base $DB..."
dropdb --if-exists "$DB"
createdb "$DB"

for fase in fase2 fase3 fase4; do
  echo ">> Ejecutando sql/$fase.sql  (salida en logs/$fase.txt)"
  psql -d "$DB" -v ON_ERROR_STOP=1 -f "sql/$fase.sql" > "logs/$fase.txt" 2>&1 \
    || { echo "ERROR en $fase. Revisa logs/$fase.txt"; tail -20 "logs/$fase.txt"; exit 1; }
done

echo ">> Regenerando gráficas..."
python scripts/graficas.py > /dev/null

echo ">> Verificación:"
psql -d "$DB" -c "SELECT 'hechos' AS tabla, COUNT(*) AS filas FROM vial.hecho
                  UNION ALL SELECT 'vehiculos', COUNT(*) FROM vial.vehiculo_involucrado
                  UNION ALL SELECT 'victimas',  COUNT(*) FROM vial.victima;"
echo ">> Base lista."
