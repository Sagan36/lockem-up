"""Data-driven prison economy: NPC opinions, black-market shops, money & job payouts."""

from .catalog import load_catalog

DEFAULT_OPINION = 50


class EconomySystem:
    """Manages NPC opinion scores, black-market shop trades and job payouts."""

    def __init__(self, roles):
        self.roles = tuple(roles)
        self.opinions: dict[str, dict[str, int]] = {}
        self.job_progress: dict[str, dict] = {}
        self.reset()

    def reset(self, npc_ids=()):
        self.opinions = {
            role: {nid: DEFAULT_OPINION for nid in npc_ids}
            for role in self.roles
        }
        self.job_progress = {
            role: {"job_id": "", "done": 0}
            for role in self.roles
        }

    def get_opinion(self, role: str, npc_id: str) -> int:
        return self.opinions.setdefault(role, {}).get(npc_id, DEFAULT_OPINION)

    def adjust_opinion(self, role: str, npc_id: str, delta: int) -> int:
        cur = self.get_opinion(role, npc_id)
        nxt = max(0, min(100, cur + delta))
        self.opinions.setdefault(role, {})[npc_id] = nxt
        return nxt

    def shop_view(self, role: str, npc_id: str) -> dict:
        shop = load_catalog().get("shops", {}).get(npc_id)
        if not shop:
            return {}
        opinion = self.get_opinion(role, npc_id)
        min_op = int(shop.get("min_opinion", 40))
        discount = 0.85 if opinion >= 75 else 1.0
        return {
            "npc_id": npc_id,
            "name": shop["name"],
            "opinion": opinion,
            "min_opinion": min_op,
            "allowed": opinion >= min_op,
            "stock": [
                {"item_id": entry["item_id"], "price": int(round(entry["price"] * discount))}
                for entry in shop["stock"]
            ],
        }

    def buy(self, role: str, npc_id: str, item_id: str, vitals, inventory, pos) -> tuple[bool, str]:
        sv = self.shop_view(role, npc_id)
        if not sv:
            return False, "This inmate is not selling anything"
        if not sv["allowed"]:
            return False, f"Low opinion ({sv['opinion']}/{sv['min_opinion']}) — won't sell to you"
        entry = next((s for s in sv["stock"] if s["item_id"] == item_id), None)
        if not entry:
            return False, "Item not in stock"
        if vitals.money[role] < entry["price"]:
            return False, f"Need ${entry['price']} (you have ${vitals.money[role]})"
        created = inventory.spawn_crafted_item(role, item_id, pos)
        if not created:
            return False, "Inventory full"
        vitals.money[role] -= entry["price"]
        return True, f"Bought {created['name']} for ${entry['price']}"

    def complete_job_task(self, role: str, job_id: str, vitals) -> tuple[bool, str]:
        job = load_catalog().get("jobs", {}).get(job_id)
        if not job:
            return False, "Unknown job"
        if not vitals.spend_energy(role, float(job["energy_cost"])):
            return False, "Too tired to work — rest or eat first"
        prog = self.job_progress[role]
        if prog["job_id"] != job_id:
            prog["job_id"] = job_id
            prog["done"] = 0
        prog["done"] += 1
        pay = int(job["pay_per_task"])
        bonus_msg = ""
        if prog["done"] >= int(job["quota"]):
            pay += int(job["bonus"])
            prog["done"] = 0
            bonus_msg = f" + ${job['bonus']} quota bonus!"
        vitals.money[role] += pay
        vitals.add_personal_heat(role, -6.0)
        return True, f"Completed {job['name']} task (+${pay}{bonus_msg})"
