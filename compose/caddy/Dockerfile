# Caddy with the Cloudflare DNS plugin compiled in.
# The stock image can't do the DNS-01 challenge, which is what lets Caddy get
# Let's Encrypt certificates without opening any port to the internet.
ARG CADDY_VERSION=2.11.9

FROM caddy:${CADDY_VERSION}-builder AS builder
RUN xcaddy build --with github.com/caddy-dns/cloudflare

FROM caddy:${CADDY_VERSION}
COPY --from=builder /usr/bin/caddy /usr/bin/caddy
