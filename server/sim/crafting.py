"""Data-driven crafting engine with Intellect (INT) tier gates."""

from .catalog import load_catalog, recipe_spec


class CraftingSystem:
    """Validates INT requirements, consumes ingredients and creates crafted items."""

    def list_recipes(self, role: str, vitals, inventory) -> list[dict]:
        intellect = vitals.stats[role]["intellect"]
        out = []
        for rec in load_catalog()["recipes"]:
            unlocked = intellect >= rec["min_int"]
            has_all = all(inventory.has_item(role, ing) for ing in rec["ingredients"])
            out.append(
                {
                    "id": rec["id"],
                    "name": rec["name"],
                    "output": rec["output"],
                    "min_int": rec["min_int"],
                    "energy_cost": rec["energy_cost"],
                    "category": rec["category"],
                    "ingredients": list(rec["ingredients"]),
                    "unlocked": unlocked,
                    "can_craft": unlocked and has_all and vitals.energy[role] >= rec["energy_cost"],
                }
            )
        return out

    def craft(self, role: str, recipe_id: str, vitals, inventory, pos) -> tuple[bool, str]:
        rec = recipe_spec(recipe_id)
        if not rec:
            return False, "Unknown recipe"
        if vitals.stats[role]["intellect"] < rec["min_int"]:
            return False, f"Requires INT {rec['min_int']}+ (Study in Library)"
        if vitals.energy[role] < rec["energy_cost"]:
            return False, "Not enough Energy to craft"
        for ing in rec["ingredients"]:
            if not inventory.has_item(role, ing):
                return False, f"Missing ingredient: {ing.replace('_', ' ').title()}"
        for ing in rec["ingredients"]:
            inventory.consume_item(role, ing)
        vitals.spend_energy(role, rec["energy_cost"])
        created = inventory.spawn_crafted_item(role, rec["output"], pos)
        if not created:
            return False, "Inventory full"
        return True, f"Crafted {created['name']}!"
