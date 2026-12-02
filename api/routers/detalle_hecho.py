"""
/hechos/{id_hecho}/... — CRUD de las ENTIDADES DÉBILES de un hecho.

Las rutas anidadas reflejan el modelo relacional: un vehículo o una víctima
solo existen dentro de su hecho, igual que su llave primaria compuesta
(id_hecho, no_vehiculo) incluye la llave del hecho.
"""
from fastapi import APIRouter, Depends, status
from psycopg import Connection

from ..comun import borrar, todos, uno
from ..db import get_conn
from ..schemas import (Atencion, AtencionCrear, Condicion, ConteoActualizar, Sexo, TipoPersona,
                       Vehiculo, VehiculoActualizar, VehiculoCrear, Victima, VictimaActualizar,
                       VictimaCrear, VictimasPorSexo, VictimasPorTipo)
from .hechos import SQL_ATENCION, SQL_POR_SEXO, SQL_POR_TIPO, SQL_VEHICULOS, SQL_VICTIMAS

router = APIRouter(prefix="/hechos/{id_hecho}", tags=["Detalle de un hecho"])

SQL_EXISTE_HECHO = "SELECT id_hecho FROM vial.hecho WHERE id_hecho = %(id)s"


def hecho_existente(id_hecho: int, conn: Connection = Depends(get_conn)) -> Connection:
    """Dependencia: responde 404 si el hecho no existe; si existe, devuelve la conexión."""
    uno(conn, SQL_EXISTE_HECHO, {"id": id_hecho})
    return conn


# ---------------------------------------------------------------------------
# Vehículos involucrados
# ---------------------------------------------------------------------------
SQL_VEHICULO_CREAR = """
    INSERT INTO vial.vehiculo_involucrado (id_hecho, no_vehiculo, id_tipo_vehiculo)
    VALUES (%(id)s, %(no_vehiculo)s, %(id_tipo_vehiculo)s)
    RETURNING id_hecho, no_vehiculo
"""
SQL_VEHICULO_ACTUALIZAR = """
    UPDATE vial.vehiculo_involucrado SET id_tipo_vehiculo = %(id_tipo_vehiculo)s
    WHERE  id_hecho = %(id)s AND no_vehiculo = %(no)s
    RETURNING id_hecho, no_vehiculo
"""
SQL_VEHICULO_OBTENER = """
    SELECT v.id_hecho, v.no_vehiculo, v.id_tipo_vehiculo, t.nombre AS tipo_vehiculo, t.categoria
    FROM   vial.vehiculo_involucrado v
    LEFT JOIN vial.tipo_vehiculo t USING (id_tipo_vehiculo)
    WHERE  v.id_hecho = %(id)s AND v.no_vehiculo = %(no)s
"""
SQL_VEHICULO_BORRAR = """
    DELETE FROM vial.vehiculo_involucrado WHERE id_hecho = %(id)s AND no_vehiculo = %(no)s
    RETURNING id_hecho
"""


@router.get("/vehiculos", response_model=list[Vehiculo], summary="Vehículos del hecho")
def listar_vehiculos(id_hecho: int, conn: Connection = Depends(hecho_existente)):
    return todos(conn, SQL_VEHICULOS, {"id": id_hecho})


@router.post("/vehiculos", response_model=Vehiculo, status_code=status.HTTP_201_CREATED,
             summary="Agregar un vehículo al hecho")
def crear_vehiculo(id_hecho: int, datos: VehiculoCrear, conn: Connection = Depends(hecho_existente)):
    uno(conn, SQL_VEHICULO_CREAR, {**datos.model_dump(), "id": id_hecho})
    return uno(conn, SQL_VEHICULO_OBTENER, {"id": id_hecho, "no": datos.no_vehiculo})


@router.put("/vehiculos/{no_vehiculo}", response_model=Vehiculo, summary="Cambiar el tipo de un vehículo")
def actualizar_vehiculo(id_hecho: int, no_vehiculo: int, datos: VehiculoActualizar,
                        conn: Connection = Depends(hecho_existente)):
    uno(conn, SQL_VEHICULO_ACTUALIZAR, {**datos.model_dump(), "id": id_hecho, "no": no_vehiculo})
    return uno(conn, SQL_VEHICULO_OBTENER, {"id": id_hecho, "no": no_vehiculo})


@router.delete("/vehiculos/{no_vehiculo}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Quitar un vehículo del hecho")
def borrar_vehiculo(id_hecho: int, no_vehiculo: int, conn: Connection = Depends(hecho_existente)):
    borrar(conn, SQL_VEHICULO_BORRAR, {"id": id_hecho, "no": no_vehiculo})


# ---------------------------------------------------------------------------
# Víctimas (una fila por persona)
# ---------------------------------------------------------------------------
SQL_VICTIMA_CREAR = """
    INSERT INTO vial.victima (id_hecho, no_victima, condicion, edad)
    VALUES (%(id)s, %(no_victima)s, %(condicion)s, %(edad)s)
    RETURNING id_hecho, no_victima, condicion, edad
"""
SQL_VICTIMA_ACTUALIZAR = """
    UPDATE vial.victima SET condicion = %(condicion)s, edad = %(edad)s
    WHERE  id_hecho = %(id)s AND no_victima = %(no)s
    RETURNING id_hecho, no_victima, condicion, edad
"""
SQL_VICTIMA_BORRAR = """
    DELETE FROM vial.victima WHERE id_hecho = %(id)s AND no_victima = %(no)s RETURNING id_hecho
"""


@router.get("/victimas", response_model=list[Victima], summary="Víctimas del hecho")
def listar_victimas(id_hecho: int, conn: Connection = Depends(hecho_existente)):
    return todos(conn, SQL_VICTIMAS, {"id": id_hecho})


@router.post("/victimas", response_model=Victima, status_code=status.HTTP_201_CREATED,
             summary="Registrar una víctima")
def crear_victima(id_hecho: int, datos: VictimaCrear, conn: Connection = Depends(hecho_existente)):
    return uno(conn, SQL_VICTIMA_CREAR, {**datos.model_dump(), "id": id_hecho})


@router.put("/victimas/{no_victima}", response_model=Victima, summary="Actualizar una víctima")
def actualizar_victima(id_hecho: int, no_victima: int, datos: VictimaActualizar,
                       conn: Connection = Depends(hecho_existente)):
    return uno(conn, SQL_VICTIMA_ACTUALIZAR, {**datos.model_dump(), "id": id_hecho, "no": no_victima})


@router.delete("/victimas/{no_victima}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Borrar una víctima")
def borrar_victima(id_hecho: int, no_victima: int, conn: Connection = Depends(hecho_existente)):
    borrar(conn, SQL_VICTIMA_BORRAR, {"id": id_hecho, "no": no_victima})


# ---------------------------------------------------------------------------
# Desgloses por sexo y por tipo de persona (conteos)
# PUT idempotente con UPSERT: INSERT ... ON CONFLICT (llave) DO UPDATE.
# Si el grupo no existe lo crea; si existe, reemplaza el total.
# ---------------------------------------------------------------------------
SQL_SEXO_UPSERT = """
    INSERT INTO vial.victimas_por_sexo (id_hecho, sexo, condicion, total)
    VALUES (%(id)s, %(sexo)s, %(condicion)s, %(total)s)
    ON CONFLICT (id_hecho, sexo, condicion) DO UPDATE SET total = EXCLUDED.total
    RETURNING id_hecho, sexo, condicion, total
"""
SQL_SEXO_BORRAR = """
    DELETE FROM vial.victimas_por_sexo
    WHERE  id_hecho = %(id)s AND sexo = %(sexo)s AND condicion = %(condicion)s
    RETURNING id_hecho
"""
SQL_TIPO_UPSERT = """
    INSERT INTO vial.victimas_por_tipo (id_hecho, tipo_persona, condicion, total)
    VALUES (%(id)s, %(tipo_persona)s, %(condicion)s, %(total)s)
    ON CONFLICT (id_hecho, tipo_persona, condicion) DO UPDATE SET total = EXCLUDED.total
    RETURNING id_hecho, tipo_persona, condicion, total
"""
SQL_TIPO_BORRAR = """
    DELETE FROM vial.victimas_por_tipo
    WHERE  id_hecho = %(id)s AND tipo_persona = %(tipo_persona)s AND condicion = %(condicion)s
    RETURNING id_hecho
"""


@router.get("/victimas-por-sexo", response_model=list[VictimasPorSexo], summary="Desglose por sexo")
def listar_por_sexo(id_hecho: int, conn: Connection = Depends(hecho_existente)):
    return todos(conn, SQL_POR_SEXO, {"id": id_hecho})


@router.put("/victimas-por-sexo/{sexo}/{condicion}", response_model=VictimasPorSexo,
            summary="Crear o reemplazar un conteo por sexo (upsert)")
def guardar_por_sexo(id_hecho: int, sexo: Sexo, condicion: Condicion, datos: ConteoActualizar,
                     conn: Connection = Depends(hecho_existente)):
    return uno(conn, SQL_SEXO_UPSERT, {"id": id_hecho, "sexo": sexo,
                                       "condicion": condicion, "total": datos.total})


@router.delete("/victimas-por-sexo/{sexo}/{condicion}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Borrar un conteo por sexo")
def borrar_por_sexo(id_hecho: int, sexo: Sexo, condicion: Condicion,
                    conn: Connection = Depends(hecho_existente)):
    borrar(conn, SQL_SEXO_BORRAR, {"id": id_hecho, "sexo": sexo, "condicion": condicion})


@router.get("/victimas-por-tipo", response_model=list[VictimasPorTipo],
            summary="Desglose por tipo de persona usuaria")
def listar_por_tipo(id_hecho: int, conn: Connection = Depends(hecho_existente)):
    return todos(conn, SQL_POR_TIPO, {"id": id_hecho})


@router.put("/victimas-por-tipo/{tipo_persona}/{condicion}", response_model=VictimasPorTipo,
            summary="Crear o reemplazar un conteo por tipo de persona (upsert)")
def guardar_por_tipo(id_hecho: int, tipo_persona: TipoPersona, condicion: Condicion,
                     datos: ConteoActualizar, conn: Connection = Depends(hecho_existente)):
    return uno(conn, SQL_TIPO_UPSERT, {"id": id_hecho, "tipo_persona": tipo_persona,
                                       "condicion": condicion, "total": datos.total})


@router.delete("/victimas-por-tipo/{tipo_persona}/{condicion}",
               status_code=status.HTTP_204_NO_CONTENT, summary="Borrar un conteo por tipo")
def borrar_por_tipo(id_hecho: int, tipo_persona: TipoPersona, condicion: Condicion,
                    conn: Connection = Depends(hecho_existente)):
    borrar(conn, SQL_TIPO_BORRAR, {"id": id_hecho, "tipo_persona": tipo_persona,
                                   "condicion": condicion})


# ---------------------------------------------------------------------------
# Atención médica (relación N:M hecho ↔ servicio médico)
# ---------------------------------------------------------------------------
SQL_ATENCION_CREAR = """
    INSERT INTO vial.atencion_medica (id_hecho, id_servicio_medico)
    VALUES (%(id)s, %(id_servicio_medico)s)
    RETURNING id_hecho
"""
SQL_ATENCION_OBTENER = """
    SELECT a.id_hecho, a.id_servicio_medico, s.nombre AS servicio, s.institucion
    FROM   vial.atencion_medica a JOIN vial.servicio_medico s USING (id_servicio_medico)
    WHERE  a.id_hecho = %(id)s AND a.id_servicio_medico = %(id_servicio_medico)s
"""
SQL_ATENCION_BORRAR = """
    DELETE FROM vial.atencion_medica
    WHERE  id_hecho = %(id)s AND id_servicio_medico = %(id_servicio_medico)s
    RETURNING id_hecho
"""


@router.get("/atencion-medica", response_model=list[Atencion], summary="Servicios que atendieron el hecho")
def listar_atencion(id_hecho: int, conn: Connection = Depends(hecho_existente)):
    return todos(conn, SQL_ATENCION, {"id": id_hecho})


@router.post("/atencion-medica", response_model=Atencion, status_code=status.HTTP_201_CREATED,
             summary="Vincular un servicio médico al hecho")
def crear_atencion(id_hecho: int, datos: AtencionCrear, conn: Connection = Depends(hecho_existente)):
    p = {"id": id_hecho, "id_servicio_medico": datos.id_servicio_medico}
    uno(conn, SQL_ATENCION_CREAR, p)
    return uno(conn, SQL_ATENCION_OBTENER, p)


@router.delete("/atencion-medica/{id_servicio_medico}", status_code=status.HTTP_204_NO_CONTENT,
               summary="Desvincular un servicio médico")
def borrar_atencion(id_hecho: int, id_servicio_medico: int,
                    conn: Connection = Depends(hecho_existente)):
    borrar(conn, SQL_ATENCION_BORRAR, {"id": id_hecho, "id_servicio_medico": id_servicio_medico})
