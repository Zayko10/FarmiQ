# Despliegue de FarmiQ en AWS (EC2)

La versión final se publica con Docker en una sola instancia: PostgreSQL, la API
y Caddy (sirve la app web y la API en `/api`, con HTTPS automático).

## 1. Crear la instancia

- AMI: **Ubuntu Server 24.04 LTS**, tipo `t3.small` o superior (2 GB de RAM), disco 20 GB.
- Grupo de seguridad (entrada): **22** (SSH, solo tu IP), **80** y **443** (HTTP/HTTPS, 0.0.0.0/0).
- Recomendado: asigna una **IP elástica** para que la dirección no cambie al reiniciar.

## 2. Instalar Docker (una sola vez)

    ssh -i tu-llave.pem ubuntu@IP_PUBLICA
    curl -fsSL https://get.docker.com | sudo sh
    sudo usermod -aG docker ubuntu
    exit        # vuelve a entrar por SSH para que tome el grupo

## 3. Subir el proyecto

Desde tu PC (Git Bash), en la carpeta donde descomprimiste el zip:

    scp -i tu-llave.pem -r FarmiQ ubuntu@IP_PUBLICA:~/

(o `git clone` de tu repositorio, si lo subes a GitHub con la carpeta `deploy/web` incluida).

## 4. Configurar

    cd ~/FarmiQ
    cp .env.production.example .env.production
    nano .env.production

- `POSTGRES_PASSWORD`: `openssl rand -hex 16`
- `JWT_SECRET`: `openssl rand -hex 32` (la API no arranca en producción con una clave corta o de ejemplo).
- `SITIO`: elige una opción
  - `:80` solo HTTP, con la IP pública.
  - `farmiq.tudominio.com` HTTPS automático (el dominio debe apuntar a la IP).
  - `3-91-20-15.sslip.io` HTTPS sin comprar dominio (tu IP con guiones).

**Usa HTTPS** (dominio o sslip.io) para la demo final: el navegador solo permite
ubicación (Sedes), cámara (escaneo del QR) y notificaciones del navegador (HU18)
en sitios seguros. Con `:80` todo lo demás funciona.

## 5. Levantar

    docker compose -f docker-compose.prod.yml --env-file .env.production up -d --build

La API aplica las migraciones `001`–`016` sola al arrancar. Comprueba:

    docker compose -f docker-compose.prod.yml ps
    curl http://localhost/api/v1/health/db

Abre en el navegador `https://TU_SITIO` (o `http://IP_PUBLICA`).

## 6. Mantenimiento

    docker compose -f docker-compose.prod.yml --env-file .env.production logs -f api
    docker compose -f docker-compose.prod.yml --env-file .env.production restart
    docker compose -f docker-compose.prod.yml --env-file .env.production down      # conserva los datos

Copia de seguridad de la base:

    docker compose -f docker-compose.prod.yml --env-file .env.production exec db \
      pg_dump -U farmiq farmiq > respaldo_$(date +%F).sql

## 7. Actualizar la app

Si cambias algo en `mobile/`, recompila en tu PC (con Flutter) y sube `deploy/web`:

    bash deploy/construir_web.sh
    scp -i tu-llave.pem -r deploy/web ubuntu@IP_PUBLICA:~/FarmiQ/deploy/

Si cambias la API: sube `api/` y vuelve a ejecutar el paso 5 (`--build`).

## 8. Cuentas de prueba

Las migraciones crean las cuentas `@farmiq.test` del README para la demo. Para
un uso real, desactívalas (no podrán iniciar sesión):

    docker compose -f docker-compose.prod.yml --env-file .env.production exec db \
      psql -U farmiq -d farmiq -c "UPDATE usuarios SET password_hash='!' WHERE email LIKE '%@farmiq.test';"

## Desarrollo local (sin cambios)

    docker compose up -d --build
    docker compose exec api npm run migrar
    docker compose exec api npm test
    cd mobile && flutter run -d chrome
