#!/bin/bash
#
# sync-obsidian.sh
# Sincronización bidireccional de una bóveda de Obsidian con un remoto de
# rclone (Google Drive u otro) usando `rclone bisync`.
#
# Destino final: ~/.local/bin/sync-obsidian.sh   (chmod +x)
#
# NO usar --resync acá. --resync es SOLO para el setup inicial o para
# recuperación de errores (ver README).

# ─────────────────────────────────────────────────────────────────────
# CONFIGURACIÓN — editá SOLO este bloque
# ─────────────────────────────────────────────────────────────────────

# Nombre del remoto de rclone (el que creaste con `rclone config`).
REMOTE="gdrive"

# Carpeta local de la bóveda. Puede tener espacios (van entre comillas).
VAULT_LOCAL="$HOME/Documents/obsidian drive/FACULTAD"

# Ruta de la bóveda DENTRO del remoto (sin el nombre del remoto ni los ":").
# rclone distingue mayúsculas/minúsculas: confirmá con
#   rclone lsf "$REMOTE:" --dirs-only
VAULT_REMOTE="obsidian drive/FACULTAD"

# Archivo de log.
LOG_FILE="$HOME/.local/share/rclone-obsidian.log"

# Exclusiones (una entrada --exclude por patrón). Dejá el array vacío
# (EXCLUDES=()) si no querés excluir nada. El live-wallpaper viene excluido
# por defecto porque reescribe su data.json y rompe bisync (ver README).
EXCLUDES=(
  --exclude ".obsidian/plugins/live-wallpaper/**"
)

# ─────────────────────────────────────────────────────────────────────
# No hace falta tocar nada de acá para abajo.
# ─────────────────────────────────────────────────────────────────────

rclone bisync "$VAULT_LOCAL" "${REMOTE}:${VAULT_REMOTE}" \
  --create-empty-src-dirs \
  --compare size,modtime,checksum \
  "${EXCLUDES[@]}" \
  --log-file "$LOG_FILE" \
  -v
