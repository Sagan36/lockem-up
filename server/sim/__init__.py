"""Modular data-driven simulation subsystems for Lock'em Up."""

from .catalog import load_catalog
from .combat import CombatSystem
from .crafting import CraftingSystem
from .economy import EconomySystem
from .inventory import InventorySystem
from .underground import UndergroundSystem
from .vitals import VitalsSystem

__all__ = [
    "CombatSystem",
    "CraftingSystem",
    "EconomySystem",
    "InventorySystem",
    "UndergroundSystem",
    "VitalsSystem",
    "load_catalog",
]
