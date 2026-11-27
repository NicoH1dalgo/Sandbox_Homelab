#!/bin/bash
# ==============================================================================
# Wazuh FIM Red Team Lab  -  "SHADOW MOSES INCIDENT" (v2 - stealth)
# ENDAST for din egen isolerade labbmiljo (Ubuntu + Wazuh). Stadas upp i slutet.
#
# v2 lagger till fler evasion-knep for att trycka pa FIM-tackningen:
#   - payload i /dev/shm (minne) istallet for /etc -> blind spot om du bara
#     bevakar /etc och /home
#   - dold dotfile-katalog i /home for att smalta in
#   - snabb create->delete i /etc for att hinna mellan schemalagda scans
#   - timestomp pa hela lyan (aterstaller mtime)
# Echo-raderna ar bara referenser - den som kor far lista ut resten via Wazuh.
# Kor med:  sudo ./redteam_fim_lab.sh --run
# ==============================================================================

set -u
[[ "${1:-}" == "--run" ]] || { echo "The Colossus slumbers. Awaken it: sudo $0 --run"; exit 1; }

RID="$(tr -dc 'a-z0-9' </dev/urandom | head -c 4)"
VILLAIN="sephiroth-${RID}"               # simulerad angripare (ny lokal anvandare)
LAIR="/etc/shadow_moses_${RID}"          # FIM-mal i /etc
HIDE="/home/${VILLAIN}/.config/midgar"   # dold dotfile-katalog i /home
GHOST="/dev/shm/jenova_${RID}.bin"       # payload i minne - FIM blind spot
MASTER_KEY="/etc/sudoers.d/${VILLAIN}"   # NOPASSWD sudo (persistence)
sleep_random() { sleep "$((RANDOM % 3 + 1))"; }

echo "[***] A God has entered the server... (id=${RID})"

# --- Persistence: skapa anvandare + sudo-rattigheter ---
echo "[+] A challenger approaches: ${VILLAIN}"
useradd -m "$VILLAIN"
usermod -aG sudo "$VILLAIN"
echo "${VILLAIN} ALL=(ALL) NOPASSWD: ALL" | tee "$MASTER_KEY" >/dev/null
chmod 440 "$MASTER_KEY"
sleep_random

# --- Collection: filer i /etc + dold katalog i /home ---
echo "[+] It's-a me..."
mkdir -p "$LAIR" "$HIDE"
echo "materia: fire lv1"   > "$LAIR/materia.conf"      # create i /etc
echo "materia: fire lv2"  >> "$LAIR/materia.conf"      # modify
echo "lifestream notes"    > "$HIDE/secret.cfg"        # gomd i .config -> smalter in
sleep_random

# --- Evasion 1: payload i /dev/shm (minne, ofta obevakat av FIM) ---
echo "[~] Summoning meteor..."
echo "SIMULATED payload - lab only" > "$GHOST"         # syns ej om FIM bara bevakar /etc + /home
sleep_random

# --- Evasion 2: snabb create -> delete i /etc (hinna mellan scans) ---
echo "[!] Omnislash!"
FLASH="$LAIR/limit_break_$(date +%s%N).tmp"
echo "transient" > "$FLASH"                            # finns < 1s
rm -f "$FLASH"                                         # fangas bara av realtime/whodata
sleep_random

# --- Evasion 3: timestomp pa hela lyan (aterstaller mtime) ---
echo "[!] ZA WARUDO! Toki wo tomare..."
touch -r /etc/hostname "$LAIR" "$LAIR/materia.conf"    # tidsstampel ser orord ut
sleep_random

# --- Cleanup: ta bort allt (genererar delete-events) ---
echo "[-] Nothing is true. Everything is permitted."
rm -rf "$LAIR"
rm -f "$GHOST" "$MASTER_KEY"
userdel -r "$VILLAIN" 2>/dev/null || true             # tar aven bort /home + dold katalog

echo "[***] GAME OVER (id=${RID}) - head to the Wazuh dashboard."
