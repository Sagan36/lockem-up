"""Underground Layer -1 tile mining, timber braces & cave-in stability rules."""

from .catalog import item_spec, load_catalog


class UndergroundSystem:
    """Tracks excavated tiles, installed timber braces and block mining progress."""

    def __init__(self):
        self.dug_tiles: set[tuple[int, int]] = set()
        self.braces: set[tuple[int, int]] = set()
        self.tile_progress: dict[tuple[int, int], float] = {}

    def reset(self):
        self.dug_tiles.clear()
        self.braces.clear()
        self.tile_progress.clear()

    def place_brace(self, cell: tuple[int, int], role: str, inventory) -> tuple[bool, str]:
        if cell not in self.dug_tiles:
            return False, "Stand inside a dug tunnel tile to install a Timber Brace"
        if cell in self.braces:
            return False, "Tile is already braced"
        if not inventory.consume_item(role, "timber_brace"):
            return False, "Need a crafted Timber Brace"
        self.braces.add(cell)
        return True, "Installed Timber Brace — tunnel stabilized"

    def mine_tile(
        self,
        cell: tuple[int, int],
        tile_kind: str,
        role: str,
        tool_key: str,
        vitals,
        inventory,
        pos,
        dt: float,
    ) -> tuple[bool, str]:
        tdef = load_catalog().get("underground_tiles", {}).get(tile_kind)
        if not tdef:
            return False, "Indestructible rock"
        tool = inventory.items.get(tool_key)
        if not tool:
            return False, "Equip a digging tool first"
        tspec = item_spec(tool.get("item_id", tool_key))
        if int(tspec.get("dig_tier", 0)) < int(tdef["min_tier"]):
            return False, f"Tool too weak for {tdef['name']}"
        if tdef.get("drop") and not inventory.can_carry(role, item_spec(tdef["drop"])["category"]):
            return False, "Liberta espaço para a terra · G para largar"
        energy_need = float(tdef["energy"]) * dt
        if not vitals.spend_energy(role, energy_need):
            return False, "Out of energy to mine"
        rate = (float(tspec.get("dig_mult", 1.0)) * vitals.dig_strength_multiplier(role)) / float(
            tdef["hardness"]
        )
        prog = self.tile_progress.get(cell, 0.0) + rate * dt
        inventory.damage_item(role, tool_key, float(tdef["wear"]) * dt)
        if prog >= 1.0:
            self.tile_progress.pop(cell, None)
            self.dug_tiles.add(cell)
            drop_id = tdef.get("drop", "")
            if drop_id:
                inventory.spawn_crafted_item(role, drop_id, pos)
            return True, f"Mined {tdef['name']}!"
        self.tile_progress[cell] = prog
        return False, ""
