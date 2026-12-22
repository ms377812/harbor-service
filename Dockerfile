# Public-repo-safe build: no secrets at build time.
# Secrets (VLESS_UUID, FEED_TOKEN) are injected at runtime via env; see start.sh.
# Binaries come from official releases and are checksum-verified during build.

# ---- Stage 1: build refresh from source ----
FROM golang:1.23-alpine AS refresh-build
WORKDIR /src
COPY refresh/ ./
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o /out/refresh .

# ---- Stage 2: download + verify Mihomo (gVisor) and Caddy, generate seeds ----
FROM alpine:3.20 AS fetch
ARG MIHOMO_VERSION=v1.19.33
ARG MIHOMO_SHA256=386508bfb1c72c43b6a0eda73708ecdce82546581b0ebcb16366c53757c622b6
ARG CADDY_VERSION=2.11.9
ARG CADDY_SHA512=0e85544340290a16ce4bfb76fe7d65e9de1bf3a6e67f5ccfff30b30d27ea4c73e078077b7bf3e58ae60b6b12e44327705287059c775bca5782e8ee85ea7edd75
ARG SEED_SOURCE=https://raw.githubusercontent.com/GeorgeXie2333/vpngate-list-mirror/main/data/vpngate.csv
RUN apk add --no-cache ca-certificates curl python3 \
 && mkdir -p /out /seeds \
 && curl -fsSL -o /tmp/mihomo.gz \
      "https://github.com/MetaCubeX/mihomo/releases/download/${MIHOMO_VERSION}/mihomo-linux-amd64-compatible-${MIHOMO_VERSION}.gz" \
 && echo "${MIHOMO_SHA256}  /tmp/mihomo.gz" | sha256sum -c - \
 && gzip -dc /tmp/mihomo.gz > /out/core \
 && curl -fsSL -o /tmp/caddy.tar.gz \
      "https://github.com/caddyserver/caddy/releases/download/v${CADDY_VERSION}/caddy_${CADDY_VERSION}_linux_amd64.tar.gz" \
 && echo "${CADDY_SHA512}  /tmp/caddy.tar.gz" | sha512sum -c - \
 && tar -xzf /tmp/caddy.tar.gz -C /tmp caddy \
 && mv /tmp/caddy /out/edge \
 && chmod +x /out/core /out/edge
COPY build_seeds.py /tmp/build_seeds.py
# Seeds are best-effort at build time: any country may be empty; refresh fills at runtime.
RUN python3 /tmp/build_seeds.py --countries JP,KR,US,CA --max-per-country 4 \
      --out /seeds --source "${SEED_SOURCE}" \
 || echo "seed generation failed; runtime refresh will fill lists"
RUN for cc in jp kr us ca; do \
      [ -f "/seeds/$cc.yaml" ] || printf 'proxies: []\n' > "/seeds/$cc.yaml"; \
    done \
 && printf 'JP\nKR\nUS\nCA\n' > /seeds/countries.txt

# ---- Stage 3: runtime ----
FROM alpine:3.20
RUN apk add --no-cache ca-certificates \
 && mkdir -p /etc/app/templates /etc/app/seeds
COPY --from=fetch /out/core /usr/local/bin/core
COPY --from=fetch /out/edge /usr/local/bin/edge
COPY --from=refresh-build /out/refresh /usr/local/bin/refresh
COPY --from=fetch /seeds/ /etc/app/seeds/
COPY templates/ /etc/app/templates/
COPY start.sh /usr/local/bin/start.sh
RUN chmod +x /usr/local/bin/start.sh /usr/local/bin/core /usr/local/bin/edge /usr/local/bin/refresh
EXPOSE 8080
CMD ["/bin/sh", "/usr/local/bin/start.sh"]
