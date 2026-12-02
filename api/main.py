"""
main.py — Punto de entrada de la API.

Ejecutar desde la raíz del repositorio:
    uvicorn api.main:app --reload
Documentación interactiva (Swagger):  http://127.0.0.1:8000/docs
"""
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI
from psycopg import Connection

from .db import get_conn, pool
from .errores import registrar_manejadores
from .routers import (alcaldias, analisis, colonias, detalle_hecho, hechos,
                      servicios_medicos, tipos_vehiculo)


@asynccontextmanager
async def lifespan(_: FastAPI):
    # Al arrancar: abre el pool y espera a que la base responda.
    # wait() falla de inmediato si DATABASE_URL es incorrecta, en lugar de
    # fallar después, en la primera petición.
    pool.open()
    pool.wait(timeout=10)
    yield
    # Al apagar: cierra todas las conexiones.
    pool.close()


app = FastAPI(
    title="API · Hechos de tránsito CDMX (SSC, 2018–2023)",
    description=(
        "CRUD sobre el esquema normalizado `vial` (4FN) del proyecto final de Bases de Datos, "
        "ITAM. Incluye consulta de las vistas de análisis de la Fase 4."
    ),
    version="1.0.0",
    lifespan=lifespan,
)
registrar_manejadores(app)

for r in (alcaldias, colonias, tipos_vehiculo, servicios_medicos, hechos, detalle_hecho, analisis):
    app.include_router(r.router)


@app.get("/", tags=["Estado"], summary="Verificar que la API y la base responden")
def estado(conn: Connection = Depends(get_conn)):
    fila = conn.execute("SELECT COUNT(*) AS hechos FROM vial.hecho").fetchone()
    return {"estado": "ok", "base_de_datos": "conectada", "hechos_registrados": fila["hechos"],
            "documentacion": "/docs"}
