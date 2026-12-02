"""
comun.py — Utilidades compartidas por los routers.
"""
from fastapi import HTTPException, Query
from psycopg import Connection


def uno(conn: Connection, sql: str, params: dict | None = None) -> dict:
    """Ejecuta una consulta que debe devolver UNA fila; si no hay, responde 404."""
    fila = conn.execute(sql, params or {}).fetchone()
    if fila is None:
        raise HTTPException(status_code=404, detail="Recurso no encontrado")
    return fila


def todos(conn: Connection, sql: str, params: dict | None = None) -> list[dict]:
    return conn.execute(sql, params or {}).fetchall()


def borrar(conn: Connection, sql: str, params: dict) -> None:
    """DELETE ... RETURNING: si no devolvió nada, el recurso no existía -> 404."""
    if conn.execute(sql, params).fetchone() is None:
        raise HTTPException(status_code=404, detail="Recurso no encontrado")


class Paginacion:
    """Parámetros ?limit=&offset= reutilizables (evita devolver 134 mil filas de golpe)."""
    def __init__(self,
                 limit: int = Query(50, ge=1, le=500, description="Máximo de filas"),
                 offset: int = Query(0, ge=0, description="Filas a saltar")):
        self.limit = limit
        self.offset = offset
