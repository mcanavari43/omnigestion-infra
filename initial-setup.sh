#!/bin/bash

API_URL="http://localhost:8080/api"
IMG_DIR="./seed-images"

echo "=== Paso 1: Creando usuario owner ==="
curl -s -X POST "$API_URL/users" \
  -H "Content-Type: application/json" \
  -d '{"name":"Juan Perez","username":"juan.perez","password":"1234"}' > /dev/null

echo "Promoviendo a owner en la base de datos..."
docker exec omnigestion-db psql -U omnigestion -d omnigestion -c "UPDATE app_user SET role = 'owner' WHERE username = 'juan.perez';" > /dev/null

echo "Usuario juan.perez creado y promovido a owner."
echo ""

echo "=== Paso 2: Cargando datos de ejemplo ==="

TOKEN=$(curl -s -X POST "$API_URL/users/login" \
  -H "Content-Type: application/json" \
  -d '{"username":"juan.perez","password":"1234"}' | grep -o '"token":"[^"]*' | cut -d'"' -f4)

if [ -z "$TOKEN" ]; then
  echo "Error: no se pudo obtener el token."
  exit 1
fi

create_product() {
  local name="$1"
  local externalCode="$2"
  local description="$3"
  local salePrice="$4"
  local costPrice="$5"
  local imageFile="$6"
  local initialStock="$7"

  RESPONSE=$(curl -s -X POST "$API_URL/products" \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d "{\"name\":\"$name\",\"externalCode\":\"$externalCode\",\"description\":\"$description\",\"salePrice\":$salePrice,\"costPrice\":$costPrice}")

  PRODUCT_ID=$(echo "$RESPONSE" | grep -o '"id":[0-9]*' | head -1 | cut -d':' -f2)

  if [ -n "$PRODUCT_ID" ]; then
    echo "Creado: $name (id: $PRODUCT_ID)"
    curl -s -X POST "$API_URL/products/$PRODUCT_ID/image" \
      -H "Authorization: Bearer $TOKEN" \
      -F "file=@$IMG_DIR/$imageFile" > /dev/null
    curl -s -X POST "$API_URL/stock/$PRODUCT_ID/movements?type=in&quantity=$initialStock&reason=Stock%20inicial" \
      -H "Authorization: Bearer $TOKEN" > /dev/null
  else
    echo "Error al crear: $name"
  fi
}

create_product "Destornillador PhillipS" "DES-001" "Destornillador Phillip Mediano" 20000 3000 "2e4af580-b05c-45e3-be2e-9a9c5be95f12_WhatsApp Image 2026-09-14 at 12.45.18.jpeg" 15
create_product "Cerradura doble" "CER-002" "Cerradura de seguridad" 37500 24000 "555bd635-376c-48f5-934d-7b6af768fff8_WhatsApp Image 2026-09-14 at 13.45.06.jpeg" 10
create_product "Regadera" "REG-001" "Regadera Jardin 5L" 17500 3500 "bfe7de4d-f4a8-42a7-8831-05a70e34d44c_images (1).jpg" 8
create_product "Martillo carpintero" "MAR-001" "Martillo de acero forjado" 4500 2200 "178d616d-dee8-4eb8-b192-9b7bd46375f1_martillo.jpg" 12
create_product "Cinta metrica 5m" "CIN-001" "Cinta metrica retractil" 2200 1100 "3ed3be10-7e98-477d-b8ab-dda83ac3a85f_cintametrica.jpg" 20
create_product "Alicate universal" "ALI-001" "Alicate combinado 8 pulgadas" 5500 2800 "57d36c62-6eb5-4a2a-be1c-9a3d55283f63_pinza.jpg" 10
create_product "Pegamento" "PEG-001" "Pegamento multisuperficie" 5500 3000 "1859dd7a-a590-4ab5-8040-117ef706f1b5_8b19d6f2-4e91-47be-b5e9-7f74342c1727.png" 15
create_product "Nivel de burbuja" "NIV-001" "Nivel de aluminio 60cm" 2900 1450 "b34b57fd-cc8c-4547-944b-544624088495_nivel.jpg" 10
create_product "Bisagra 3 pulgadas" "BIS-003" "Bisagra de acero" 3300 220 "5caf2cc7-278a-4539-baa4-cc97ad43c903_bisagra3.jpg" 30
create_product "Guantes electricista" "GUA-001" "Guantes Electricista" 38000 22000 "cb41e2e4-f35a-4afa-9c64-ded050108323_guantes.jpg" 15
create_product "Jabon" "JAB-001" "Jabon de manos" 2500 700 "6cb04a65-0021-46ca-b289-cdce3b5dadad_jabon.jpg" 25
create_product "Candado bronce" "CAN-001" "Candado resistente" 850 500 "e3f9bbd7-4c04-4660-90de-0ac71821e93c_candadoBronce.jpg" 20

echo ""
echo "=== Setup completo ==="
echo "Usuario: juan.perez / Contraseña: 1234 (rol: owner)"
echo "12 productos cargados con imagenes y stock inicial."