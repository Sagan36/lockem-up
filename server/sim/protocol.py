"""Shared session symbols for both python server/server.py and python -m server.server."""

if __package__ == "sim":
    from session import HZ, NAV, ROLES, SIGNALS, SMUG, SYMBOLS, Player, intersects
else:
    from ..session import HZ, NAV, ROLES, SIGNALS, SMUG, SYMBOLS, Player, intersects

__all__ = ["HZ", "NAV", "Player", "ROLES", "SIGNALS", "SMUG", "SYMBOLS", "intersects"]
