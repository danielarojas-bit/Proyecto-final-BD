"""
test_api.py — Pruebas de punta a punta de la API contra la base real.

Requisitos: la base `hechos_transito` cargada (fases 2 y 3) y DATABASE_URL
configurada. Las pruebas crean sus propios registros y los borran al final,
así que no alteran los datos del proyecto.

Ejecutar desde la raíz del repositorio:
    pytest -v
"""
import pytest
from fastapi.testclient import TestClient

from api.main import app

ALCALDIA_PRUEBA = 99   # clave que no usa el INEGI en la CDMX


@pytest.fixture(scope="module")
def client():
    # `with` dispara el lifespan: abre y cierra el pool de conexiones
    with TestClient(app) as c:
        yield c


@pytest.fixture(scope="module")
def colonia(client):
    """Crea una alcaldía y una colonia de prueba; las borra al terminar."""
    r = client.post("/alcaldias", json={"id_alcaldia": ALCALDIA_PRUEBA, "nombre": "PRUEBA PYTEST",
                                        "nombre_oficial": "Prueba Pytest", "poblacion_2020": 1})
    assert r.status_code == 201, r.text
    r = client.post("/colonias", json={"nombre": "COLONIA PYTEST", "id_alcaldia": ALCALDIA_PRUEBA})
    assert r.status_code == 201, r.text
    yield r.json()
    client.delete(f"/colonias/{r.json()['id_colonia']}")
    client.delete(f"/alcaldias/{ALCALDIA_PRUEBA}")


def test_estado(client):
    r = client.get("/")
    assert r.status_code == 200
    assert r.json()["hechos_registrados"] >= 134_079


def test_catalogos_y_filtros(client):
    assert len(client.get("/alcaldias").json()) >= 16
    r = client.get("/colonias", params={"id_alcaldia": 15, "buscar": "roma", "limit": 5})
    assert r.status_code == 200
    assert all(c["id_alcaldia"] == 15 for c in r.json())
    r = client.get("/hechos", params={"id_alcaldia": 7, "con_fallecidos": True, "limit": 3})
    assert r.status_code == 200
    assert all(h["personas_fallecidas"] > 0 and h["id_alcaldia"] == 7 for h in r.json())


def test_validacion_pydantic_422(client, colonia):
    r = client.post("/hechos", json={"fecha_evento": "2026-11-30", "tipo_evento": "INCENDIO",
                                     "id_colonia": colonia["id_colonia"], "prioridad": "BAJA"})
    assert r.status_code == 422


def test_borrado_restringido_409(client):
    # La alcaldía 15 (Cuauhtémoc) tiene colonias: ON DELETE RESTRICT
    r = client.delete("/alcaldias/15")
    assert r.status_code == 409
    assert "colonia" in r.json()["detalle"]


def test_ciclo_completo_de_un_hecho(client, colonia):
    # CREATE
    r = client.post("/hechos", json={
        "fecha_evento": "2026-11-30", "hora_evento": "07:45:00", "tipo_evento": "ATROPELLADO",
        "id_colonia": colonia["id_colonia"], "prioridad": "MEDIA", "canal_reporte": "SISTEMA 911",
        "latitud": 19.4326, "longitud": -99.1332})
    assert r.status_code == 201, r.text
    hecho = r.json()
    id_hecho = hecho["id_hecho"]
    assert hecho["dia_semana"] == "Lunes"           # dato derivado por la vista
    assert hecho["alcaldia"] == "Prueba Pytest"     # se obtiene vía colonia

    # Entidades débiles
    assert client.post(f"/hechos/{id_hecho}/vehiculos",
                       json={"no_vehiculo": 1, "id_tipo_vehiculo": None}).status_code == 201
    assert client.post(f"/hechos/{id_hecho}/vehiculos",                       # PK duplicada
                       json={"no_vehiculo": 1}).status_code == 409
    assert client.post(f"/hechos/{id_hecho}/victimas",
                       json={"no_victima": 1, "condicion": "LESIONADA", "edad": 30}).status_code == 201
    r = client.put(f"/hechos/{id_hecho}/victimas-por-sexo/MUJER/LESIONADA", json={"total": 1})
    assert r.status_code == 200

    # READ con detalle: las víctimas se calculan desde victimas_por_sexo
    det = client.get(f"/hechos/{id_hecho}").json()
    assert det["personas_lesionadas"] == 1
    assert len(det["vehiculos"]) == 1 and len(det["victimas"]) == 1

    # UPDATE parcial
    r = client.patch(f"/hechos/{id_hecho}", json={"tipo_evento": "CHOQUE", "prioridad": "ALTA"})
    assert r.status_code == 200
    assert r.json()["tipo_evento"] == "CHOQUE" and r.json()["canal_reporte"] == "SISTEMA 911"

    # DELETE en cascada
    assert client.delete(f"/hechos/{id_hecho}").status_code == 204
    assert client.get(f"/hechos/{id_hecho}").status_code == 404
    assert client.get(f"/hechos/{id_hecho}/vehiculos").status_code == 404


def test_analisis(client):
    nombres = [v["nombre"] for v in client.get("/analisis").json()]
    assert "a1_alcaldias" in nombres
    assert len(client.get("/analisis/a1_alcaldias").json()) == 16
    assert client.get("/analisis/pg_shadow").status_code == 404   # fuera de la lista blanca
