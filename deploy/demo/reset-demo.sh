#!/usr/bin/env bash
# Resets the public demo to a clean, fictitious dataset.
#
#   1. Drops the demo containers AND volumes (project "omnigestion-demo" only).
#   2. Starts the stack again from the already built images (no build at night).
#   3. Waits for the backend; DataInitializer recreates the owner from .env.
#   4. Loads the 12 base products (../../initial-setup.sh) and the 30 illustrated
#      products of the TP5 scenario (catalogo-demo.txt + seed-catalog/).
#   5. Creates the demo employee with the TP5 employee permissions.
#
# Safe for cron: absolute paths, lock file, log file, non-zero exit on failure.
# Usage: deploy/demo/reset-demo.sh   (from any directory)
set -euo pipefail

# cron starts with a minimal PATH; append the standard locations without dropping the caller's
export PATH="${PATH:+$PATH:}/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
COMPOSE_FILE="$SCRIPT_DIR/compose.demo.yml"
# Override with DEMO_ENV_FILE=/path/to/file (default: deploy/demo/.env)
ENV_FILE="${DEMO_ENV_FILE:-$SCRIPT_DIR/.env}"
CATALOG_FILE="$SCRIPT_DIR/catalogo-demo.txt"
CATALOG_IMG_DIR="$SCRIPT_DIR/seed-catalog"
LOG_DIR="${LOG_DIR:-$SCRIPT_DIR/logs}"
LOG_FILE="$LOG_DIR/reset-demo.log"

# Hard-coded on purpose: "down -v" must never touch volumes of another project.
readonly PROJECT="omnigestion-demo"

# Permissions the TP5 employee (cajero.prueba) had in the usability-test snapshot.
readonly EMPLOYEE_PERMISSIONS='["product.view","stock.adjust","sale.create","sale.view","pending_order.manage"]'

umask 027
mkdir -p "$LOG_DIR"
exec > >(tee -a "$LOG_FILE") 2>&1

log() { printf '%s [reset-demo] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }
fail() { log "ERROR: $*"; exit 1; }
trap 'log "ERROR: fallo en la linea $LINENO (codigo $?)"' ERR

# Only one run at a time (manual run + cron overlap)
if command -v flock > /dev/null 2>&1; then
  exec 9>"$LOG_DIR/.reset-demo.lock"
  flock -n 9 || fail "ya hay un reset en curso"
else
  log "aviso: flock no disponible, se omite el bloqueo"
fi

for cmd in docker curl jq; do
  command -v "$cmd" > /dev/null 2>&1 || fail "falta el comando '$cmd' (sudo apt install -y curl jq util-linux)"
done
[ -f "$ENV_FILE" ] || fail "no existe $ENV_FILE (ver GUIA_DEMO.md, paso 3)"
[ -f "$CATALOG_FILE" ] || fail "no existe $CATALOG_FILE"

# Reads KEY=value from the env file without executing it (values may contain spaces).
env_get() {
  local value
  value="$(grep -E "^$1=" "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)"
  value="${value%\"}"; value="${value#\"}"
  value="${value%\'}"; value="${value#\'}"
  printf '%s' "$value"
}

OWNER_USER="$(env_get APP_OWNER_USERNAME)"; OWNER_USER="${OWNER_USER:-dueno.demo}"
OWNER_PASS="$(env_get APP_OWNER_PASSWORD)"
EMP_NAME="$(env_get DEMO_EMPLOYEE_NAME)"; EMP_NAME="${EMP_NAME:-Cajero Demo}"
EMP_USER="$(env_get DEMO_EMPLOYEE_USERNAME)"; EMP_USER="${EMP_USER:-cajero.demo}"
EMP_PASS="$(env_get DEMO_EMPLOYEE_PASSWORD)"
HTTP_PORT="$(env_get DEMO_HTTP_PORT)"; HTTP_PORT="${HTTP_PORT:-9300}"
JWT_SECRET_VALUE="$(env_get JWT_SECRET)"

for var in POSTGRES_PASSWORD JWT_SECRET APP_OWNER_PASSWORD DEMO_EMPLOYEE_PASSWORD; do
  [ -n "$(env_get "$var")" ] || fail "$var esta vacio en $ENV_FILE"
done
[ "${#JWT_SECRET_VALUE}" -ge 32 ] || fail "JWT_SECRET debe tener al menos 32 caracteres"

API="http://127.0.0.1:$HTTP_PORT/api"

dc() { docker compose -p "$PROJECT" -f "$COMPOSE_FILE" --env-file "$ENV_FILE" "$@"; }

login_token() {
  curl -s --max-time 10 -X POST "$API/users/login" -H "Content-Type: application/json" \
    -d "$(jq -n --arg u "$1" --arg p "$2" '{username: $u, password: $p}')" \
    | jq -r '.token // empty' 2> /dev/null || true
}

START=$(date +%s)
log "=== Inicio del reset (proyecto $PROJECT, puerto 127.0.0.1:$HTTP_PORT) ==="

cd "$INFRA_DIR"

log "Bajando el stack demo y borrando sus volumenes..."
dc down -v --remove-orphans

log "Levantando el stack demo (sin build)..."
dc up -d --no-build --wait --wait-timeout 180 \
  || fail "el stack no levanto; si faltan imagenes: docker compose -p $PROJECT -f $COMPOSE_FILE --env-file $ENV_FILE build"

log "Esperando al backend..."
TOKEN=""
for _ in $(seq 1 60); do
  TOKEN="$(login_token "$OWNER_USER" "$OWNER_PASS")"
  [ -n "$TOKEN" ] && break
  sleep 3
done
[ -n "$TOKEN" ] || fail "no se pudo iniciar sesion como $OWNER_USER (ver: docker compose -p $PROJECT logs backend)"
log "Backend listo, sesion de dueno obtenida."

log "Cargando los 12 productos base (initial-setup.sh)..."
API_URL="$API" OWNER_USER="$OWNER_USER" OWNER_PASS="$OWNER_PASS" bash "$INFRA_DIR/initial-setup.sh"

log "Cargando el catalogo ilustrado (catalogo-demo.txt)..."
AUTH=(-H "Authorization: Bearer $TOKEN")
EXISTING="$(curl -sf "${AUTH[@]}" "$API/products")" || fail "no se pudo listar productos"
CATALOG_ERRORS=0
while IFS='|' read -r code name description sale_price cost_price stock image; do
  case "$code" in ''|'#'*) continue ;; esac
  if jq -e --arg c "$code" 'any(.[]; .externalCode == $c)' <<< "$EXISTING" > /dev/null; then
    log "  skip $code"
    continue
  fi
  payload="$(jq -n --arg n "$name" --arg c "$code" --arg d "$description" \
    --argjson s "$sale_price" --argjson k "$cost_price" \
    '{name: $n, externalCode: $c, description: $d, salePrice: $s, costPrice: $k}')"
  id="$(curl -s "${AUTH[@]}" -H "Content-Type: application/json" -X POST "$API/products" -d "$payload" \
    | jq -r '.id // empty' 2> /dev/null || true)"
  if [ -z "$id" ]; then
    log "  ERROR al crear $code"
    CATALOG_ERRORS=$((CATALOG_ERRORS + 1))
    continue
  fi
  status="$(curl -s -o /dev/null -w '%{http_code}' "${AUTH[@]}" -X POST "$API/products/$id/image" \
    -F "file=@$CATALOG_IMG_DIR/$image" || true)"
  [[ "$status" == 2* ]] || log "  aviso: imagen de $code (HTTP $status)"
  status="$(curl -s -o /dev/null -w '%{http_code}' "${AUTH[@]}" -X POST \
    "$API/stock/$id/movements?type=in&quantity=$stock&reason=Stock%20inicial" || true)"
  [[ "$status" == 2* ]] || log "  aviso: stock inicial de $code (HTTP $status)"
  log "  creado $code (id $id)"
done < "$CATALOG_FILE"

log "Creando el usuario empleado $EMP_USER..."
EMP_ID="$(curl -s "${AUTH[@]}" -H "Content-Type: application/json" -X POST "$API/users" \
  -d "$(jq -n --arg n "$EMP_NAME" --arg u "$EMP_USER" --arg p "$EMP_PASS" '{name: $n, username: $u, password: $p}')" \
  | jq -r '.id // empty' 2> /dev/null || true)"
if [ -z "$EMP_ID" ]; then
  EMP_ID="$(curl -s "${AUTH[@]}" "$API/users" | jq -r --arg u "$EMP_USER" '.[] | select(.username == $u) | .id' | head -n 1)"
fi
[ -n "$EMP_ID" ] || fail "no se pudo crear ni encontrar al usuario $EMP_USER"

ACTION_IDS="$(curl -sf "${AUTH[@]}" "$API/actions" \
  | jq -c --argjson want "$EMPLOYEE_PERMISSIONS" '[.[] | select(.code as $c | $want | index($c)) | .id]')"
[ "$(jq 'length' <<< "$ACTION_IDS")" -eq "$(jq 'length' <<< "$EMPLOYEE_PERMISSIONS")" ] \
  || fail "no se encontraron todas las acciones esperadas ($ACTION_IDS)"
status="$(curl -s -o /dev/null -w '%{http_code}' "${AUTH[@]}" -H "Content-Type: application/json" \
  -X PUT "$API/users/$EMP_ID/permissions" -d "$ACTION_IDS")"
[[ "$status" == 2* ]] || fail "no se pudieron asignar permisos (HTTP $status)"

log "Verificando..."
EMP_PERMS="$(curl -s -X POST "$API/users/login" -H "Content-Type: application/json" \
  -d "$(jq -n --arg u "$EMP_USER" --arg p "$EMP_PASS" '{username: $u, password: $p}')" \
  | jq -c '.permissions // empty' 2> /dev/null || true)"
[ -n "$EMP_PERMS" ] || fail "el empleado $EMP_USER no puede iniciar sesion"
PRODUCT_COUNT="$(curl -sf "${AUTH[@]}" "$API/products" | jq 'length')"
log "Empleado $EMP_USER (id $EMP_ID) con permisos $EMP_PERMS"
log "Productos activos: $PRODUCT_COUNT"
[ "$CATALOG_ERRORS" -eq 0 ] || fail "$CATALOG_ERRORS productos del catalogo no se pudieron crear"

log "=== Reset completo en $(( $(date +%s) - START )) s ==="
