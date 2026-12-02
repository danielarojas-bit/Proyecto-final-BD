"""
/analisis — Consulta de solo lectura de las vistas de la Fase 4 (esquema `analisis`).

El nombre de la vista viene en la URL, así que se valida contra una LISTA
BLANCA antes de construir la consulta: nunca se inserta texto del usuario
directamente en el SQL.
"""
from fastapi import APIRouter, Depends, HTTPException
from psycopg import Connection, sql

from ..comun import todos
from ..db import get_conn

router = APIRouter(prefix="/analisis", tags=["Análisis (Fase 4)"])

VISTAS = {
    "a1_alcaldias": "Alcaldías: conteo, tasa por 100 mil habitantes y letalidad, con rankings",
    "a2_colonias_criticas": "Top 3 colonias por víctimas en las 5 alcaldías con más hechos",
    "b1_tipo_persona": "Víctimas y letalidad por tipo de persona usuaria (2020–2023)",
    "b2_tipo_persona_anual": "Composición anual de víctimas por tipo de persona (con LAG)",
    "b3_grupo_edad": "Letalidad por grupo de edad",
    "b4_sexo": "Letalidad por sexo",
    "c1_con_sin_transporte_publico": "Hechos con y sin transporte público",
    "c2_tipo_vehiculo": "Perfil de severidad por tipo de vehículo",
    "c3_transporte_publico_alcaldia": "Peso del transporte público en cada alcaldía",
    "d1_franja_dia": "Letalidad por franja horaria y tipo de día",
    "d2_hora": "Hechos y letalidad por hora del día",
    "d3_serie_mensual": "Serie mensual con promedio móvil y % de hechos con motocicleta",
    "d3b_moto_anual": "Participación anual de la motocicleta",
    "e1_semaforo": "Intersecciones con y sin semáforo (2020–2023)",
    "e2_vialidad": "Letalidad por clasificación de la vialidad (2020–2023)",
}


@router.get("", summary="Listar las consultas de análisis disponibles")
def listar():
    return [{"nombre": n, "descripcion": d, "url": f"/analisis/{n}"} for n, d in VISTAS.items()]


@router.get("/{nombre}", summary="Resultado de una consulta de análisis")
def obtener(nombre: str, conn: Connection = Depends(get_conn)) -> list[dict]:
    if nombre not in VISTAS:
        raise HTTPException(status_code=404, detail=f"No existe el análisis '{nombre}'")
    consulta = sql.SQL("SELECT * FROM {}").format(sql.Identifier("analisis", nombre))
    return todos(conn, consulta)
