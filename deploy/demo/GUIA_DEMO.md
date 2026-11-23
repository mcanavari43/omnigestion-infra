# Guía de despliegue: demo pública de OmniGestion Edge

Publica una demo en **https://demo.omnigestion.app** en el VPS propio, sin tocar los demás sitios. El stack corre en Docker con el proyecto `omnigestion-demo`, solo expone `127.0.0.1:9300` y el nginx del host hace de proxy con HTTPS de Certbot. Todas las noches se borra y se vuelve a cargar con datos ficticios.

## Resumen rápido

| Paso | Qué se hace | Verificación |
|------|-------------|--------------|
| 1 | Instalar herramientas | `jq --version` |
| 2 | Deploy keys de solo lectura + clonar los repos como carpetas hermanas | `ssh -T git@github-omnigestion-backend` + `ls ~/omnigestion` |
| 3 | Crear `deploy/demo/.env` con secretos | `docker compose ... config` |
| 4 | Construir y levantar | `curl -I http://127.0.0.1:9300` |
| 5 | Sitio nginx del host | `sudo nginx -t` + `curl -I http://demo.omnigestion.app` |
| 6 | HTTPS con Certbot | `curl -I https://demo.omnigestion.app` |
| 7 | Primer reset/carga de datos | login como `cajero.demo` |
| 8 | Cron nocturno + rotación de logs | `crontab -l` |

## Arquitectura

```
Internet ──443──> nginx del host (Certbot) ──> 127.0.0.1:9300
                                                  │
                         omnigestion-demo-frontend-1 (nginx :80)
                           ├── /            SPA Angular
                           └── /api, /uploads ──> backend:8080 ──> postgres:5432
                                                  (red interna, sin puertos publicados)
```

| Decisión | Valor | Ajustable |
|----------|-------|-----------|
| Nombre del proyecto Compose | `omnigestion-demo` | No (el reset lo usa fijo para no borrar volúmenes ajenos) |
| Puerto publicado | `127.0.0.1:9300` | Sí: `DEMO_HTTP_PORT` en `.env` **y** `proxy_pass` en el `.conf` de nginx |
| Puertos 80/443 | Los sigue manejando el nginx del host | — |
| Base de datos / backend | Sin puertos publicados | — |
| Memoria del backend | Heap máximo 512 MB | Sí: `DEMO_JAVA_OPTS` |
| Orígenes CORS permitidos | `https://demo.omnigestion.app` | Sí: `DEMO_CORS_ALLOWED_ORIGINS` (lista separada por comas) |
| Datos | 12 productos base + 30 ilustrados (escenario TP5), todos ficticios | `catalogo-demo.txt` |

---

## 1. Instalar herramientas

```bash
sudo apt update && sudo apt install -y git curl jq openssl util-linux
docker --version && docker compose version
```

**Verificación:** `jq --version` imprime una versión; `docker compose version` es v2 o superior.

## 2. Acceso a GitHub y clonado de los repositorios

Los repositorios son **privados**. El VPS usa una deploy key de **solo lectura** por repositorio (backend, frontend e infra; mobile no hace falta). Cada key da acceso a un único repo y no permite hacer push.

> Desplegar desde `main` una vez mergeadas las ramas pendientes (incluida `feat/demo-deploy`). Hasta entonces, ver la nota al final del paso 2.3.

### 2.1 Generar una key por repositorio

```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
for repo in omnigestion-backend omnigestion-frontend omnigestion-infra; do
  ssh-keygen -t ed25519 -f ~/.ssh/omnigestion_${repo#omnigestion-} -N "" -C "vps-demo-${repo#omnigestion-}"
done
# Mostrar las claves públicas para copiarlas en GitHub:
for k in backend frontend infra; do echo "== $k"; cat ~/.ssh/omnigestion_$k.pub; done
```

Equivale a ejecutar `ssh-keygen -t ed25519 -f ~/.ssh/omnigestion_<repo> -N "" -C "vps-demo-<repo>"` con `<repo>` = `backend`, `frontend` e `infra`.

Pegar **cada** clave pública en **su** repositorio:

GitHub → repositorio (p. ej. `omnigestion-backend`) → **Settings** → **Deploy keys** → **Add deploy key** → título `vps-demo-backend` → pegar el contenido de `~/.ssh/omnigestion_backend.pub` → dejar **"Allow write access" sin marcar** → **Add key**.

Repetir para `omnigestion-frontend` (`omnigestion_frontend.pub`) y `omnigestion-infra` (`omnigestion_infra.pub`). GitHub no permite usar la misma deploy key en dos repos; por eso hay una por repo.

### 2.2 Configurar `~/.ssh/config` con un alias por repositorio

```bash
cat >> ~/.ssh/config <<'EOF'

Host github-omnigestion-backend
    HostName github.com
    User git
    IdentityFile ~/.ssh/omnigestion_backend
    IdentitiesOnly yes

Host github-omnigestion-frontend
    HostName github.com
    User git
    IdentityFile ~/.ssh/omnigestion_frontend
    IdentitiesOnly yes

Host github-omnigestion-infra
    HostName github.com
    User git
    IdentityFile ~/.ssh/omnigestion_infra
    IdentitiesOnly yes
EOF
chmod 600 ~/.ssh/config
```

**Verificación** (la primera vez, aceptar la huella de github.com con `yes`):

```bash
ssh -T git@github-omnigestion-backend
ssh -T git@github-omnigestion-frontend
ssh -T git@github-omnigestion-infra
# Esperado: "Hi mcanavari43/omnigestion-<repo>! You've successfully authenticated, but GitHub does not provide shell access."
```

Si responde `Permission denied (publickey)`, revisar que la clave pública esté en el repo correcto y que `IdentityFile` apunte a la clave privada (sin `.pub`).

### 2.3 Clonar como carpetas hermanas

El archivo `compose.demo.yml` espera esta estructura (los build contexts son `../../../omnigestion-backend` y `../../../omnigestion-frontend`):

```bash
mkdir -p ~/omnigestion && cd ~/omnigestion
git clone git@github-omnigestion-infra:mcanavari43/omnigestion-infra.git
git clone git@github-omnigestion-backend:mcanavari43/omnigestion-backend.git
git clone git@github-omnigestion-frontend:mcanavari43/omnigestion-frontend.git
```

Los remotos quedan con el alias, así que `git pull` en el VPS usa automáticamente la deploy key de cada repo (`git -C omnigestion-backend remote -v` muestra `git@github-omnigestion-backend:...`).

> Mientras `feat/demo-deploy` no esté mergeada en `main`: `cd ~/omnigestion/omnigestion-infra && git checkout feat/demo-deploy`. Después del merge, volver a `main` (`git checkout main && git pull`).

**Verificación:**

```bash
ls ~/omnigestion
# omnigestion-backend  omnigestion-frontend  omnigestion-infra
git -C ~/omnigestion/omnigestion-backend branch --show-current   # main
ls ~/omnigestion/omnigestion-infra/deploy/demo
```

## 3. Crear `deploy/demo/.env` con secretos fuertes

Este bloque genera los secretos al vuelo. Copiarlo completo:

```bash
cd ~/omnigestion/omnigestion-infra
umask 077
cat > deploy/demo/.env <<EOF
# PostgreSQL (interno, sin puerto publicado)
POSTGRES_PASSWORD=$(openssl rand -hex 24)
# Firma JWT (HS256, minimo 32 bytes). Cambiarla cierra todas las sesiones.
JWT_SECRET=$(openssl rand -base64 48 | tr -d '\n')
# Duenio: PRIVADO, no publicar (gestiona usuarios y permisos)
APP_OWNER_NAME=Dueno Demo
APP_OWNER_USERNAME=dueno.demo
APP_OWNER_PASSWORD=$(openssl rand -hex 16)
# Empleado: estas credenciales SON las que se publican para los visitantes
DEMO_EMPLOYEE_NAME=Cajero Demo
DEMO_EMPLOYEE_USERNAME=cajero.demo
DEMO_EMPLOYEE_PASSWORD=$(openssl rand -hex 6)
# Puerto local (127.0.0.1). Debe coincidir con proxy_pass del sitio nginx.
DEMO_HTTP_PORT=9300
# Opciones de la JVM del backend
DEMO_JAVA_OPTS="-Xms128m -Xmx512m"
EOF
chmod 600 deploy/demo/.env
```

`POSTGRES_PASSWORD`, `JWT_SECRET` y `APP_OWNER_PASSWORD` son **obligatorias**: Compose se niega a arrancar si están vacías. El archivo `.env` está ignorado por git.

Para ver las credenciales generadas (anotarlas en un gestor de contraseñas):

```bash
grep -E 'APP_OWNER_(USERNAME|PASSWORD)|DEMO_EMPLOYEE_(USERNAME|PASSWORD)' deploy/demo/.env
```

**Verificación:**

```bash
docker compose -f deploy/demo/compose.demo.yml --env-file deploy/demo/.env config --quiet && echo OK
```

## 4. Construir y levantar el stack

```bash
cd ~/omnigestion/omnigestion-infra
docker compose -f deploy/demo/compose.demo.yml --env-file deploy/demo/.env build
docker compose -f deploy/demo/compose.demo.yml --env-file deploy/demo/.env up -d
```

El build (Maven + Angular) tarda varios minutos y usa bastante RAM. El VPS no tiene swap: si el build se corta por memoria, ver *Solución de problemas*.

Para no repetir los flags, se puede definir un alias en la sesión:

```bash
alias dcdemo='docker compose -f ~/omnigestion/omnigestion-infra/deploy/demo/compose.demo.yml --env-file ~/omnigestion/omnigestion-infra/deploy/demo/.env'
```

**Verificación:**

```bash
dcdemo ps                         # postgres (healthy), backend y frontend en "Up"
curl -I http://127.0.0.1:9300     # HTTP/1.1 200 OK
curl -s -o /dev/null -w '%{http_code}\n' -X POST http://127.0.0.1:9300/api/users/login \
  -H 'Content-Type: application/json' -d '{}'   # 401 = backend vivo
sudo ss -ltnp | grep 9300         # solo 127.0.0.1:9300, nunca 0.0.0.0
```

## 5. Instalar el sitio en el nginx del host

```bash
cd ~/omnigestion/omnigestion-infra
sudo cp deploy/demo/nginx/demo.omnigestion.app.conf /etc/nginx/sites-available/
sudo ln -s /etc/nginx/sites-available/demo.omnigestion.app.conf /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
```

**Verificación:**

```bash
dig +short demo.omnigestion.app          # IP del VPS (registro comodín de Namecheap)
curl -I http://demo.omnigestion.app      # 200 OK servido por la demo
```

Los demás sitios del servidor deben seguir respondiendo igual.

## 6. HTTPS con Certbot

```bash
sudo certbot --nginx -d demo.omnigestion.app
```

Elegir la opción de redirigir HTTP a HTTPS si la pregunta. Certbot agrega el bloque 443 y el certificado al mismo archivo del sitio.

**Verificación:**

```bash
curl -I https://demo.omnigestion.app     # 200 OK
curl -I http://demo.omnigestion.app      # 301 hacia https
sudo certbot renew --dry-run             # renovación automática OK
```

Abrir https://demo.omnigestion.app en el navegador: debe aparecer el login.

## 7. Primer reset y carga de datos

```bash
cd ~/omnigestion/omnigestion-infra
bash deploy/demo/reset-demo.sh
```

Por defecto lee `deploy/demo/.env`; para usar otro archivo: `DEMO_ENV_FILE=/ruta/al/archivo bash deploy/demo/reset-demo.sh` (y el mismo archivo en `--env-file` de los comandos `docker compose`).

El script:

1. `down -v` **solo** del proyecto `omnigestion-demo` (borra su base y sus imágenes subidas).
2. `up -d --no-build --wait` con las imágenes ya construidas.
3. Espera al backend; `DataInitializer` crea el dueño con los valores de `.env`.
4. Carga los 12 productos base (`initial-setup.sh`) y los 30 productos ilustrados (`catalogo-demo.txt` + `seed-catalog/`).
5. Crea `cajero.demo` con los permisos del empleado de las pruebas TP5: `product.view`, `stock.adjust`, `sale.create`, `sale.view`, `pending_order.manage`.
6. Verifica el login del empleado y cuenta los productos.

**Verificación:**

```bash
tail -n 20 deploy/demo/logs/reset-demo.log
# ... Productos activos: 42
# ... === Reset completo en N s ===
```

Entrar en https://demo.omnigestion.app como `cajero.demo` y como el dueño. El cajero debe poder abrir caja y registrar una venta.

## 8. Reset nocturno (cron) y rotación de logs

```bash
crontab -e
```

Agregar esta línea (todos los días a las 04:00, hora del servidor):

```cron
0 4 * * * /usr/bin/bash /home/administrator/omnigestion/omnigestion-infra/deploy/demo/reset-demo.sh > /dev/null 2>&1
```

La salida ya queda en `deploy/demo/logs/reset-demo.log`. Para rotarla:

```bash
sudo tee /etc/logrotate.d/omnigestion-demo > /dev/null <<'EOF'
/home/administrator/omnigestion/omnigestion-infra/deploy/demo/logs/reset-demo.log {
    weekly
    rotate 8
    compress
    missingok
    notifempty
    copytruncate
    su administrator administrator
}
EOF
sudo logrotate -d /etc/logrotate.d/omnigestion-demo
```

**Verificación:** `crontab -l` muestra la línea; al día siguiente el log tiene una entrada de las 04:00. `timedatectl` indica la zona horaria del servidor.

---

## Actualizar la demo

Los `git pull` usan los alias SSH del paso 2.2 (las deploy keys de solo lectura).

```bash
cd ~/omnigestion
git -C omnigestion-infra pull
git -C omnigestion-backend pull
git -C omnigestion-frontend pull
dcdemo build
bash omnigestion-infra/deploy/demo/reset-demo.sh   # recrea con las imágenes nuevas y datos limpios
```

Si solo se quiere recrear sin borrar datos: `dcdemo up -d` (después de `build`).

**Verificación:** `curl -I https://demo.omnigestion.app` y login correcto.

## Rollback

```bash
cd ~/omnigestion/omnigestion-backend   && git log --oneline -5 && git checkout <commit-anterior>
cd ~/omnigestion/omnigestion-frontend  && git log --oneline -5 && git checkout <commit-anterior>
dcdemo build && bash ~/omnigestion/omnigestion-infra/deploy/demo/reset-demo.sh
```

Para volver a la última versión: `git checkout main && git pull` en cada repo y repetir el build.

## Detener o eliminar la demo

| Acción | Comando |
|--------|---------|
| Detener (conserva datos) | `dcdemo stop` |
| Volver a arrancar | `dcdemo start` |
| Eliminar contenedores y datos de la demo | `dcdemo down -v` |
| Quitar el sitio de nginx | `sudo rm /etc/nginx/sites-enabled/demo.omnigestion.app.conf && sudo nginx -t && sudo systemctl reload nginx` |
| Revocar el certificado (opcional) | `sudo certbot delete --cert-name demo.omnigestion.app` |
| Quitar el cron | `crontab -e` y borrar la línea |
| Borrar las imágenes | `docker image rm omnigestion-demo-backend:latest omnigestion-demo-frontend:latest` |

`dcdemo down -v` afecta **solo** a los volúmenes `omnigestion-demo_*`. Revisar con `docker volume ls | grep omnigestion-demo` antes de ejecutarlo.

## Seguridad

- **Demo pública con credenciales de prueba.** Publicar solo las de `cajero.demo`. Las del dueño son privadas: permiten crear usuarios y cambiar permisos.
- **Reset nocturno.** Todo lo que carguen los visitantes (productos, ventas, imágenes) se borra a las 04:00.
- **Sin datos reales.** El catálogo es ficticio. No se usan los dumps de `TP5_entorno` porque contienen usuarios de prueba, hashes de contraseñas conocidas y registros residuales de pruebas.
- **Imágenes subidas por visitantes.** Pueden subir cualquier imagen de hasta 10 MB; el reset las elimina. Si aparece contenido inapropiado, ejecutar el reset manualmente.
- **Cambiar contraseñas.** Para rotar, editar `deploy/demo/.env` y ejecutar `reset-demo.sh` (recrea la base con los valores nuevos). Rotar `JWT_SECRET` también invalida las sesiones abiertas.
- **Puertos.** Solo `127.0.0.1:9300`. Confirmar con `sudo ss -ltnp | grep -E '9300|5432|8080'`: ni la base ni el backend deben aparecer.
- **Rate limiting (opcional).** Para frenar ataques de fuerza bruta al login, agregar en `/etc/nginx/nginx.conf` dentro de `http { }`:

  ```nginx
  limit_req_zone $binary_remote_addr zone=demo_login:10m rate=10r/m;
  ```

  y en el sitio, antes de `location /`:

  ```nginx
  location = /api/users/login {
      limit_req zone=demo_login burst=5 nodelay;
      proxy_pass http://127.0.0.1:9300;
      proxy_set_header Host $host;
      proxy_set_header X-Real-IP $remote_addr;
      proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
      proxy_set_header X-Forwarded-Proto $scheme;
  }
  ```

  Luego `sudo nginx -t && sudo systemctl reload nginx`.

## Solución de problemas

| Síntoma | Causa probable | Qué hacer |
|---------|----------------|-----------|
| **502 Bad Gateway** en el dominio | El stack no está arriba o el puerto no coincide | `dcdemo ps`; `curl -I http://127.0.0.1:9300`; comparar `DEMO_HTTP_PORT` con `proxy_pass`; `sudo tail /var/log/nginx/error.log` |
| 502 solo en `/api` | El backend todavía arranca o falló | `dcdemo logs --tail 100 backend` |
| 403 "Invalid CORS request" al iniciar sesión | El origen del navegador no está en `APP_CORS_ALLOWED_ORIGINS` del backend | Verificar `DEMO_CORS_ALLOWED_ORIGINS` (por defecto `https://demo.omnigestion.app`); si el backend es anterior a esta variable, `git pull` en el backend y `dcdemo up -d --build backend`; luego reintentar |
| `port is already allocated` / `address already in use` | Otro proceso usa 9300 | `sudo ss -ltnp \| grep 9300`; cambiar `DEMO_HTTP_PORT` y el `proxy_pass`, luego `dcdemo up -d` y recargar nginx |
| `required variable ... is missing a value` | Falta un secreto en `.env` | Completar el paso 3 |
| Certbot falla el desafío HTTP | DNS o sitio no habilitado | `dig +short demo.omnigestion.app`; `curl -I http://demo.omnigestion.app`; `sudo nginx -t` |
| Advertencia de certificado en el navegador | Certificado de otro sitio (server_name no coincide) | `sudo nginx -T \| grep -n demo.omnigestion.app`; repetir `sudo certbot --nginx -d demo.omnigestion.app` |
| El dueño no puede iniciar sesión | `DataInitializer` solo crea el dueño si la base no tiene uno; si se cambió `APP_OWNER_*` sin resetear, sigue el anterior | Ejecutar `reset-demo.sh` (recrea la base y el dueño desde `.env`) |
| `reset-demo.sh`: `ya hay un reset en curso` | Otro reset corriendo (manual + cron) | Esperar; si quedó colgado, revisar `ps aux \| grep reset-demo` |
| `reset-demo.sh`: `el stack no levanto` | Faltan las imágenes (el reset no hace build) | `dcdemo build` y repetir |
| Build interrumpido (`Killed`, exit 137) | Sin memoria: el VPS no tiene swap | Crear swap temporal: `sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile`; al terminar `sudo swapoff /swapfile && sudo rm /swapfile` |
| Imágenes de productos rotas | Volumen de imágenes recreado sin reset | Ejecutar `reset-demo.sh` |
| Subida de imagen rechazada (413) | Límite de nginx | El sitio ya define `client_max_body_size 12m`; verificar que se recargó nginx |

## Archivos de este paquete

| Archivo | Uso |
|---------|-----|
| `compose.demo.yml` | Stack independiente `omnigestion-demo` |
| `nginx/demo.omnigestion.app.conf` | Sitio para el nginx del host (solo HTTP; Certbot agrega TLS) |
| `reset-demo.sh` | Reset nocturno + carga de datos + usuario empleado |
| `catalogo-demo.txt`, `seed-catalog/` | 30 productos ilustrados del escenario TP5 |
| `logs/` | Log del reset (se crea en el servidor, ignorado por git) |
