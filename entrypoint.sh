#!/usr/bin/env bash
set -euo pipefail

# ─── Defaults ────────────────────────────────────────────────────────────────
STEAMCMD_DIR="/home/steam/steamcmd"
SERVER_DIR="${SERVER_DIR:-/home/steam/dragonwilds-server}"
STEAM_APP_ID="4019830"
UPDATE_ON_BOOT="${UPDATE_ON_BOOT:-true}"
BACKUP_ENABLED="${BACKUP_ENABLED:-true}"
BACKUP_DIR="${BACKUP_DIR:-/home/steam/backups}"
BACKUP_INTERVAL="${BACKUP_INTERVAL:-3600}"  # seconds between backups
BACKUP_MAX_COUNT="${BACKUP_MAX_COUNT:-24}"  # number of backups to keep

# Mandatory config — fail immediately with a clear message if not set
OWNER_ID="${OWNER_ID:?ERROR: OWNER_ID must be set (your RuneScape: Dragonwilds Player ID, found in Settings)}"
SERVER_NAME="${SERVER_NAME:?ERROR: SERVER_NAME must be set}"
DEFAULT_WORLD_NAME="${DEFAULT_WORLD_NAME:?ERROR: DEFAULT_WORLD_NAME must be set}"
ADMIN_PASSWORD="${ADMIN_PASSWORD:?ERROR: ADMIN_PASSWORD must be set}"

# Optional config
WORLD_PASSWORD="${WORLD_PASSWORD:-}"  # empty = public server

# ─── Step 1: Install / Update via SteamCMD ───────────────────────────────────
if [[ "${UPDATE_ON_BOOT,,}" == "true" ]]; then
    echo "[entrypoint] Running SteamCMD to install/update app ${STEAM_APP_ID}..."
    "${STEAMCMD_DIR}/steamcmd.sh" \
        +force_install_dir "${SERVER_DIR}" \
        +login anonymous \
        +app_update "${STEAM_APP_ID}" validate \
        +quit
    echo "[entrypoint] SteamCMD finished."
else
    echo "[entrypoint] UPDATE_ON_BOOT=false — skipping SteamCMD update."
    if [[ ! -f "${SERVER_DIR}/steamapps/appmanifest_${STEAM_APP_ID}.acf" ]]; then
        echo "ERROR: Server not installed at ${SERVER_DIR} and UPDATE_ON_BOOT=false."
        echo "       Set UPDATE_ON_BOOT=true on first run, or mount a pre-populated volume."
        exit 1
    fi
fi

# ─── Step 2: Discover the server binary ──────────────────────────────────────
# UE5 servers ship with a shell wrapper (.sh) that sets LD_LIBRARY_PATH and
# calls the actual ELF binary. The wrapper is the correct entry point.
# Search order: canonical UE5 name → .sh wrapper → any *Server binary → fallback.

BINARY=""
BINARY_DIR="${SERVER_DIR}/RSDragonwilds/Binaries/Linux"

# Priority 1: Exact canonical UE5 binary name
if [[ -x "${BINARY_DIR}/RSDragonwildsServer" ]]; then
    BINARY="${BINARY_DIR}/RSDragonwildsServer"

# Priority 2: Shell wrapper in canonical location (sets LD_LIBRARY_PATH)
elif WRAPPER=$(find "${BINARY_DIR}" -maxdepth 1 -name "*.sh" -executable 2>/dev/null | head -1) \
     && [[ -n "${WRAPPER}" ]]; then
    BINARY="${WRAPPER}"

# Priority 3: Any *Server executable in canonical location
elif SERVER_BIN=$(find "${BINARY_DIR}" -maxdepth 1 -name "*Server" -executable 2>/dev/null | head -1) \
     && [[ -n "${SERVER_BIN}" ]]; then
    BINARY="${SERVER_BIN}"

# Priority 4: Fallback — search the whole server dir for any Dragonwilds .sh script
elif FALLBACK=$(find "${SERVER_DIR}" -maxdepth 4 -name "RSDragonwilds*.sh" -executable 2>/dev/null | head -1) \
     && [[ -n "${FALLBACK}" ]]; then
    BINARY="${FALLBACK}"
fi

if [[ -z "${BINARY}" ]]; then
    echo "ERROR: Could not find a server binary under ${SERVER_DIR}."
    echo "       Listing executables found:"
    find "${SERVER_DIR}" -maxdepth 5 \( -name "*.sh" -o -name "*Server" \) 2>/dev/null | head -30
    exit 1
fi

echo "[entrypoint] Using server binary: ${BINARY}"

# ─── Step 3: Generate DedicatedServer.ini ────────────────────────────────────
CONFIG_DIR="${SERVER_DIR}/RSDragonwilds/Saved/Config/Linux"
CONFIG_FILE="${CONFIG_DIR}/DedicatedServer.ini"
mkdir -p "${CONFIG_DIR}"

echo "[entrypoint] Writing config to ${CONFIG_FILE}..."
cat > "${CONFIG_FILE}" <<EOF
[ServerSettings]
OwnerId=${OWNER_ID}
ServerName=${SERVER_NAME}
DefaultWorldName=${DEFAULT_WORLD_NAME}
AdminPassword=${ADMIN_PASSWORD}
WorldPassword=${WORLD_PASSWORD}
EOF

echo "[entrypoint] Config written."

# ─── Step 4: Start backup loop (background) ──────────────────────────────────
if [[ "${BACKUP_ENABLED,,}" == "true" ]]; then
    mkdir -p "${BACKUP_DIR}"
    (
        # Wait for the server to start before taking the first backup
        sleep "${BACKUP_INTERVAL}"
        while true; do
            TIMESTAMP=$(date +%Y%m%d_%H%M%S)
            DEST="${BACKUP_DIR}/saves_${TIMESTAMP}"
            echo "[backup] Creating backup: ${DEST}..."
            if cp -a "${SERVER_DIR}/RSDragonwilds/Saved/Savegames" "${DEST}" 2>/dev/null; then
                echo "[backup] Backup complete."
            else
                echo "[backup] WARNING: backup failed (saves directory may not exist yet)."
            fi
            # Prune old backups, keeping only the most recent BACKUP_MAX_COUNT
            ls -1dt "${BACKUP_DIR}"/saves_* 2>/dev/null \
                | tail -n +"$((BACKUP_MAX_COUNT + 1))" \
                | xargs -r rm -rf
            sleep "${BACKUP_INTERVAL}"
        done
    ) &
    echo "[entrypoint] Backup loop started (interval: ${BACKUP_INTERVAL}s, keep last: ${BACKUP_MAX_COUNT})."
else
    echo "[entrypoint] BACKUP_ENABLED=false — skipping backup loop."
fi

# ─── Step 5: Launch the server ───────────────────────────────────────────────
echo "[entrypoint] Starting RSDragonwilds dedicated server..."

# exec replaces the shell with the server process as PID 1,
# so Docker SIGTERM propagates correctly for clean saves on shutdown.
exec "${BINARY}" -log -NewConsole
