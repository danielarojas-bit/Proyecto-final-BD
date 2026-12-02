"""
db.py — Conexión a PostgreSQL con psycopg 3 y un pool de conexiones.

¿Por qué un pool? Abrir una conexión a PostgreSQL cuesta decenas de
milisegundos (autenticación, proceso nuevo en el servidor). El pool abre unas
cuantas al iniciar la API y las PRESTA a cada petición; al terminar, la
conexión regresa al pool en lugar de cerrarse.

¿Por qué SQL directo y no un ORM? Porque este es un curso de bases de datos:
cada endpoint ejecuta una consulta SQL visible y explicable, la misma que se
podría correr en psql.
"""
from collections.abc import Iterator

from psycopg import Connection
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

from .config import DATABASE_URL, POOL_MAX, POOL_MIN

# open=False: el pool se abre en el arranque de la app (lifespan en main.py)
pool = ConnectionPool(
    conninfo=DATABASE_URL,
    min_size=POOL_MIN,
    max_size=POOL_MAX,
    kwargs={"row_factory": dict_row},   # cada fila llega como dict {columna: valor}
    open=False,
)


def get_conn() -> Iterator[Connection]:
    """
    Dependencia de FastAPI: presta una conexión por petición.

    `with pool.connection()` abre una TRANSACCIÓN: si el endpoint termina sin
    errores hace COMMIT; si lanza una excepción hace ROLLBACK. Así una
    operación nunca queda a medias.
    """
    with pool.connection() as conn:
        yield conn
