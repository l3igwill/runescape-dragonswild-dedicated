FROM cm2network/steamcmd:latest

# UE5 Linux dedicated servers require these runtime libs.
USER root
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        libstdc++6 \
        libsdl2-2.0-0 \
        libcurl4 \
        libc6 \
        procps \
    && rm -rf /var/lib/apt/lists/*

USER steam

ENV SERVER_DIR=/home/steam/dragonwilds-server

RUN mkdir -p "${SERVER_DIR}"

COPY --chown=steam:steam entrypoint.sh /home/steam/entrypoint.sh
RUN chmod +x /home/steam/entrypoint.sh

WORKDIR /home/steam

# 7777/UDP is the default port; each extra instance on the same host uses 7778, etc.
EXPOSE 7777/udp

# start-period gives SteamCMD + server boot time before health checks begin
HEALTHCHECK --interval=60s --timeout=10s --start-period=300s --retries=3 \
    CMD pgrep -f "RSDragonwilds" > /dev/null || exit 1

ENTRYPOINT ["/home/steam/entrypoint.sh"]
