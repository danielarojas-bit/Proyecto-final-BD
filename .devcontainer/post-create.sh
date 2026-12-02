#!/usr/bin/env bash
# Se ejecuta UNA vez, cuando GitHub crea el codespace.
set -euo pipefail
echo ">> Instalando el cliente de PostgreSQL (psql)..."
sudo apt-get update -qq
sudo apt-get install -y -qq postgresql-client > /dev/null
echo ">> Instalando dependencias de Python..."
pip install --quiet -r requirements.txt
echo ">> Listo. Siguiente paso:  bash scripts/preparar_base.sh"
