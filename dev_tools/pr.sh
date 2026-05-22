#!/usr/bin/env bash
set -e

echo "=== Sofle Pico PR Submission Script ==="
echo "Did you flash the keyboard and verify the power-on bug is fully resolved?"
read -p "Continue with PR submission? (y/n) " -n 1 -r
echo ""
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 1
fi

GH_TOKEN=${GH_TOKEN:-"Enter_Token_Here"}
USERNAME=$(curl -s -H "Authorization: token $GH_TOKEN" https://api.github.com/user | grep -oP '"login": "\K[^"]+')

if [ -z "$USERNAME" ]; then
    echo "Failed to authenticate with GitHub. Token might be invalid or expired."
    exit 1
fi

echo "Authenticated as $USERNAME"
echo "Creating fork of JellyTitan/Sofle-Pico on your account..."

curl -s -X POST -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" https://api.github.com/repos/JellyTitan/Sofle-Pico/forks > /dev/null

echo "Waiting a few seconds for GitHub to create the fork..."
sleep 5

echo "Creating branch fix-rp2040-split-boot and committing config.h fix..."
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." >/dev/null 2>&1 && pwd)"
cd "$REPO_DIR"
git checkout main || true
git checkout -b fix-rp2040-split-boot || true
git add qmk/sofle_pico/config.h
git add Sofle_Pico/Firmware/sofle_pico_default_via_LH.uf2
git add Sofle_Pico/Firmware/sofle_pico_default_via_RH.uf2
git reset HEAD -- dev_tools/ 2>/dev/null || true
git commit -m "fix(qmk): solve rp2040 intermittent split boot issue

Added SPLIT_WATCHDOG_ENABLE and USB timeout configurations to config.h
to resolve intermittent communication failures (power-on bug) commonly
seen on RP2040 split keyboards when both halves boot simultaneously.

This prevents the primary side from silently dropping initialization
if USB enumeration takes too long during cold boot.

Recompiled LH/RH firmware files include the fix so users can
drag-and-drop flash without building from source." || true

echo "Pushing branch to your fork..."
# Add or update remote using the token
git remote add fork "https://$USERNAME:$GH_TOKEN@github.com/$USERNAME/Sofle-Pico.git" || git remote set-url fork "https://$USERNAME:$GH_TOKEN@github.com/$USERNAME/Sofle-Pico.git"
git push -u -f fork fix-rp2040-split-boot

echo "Opening Pull Request to JellyTitan/Sofle-Pico..."
PR_RESPONSE=$(curl -s -X POST \
  -H "Authorization: token $GH_TOKEN" \
  -H "Accept: application/vnd.github.v3+json" \
  -d "{\"title\":\"fix: solve RP2040 intermittent split boot power-on issue\",\
      \"body\":\"## Problem\\n\\nRP2040-based split keyboards (like the Sofle Pico) can fail to initialize communication between halves on cold boot due to USB enumeration timing issues (VBUS detection race condition).\\n\\n## Fix\\n\\nAdded \`SPLIT_WATCHDOG_ENABLE\` and USB timeout configurations to \`config.h\`:\\n- \`SPLIT_WATCHDOG_ENABLE\` — restarts the slave half if communication drops\\n- \`SPLIT_WATCHDOG_TIMEOUT 3000\` — 3s watchdog timeout\\n- \`SPLIT_USB_TIMEOUT 2500\` — 2.5s USB detection window\\n- \`SPLIT_USB_TIMEOUT_POLL 10\` — 10ms poll interval\\n\\n## Included\\n\\n- Updated \`qmk/sofle_pico/config.h\`\\n- Recompiled \`Sofle_Pico/Firmware/sofle_pico_default_via_LH.uf2\` and \`sofle_pico_default_via_RH.uf2\` with the fix baked in for drag-and-drop flashing.\",\
      \"head\":\"$USERNAME:fix-rp2040-split-boot\",\
      \"base\":\"main\"}" \
  https://api.github.com/repos/JellyTitan/Sofle-Pico/pulls)

# Extract URL using grep
PR_URL=$(echo "$PR_RESPONSE" | grep -oP '"html_url": "\K[^"]+' | head -1)

if [ ! -z "$PR_URL" ]; then
    echo ""
    echo "=== Success! ==="
    echo "PR successfully opened here: $PR_URL"
else
    echo ""
    echo "Failed to create PR. Maybe it already exists? See response:"
    echo "$PR_RESPONSE"
fi
