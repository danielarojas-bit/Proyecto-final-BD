"""
errores.py — Traduce los errores de integridad de PostgreSQL a códigos HTTP.

La base de datos es la última línea de defensa: aunque Pydantic valida la
entrada, solo PostgreSQL sabe si una llave ya existe o si una FK apunta a
algo inexistente. Aquí convertimos esas violaciones en respuestas claras
en lugar de un "500 Internal Server Error".

    UniqueViolation (23505)      -> 409 Conflict      (llave o UNIQUE duplicado)
    ForeignKeyViolation (23503)  -> 409 Conflict      (FK inexistente o borrado restringido)
    CheckViolation (23514)       -> 422 Unprocessable (valor fuera de dominio)
    NotNullViolation (23502)     -> 422 Unprocessable (falta un dato obligatorio)
"""
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from psycopg import errors


def _respuesta(status: int, titulo: str, exc: errors.Error) -> JSONResponse:
    diag = exc.diag
    return JSONResponse(
        status_code=status,
        content={
            "error": titulo,
            "detalle": diag.message_detail or diag.message_primary,
            "restriccion": diag.constraint_name,
        },
    )


def registrar_manejadores(app: FastAPI) -> None:
    @app.exception_handler(errors.UniqueViolation)
    async def _unico(_: Request, exc: errors.UniqueViolation):
        return _respuesta(409, "El registro ya existe", exc)

    @app.exception_handler(errors.ForeignKeyViolation)
    async def _fk(_: Request, exc: errors.ForeignKeyViolation):
        return _respuesta(409, "Violación de integridad referencial", exc)

    @app.exception_handler(errors.CheckViolation)
    async def _check(_: Request, exc: errors.CheckViolation):
        return _respuesta(422, "Valor fuera del dominio permitido", exc)

    @app.exception_handler(errors.NotNullViolation)
    async def _not_null(_: Request, exc: errors.NotNullViolation):
        return _respuesta(422, "Falta un dato obligatorio", exc)
