"""
/hechos — CRUD de la entidad central.

Las lecturas usan la vista vial.v_hecho, que agrega los datos DERIVADOS
(alcaldía, día de la semana, total de víctimas) sin almacenarlos. Las
escrituras van a la tabla vial.hecho.
"""
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from psycopg import Connection, sql

from ..comun import Paginacion, borrar, todos, uno
from ..db import get_conn
from ..schemas import Hecho, HechoActualizar, HechoCrear, HechoDetalle, TipoEvento

router = APIRouter(prefix="/hechos", tags=["Hechos de tránsito"])

COLUMNAS_INSERT = list(HechoCrear.model_fields)       # las columnas salen del modelo

SQL_LISTAR = """
    SELECT *
    FROM   vial.v_hecho
    WHERE  (%(desde)s::date       IS NULL OR fecha_evento >= %(desde)s::date)
      AND  (%(hasta)s::date       IS NULL OR fecha_evento <= %(hasta)s::date)
      AND  (%(id_alcaldia)s::int  IS NULL OR id_alcaldia  =  %(id_alcaldia)s::int)
      AND  (%(tipo_evento)s::text IS NULL OR tipo_evento  =  %(tipo_evento)s::text)
      AND  (NOT %(con_fallecidos)s::boolean OR personas_fallecidas > 0)
    ORDER  BY fecha_evento DESC, id_hecho DESC
    LIMIT  %(limit)s OFFSET %(offset)s
"""
SQL_OBTENER = "SELECT * FROM vial.v_hecho WHERE id_hecho = %(id)s"
SQL_CREAR = (
    "INSERT INTO vial.hecho ({cols}) VALUES ({vals}) RETURNING id_hecho".format(
        cols=", ".join(COLUMNAS_INSERT),
        vals=", ".join(f"%({c})s" for c in COLUMNAS_INSERT),
    )
)
SQL_BORRAR = "DELETE FROM vial.hecho WHERE id_hecho = %(id)s RETURNING id_hecho"

# Entidades débiles para el detalle (reconstrucción con JOIN)
SQL_VEHICULOS = """
    SELECT v.id_hecho, v.no_vehiculo, v.id_tipo_vehiculo,
           t.nombre AS tipo_vehiculo, t.categoria
    FROM   vial.vehiculo_involucrado v
    LEFT JOIN vial.tipo_vehiculo t USING (id_tipo_vehiculo)
    WHERE  v.id_hecho = %(id)s
    ORDER  BY v.no_vehiculo
"""
SQL_VICTIMAS = """
    SELECT id_hecho, no_victima, condicion, edad
    FROM   vial.victima WHERE id_hecho = %(id)s ORDER BY no_victima
"""
SQL_POR_SEXO = """
    SELECT id_hecho, sexo, condicion, total
    FROM   vial.victimas_por_sexo WHERE id_hecho = %(id)s ORDER BY sexo, condicion
"""
SQL_POR_TIPO = """
    SELECT id_hecho, tipo_persona, condicion, total
    FROM   vial.victimas_por_tipo WHERE id_hecho = %(id)s ORDER BY tipo_persona, condicion
"""
SQL_ATENCION = """
    SELECT a.id_hecho, a.id_servicio_medico, s.nombre AS servicio, s.institucion
    FROM   vial.atencion_medica a
    JOIN   vial.servicio_medico s USING (id_servicio_medico)
    WHERE  a.id_hecho = %(id)s
    ORDER  BY s.nombre
"""


@router.get("", response_model=list[Hecho], summary="Listar hechos (con filtros)")
def listar(desde: Optional[date] = Query(None, description="Fecha mínima (AAAA-MM-DD)"),
           hasta: Optional[date] = Query(None, description="Fecha máxima (AAAA-MM-DD)"),
           id_alcaldia: Optional[int] = Query(None, description="Clave INEGI de la alcaldía"),
           tipo_evento: Optional[TipoEvento] = Query(None),
           con_fallecidos: bool = Query(False, description="Solo hechos con personas fallecidas"),
           pag: Paginacion = Depends(), conn: Connection = Depends(get_conn)):
    return todos(conn, SQL_LISTAR, {
        "desde": desde, "hasta": hasta, "id_alcaldia": id_alcaldia,
        "tipo_evento": tipo_evento, "con_fallecidos": con_fallecidos,
        "limit": pag.limit, "offset": pag.offset,
    })


@router.get("/{id_hecho}", response_model=HechoDetalle,
            summary="Obtener un hecho con sus vehículos, víctimas y atención médica")
def obtener(id_hecho: int, conn: Connection = Depends(get_conn)):
    p = {"id": id_hecho}
    hecho = uno(conn, SQL_OBTENER, p)
    return {
        **hecho,
        "vehiculos": todos(conn, SQL_VEHICULOS, p),
        "victimas": todos(conn, SQL_VICTIMAS, p),
        "victimas_por_sexo": todos(conn, SQL_POR_SEXO, p),
        "victimas_por_tipo": todos(conn, SQL_POR_TIPO, p),
        "atencion_medica": todos(conn, SQL_ATENCION, p),
    }


@router.post("", response_model=Hecho, status_code=status.HTTP_201_CREATED,
             summary="Registrar un hecho")
def crear(datos: HechoCrear, conn: Connection = Depends(get_conn)):
    # Dos sentencias en la MISMA transacción: el INSERT devuelve la llave
    # generada y la lectura de la vista agrega los datos derivados.
    nuevo = uno(conn, SQL_CREAR, datos.model_dump())
    return uno(conn, SQL_OBTENER, {"id": nuevo["id_hecho"]})


@router.patch("/{id_hecho}", response_model=Hecho,
              summary="Actualizar parcialmente un hecho (solo los campos enviados)")
def actualizar(id_hecho: int, datos: HechoActualizar, conn: Connection = Depends(get_conn)):
    # exclude_unset=True: solo los campos que el cliente envió. Un campo enviado
    # como null SÍ se actualiza a NULL; uno omitido no se toca.
    campos = datos.model_dump(exclude_unset=True)
    if not campos:
        raise HTTPException(status_code=422, detail="No se envió ningún campo para actualizar")
    # SQL dinámico SEGURO: los nombres de columna salen del modelo Pydantic
    # (lista blanca) y se escapan con sql.Identifier; los valores viajan como
    # parámetros. Nunca se concatena texto del usuario en la consulta.
    consulta = sql.SQL("UPDATE vial.hecho SET {asignaciones} WHERE id_hecho = %(id)s "
                       "RETURNING id_hecho").format(
        asignaciones=sql.SQL(", ").join(
            sql.SQL("{} = {}").format(sql.Identifier(col), sql.Placeholder(col))
            for col in campos
        )
    )
    uno(conn, consulta, {**campos, "id": id_hecho})
    return uno(conn, SQL_OBTENER, {"id": id_hecho})


@router.delete("/{id_hecho}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Borrar un hecho (borra en cascada sus vehículos y víctimas)")
def eliminar(id_hecho: int, conn: Connection = Depends(get_conn)):
    borrar(conn, SQL_BORRAR, {"id": id_hecho})
