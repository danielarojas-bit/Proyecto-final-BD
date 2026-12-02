"""
/alcaldias — CRUD del catálogo de alcaldías.
La llave primaria es la clave INEGI, así que el cliente la envía al crear.
"""
from fastapi import APIRouter, Depends, status
from psycopg import Connection

from ..comun import borrar, todos, uno
from ..db import get_conn
from ..schemas import Alcaldia, AlcaldiaActualizar, AlcaldiaCrear

router = APIRouter(prefix="/alcaldias", tags=["Alcaldías"])

SQL_LISTAR = """
    SELECT id_alcaldia, nombre, nombre_oficial, poblacion_2020
    FROM   vial.alcaldia
    ORDER  BY id_alcaldia
"""
SQL_OBTENER = """
    SELECT id_alcaldia, nombre, nombre_oficial, poblacion_2020
    FROM   vial.alcaldia
    WHERE  id_alcaldia = %(id)s
"""
SQL_CREAR = """
    INSERT INTO vial.alcaldia (id_alcaldia, nombre, nombre_oficial, poblacion_2020)
    VALUES (%(id_alcaldia)s, %(nombre)s, %(nombre_oficial)s, %(poblacion_2020)s)
    RETURNING id_alcaldia, nombre, nombre_oficial, poblacion_2020
"""
SQL_ACTUALIZAR = """
    UPDATE vial.alcaldia
    SET    nombre = %(nombre)s, nombre_oficial = %(nombre_oficial)s,
           poblacion_2020 = %(poblacion_2020)s
    WHERE  id_alcaldia = %(id)s
    RETURNING id_alcaldia, nombre, nombre_oficial, poblacion_2020
"""
SQL_BORRAR = "DELETE FROM vial.alcaldia WHERE id_alcaldia = %(id)s RETURNING id_alcaldia"


@router.get("", response_model=list[Alcaldia], summary="Listar alcaldías")
def listar(conn: Connection = Depends(get_conn)):
    return todos(conn, SQL_LISTAR)


@router.get("/{id_alcaldia}", response_model=Alcaldia, summary="Obtener una alcaldía")
def obtener(id_alcaldia: int, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_OBTENER, {"id": id_alcaldia})


@router.post("", response_model=Alcaldia, status_code=status.HTTP_201_CREATED,
             summary="Crear una alcaldía")
def crear(datos: AlcaldiaCrear, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_CREAR, datos.model_dump())


@router.put("/{id_alcaldia}", response_model=Alcaldia, summary="Reemplazar una alcaldía")
def actualizar(id_alcaldia: int, datos: AlcaldiaActualizar, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_ACTUALIZAR, {**datos.model_dump(), "id": id_alcaldia})


@router.delete("/{id_alcaldia}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Borrar una alcaldía (409 si tiene colonias)")
def eliminar(id_alcaldia: int, conn: Connection = Depends(get_conn)):
    borrar(conn, SQL_BORRAR, {"id": id_alcaldia})
