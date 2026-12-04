#!/bin/sh
# Holt den neuesten Stand von GitHub und lädt web/ per butler zu itch.io hoch.
# Einmalig: butler installieren (https://itch.io/docs/butler/) und "butler login" ausführen.
# Aufruf:  ./itch-upload.sh benutzername/spielname
set -e
TARGET="${1:?Aufruf: ./itch-upload.sh benutzername/spielname}"
cd "$(dirname "$0")"
git pull --ff-only
butler push web "$TARGET:html5" --ignore "*.gz" --ignore ".gdignore" --ignore "*.import" \
  --userversion "$(git rev-parse --short HEAD)"
