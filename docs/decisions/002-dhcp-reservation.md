# 002: DHCP reservation instead of a static IP

**Status:** Accepted

## Context

The server originally had static IPs set in netplan for both Ethernet and Wi-Fi. When the home network moved to a TP-Link Deco mesh on a different subnet, those addresses broke and the server dropped off the network until I fixed it locally.

## Decision

Configure netplan for DHCP and create an address reservation on the Deco router so the server always receives `192.168.68.50`.

## Consequences

- The router is the single source of truth for addresses, so there is no risk of an address conflict with another device.
- If the network changes again, the server still gets an address automatically and stays reachable.
- The server's address now depends on the router's reservation, which has to be recreated if the router is replaced.
