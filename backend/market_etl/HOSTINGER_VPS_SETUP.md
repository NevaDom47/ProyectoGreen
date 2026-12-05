# Guía de Despliegue en Hostinger VPS — Backend Análisis de Mercado y ETL Diario

Esta guía detalla exactamente qué necesitas configurar en tu **VPS de Hostinger** para levantar **PostgreSQL 16 + PostgREST + Job Diario ETL** y servir precios reales del Ministerio de Agricultura RD y noticias dominicanas a todos los usuarios de **El Mercadito**.

---

## 1. Requisitos Previos en tu Hostinger VPS

1. **Sistema Operativo**: Ubuntu 22.04 / 24.04 LTS (KVM 1 o superior en Hostinger).
2. **Software en el VPS**:
   - `docker` y `docker compose` (v2).
   - `nginx` + `certbot` (para exponer PostgREST de forma segura bajo `HTTPS`).
3. **DNS (Subdominio recomendado)**:
   - Un registro tipo **`A`** apuntando `api.tudominio.com` → **IP pública de tu VPS Hostinger**.
4. **Puertos en Firewall de Hostinger (hPanel)**:
   - Abrir únicamente **`22` (SSH)**, **`80` (HTTP/Certbot)** y **`443` (HTTPS)**.
   - **No abrir** `5432` (PostgreSQL) ni `3000` (PostgREST directo) a Internet; `docker-compose.yml` los enlaza únicamente a `127.0.0.1`.

---

## 2. Subir archivos y configurar variables (`.env`)

En tu VPS Hostinger (por SSH):

```bash
# Instalar Docker si aún no está instalado
curl -fsSL https://get.docker.com | sh

# Crear directorio de despliegue y copiar la carpeta backend/market_etl/
mkdir -p /opt/mercadito-backend
cd /opt/mercadito-backend
# (Sube aquí los archivos de backend/market_etl/ mediante scp, rsync o git pull)

cp .env.example .env
nano .env
```

En `.env`, define **contraseñas fuertes** y un secreto JWT de al menos **32 caracteres**:

```bash
openssl rand -hex 32   # Usa esta salida para PGRST_JWT_SECRET
```

---

## 3. Levantar PostgreSQL + PostgREST y Construir la Imagen ETL

```bash
cd /opt/mercadito-backend

# Levantar base de datos y API PostgREST (aplica automáticamente sql/001_market_analysis_schema.sql)
docker compose up -d postgres postgrest

# Construir la imagen Python del ETL diario
docker compose --profile etl build market_etl
```

Verifica la contraseña del rol `authenticator` para que coincida con `.env`:

```bash
docker exec -it mercadito_postgres psql -U mercadito -d mercadito_db -c "SELECT count(*) FROM market_catalog_products;"
```

### Cargar boletín de prueba / primera ingesta manual

```bash
# Prueba usando el archivo oficial del 25 Nov 2026
docker compose --profile etl run --rm market_etl --help
docker compose --profile etl run --rm --entrypoint python market_etl etl/sync_agricultura_prices.py --local-file etl/sample_agricultura_2026_11_25.csv

# Ejecutar sincronización en vivo (precios + 5 fuentes de noticias)
docker compose --profile etl run --rm market_etl
```

---

## 4. Exponer PostgREST con HTTPS usando Nginx + Certbot

En el VPS:

```bash
sudo apt update && sudo apt install -y nginx certbot python3-certbot-nginx
sudo nano /etc/nginx/sites-available/api.tudominio.com
```

Pega esta configuración:

```nginx
server {
    listen 80;
    server_name api.tudominio.com;

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;

        # Caché ligero para lecturas GET masivas de usuarios
        proxy_cache_valid 200 5m;
    }
}
```

Activa el sitio y el certificado SSL gratuito:

```bash
sudo ln -s /etc/nginx/sites-available/api.tudominio.com /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d api.tudominio.com
```

Prueba el endpoint desde cualquier navegador o `curl`:

```bash
curl "https://api.tudominio.com/mv_latest_market_prices?select=code,parent_group,canonical_name,market_channel,unit_label,avg_price_rd&limit=5"
```

---

## 5. Programar el Cron Diario Automático en Hostinger

Configura el huso horario del servidor a República Dominicana y agrega la tarea en `crontab`:

```bash
sudo timedatectl set-timezone America/Santo_Domingo
crontab -e
```

Agrega estas dos líneas (ejecución **8:30 AM** y **1:30 PM** todos los días, con log rotado):

```cron
30 8,13 * * * cd /opt/mercadito-backend && /usr/bin/docker compose --profile etl run --rm market_etl >> /var/log/mercadito_etl.log 2>&1
```

---

## 6. Conectar la App Flutter (`app_mercadito`) a tu Servidor

La aplicación Flutter ya incluye `PostgrestMarketDataRepository` con respaldo automático offline (`SeedMarketDataRepository`). Solo debes compilar o ejecutar pasando la URL pública HTTPS de tu PostgREST mediante `--dart-define`:

```bash
flutter run --dart-define=POSTGREST_BASE_URL=https://api.tudominio.com
```

O al generar el APK/AAB de producción:

```bash
flutter build apk --release --dart-define=POSTGREST_BASE_URL=https://api.tudominio.com
```
