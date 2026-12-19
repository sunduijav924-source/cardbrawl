#!/usr/bin/env bash
# itch.io-д зориулсан build: Web (хөтөч дээр тоглох) + Windows/Linux (татаж авах, онлайн тоглоомтой).
# Үр дүн: builds/itch/CardBrawl-web.zip, CardBrawl-windows.zip, CardBrawl-linux.zip
# Ажиллуулах: tools/export_itch.sh   (төслийн үндсэн хавтаснаас)
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=builds/itch
if grep -q 'const SIGNAL_URL := ""' scripts/game.gd; then
	echo "!! Game.SIGNAL_URL хоосон: вэб хувилбарт онлайн ажиллахгүй (README → «Вэб дээр»)"
fi
rm -rf builds/web builds/windows builds/linux "$OUT"
mkdir -p builds/web builds/windows builds/linux "$OUT"
touch builds/.gdignore  # builds/ доторх файлыг Godot import хийхгүй

for preset in Web Windows Linux; do
	echo "== $preset"
	if ! godot --headless --path . --export-release "$preset"; then
		echo "!! $preset export амжилтгүй (export template суусан эсэхийг шалгана уу)"
	fi
done

# Web: index.html нь zip-ийн үндсэнд байх ёстой (itch.io шаардлага)
[ -f builds/web/index.html ] && (cd builds/web && zip -qr "../../$OUT/CardBrawl-web.zip" .)
[ -f builds/windows/CardBrawl.exe ] && (cd builds/windows && zip -qr "../../$OUT/CardBrawl-windows.zip" .)
[ -f builds/linux/CardBrawl.x86_64 ] && (cd builds/linux && chmod +x CardBrawl.x86_64 && zip -qr "../../$OUT/CardBrawl-linux.zip" .)

ls -lh "$OUT"
