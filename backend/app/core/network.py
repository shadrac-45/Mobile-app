from __future__ import annotations

import ipaddress
from functools import lru_cache

from fastapi import Request

from app.core.config import Settings

IPNetwork = ipaddress.IPv4Network | ipaddress.IPv6Network
IPAddress = ipaddress.IPv4Address | ipaddress.IPv6Address


@lru_cache(maxsize=32)
def parse_trusted_proxy_networks(raw_cidrs: str) -> tuple[IPNetwork, ...]:
    networks: list[IPNetwork] = []
    for part in raw_cidrs.split(","):
        item = part.strip()
        if not item:
            continue
        networks.append(ipaddress.ip_network(item, strict=False))
    return tuple(networks)


def _try_parse_ip(raw: str) -> IPAddress | None:
    candidate = raw.strip()
    if not candidate:
        return None
    try:
        return ipaddress.ip_address(candidate)
    except ValueError:
        return None


def is_trusted_proxy(peer_host: str, raw_cidrs: str) -> bool:
    addr = _try_parse_ip(peer_host)
    if addr is None:
        return False
    try:
        networks = parse_trusted_proxy_networks(raw_cidrs)
    except ValueError:
        return False
    return any(addr in net for net in networks)


def resolve_client_ip(request: Request, settings: Settings) -> str:
    """Resolve the real client IP only when the immediate TCP peer is a trusted proxy."""
    peer = request.client.host if request.client is not None else "unknown"
    if not is_trusted_proxy(peer, settings.trusted_proxy_cidrs):
        return peer

    cf_ip = request.headers.get("CF-Connecting-IP")
    if cf_ip:
        parsed_cf = _try_parse_ip(cf_ip)
        if parsed_cf is not None:
            return str(parsed_cf)

    xff = request.headers.get("X-Forwarded-For")
    if xff:
        hops = [hop.strip() for hop in xff.split(",") if hop.strip()]
        # Walk right-to-left and return the first valid IP that is not itself a trusted proxy.
        for hop in reversed(hops):
            parsed_hop = _try_parse_ip(hop)
            if parsed_hop is None:
                continue
            if not is_trusted_proxy(str(parsed_hop), settings.trusted_proxy_cidrs):
                return str(parsed_hop)
        for hop in reversed(hops):
            parsed_hop = _try_parse_ip(hop)
            if parsed_hop is not None:
                return str(parsed_hop)

    return peer


def is_effectively_https(request: Request, settings: Settings) -> bool:
    if request.url.scheme.lower() == "https":
        return True
    peer = request.client.host if request.client is not None else "unknown"
    if not is_trusted_proxy(peer, settings.trusted_proxy_cidrs):
        return False
    forwarded_proto = request.headers.get("X-Forwarded-Proto", "")
    first_proto = forwarded_proto.split(",")[0].strip().lower()
    return first_proto == "https"
