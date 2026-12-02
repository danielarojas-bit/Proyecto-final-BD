"""
schemas.py — Modelos de entrada y salida (Pydantic).

Pydantic valida cada petición ANTES de tocar la base de datos: si llega un
tipo_evento que no existe o una edad de 523, FastAPI responde 422 con un
mensaje claro y la consulta nunca se ejecuta. Los CHECK de PostgreSQL siguen
ahí como última línea de defensa.

Convención por recurso:
    XxxCrear      -> cuerpo del POST (lo que el cliente envía)
    XxxActualizar -> cuerpo del PUT / PATCH
    Xxx           -> respuesta (lo que la API devuelve)
"""
from datetime import date, time
from decimal import Decimal
from typing import Literal, Optional

from pydantic import BaseModel, ConfigDict, Field

# ---------------------------------------------------------------------------
# Dominios cerrados: los mismos valores que los CHECK del DDL
# ---------------------------------------------------------------------------
TipoEvento = Literal["CHOQUE", "DERRAPADO", "ATROPELLADO", "CAIDA DE CICLISTA",
                     "VOLCADURA", "CAIDA DE PASAJERO"]
Prioridad = Literal["BAJA", "MEDIA", "ALTA"]
TipoInterseccion = Literal["CRUZ", "T", "RECTA", "Y", "RAMAS MULTIPLES", "CURVA", "GLORIETA",
                           "DESNIVEL", "GAZA", "RECTA DESNIVEL", "CARRILES LATERALES"]
ClasificacionVialidad = Literal["EJE VIAL", "VIA PRIMARIA", "VIA SECUNDARIA", "VAC ANULAR",
                                "VAC RADIAL", "VAC VIADUCTO", "ACCESO CARRETERO"]
Sentido = Literal["N-S", "S-N", "O-P", "P-O", "NP-SO", "SO-NP", "SP-NO", "NO-SP"]
CanalReporte = Literal["SISTEMA 911", "RADIO", "BOTON DE AUXILIO", "PM", "VIDEOVIGILANCIA",
                       "REDES SOCIALES Y WEB", "OTROS"]
Condicion = Literal["LESIONADA", "FALLECIDA"]
Sexo = Literal["HOMBRE", "MUJER", "DESCONOCIDO"]
TipoPersona = Literal["PEATÓN", "CICLISTA", "MOTOCICLISTA", "CONDUCTORA", "PASAJERA"]
CategoriaVehiculo = Literal["PARTICULAR MOTORIZADO", "MOTOCICLETA", "TRANSPORTE PUBLICO COLECTIVO",
                            "TRANSPORTE PUBLICO INDIVIDUAL", "CARGA", "NO MOTORIZADO", "OTRO"]
Institucion = Literal["ERUM", "CRUZ ROJA", "PROTECCION CIVIL", "SAMU", "CRUM", "PARTICULAR", "OTRA"]


class Salida(BaseModel):
    """Base de las respuestas: permite construir el modelo desde un dict de psycopg."""
    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------------------------
# Alcaldía (la PK es la clave INEGI: la envía el cliente)
# ---------------------------------------------------------------------------
class AlcaldiaActualizar(BaseModel):
    nombre: str = Field(min_length=1, max_length=40, examples=["CUAUHTEMOC"])
    nombre_oficial: str = Field(min_length=1, max_length=40, examples=["Cuauhtémoc"])
    poblacion_2020: int = Field(gt=0, examples=[545884])


class AlcaldiaCrear(AlcaldiaActualizar):
    id_alcaldia: int = Field(ge=1, le=999, description="Clave geoestadística INEGI")


class Alcaldia(Salida, AlcaldiaCrear):
    pass


# ---------------------------------------------------------------------------
# Colonia
# ---------------------------------------------------------------------------
class ColoniaCrear(BaseModel):
    nombre: str = Field(min_length=1, max_length=80, examples=["ROMA NTE"])
    id_alcaldia: int = Field(ge=1, examples=[15])


class Colonia(Salida, ColoniaCrear):
    id_colonia: int


# ---------------------------------------------------------------------------
# Tipo de vehículo
# ---------------------------------------------------------------------------
class TipoVehiculoCrear(BaseModel):
    nombre: str = Field(min_length=1, max_length=40, examples=["SCOOTER ELECTRICO"])
    categoria: CategoriaVehiculo


class TipoVehiculo(Salida, TipoVehiculoCrear):
    id_tipo_vehiculo: int


# ---------------------------------------------------------------------------
# Servicio médico
# ---------------------------------------------------------------------------
class ServicioMedicoCrear(BaseModel):
    nombre: str = Field(min_length=1, max_length=80, examples=["ERUM"])
    institucion: Institucion


class ServicioMedico(Salida, ServicioMedicoCrear):
    id_servicio_medico: int


# ---------------------------------------------------------------------------
# Hecho
# ---------------------------------------------------------------------------
class HechoBase(BaseModel):
    fecha_evento: date
    hora_evento: Optional[time] = None
    tipo_evento: TipoEvento
    fecha_captura: Optional[date] = None
    folio: Optional[str] = Field(default=None, max_length=30)
    latitud: Optional[Decimal] = Field(default=None, ge=Decimal("19.0"), le=Decimal("19.6"),
                                       max_digits=9, decimal_places=6)
    longitud: Optional[Decimal] = Field(default=None, ge=Decimal("-99.4"), le=Decimal("-98.9"),
                                        max_digits=9, decimal_places=6)
    punto_1: Optional[str] = Field(default=None, max_length=120)
    punto_2: Optional[str] = Field(default=None, max_length=120)
    id_colonia: int
    zona_vial: Optional[int] = Field(default=None, ge=1, le=6)
    sector: Optional[str] = Field(default=None, max_length=60)
    unidad_a_cargo: Optional[str] = Field(default=None, max_length=100)
    tipo_interseccion: Optional[TipoInterseccion] = None
    interseccion_semaforizada: Optional[bool] = None
    clasificacion_vialidad: Optional[ClasificacionVialidad] = None
    sentido_circulacion: Optional[Sentido] = None
    prioridad: Prioridad
    canal_reporte: Optional[CanalReporte] = None
    matricula_unidad_medica: Optional[str] = Field(default=None, max_length=40)
    trasladado_lesionados: Optional[bool] = None


class HechoCrear(HechoBase):
    model_config = ConfigDict(json_schema_extra={"examples": [{
        "fecha_evento": "2026-11-30", "hora_evento": "07:45:00", "tipo_evento": "ATROPELLADO",
        "latitud": 19.4326, "longitud": -99.1332, "punto_1": "EJE CENTRAL", "punto_2": "MADERO",
        "id_colonia": 1, "zona_vial": 2, "tipo_interseccion": "CRUZ",
        "interseccion_semaforizada": True, "clasificacion_vialidad": "EJE VIAL",
        "sentido_circulacion": "N-S", "prioridad": "MEDIA", "canal_reporte": "SISTEMA 911",
        "trasladado_lesionados": True}]})


class HechoActualizar(BaseModel):
    """PATCH: todos los campos son opcionales; solo se actualizan los que se envían."""
    fecha_evento: Optional[date] = None
    hora_evento: Optional[time] = None
    tipo_evento: Optional[TipoEvento] = None
    fecha_captura: Optional[date] = None
    folio: Optional[str] = Field(default=None, max_length=30)
    latitud: Optional[Decimal] = Field(default=None, ge=Decimal("19.0"), le=Decimal("19.6"))
    longitud: Optional[Decimal] = Field(default=None, ge=Decimal("-99.4"), le=Decimal("-98.9"))
    punto_1: Optional[str] = Field(default=None, max_length=120)
    punto_2: Optional[str] = Field(default=None, max_length=120)
    id_colonia: Optional[int] = None
    zona_vial: Optional[int] = Field(default=None, ge=1, le=6)
    sector: Optional[str] = Field(default=None, max_length=60)
    unidad_a_cargo: Optional[str] = Field(default=None, max_length=100)
    tipo_interseccion: Optional[TipoInterseccion] = None
    interseccion_semaforizada: Optional[bool] = None
    clasificacion_vialidad: Optional[ClasificacionVialidad] = None
    sentido_circulacion: Optional[Sentido] = None
    prioridad: Optional[Prioridad] = None
    canal_reporte: Optional[CanalReporte] = None
    matricula_unidad_medica: Optional[str] = Field(default=None, max_length=40)
    trasladado_lesionados: Optional[bool] = None


class Hecho(Salida, HechoBase):
    """Respuesta: incluye la llave y los datos derivados que calcula vial.v_hecho."""
    id_hecho: int
    id_fila_origen: Optional[int] = None
    colonia: str
    id_alcaldia: int
    alcaldia: str
    anio: int
    mes: int
    dia_semana: str
    personas_lesionadas: int
    personas_fallecidas: int


# ---------------------------------------------------------------------------
# Entidades débiles de un hecho
# ---------------------------------------------------------------------------
class VehiculoCrear(BaseModel):
    no_vehiculo: int = Field(ge=1, examples=[1])
    id_tipo_vehiculo: Optional[int] = Field(default=None, description="NULL = sin dato")


class VehiculoActualizar(BaseModel):
    id_tipo_vehiculo: Optional[int] = None


class Vehiculo(Salida):
    id_hecho: int
    no_vehiculo: int
    id_tipo_vehiculo: Optional[int] = None
    tipo_vehiculo: Optional[str] = None
    categoria: Optional[str] = None


class VictimaCrear(BaseModel):
    no_victima: int = Field(ge=1, examples=[1])
    condicion: Condicion
    edad: Optional[int] = Field(default=None, ge=0, le=100)


class VictimaActualizar(BaseModel):
    condicion: Condicion
    edad: Optional[int] = Field(default=None, ge=0, le=100)


class Victima(Salida, VictimaCrear):
    id_hecho: int


class ConteoActualizar(BaseModel):
    total: int = Field(gt=0, examples=[1])


class VictimasPorSexo(Salida):
    id_hecho: int
    sexo: Sexo
    condicion: Condicion
    total: int


class VictimasPorTipo(Salida):
    id_hecho: int
    tipo_persona: TipoPersona
    condicion: Condicion
    total: int


class AtencionCrear(BaseModel):
    id_servicio_medico: int


class Atencion(Salida):
    id_hecho: int
    id_servicio_medico: int
    servicio: str
    institucion: str


class HechoDetalle(Hecho):
    """GET /hechos/{id}: el hecho con TODAS sus entidades débiles (reconstrucción con JOIN)."""
    vehiculos: list[Vehiculo]
    victimas: list[Victima]
    victimas_por_sexo: list[VictimasPorSexo]
    victimas_por_tipo: list[VictimasPorTipo]
    atencion_medica: list[Atencion]
