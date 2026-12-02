"""
/servicios-medicos — CRUD del catálogo de servicios médicos de emergencia.
"""
from typing import Optional

from fastapi import APIRouter, Depends, Query, status
from psycopg import Connection

from ..comun import Paginacion, borrar, todos, uno
from ..db import get_conn
from ..schemas import Institucion, ServicioMedico, ServicioMedicoCrear

router = APIRouter(prefix="/servicios-medicos", tags=["Servicios médicos"])

SQL_LISTAR = """
    SELECT id_servicio_medico, nombre, institucion
    FROM   vial.servicio_medico
    WHERE  (%(institucion)s::text IS NULL OR institucion = %(institucion)s::text)
    ORDER  BY nombre
    LIMIT  %(limit)s OFFSET %(offset)s
"""
SQL_OBTENER = """
    SELECT id_servicio_medico, nombre, institucion
    FROM   vial.servicio_medico WHERE id_servicio_medico = %(id)s
"""
SQL_CREAR = """
    INSERT INTO vial.servicio_medico (nombre, institucion) VALUES (%(nombre)s, %(institucion)s)
    RETURNING id_servicio_medico, nombre, institucion
"""
SQL_ACTUALIZAR = """
    UPDATE vial.servicio_medico SET nombre = %(nombre)s, institucion = %(institucion)s
    WHERE  id_servicio_medico = %(id)s
    RETURNING id_servicio_medico, nombre, institucion
"""
SQL_BORRAR = """
    DELETE FROM vial.servicio_medico WHERE id_servicio_medico = %(id)s RETURNING id_servicio_medico
"""


@router.get("", response_model=list[ServicioMedico], summary="Listar servicios médicos")
def listar(institucion: Optional[Institucion] = Query(None), pag: Paginacion = Depends(),
           conn: Connection = Depends(get_conn)):
    return todos(conn, SQL_LISTAR, {"institucion": institucion,
                                    "limit": pag.limit, "offset": pag.offset})


@router.get("/{id_servicio_medico}", response_model=ServicioMedico, summary="Obtener un servicio")
def obtener(id_servicio_medico: int, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_OBTENER, {"id": id_servicio_medico})


@router.post("", response_model=ServicioMedico, status_code=status.HTTP_201_CREATED,
             summary="Crear un servicio médico")
def crear(datos: ServicioMedicoCrear, conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_CREAR, datos.model_dump())


@router.put("/{id_servicio_medico}", response_model=ServicioMedico, summary="Reemplazar un servicio")
def actualizar(id_servicio_medico: int, datos: ServicioMedicoCrear,
               conn: Connection = Depends(get_conn)):
    return uno(conn, SQL_ACTUALIZAR, {**datos.model_dump(), "id": id_servicio_medico})


@router.delete("/{id_servicio_medico}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Borrar un servicio (409 si atendió hechos)")
def eliminar(id_servicio_medico: int, conn: Connection = Depends(get_conn)):
    borrar(conn, SQL_BORRAR, {"id": id_servicio_medico})
