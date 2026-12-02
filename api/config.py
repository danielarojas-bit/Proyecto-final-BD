"""
config.py — Configuración leída de variables de entorno.

Nunca se escribe la contraseña en el código: se lee de DATABASE_URL.
Formato:  postgresql://USUARIO:CONTRASEÑA@HOST:PUERTO/BASE
"""
import os

DATABASE_URL = os.environ.get(
    "DATABASE_URL", "postgresql://postgres@localhost:5432/hechos_transito"
)

# Tamaño del pool de conexiones (ver db.py)
POOL_MIN = int(os.environ.get("POOL_MIN", "1"))
POOL_MAX = int(os.environ.get("POOL_MAX", "10"))
