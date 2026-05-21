#!/bin/bash
# DevDrive — Tunnel Helper
# Start een Cloudflare Tunnel voor de lokale WebSocket server

PORT="${WS_PORT:-3001}"

echo "🚇 DevDrive Tunnel starten op poort $PORT..."
echo "Zorg dat cloudflared is geïnstalleerd: brew install cloudflare/cloudflare/cloudflared"
echo ""

cloudflared tunnel --url "http://localhost:${PORT}" 2>&1 | while IFS= read -r line; do
  echo "$line"
  # Extract de tunnel URL en sla hem op
  if echo "$line" | grep -qE 'https://[a-z0-9\-]+\.trycloudflare\.com'; then
    TUNNEL_URL=$(echo "$line" | grep -oE 'https://[a-z0-9\-]+\.trycloudflare\.com')
    WS_URL="${TUNNEL_URL/https:\/\//wss://}"
    echo ""
    echo "✅ Tunnel actief!"
    echo "   WebSocket URL: $WS_URL"
    echo "   Kopieer deze URL naar de Flutter app config of het dashboard"
    echo "$WS_URL" > /tmp/devdrive-tunnel-url.txt
  fi
done
