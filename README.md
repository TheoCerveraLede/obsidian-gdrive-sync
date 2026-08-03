# Sync bidireccional de Obsidian ↔ nube (rclone bisync + systemd)

Sincronización bidireccional real de una bóveda de Obsidian con un remoto de
`rclone` (Google Drive, OneDrive, Dropbox, S3, etc.). Automatizada con un timer
de systemd cada 5 minutos, más un hook best-effort de apagado.

Pensado para Linux con systemd (probado en Fedora). Obsidian puede estar
instalado como Flatpak o nativo — da igual, esto sincroniza la carpeta de la
bóveda en disco.

- **Sync:** `rclone` (instalalo con el gestor de paquetes de tu distro:
  `sudo dnf install rclone`, `sudo apt install rclone`, `sudo pacman -S rclone`…)
- **Remoto:** cualquiera soportado por rclone, configurado con `rclone config`.

### Por qué `bisync` y no otra cosa

- `rclone sync` → unidireccional, pisa un lado con el otro. No sirve.
- `rclone mount` → riesgoso para Obsidian, que escribe muchos archivos chicos
  seguido (índices de búsqueda, `workspace.json`).
- `rclone bisync` → bidireccional real. **Es el elegido.**

---

## ⚙️ Qué tenés que configurar (imprescindible)

Todo lo específico de tu equipo está parametrizado. Antes de instalar, ajustá:

### 1. En `bin/sync-obsidian.sh` — bloque `CONFIGURACIÓN` arriba del todo

| Variable | Qué es | Cómo averiguar el valor |
|---|---|---|
| `REMOTE` | Nombre del remoto de rclone | El que pusiste en `rclone config`; listalos con `rclone listremotes` |
| `VAULT_LOCAL` | Carpeta local de la bóveda | Ruta a la carpeta de tu bóveda en disco. Puede llevar espacios |
| `VAULT_REMOTE` | Ruta de la bóveda dentro del remoto | Verificá el nombre exacto con `rclone lsf "$REMOTE:" --dirs-only` (rclone distingue mayúsculas/minúsculas) |
| `LOG_FILE` | Dónde escribir el log | Dejalo como está salvo que quieras otra ruta |
| `EXCLUDES` | Patrones a excluir | Ver nota sobre `live-wallpaper` abajo. Dejá `EXCLUDES=()` si no querés excluir nada |

> **Nota sobre `EXCLUDES`:** viene con
> `--exclude ".obsidian/plugins/live-wallpaper/**"` porque ese plugin reescribe
> su `data.json` constantemente y rompe bisync (ver Troubleshooting #1). Si no
> usás ese plugin no molesta dejarlo. Si otro plugin tuyo tiene el mismo
> problema, agregá otra línea `--exclude "..."` al array.

### 2. En `systemd-system/sync-obsidian-shutdown.service` — reemplazá placeholders

Solo si vas a instalar el hook de apagado (paso opcional). Reemplazá:

| Placeholder | Valor | Cómo averiguarlo |
|---|---|---|
| `__USER__` | tu usuario | `whoami` |
| `__GROUP__` | tu grupo (normalmente = usuario) | `id -gn` |
| `__HOME__` | tu home | `echo $HOME` (ej: `/home/tuusuario`) |

### 3. Las unidades de usuario NO necesitan edición

`systemd-user/sync-obsidian.service` y `.timer` usan `%h` (systemd lo expande a
tu home automáticamente). No hay nada que tocar ahí.

---

## Archivos y dónde va cada uno

```
obsidian-gdrive-sync/
├── README.md                                  (este archivo)
├── bin/
│   └── sync-obsidian.sh              →  ~/.local/bin/sync-obsidian.sh
├── systemd-user/
│   ├── sync-obsidian.service        →  ~/.config/systemd/user/sync-obsidian.service
│   └── sync-obsidian.timer          →  ~/.config/systemd/user/sync-obsidian.timer
├── systemd-system/
│   └── sync-obsidian-shutdown.service →  /etc/systemd/system/sync-obsidian-shutdown.service
└── bashrc-snippet.sh                 →  (pegar el alias al final de ~/.bashrc)
```

---

## Instalación paso a paso

### 0. Prerrequisitos

```bash
# instalá rclone con tu gestor (ejemplo Fedora):
sudo dnf install rclone

rclone config                    # crear el remoto (anotá el nombre)
rclone listremotes               # confirmar el nombre del remoto
rclone lsf "TU_REMOTO:" --dirs-only   # confirmar la ruta de la bóveda
```

### 1. Script de sync (ya configurado en el paso ⚙️.1)

```bash
mkdir -p ~/.local/bin ~/.local/share
cp bin/sync-obsidian.sh ~/.local/bin/sync-obsidian.sh
chmod +x ~/.local/bin/sync-obsidian.sh
```

### 2. Primer setup — resync inicial (OBLIGATORIO, una sola vez)

La primera vez que se enlazan dos carpetas con contenido preexistente hay que
correr un `--resync` para que bisync arme sus listados de referencia. Reemplazá
las rutas por las tuyas:

```bash
rclone bisync "$HOME/RUTA/A/TU/BOVEDA" "TU_REMOTO:RUTA/EN/EL/REMOTO" \
  --resync --create-empty-src-dirs --compare size,modtime,checksum -v
```

> Después de este primer resync **nunca más** uses `--resync` en el uso normal.
> Solo se vuelve a usar para recuperación de errores (ver Troubleshooting).

### 3. Alias en bashrc

```bash
echo "alias obsidiansync='~/.local/bin/sync-obsidian.sh'" >> ~/.bashrc
source ~/.bashrc
```

### 4. Timer de systemd (usuario) — corre cada 5 min

```bash
mkdir -p ~/.config/systemd/user
cp systemd-user/sync-obsidian.service ~/.config/systemd/user/
cp systemd-user/sync-obsidian.timer   ~/.config/systemd/user/

systemctl --user daemon-reload
systemctl --user enable --now sync-obsidian.timer
```

Para que corra aunque no haya sesión gráfica abierta (lingering):

```bash
sudo loginctl enable-linger "$USER"
```

Verificar:

```bash
systemctl --user list-timers | grep obsidian
systemctl --user status sync-obsidian.service
```

### 5. Hook de apagado (best-effort, OPCIONAL)

Primero editá los placeholders (paso ⚙️.2), después:

```bash
sudo cp systemd-system/sync-obsidian-shutdown.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now sync-obsidian-shutdown.service
```

> **Limitación:** si la red ya se cortó, o hay demasiados cambios, puede no
> completar a tiempo. No es una garantía. Acostumbrate a correr `obsidiansync`
> a mano antes de apagar; este hook es un extra.

---

## Uso normal

1. Editás/borrás notas en Obsidian.
2. Corrés `obsidiansync` (o esperás el timer de 5 min).
3. El script no imprime nada por diseño; todo va al log. Revisalo con:
   ```bash
   tail -n 30 ~/.local/share/rclone-obsidian.log
   ```
4. Verificás en tu nube que los cambios llegaron.

---

## Personalización opcional

- **Cambiar el intervalo del timer:** editá `OnUnitActiveSec=5min` en
  `sync-obsidian.timer` (ej: `2min`, `10min`). Después de cambiarlo:
  `systemctl --user daemon-reload && systemctl --user restart sync-obsidian.timer`.
- **Distinto nombre de log o de script:** si renombrás el script, acordate de
  ajustar la ruta en las tres unidades systemd y en el alias.

---

## Troubleshooting (ya resuelto — para no repetir)

### 1. Bisync se rompe por archivo modificado durante la subida

**Síntoma en el log:** `source file is being updated (mod time changed...)`,
seguido de `Bisync critical error` y `Bisync aborted. Must run --resync to recover.`

**Causa:** un plugin de Obsidian (típicamente `live-wallpaper`) reescribe su
`data.json` muy seguido. Si cambia mientras rclone lo sube, el remoto rechaza la
subida y bisync aborta, dejando corruptos los archivos de referencia en
`~/.cache/rclone/bisync/`.

**Solución permanente (ya en el script):** excluir el plugin con
`--exclude ".obsidian/plugins/NOMBRE-DEL-PLUGIN/**"` en el array `EXCLUDES`.

### 2. "cannot find prior Path1 or Path2 listings" en cada corrida

Consecuencia directa del error 1. Bisync queda inutilizable hasta reparar
(ver punto 3).

### 3. Reparar sin perder los borrados hechos en local

Un `--resync` normal **no borra nada**: si un archivo existe solo en el remoto,
lo trae de vuelta (revierte borrados locales). Para que **el disco local sea la
fuente de verdad** y los borrados locales se repliquen en el remoto:

**Primero** verificá qué se va a borrar en el remoto (reemplazá rutas):

```bash
diff <(rclone lsf "$HOME/RUTA/A/TU/BOVEDA" -R | sort) \
     <(rclone lsf "TU_REMOTO:RUTA/EN/EL/REMOTO" -R | sort)
```

Las líneas con `>` son archivos que están **solo en el remoto** — eso es lo que
se va a eliminar. Confirmá que son exactamente los borrados intencionales.

**Después** reparás con `path1` (local) como fuente de verdad:

```bash
rclone bisync "$HOME/RUTA/A/TU/BOVEDA" "TU_REMOTO:RUTA/EN/EL/REMOTO" \
  --resync --resync-mode path1 \
  --create-empty-src-dirs --compare size,modtime,checksum \
  --exclude ".obsidian/plugins/live-wallpaper/**" \
  -v
```

### 4. Papelera de Obsidian (comportamiento esperado)

Por defecto Obsidian mueve las notas borradas a `.trash/` dentro de la bóveda en
vez de eliminarlas de verdad. Es correcto, y bisync lo sincroniza como cualquier
archivo (aparece en `.trash/` en el remoto). Para que el borrado sea definitivo,
cambiá en Obsidian:

`Configuración → Archivos y enlaces → Ubicación de archivos eliminados →
Eliminar permanentemente`.

---

## Pendiente / a validar

- Confirmar con una nota de prueba que crear + borrar en Obsidian se refleja
  bien en el remoto tras una reparación con `--resync-mode path1`.
- Evaluar bajar el intervalo del timer (por defecto 5 min) para achicar la
  ventana de riesgo ante apagados inesperados.
