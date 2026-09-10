# OmniGestion Edge — Infraestructura

Este repositorio contiene la configuración de despliegue de OmniGestion Edge, orquestando los distintos componentes del sistema mediante Docker Compose.

## Componentes orquestados

- **postgres** — Base de datos PostgreSQL 16, con volumen persistente
- **backend** — API REST en Spring Boot (repo [omnigestion-backend](https://github.com/mcanavari43/omnigestion-backend))

## Requisitos

- Docker Desktop instalado
- Repos clonados en carpetas hermanas:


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

## Puertos expuestos

| Servicio | Puerto |
|---|---|
| Backend (API) | 8080 |
| PostgreSQL | 5432 |

## Notas

- Este `docker-compose.yml` representa el **modo local** definido en la Arquitectura del sistema (RNF-03): todos los componentes corren en la misma red, sin depender de internet.
- Las credenciales de base de datos están hardcodeadas en este archivo por simplicidad de desarrollo — para un despliegue real (modo cloud), deberían gestionarse mediante variables de entorno o un gestor de secrets keys.