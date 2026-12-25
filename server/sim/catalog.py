"""Data-driven JSON catalog and balance loaders for items, recipes, shops, jobs & tuning."""

import json
from functools import lru_cache
from pathlib import Path

DATA_DIR = Path(__file__).resolve().parents[2] / "game" / "data"
CATALOG_PATH = DATA_DIR / "catalog.json"
BALANCE_PATH = DATA_DIR / "balance.json"
REQUIRED_BALANCE_SECTIONS = ("movement", "stealth", "tunnel", "services", "activities")


@lru_cache(maxsize=1)
def load_catalog() -> dict:
    with CATALOG_PATH.open(encoding="utf-8") as source:
        data = json.load(source)
    if not isinstance(data.get("items"), dict) or not isinstance(data.get("recipes"), list):
        raise ValueError("Invalid game/data/catalog.json structure")
    return data


@lru_cache(maxsize=1)
def load_balance() -> dict:
    with BALANCE_PATH.open(encoding="utf-8") as source:
        data = json.load(source)
    if not isinstance(data, dict) or any(
        not isinstance(data.get(section), dict) for section in REQUIRED_BALANCE_SECTIONS
    ):
        raise ValueError("Invalid game/data/balance.json structure")
    return data


def item_spec(item_id: str) -> dict:
    return load_catalog()["items"].get(item_id, {})


def recipe_spec(recipe_id: str) -> dict | None:
    for recipe in load_catalog()["recipes"]:
        if recipe["id"] == recipe_id:
            return recipe
    return None
