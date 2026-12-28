FROM cloudflare/cloudflared:2026.9.3 AS cloudflared_bin

FROM python:3.12-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10002 tunnelgroup \
    && useradd --uid 10002 --gid tunnelgroup --no-create-home --shell /usr/sbin/nologin tunneluser

COPY --from=cloudflared_bin /usr/local/bin/cloudflared /usr/local/bin/cloudflared
COPY entrypoint.sh /usr/local/bin/tunnel-entrypoint.sh

RUN sed -i 's/\r$//' /usr/local/bin/tunnel-entrypoint.sh \
    && chmod +x /usr/local/bin/tunnel-entrypoint.sh /usr/local/bin/cloudflared

USER tunneluser

CMD ["/usr/local/bin/tunnel-entrypoint.sh"]
