"""
/tipos-vehiculo — CRUD del catálogo de tipos de vehículo, con su conteo de uso.
"""
from fastapi import APIRouter, Depends, status
from psycopg import Connection

from ..comun import borrar, todos, uno
from ..db import get_conn
from ..schemas import TipoVehiculo, TipoVehiculoCrear

router = APIRouter(prefix="/tipos-vehiculo", tags=["Tipos de vehículo"])

SQL_LISTAR = """
    SELECT id_tipo_vehiculo, nombre, categoria
    FROM   vial.tipo_vehiculo
    ORDER  BY nombre
"""
SQL_OBTENER = """
    SELECT id_tipo_vehiculo, nombre, categoria
    FROM   vial.tipo_vehiculo WHERE id_tipo_vehiculo = %(id)s
"""
SQL_CREAR = """
    INSERT INTO vial.tipo_vehiculo (nombre, categoria) VALUES (%(nombre)s, %(categoria)s)
    RETURNING id_tipo_vehiculo, nombre, categoria
"""
SQL_ACTUALIZAR = """
    UPDATE vial.tipo_vehiculo SET nombre = %(nombre)s, categoria = %(categoria)s
    WHERE  id_tipo_vehiculo = %(id)s
    RETURNING id_tipo_vehiculo, nombre, categoria
"""
SQL_BORRAR = """
    DELETE FROM vial.tipo_vehiculo WHERE id_tipo_vehiculo = %(id)s RETURNING id_tipo_vehiculo
"""


@router.get("", response_model=list[TipoVehiculo], summary="Listar tipos de vehículo")
def listar(conn: Connection = Depends(get_conn)):
    return todos(conn, SQL_LISTAR)


@router.get("/{id_tipo_vehiculo}", response_model=TipoVehiculo, summary="Obtener un tipo")
def obtener(id_tipo_vehiculo: int, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_OBTENER, {"id": id_tipo_vehiculo})


@router.post("", response_model=TipoVehiculo, status_code=status.HTTP_201_CREATED,
             summary="Crear un tipo de vehículo")
def crear(datos: TipoVehiculoCrear, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_CREAR, datos.model_dump())


@router.put("/{id_tipo_vehiculo}", response_model=TipoVehiculo, summary="Reemplazar un tipo")
def actualizar(id_tipo_vehiculo: int, datos: TipoVehiculoCrear,
               conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_ACTUALIZAR, {**datos.model_dump(), "id": id_tipo_vehiculo})


@router.delete("/{id_tipo_vehiculo}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Borrar un tipo (409 si hay vehículos de ese tipo)")
def eliminar(id_tipo_vehiculo: int, conn: Connection = Depends(get_conn)):
    borrar(conn, SQL_BORRAR, {"id": id_tipo_vehiculo})
