# RuneScape: Dragonwilds — Dedicated Server (Docker)

Runs a RuneScape: Dragonwilds dedicated server in Docker via SteamCMD. On each start the container installs/updates the server automatically and writes the config from environment variables.

## Requirements

- Docker & Docker Compose
- A RuneScape: Dragonwilds **Player ID** (found in-game: Settings menu, bottom of the screen)

## Quick Start

1. Copy the example env file and fill in your values:

   ```sh
   cp .env.example .env
   ```

2. Edit `.env`:

   ```env
   OWNER_ID=your_player_id_here
   SERVER_NAME=My Dragonwilds Server
   DEFAULT_WORLD_NAME=My World
   ADMIN_PASSWORD=changeme

   # Optional — leave empty for a public server
   WORLD_PASSWORD=

   # Port to expose on the host (default: 7777)
   SERVER_PORT=7777

   # Set to false to skip the update check on startup (faster restarts)
   UPDATE_ON_BOOT=true
   ```

3. Start the server:

   ```sh
   docker compose up -d
   ```

4. Follow logs:

   ```sh
   docker compose logs -f
   ```

## Configuration

All configuration is set via environment variables. The container writes `DedicatedServer.ini` at startup — **do not edit the file directly**, changes will be overwritten on the next restart.

| Variable | Required | Description |
|---|---|---|
| `OWNER_ID` | Yes | Your Dragonwilds Player ID |
| `SERVER_NAME` | Yes | Name of your server |
| `DEFAULT_WORLD_NAME` | Yes | Name of the world created on first run |
| `ADMIN_PASSWORD` | Yes | Password for the in-game Server Management tab |
| `WORLD_PASSWORD` | No | Join password — leave empty for a public server |
| `SERVER_PORT` | No | Host port to map to `7777/udp` (default: `7777`) |
| `UPDATE_ON_BOOT` | No | Run SteamCMD update on startup (default: `true`) |

## Memory Recommendations

The server requires approximately 2 GB base + 1 GB per player slot. Uncomment and adjust the `deploy.resources` block in [docker-compose.yml](docker-compose.yml):

| Players | Recommended Memory |
|---|---|
| 2 | 3 GB |
| 4 | 6 GB |
| 6 | 8 GB (max supported) |

## Persistent Volumes

| Volume | Path in container | Contents |
|---|---|---|
| `server_install` | `/home/steam/dragonwilds-server` | Game server files |
| `server_saves` | `…/Saved/Savegames` | World save files — **back this up** |
| `server_config` | `…/Saved/Config` | Generated config (read-only reference) |
| `server_logs` | `…/Saved/Logs` | Server logs |

## Moving a World to the Server

1. Stop the server: `docker compose down`
2. Copy your local save file into the `server_saves` volume:
   - Local save location (Windows): `C:\Users\<username>\AppData\Local\RSDragonwilds\Saved\SaveGames`
   - Target: the `server_saves` Docker volume (`…/Saved/Savegames`)
3. Start the server: `docker compose up -d`

The server loads the latest `.sav` file in `Savegames` on startup. If none exists, it creates a new world using `DEFAULT_WORLD_NAME`.

## Finding Your Server In-Game

1. Go to the **Worlds** screen → **Public** tab
2. Search for your exact **world name** (case-sensitive)

If your server doesn't appear:
- Confirm the mandatory env vars are set and the container is running
- Ensure you're on the latest game version
- Check the logs: `docker compose logs -f`

## Updating the Server

Restart the container — SteamCMD will pull the latest version automatically if `UPDATE_ON_BOOT=true`:

```sh
docker compose restart
```

## Stopping the Server

```sh
docker compose down
```

The server process runs as PID 1, so `docker compose down` sends SIGTERM directly to the game for a clean world save before shutdown.
