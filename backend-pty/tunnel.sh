#!/bin/bash
# DevDrive — Tunnel Helper
# Start een Cloudflare Tunnel en toon een QR code om te scannen met de app.
#
# Vereisten:
#   brew install cloudflare/cloudflare/cloudflared
#   brew install qrencode

PORT="${WS_PORT:-3001}"
AUTH_TOKEN="${AUTH_TOKEN:-devdrive-dev-token}"

print_qr() {
  local WS_URL="$1"
  # Codeer zowel de WS URL als het auth token in één scan: devdrive://url|token
  local PAYLOAD="devdrive://${WS_URL#wss://}|${AUTH_TOKEN}"

  echo ""
  echo "╔══════════════════════════════════════════════════╗"
  echo "║          📱 Scan met de DevDrive app             ║"
  echo "╠══════════════════════════════════════════════════╣"
  echo "║  $WS_URL"
  echo "╚══════════════════════════════════════════════════╝"
  echo ""

  # Genereer QR code in de terminal
  if command -v qrencode &>/dev/null; then
    qrencode -t UTF8 -m 2 "$PAYLOAD"
  else
    echo "⚠️  qrencode niet gevonden. Installeer via: brew install qrencode"
    echo "   Of kopieer de URL handmatig naar de app."
  fi

  echo ""
  echo "✅ Klaar! Scan de QR code met de DevDrive app vóórdat je in de auto stapt."
  echo "   De verbinding blijft actief zolang cloudflared draait."
  echo ""

  # Sla URL op voor andere tools
  echo "$WS_URL" > /tmp/devdrive-tunnel-url.txt
}

echo ""
echo "🚗 DevDrive — Tunnel starten op poort $PORT..."
echo ""

# Check of cloudflared beschikbaar is
if ! command -v cloudflared &>/dev/null; then
  echo "❌ cloudflared niet gevonden."
  echo "   Installeer via: brew install cloudflare/cloudflare/cloudflared"
  exit 1
fi

QR_SHOWN=false

cloudflared tunnel --url "http://localhost:${PORT}" 2>&1 | while IFS= read -r line; do
  # Verberg de ruwe cloudflared output tenzij het een fout is
  if echo "$line" | grep -qiE '(err|fail|fatal)'; then
    echo "⚠️  $line"
  fi

  # Detecteer de tunnel URL en toon de QR code (eenmalig)
  if [ "$QR_SHOWN" = false ] && echo "$line" | grep -qE 'https://[a-z0-9\-]+\.trycloudflare\.com'; then
    TUNNEL_URL=$(echo "$line" | grep -oE 'https://[a-z0-9\-]+\.trycloudflare\.com')
    WS_URL="${TUNNEL_URL/https:\/\//wss://}"
    QR_SHOWN=true
    print_qr "$WS_URL"
  fi
done
