# Beraflix

A self-hosted media stack in a single Docker Compose file: the *arr apps, qBittorrent and Jellyfin, with all download traffic routed through [Private Internet Access](https://www.privateinternetaccess.com/) over WireGuard.

- **Kill switch:** if the VPN tunnel goes down, traffic is blocked instead of leaving through your normal connection.
- **Automatic port forwarding:** the port assigned by PIA is applied to qBittorrent for you, and updated whenever it changes.
- **Automatic API keys:** the start script creates the Sonarr and Radarr keys and shares them with Unpackerr.

## Services

| Service | Purpose | Address | Behind VPN |
|---|---|---|---|
| [Jellyfin](https://jellyfin.org/) | Media server | `http://HOST_IP:8096` | No |
| [Radarr](https://radarr.video/) | Movies | `http://HOST_IP:7878` | Yes |
| [Sonarr](https://sonarr.tv/) | TV series | `http://HOST_IP:8989` | Yes |
| [Lidarr](https://lidarr.audio/) | Music | `http://HOST_IP:8686` | Yes |
| [Bazarr](https://www.bazarr.media/) | Subtitles | `http://HOST_IP:6767` | Yes |
| [Prowlarr](https://prowlarr.com/) | Indexer manager | `http://HOST_IP:9696` | Yes |
| [qBittorrent](https://www.qbittorrent.org/) | Torrent client | `http://HOST_IP:8080` | Yes |
| [FlareSolverr](https://github.com/FlareSolverr/FlareSolverr) | Cloudflare challenge proxy for Prowlarr | Internal, port 8191 | Yes |
| [Unpackerr](https://github.com/Unpackerr/unpackerr) | Extracts archived downloads | None | Yes |
| [vpn](https://github.com/thrnz/docker-wireguard-pia) | PIA WireGuard tunnel and firewall | None | n/a |
| `qbt-port-helper` | Copies the forwarded port into qBittorrent | None | Yes |

## Prerequisites

- A Linux host with WireGuard support in the kernel (5.6 or later)
- Docker Engine with the Compose v2 plugin
- An active PIA subscription
- `openssl`, used by the start script to generate API keys
- An NVIDIA GPU with the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html), for hardware transcoding in Jellyfin

**No NVIDIA GPU?** Remove `runtime: nvidia` and `NVIDIA_VISIBLE_DEVICES=all` from the `jellyfin` service in `docker-compose.yml`, otherwise Jellyfin will not start.

## Getting started

### 1. Clone and configure

```bash
git clone https://github.com/AleBera03/beraflix.git
cd beraflix
cp .env.example .env
```

Edit `.env`:

| Variable | What to set |
|---|---|
| `MEDIA_PATH` | Absolute path of the folder that will hold your media, without spaces |
| `TIMEZONE` | Your timezone, **including the `TZ=` prefix**, e.g. `TZ=Europe/Rome` |
| `VPN_ZONE` | PIA location id, e.g. `italy` ([list them](#choosing-a-vpn-location)) |
| `VPN_USER`, `VPN_PASS` | Your PIA credentials |
| `LOCAL_SUBNET` | Your LAN, e.g. `192.168.1.0/24`. Only this network can reach the web UIs behind the VPN |
| `PUID`, `PGID` | Owner of the media files (run `id` to find yours) |
| `HOST_IP` | LAN IP address of the host |
| `QBT_USER`, `QBT_PSW` | qBittorrent login. Leave the defaults for now, you will set them in step 3 |
| `SONARR_API_KEY`, `RADARR_API_KEY` | Leave as they are, the start script fills them in |

If a password contains `$` or other special characters, wrap it in single quotes: `VPN_PASS='pa$$word'`.

### 2. Start the stack

Run these from the repository folder, replacing the path with your `MEDIA_PATH`:

```bash
mkdir -p /your/media/path/arr/data/downloads/auto_extract
./start_service.sh
```

The script creates the media folders, sets the API keys and starts the containers. Everything behind the VPN waits until the tunnel is up.

### 3. Set the qBittorrent password

1. Get the temporary password from the logs:
   ```bash
   docker logs qbittorrent 2>&1 | grep -i password
   ```
2. Log in at `http://HOST_IP:8080` as `admin` and set your own password in the WebUI options.
3. Put the same credentials in `QBT_USER` and `QBT_PSW` in `.env`.
4. Run `./start_service.sh` again, so that the port helper can log in.

### 4. Check the VPN

```bash
curl -s https://ifconfig.me                           # your real IP
docker exec qbittorrent curl -s https://ifconfig.me   # must be different
docker logs --tail 5 qbt-port-helper                  # should show "Listen port set to ..."
```

### 5. Connect the apps

All the services behind the VPN share one network, so they reach each other at `localhost`.

| In | Configure |
|---|---|
| qBittorrent | Default save path: `/data/torrents` |
| Radarr | Root folder `/data/media/movies`, download client qBittorrent at `localhost:8080` |
| Sonarr | Root folder `/data/media/tv`, download client qBittorrent at `localhost:8080` |
| Lidarr | Root folder `/data/media/music`, download client qBittorrent at `localhost:8080` |
| Prowlarr | Apps: Prowlarr server `http://localhost:9696`, Radarr `http://localhost:7878`, Sonarr `http://localhost:8989`, Lidarr `http://localhost:8686` |
| Prowlarr | Indexer proxy: FlareSolverr at `http://localhost:8191/` |
| Bazarr | Radarr at `localhost:7878`, Sonarr at `localhost:8989` |
| Jellyfin | Libraries: `/media/movies`, `/media/tv`, `/media/music`, `/media/books` |

## Folder layout

```text
MEDIA_PATH/arr/data/          mounted as /data in the *arr apps
├── downloads/
│   └── auto_extract/         archives dropped here are extracted by Unpackerr
├── media/                    final library, mounted read-only as /media in Jellyfin
│   ├── books/
│   ├── movies/
│   ├── music/
│   └── tv/
└── torrents/                 qBittorrent downloads
```

`media/` and `torrents/` share the same mount, so the *arr apps can hardlink files instead of copying them. A torrent can keep seeding without using the disk space twice.

The configuration of each service is stored in its own folder in the repository (`./radarr`, `./sonarr`, and so on). These folders and `.env` are ignored by git and contain credentials: include them in your backups and do not share them.

## Common tasks

```bash
./start_service.sh                              # start, or apply changes to .env
docker compose down                             # stop everything
docker compose pull && ./start_service.sh       # update the images
git pull && docker compose up -d --build        # update this repository and rebuild the port helper
docker compose logs -f vpn                      # follow the logs of one service
```

### Choosing a VPN location

List the available ids, with their port forwarding support:

```bash
docker run --rm --entrypoint /scripts/wg-gen.sh thrnz/docker-wireguard-pia -a
```

Choose one with `"port_forward": true`. PIA does not offer port forwarding on its US locations.

## Troubleshooting

**The VPN container is not healthy and the other services do not start**
Check `docker logs vpn-pia`. The usual causes are wrong PIA credentials or an invalid `VPN_ZONE`.

**The web UIs do not open, but the containers are running**
Your device must be in `LOCAL_SUBNET`: the firewall drops requests from other networks. To allow more than one, separate them with a comma: `192.168.1.0/24,10.8.0.0/24`.

**Services behind the VPN lose their connection after the `vpn` container restarts**
They are still attached to its old network. Recreate everything with `docker compose up -d --force-recreate`.

**`required variable QBT_PSW is missing a value`**
Set `QBT_PSW` in `.env`. The name uses an underscore, not a hyphen.

**`qbt-port-helper` logs `Login failed`**
`QBT_USER` and `QBT_PSW` do not match the qBittorrent login. Correct them and run `./start_service.sh`. After too many failed attempts qBittorrent bans the helper for a while: `docker restart qbittorrent` clears the ban.

**Jellyfin fails with `unknown or invalid runtime name: nvidia`**
The NVIDIA Container Toolkit is missing or not configured. Install it, or remove the GPU settings as described in [Prerequisites](#prerequisites).

**Permission errors on media files**
`PUID` and `PGID` must match the owner of `MEDIA_PATH`. Fix the ownership with `sudo chown -R PUID:PGID MEDIA_PATH/arr`, using your own values.

**Wrong time in the logs**
Check that `TIMEZONE` includes the `TZ=` prefix. Prowlarr and Lidarr always use UTC.
