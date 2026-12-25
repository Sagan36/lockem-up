"""6-slot inventory, active selection, durability wear/break, repair & contraband checks."""

from .catalog import item_spec

MAX_POCKET_ITEMS = 6
DEFAULT_REPAIR_AMOUNT = 45.0


class InventorySystem:
    """Manages carried items, hotbar selection, tool durability and contraband rules."""

    def __init__(self, roles, smuggler_role: str):
        self.roles = tuple(roles)
        self.smuggler_role = smuggler_role
        self.items: dict[str, dict] = {}
        self.inventory: dict[str, list[str]] = {}
        self.selected_slot: dict[str, int] = {}
        self.bulky: dict[str, str] = {}
        self._next_uid = 1

    def reset(self, map_items):
        self.inventory = {role: [] for role in self.roles}
        self.selected_slot = {role: 0 for role in self.roles}
        self.bulky = {role: "" for role in self.roles}
        self.items = {}
        self._next_uid = 1
        for spec in map_items:
            pos = tuple(float(v) for v in spec["position"])
            cat_def = item_spec(spec["id"])
            max_dur = float(spec.get("max_durability", cat_def.get("max_durability", 0)))
            self.items[spec["id"]] = {
                "id": spec["id"],
                "item_id": spec["id"],
                "name": spec["name"],
                "category": spec["category"],
                "origin": pos,
                "position": pos,
                "state": "world",
                "holder": "",
                "contraband": bool(spec.get("contraband", cat_def.get("contraband", True))),
                "durability": max_dur,
                "max_durability": max_dur,
            }

    def spawn_crafted_item(self, role: str, item_id: str, pos) -> dict | None:
        spec = item_spec(item_id)
        if not spec:
            return None
        category = spec.get("category", "discreet")
        if not self.can_carry(role, category):
            return None
        key = item_id if item_id not in self.items else f"{item_id}_{self._next_uid}"
        self._next_uid += 1
        max_dur = float(spec.get("max_durability", 0))
        inst = {
            "id": key,
            "item_id": item_id,
            "name": spec["name"],
            "category": category,
            "origin": tuple(pos),
            "position": tuple(pos),
            "state": "carried",
            "holder": role,
            "contraband": bool(spec.get("contraband", True)),
            "durability": max_dur,
            "max_durability": max_dur,
        }
        self.items[key] = inst
        self.give_item(role, inst, pos)
        return inst

    def can_carry(self, role: str, category: str) -> bool:
        if category == "bulky":
            return not self.bulky[role]
        return len(self.inventory[role]) < MAX_POCKET_ITEMS

    def give_item(self, role: str, item: dict, pos):
        item["state"] = "carried"
        item["holder"] = role
        item["position"] = pos
        if item["category"] == "bulky":
            self.bulky[role] = item["id"]
        else:
            self.inventory[role].append(item["id"])
            if (
                self.selected_slot[role] >= len(self.inventory[role])
                or len(self.inventory[role]) == 1
            ):
                self.selected_slot[role] = len(self.inventory[role]) - 1

    def take_carried_item(self, role: str, allow_bulky: bool = True) -> dict | None:
        if allow_bulky and self.bulky[role]:
            item_id = self.bulky[role]
            self.bulky[role] = ""
            return self.items[item_id]
        if self.inventory[role]:
            idx = self.selected_slot[role]
            if 0 <= idx < len(self.inventory[role]):
                item_id = self.inventory[role].pop(idx)
            else:
                item_id = self.inventory[role].pop()
            self.selected_slot[role] = min(
                self.selected_slot[role], max(0, len(self.inventory[role]) - 1)
            )
            return self.items[item_id]
        return None

    def find_carried_by_kind(self, role: str, item_id: str) -> str:
        if (
            self.bulky[role]
            and self.items[self.bulky[role]].get("item_id", self.bulky[role]) == item_id
        ):
            return self.bulky[role]
        for key in self.inventory[role]:
            if key == item_id or self.items[key].get("item_id") == item_id:
                return key
        return ""

    def has_item(self, role: str, item_id: str) -> bool:
        return bool(self.find_carried_by_kind(role, item_id))

    def consume_item(self, role: str, item_id: str) -> bool:
        key = self.find_carried_by_kind(role, item_id)
        if not key:
            return False
        if key in self.inventory[role]:
            self.inventory[role].remove(key)
            self.selected_slot[role] = min(
                self.selected_slot[role], max(0, len(self.inventory[role]) - 1)
            )
        elif self.bulky[role] == key:
            self.bulky[role] = ""
        if key in self.items:
            self.items[key]["state"] = "used"
            self.items[key]["holder"] = ""
        return True

    def concealed_item_id(self, role: str) -> str:
        if role != self.smuggler_role:
            return ""
        for key in self.inventory[role]:
            if self.items[key]["category"] == "concealable":
                return key
        return ""

    def has_visible_contraband(self, role: str) -> bool:
        if self.bulky[role]:
            return True
        hidden = self.concealed_item_id(role)
        for key in self.inventory[role]:
            it = self.items[key]
            if it["category"] == "concealable" and it["contraband"] and key != hidden:
                return True
        return False

    def has_frisk_contraband(self, role: str) -> bool:
        return bool(self.bulky[role]) or any(
            self.items[k]["contraband"] for k in self.inventory[role]
        )

    def active_dig_tool(self, role: str) -> str:
        inv = self.inventory[role]
        idx = self.selected_slot[role]
        if 0 <= idx < len(inv):
            key = inv[idx]
            spec = item_spec(self.items[key].get("item_id", key))
            if spec.get("dig_mult", 0) > 0 and self.items[key]["durability"] > 0:
                return key
        best, best_mult = "", 0.0
        for key in inv:
            spec = item_spec(self.items[key].get("item_id", key))
            mult = float(spec.get("dig_mult", 0))
            if mult > best_mult and self.items[key]["durability"] > 0:
                best, best_mult = key, mult
        return best

    def damage_item(self, role: str, key: str, amount: float) -> bool:
        item = self.items.get(key)
        if not item or item["max_durability"] <= 0:
            return False
        item["durability"] = max(0.0, item["durability"] - amount)
        if item["durability"] <= 0.0:
            if key in self.inventory[role]:
                self.inventory[role].remove(key)
                self.selected_slot[role] = min(
                    self.selected_slot[role], max(0, len(self.inventory[role]) - 1)
                )
            item["state"] = "world"
            item["holder"] = ""
            item["position"] = item["origin"]
            item["durability"] = item["max_durability"]
            return True
        return False

    def repair_target(self, role):
        inv = self.inventory[role]
        target_key = ""
        idx = self.selected_slot[role]
        if 0 <= idx < len(inv):
            cand = self.items[inv[idx]]
            if cand["max_durability"] > 0 and cand["durability"] < cand["max_durability"]:
                target_key = cand["id"]
        if not target_key:
            damaged = [
                k
                for k in inv
                if self.items[k]["max_durability"] > 0
                and self.items[k]["durability"] < self.items[k]["max_durability"]
            ]
            if damaged:
                target_key = min(damaged, key=lambda k: self.items[k]["durability"])
        return target_key

    def repair_preview(self, role):
        key = self.repair_target(role)
        if not key:
            return {}
        tool = self.items[key]
        amount = float(item_spec("duct_tape").get("repair_amount", DEFAULT_REPAIR_AMOUNT))
        return dict(
            id=tool.get("item_id", key),
            name=tool["name"],
            before=tool["durability"] / tool["max_durability"],
            after=min(1.0, (tool["durability"] + amount) / tool["max_durability"]),
        )

    def repair_tool(self, role: str) -> tuple[bool, str]:
        if not self.has_item(role, "duct_tape"):
            return False, "Need Duct Tape from Maintenance to repair tools"
        target_key = self.repair_target(role)
        if not target_key:
            return False, "No damaged tool to repair"
        tool = self.items[target_key]
        amount = float(item_spec("duct_tape").get("repair_amount", DEFAULT_REPAIR_AMOUNT))
        tool["durability"] = min(tool["max_durability"], tool["durability"] + amount)
        self.consume_item(role, "duct_tape")
        pct = int(round(100.0 * tool["durability"] / tool["max_durability"]))
        return True, f"Repaired {tool['name']} to {pct}% using Duct Tape!"

    def build_view(self, role: str) -> tuple[list[dict], dict]:
        hidden_id = self.concealed_item_id(role)
        inv_view = []
        for key in self.inventory[role]:
            it = self.items[key]
            max_dur = it["max_durability"]
            inv_view.append(
                {
                    "id": it.get("item_id", key),
                    "uid": key,
                    "name": it["name"],
                    "category": it["category"],
                    "concealed": key == hidden_id,
                    "contraband": it["contraband"],
                    "durability": int(round(it["durability"])) if max_dur > 0 else 0,
                    "max_durability": int(round(max_dur)),
                    "durability_pct": int(round(100.0 * it["durability"] / max_dur))
                    if max_dur > 0
                    else -1,
                }
            )
        slots = [inv_view[i] if i < len(inv_view) else {} for i in range(MAX_POCKET_ITEMS)]
        sel_idx = max(0, min(MAX_POCKET_ITEMS - 1, self.selected_slot[role]))
        equipped = slots[sel_idx] if slots[sel_idx] else {}
        if not equipped and self.bulky[role]:
            bit = self.items[self.bulky[role]]
            equipped = {
                "id": bit.get("item_id", bit["id"]),
                "uid": bit["id"],
                "name": bit["name"],
                "category": "bulky",
                "concealed": False,
                "contraband": bit["contraband"],
                "durability": 0,
                "max_durability": 0,
                "durability_pct": -1,
            }
        hotbar = {
            "selected": sel_idx,
            "slots": slots,
            "equipped": equipped,
            "false_pocket_id": hidden_id,
        }
        return inv_view, hotbar
