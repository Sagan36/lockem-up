"""Escape routes package combining the Tunnel and Boat escape subsystems."""

from .boat import BoatEscape
from .tunnel import TunnelEscape


class Escapes(TunnelEscape, BoatEscape):
    def _use_escape(self, role):
        return self._use_tunnel(role) or self._use_boat(role)
