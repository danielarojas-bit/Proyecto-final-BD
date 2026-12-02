#!/usr/bin/env bash
# =============================================================================
# demo/fase5_api.sh — Fase 5: recorrido por la API con curl
#
# Requiere la API corriendo en otra terminal:   uvicorn api.main:app --reload
# Uso:   bash demo/fase5_api.sh            (pausa entre pasos: presiona Enter)
# =============================================================================
API="${API:-http://127.0.0.1:8000}"
paso() { echo; echo "=== $1 ==="; echo "\$ $2"; }
pausa() { read -r -p "   [Enter para continuar]" _ || true; }
json() { python -m json.tool --no-ensure-ascii 2>/dev/null || cat; }

curl -s "$API/" > /dev/null || { echo "La API no responde en $API. Arráncala con: uvicorn api.main:app --reload"; exit 1; }

paso "1. Estado de la API y de la base" "curl $API/"
curl -s "$API/" | json; pausa

paso "2. READ con filtros: atropellos con fallecidos en Iztapalapa, dic-2023 (2 resultados)" \
     "curl '$API/hechos?id_alcaldia=7&tipo_evento=ATROPELLADO&con_fallecidos=true&desde=2023-12-01&limit=2'"
curl -s "$API/hechos?id_alcaldia=7&tipo_evento=ATROPELLADO&con_fallecidos=true&desde=2023-12-01&limit=2" \
  | python -c "import sys,json; [print(f\"  id {h['id_hecho']}: {h['fecha_evento']} {h['hora_evento']} · {h['colonia']} · fallecidas={h['personas_fallecidas']}\") for h in json.load(sys.stdin)]"
pausa

paso "3. CREATE: registrar un hecho nuevo" "curl -X POST $API/hechos -d '{...}'"
NUEVO=$(curl -s -X POST "$API/hechos" -H "Content-Type: application/json" -d '{
  "fecha_evento": "2026-11-30", "hora_evento": "07:45:00", "tipo_evento": "ATROPELLADO",
  "id_colonia": 1, "prioridad": "MEDIA", "canal_reporte": "SISTEMA 911",
  "latitud": 19.4326, "longitud": -99.1332 }')
echo "$NUEVO" | python -c "
import sys,json; h=json.load(sys.stdin)
for k in ('id_hecho','fecha_evento','tipo_evento','colonia','alcaldia','dia_semana','personas_lesionadas'):
    print(f'  {k:<20} {h[k]}')"
ID=$(echo "$NUEVO" | python -c "import sys,json; print(json.load(sys.stdin)['id_hecho'])")
echo "   → id_hecho generado: $ID   (dia_semana y alcaldia los calcula la vista)"; pausa

paso "4. CREATE en entidades débiles: un vehículo, una víctima y su desglose por sexo" \
     "POST /hechos/$ID/vehiculos · POST /hechos/$ID/victimas · PUT /hechos/$ID/victimas-por-sexo/MUJER/LESIONADA"
curl -s -X POST "$API/hechos/$ID/vehiculos" -H "Content-Type: application/json" -d '{"no_vehiculo": 1, "id_tipo_vehiculo": null}' > /dev/null
curl -s -X POST "$API/hechos/$ID/victimas" -H "Content-Type: application/json" -d '{"no_victima": 1, "condicion": "LESIONADA", "edad": 67}' > /dev/null
curl -s -X PUT  "$API/hechos/$ID/victimas-por-sexo/MUJER/LESIONADA" -H "Content-Type: application/json" -d '{"total": 1}' > /dev/null
curl -s "$API/hechos/$ID" | python -c "
import sys,json; h=json.load(sys.stdin)
print('  personas_lesionadas (calculado):', h['personas_lesionadas'])
print('  vehiculos:', h['vehiculos']); print('  victimas :', h['victimas'])"
pausa

paso "5. UPDATE parcial (PATCH): solo cambia la prioridad" "curl -X PATCH $API/hechos/$ID -d '{\"prioridad\": \"ALTA\"}'"
curl -s -X PATCH "$API/hechos/$ID" -H "Content-Type: application/json" -d '{"prioridad": "ALTA"}' \
  | python -c "import sys,json; h=json.load(sys.stdin); print('  prioridad:', h['prioridad'], '| tipo_evento sin cambio:', h['tipo_evento'])"
pausa

paso "6. Validación (Pydantic): tipo_evento inexistente → 422" "curl -X POST $API/hechos -d '{\"tipo_evento\": \"INCENDIO\", ...}'"
curl -s -o /dev/null -w "   HTTP %{http_code}\n" -X POST "$API/hechos" -H "Content-Type: application/json" \
  -d '{"fecha_evento": "2026-11-30", "tipo_evento": "INCENDIO", "id_colonia": 1, "prioridad": "BAJA"}'
pausa

paso "7. Integridad referencial (PostgreSQL): borrar Cuauhtémoc, que tiene colonias → 409" "curl -X DELETE $API/alcaldias/15"
curl -s -w "\n   HTTP %{http_code}\n" -X DELETE "$API/alcaldias/15"
pausa

paso "8. DELETE en cascada: borrar el hecho borra su vehículo y su víctima" "curl -X DELETE $API/hechos/$ID"
curl -s -o /dev/null -w "   DELETE → HTTP %{http_code}\n" -X DELETE "$API/hechos/$ID"
curl -s -o /dev/null -w "   GET hecho → HTTP %{http_code}\n" "$API/hechos/$ID"

paso "9. Los resultados de la Fase 4 también están en la API" "curl $API/analisis/b1_tipo_persona"
curl -s "$API/analisis/b1_tipo_persona" | python -c "import sys,json; [print(f\"  {r['tipo_persona']:<13} letalidad {r['letalidad_pct']} %  ({r['veces_vs_conductora']}× conductora)\") for r in json.load(sys.stdin)]"
echo; echo "Fin del recorrido. Swagger: $API/docs"
