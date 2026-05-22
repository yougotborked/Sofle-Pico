#!/bin/bash
# Sofle Pico RTC Sync Server
# Serves the WebHID tool on http://localhost:8765

# Kill any existing server on this port
fuser -k 8765/tcp 2>/dev/null || true

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT=8765
URL="http://localhost:$PORT/webhid_rtc_sync.html"

echo "==============================================="
echo "   SOFLE PICO RTC SYNC SERVER"
echo "==============================================="
echo "IMPORTANT: Use HTTP (not HTTPS) to avoid errors."
echo ""
echo "Open this link in Chrome:"
echo "$URL"
echo "==============================================="
echo ""

# Try to open the browser automatically
(sleep 1 && xdg-open "$URL" 2>/dev/null || google-chrome "$URL" 2>/dev/null || chromium-browser "$URL" 2>/dev/null) &

# Start the server
cd "$SCRIPT_DIR"
python3 -m http.server $PORT
