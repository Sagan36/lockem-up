"""Tactical melee combat calculation helpers (damage, energy, weapon durability)."""

from .catalog import item_spec

UNARMED_DAMAGE = 8.0
MELEE_ENERGY_COST = 10.0
WEAPON_HIT_WEAR = 7.0


class CombatSystem:
    """Computes melee strikes with weapon durability wear and strength scaling."""

    def strike(
        self, attacker_role: str, target_hp: float, vitals, inventory
    ) -> tuple[bool, float, float]:
        if not vitals.spend_energy(attacker_role, MELEE_ENERGY_COST):
            return False, 0.0, target_hp
        idx = inventory.selected_slot[attacker_role]
        inv = inventory.inventory[attacker_role]
        base_dmg = UNARMED_DAMAGE
        if 0 <= idx < len(inv):
            key = inv[idx]
            spec = item_spec(inventory.items[key].get("item_id", key))
            if spec.get("damage", 0) > 0:
                base_dmg = float(spec["damage"])
                inventory.damage_item(attacker_role, key, WEAPON_HIT_WEAR)
        dmg = base_dmg * (1.0 + max(0, vitals.stats[attacker_role]["strength"] - 25) * 0.008)
        new_hp = max(0.0, target_hp - dmg)
        return True, round(dmg, 1), round(new_hp, 1)
