#!/usr/bin/env bash
# Vuelve a compilar la app web (Flutter) y la deja en deploy/web para publicarla.
# Ejecútalo en tu PC (con Flutter instalado) después de cambiar el código de mobile/.
set -euo pipefail
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ/mobile"
flutter pub get
flutter build web --release --no-web-resources-cdn
mkdir -p "$RAIZ/deploy/web"
cp -r build/web/. "$RAIZ/deploy/web/"
echo "Listo: deploy/web actualizado. Súbelo al servidor y reinicia con:"
echo "  docker compose -f docker-compose.prod.yml --env-file .env.production up -d"
