"""Player vitals (HP, Energy, Personal Heat, Money), match stats (STR/INT/SPD) & 24h clock."""

MAX_HP = 100.0
MAX_ENERGY = 100.0
MAX_PERSONAL_HEAT = 100.0
BASE_STAT = 25
MAX_STAT = 100
ENERGY_DIG_FAST_RATE = 7.5
ENERGY_DIG_QUIET_RATE = 4.5
ENERGY_BULKY_RATE = 1.6
ENERGY_REGEN_IDLE = 6.5
ENERGY_REGEN_WALK = 2.4
ENERGY_REGEN_CELL = 16.0
HP_REGEN_CELL = 8.0
MIN_DIG_ENERGY = 2.0
PERSONAL_HEAT_DECAY = 2.4


class VitalsSystem:
    """Owns per-role HP, Energy, Personal Heat, Money and persistent match attributes."""

    def __init__(self, roles):
        self.roles = tuple(roles)
        self.hp = {}
        self.energy = {}
        self.personal_heat = {}
        self.money = {}
        self.stats = {}
        self.reset()

    def reset(self):
        self.hp = {role: MAX_HP for role in self.roles}
        self.energy = {role: MAX_ENERGY for role in self.roles}
        self.personal_heat = {role: 0.0 for role in self.roles}
        self.money = {role: 0 for role in self.roles}
        self.stats = {
            role: {"strength": BASE_STAT, "intellect": BASE_STAT, "speed": BASE_STAT}
            for role in self.roles
        }

    def add_personal_heat(self, role: str, delta: float):
        self.personal_heat[role] = max(
            0.0, min(MAX_PERSONAL_HEAT, self.personal_heat[role] + delta)
        )

    def add_stat(self, role: str, stat: str, amount: int) -> int:
        val = min(MAX_STAT, max(0, self.stats[role][stat] + amount))
        self.stats[role][stat] = val
        return val

    def spend_energy(self, role: str, amount: float) -> bool:
        if self.energy[role] < amount:
            return False
        self.energy[role] = max(0.0, self.energy[role] - amount)
        return True

    def restore(self, role: str, hp_delta: float = 0.0, energy_delta: float = 0.0):
        self.hp[role] = max(0.0, min(MAX_HP, self.hp[role] + hp_delta))
        self.energy[role] = max(0.0, min(MAX_ENERGY, self.energy[role] + energy_delta))

    def on_capture(self, role: str):
        self.hp[role] = max(60.0, self.hp[role] - 15.0)
        self.energy[role] = MAX_ENERGY
        self.personal_heat[role] = 0.0

    def lockpick_tolerance(self, role: str) -> float:
        bonus = max(0, self.stats[role]["intellect"] - BASE_STAT) * 0.0012
        return min(0.20, 0.11 + bonus)

    def speed_multiplier(self, role: str) -> float:
        return 1.0 + max(0, self.stats[role]["speed"] - BASE_STAT) * 0.0022

    def dig_strength_multiplier(self, role: str) -> float:
        return 1.0 + max(0, self.stats[role]["strength"] - BASE_STAT) * 0.004

    def carry_strength_bonus(self, role: str) -> float:
        return max(0, self.stats[role]["strength"] - BASE_STAT) * 0.002

    @staticmethod
    def prison_clock(ticks: int, cycle_ticks: int) -> str:
        progress = (ticks % max(1, cycle_ticks)) / max(1, cycle_ticks)
        total_minutes = int(8 * 60 + progress * (16 * 60))
        return f"{(total_minutes // 60) % 24:02d}:{total_minutes % 60:02d}"

    def view(self, role: str) -> tuple[dict, dict]:
        return (
            {
                "hp": int(round(self.hp[role])),
                "max_hp": int(MAX_HP),
                "energy": int(round(self.energy[role])),
                "max_energy": int(MAX_ENERGY),
                "personal_heat": int(round(self.personal_heat[role])),
                "money": self.money[role],
            },
            dict(self.stats[role]),
        )
