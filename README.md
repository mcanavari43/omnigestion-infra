# OmniGestion Edge — Infraestructura

Este repositorio contiene la configuración de despliegue de OmniGestion Edge, orquestando los distintos componentes del sistema mediante Docker Compose.

## Componentes orquestados

- **postgres** — Base de datos PostgreSQL 16, con volumen persistente y healthcheck (`pg_isready`)
- **backend** — API REST en Spring Boot (repo [omnigestion-backend](https://github.com/mcanavari43/omnigestion-backend)); arranca cuando la base de datos está `healthy` y guarda las imágenes subidas en el volumen `product_images`
- **frontend** — Aplicación web Angular servida por Nginx (repo [omnigestion-frontend](https://github.com/mcanavari43/omnigestion-frontend)); Nginx reenvía `/api` y `/uploads` al backend

## Requisitos

- Docker Desktop instalado
- Repos clonados en carpetas hermanas:

```
omnigestion-infra/
omnigestion-backend/
omnigestion-frontend/
```

## Configuración (`.env`)

Las credenciales se leen de variables de entorno. Para personalizarlas, copiar `.env.example` a `.env` (ignorado por git) y ajustar los valores; sin `.env` se usan los valores de desarrollo.

| Variable | Uso |
|---|---|
| `POSTGRES_PASSWORD` | Contraseña de PostgreSQL, usada por la base y por el backend (por defecto `omnigestion123`). Postgres solo la aplica al crear el volumen de datos por primera vez. |
| `JWT_SECRET` | Clave de firma de los tokens (HS256, mínimo 32 bytes). Si queda vacía, el backend genera una clave aleatoria en cada arranque y las sesiones se pierden al reiniciarlo. |
| `APP_OWNER_NAME`, `APP_OWNER_USERNAME`, `APP_OWNER_PASSWORD` | Usuario dueño (owner) que crea el backend al arrancar si no existe ningún usuario (por defecto `Juan Perez` / `juan.perez` / `1234`). |

En un despliegue real se deben cambiar todos los valores por defecto.

## Uso

Levantar todo el sistema:
```bash
docker compose up
```

Levantar reconstruyendo las imágenes (después de cambios en el código):
```bash
docker compose up --build
```

Detener y eliminar los contenedores (conserva los datos, gracias al volumen):
```bash
docker compose down
```

Cargar el catálogo de productos de ejemplo (con el sistema levantado):
```bash
./initial-setup.sh
```

El script inicia sesión como owner (`OWNER_USER` / `OWNER_PASS`, por defecto `juan.perez` / `1234`), crea los productos con su imagen y stock inicial, y omite los que ya existen, por lo que puede ejecutarse más de una vez. No crea usuarios: el owner lo crea el backend al arrancar.

## Puertos expuestos

| Servicio | Puerto |
|---|---|
| Frontend (web) | 4200 (Nginx en el puerto 80 del contenedor) |
| Backend (API) | 8080 |
| PostgreSQL | 5432 (solo en `127.0.0.1`) |

## Notas

- Este `docker-compose.yml` representa el **modo local** definido en la Arquitectura del sistema (RNF-03): todos los componentes corren en la misma red, sin depender de internet.
- Las credenciales no están escritas en `docker-compose.yml`: se toman de `.env` (ver [Configuración](#configuración-env)). Para un despliegue real (modo cloud) se recomienda además un gestor de secretos.