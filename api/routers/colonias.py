"""
/colonias — CRUD del catálogo de colonias, con filtro por alcaldía y búsqueda.
"""
from typing import Optional

from fastapi import APIRouter, Depends, Query, status
from psycopg import Connection

from ..comun import Paginacion, borrar, todos, uno
from ..db import get_conn
from ..schemas import Colonia, ColoniaCrear

router = APIRouter(prefix="/colonias", tags=["Colonias"])

# Filtros opcionales sin SQL dinámico: (%(x)s IS NULL OR columna = %(x)s)
# Si el parámetro no se envía (NULL), la condición es verdadera y no filtra.
# El cast explícito (::smallint, ::text) le dice a PostgreSQL el tipo del
# parámetro aunque llegue como NULL.
SQL_LISTAR = """
    SELECT id_colonia, nombre, id_alcaldia
    FROM   vial.colonia
    WHERE  (%(id_alcaldia)s::smallint IS NULL OR id_alcaldia = %(id_alcaldia)s::smallint)
      AND  (%(buscar)s::text IS NULL OR nombre ILIKE '%%' || %(buscar)s::text || '%%')
    ORDER  BY id_alcaldia, nombre
    LIMIT  %(limit)s OFFSET %(offset)s
"""
SQL_OBTENER = "SELECT id_colonia, nombre, id_alcaldia FROM vial.colonia WHERE id_colonia = %(id)s"
SQL_CREAR = """
    INSERT INTO vial.colonia (nombre, id_alcaldia)
    VALUES (%(nombre)s, %(id_alcaldia)s)
    RETURNING id_colonia, nombre, id_alcaldia
"""
SQL_ACTUALIZAR = """
    UPDATE vial.colonia SET nombre = %(nombre)s, id_alcaldia = %(id_alcaldia)s
    WHERE  id_colonia = %(id)s
    RETURNING id_colonia, nombre, id_alcaldia
"""
SQL_BORRAR = "DELETE FROM vial.colonia WHERE id_colonia = %(id)s RETURNING id_colonia"


@router.get("", response_model=list[Colonia], summary="Listar colonias")
def listar(id_alcaldia: Optional[int] = Query(None, description="Filtrar por clave INEGI"),
           buscar: Optional[str] = Query(None, description="Texto contenido en el nombre"),
           pag: Paginacion = Depends(), conn: Connection = Depends(get_conn)):
    return todos(conn, SQL_LISTAR, {"id_alcaldia": id_alcaldia, "buscar": buscar,
                                    "limit": pag.limit, "offset": pag.offset})


@router.get("/{id_colonia}", response_model=Colonia, summary="Obtener una colonia")
def obtener(id_colonia: int, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_OBTENER, {"id": id_colonia})


@router.post("", response_model=Colonia, status_code=status.HTTP_201_CREATED,
             summary="Crear una colonia")
def crear(datos: ColoniaCrear, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_CREAR, datos.model_dump())


@router.put("/{id_colonia}", response_model=Colonia, summary="Reemplazar una colonia")
def actualizar(id_colonia: int, datos: ColoniaCrear, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_ACTUALIZAR, {**datos.model_dump(), "id": id_colonia})


@router.delete("/{id_colonia}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Borrar una colonia (409 si tiene hechos)")
def eliminar(id_colonia: int, conn: Connection = Depends(get_conn)):
    borrar(conn, SQL_BORRAR, {"id": id_colonia})
