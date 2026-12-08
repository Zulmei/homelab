# 001: PhotoPrism over Immich

**Status:** Accepted. Revisit after the RAM upgrade.

## Context

I want a self-hosted replacement for Google Photos. The two main options are Immich and PhotoPrism. The server has 4 GB of RAM, shared with the OS, Samba, and CasaOS.

## Measurements

- Immich runs as several containers (server, machine learning, Postgres, Redis). On this server it used about 55% of RAM at idle, roughly 1.5 to 2 GB.
- PhotoPrism runs as a single container and typically uses about 300 to 500 MB.

## Decision

Use PhotoPrism while the server has 4 GB of RAM.

## Consequences

- Leaves room for other services on the same hardware.
- Trade-offs compared with Immich: slower and less accurate face recognition, no "Memories" feature, weaker sharing, and no native mobile app.
- Indexing is slow on the HDD and older CPU. The planned SSD upgrade should help.
- After upgrading to 8 GB, Immich becomes realistic and is worth re-evaluating for its mobile app.
