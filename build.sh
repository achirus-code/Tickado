#!/bin/bash
# Baut Tickado.app (Release) im Projektordner.
set -euo pipefail
cd "$(dirname "$0")"

# App-Icon einmalig erzeugen
if [[ ! -f Resources/AppIcon.icns ]]; then
    swift Scripts/make-icon.swift Resources/AppIcon.icns
fi

swift build -c release
APP=Tickado.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Tickado "$APP/Contents/MacOS/Tickado"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Mit festem Zertifikat signieren, sonst ad hoc. Ad-hoc-Signaturen ändern sich bei jedem Build,
# dann fragt der Schlüsselbund nach jedem Update erneut nach dem API-Key.
IDENTITY="${TICKADO_SIGN_IDENTITY:-$(security find-identity -v -p codesigning \
    | grep -E '"(Developer ID Application|Apple Development):' | head -1 | awk '{print $2}')}"
codesign --force --sign "${IDENTITY:--}" "$APP" >/dev/null
echo "Signiert mit: ${IDENTITY:-ad hoc}"
echo "Fertig: $(pwd)/$APP"

# Mit "./build.sh install" nach /Applications installieren und starten
if [[ "${1:-}" == "install" ]]; then
    pkill -x Tickado || true
    rm -rf "/Applications/$APP"
    ditto "$APP" "/Applications/$APP"
    echo "Installiert: /Applications/$APP"
    open "/Applications/$APP"
fi
