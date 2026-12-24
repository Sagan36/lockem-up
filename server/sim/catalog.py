"""Data-driven JSON catalog loader for items, crafting recipes, shops, jobs & mining."""

import json
from functools import lru_cache
from pathlib import Path

CATALOG_PATH = Path(__file__).resolve().parents[2] / "game" / "data" / "catalog.json"


@lru_cache(maxsize=1)
def load_catalog() -> dict:
    with CATALOG_PATH.open(encoding="utf-8") as source:
        data = json.load(source)
    if not isinstance(data.get("items"), dict) or not isinstance(data.get("recipes"), list):
        raise ValueError("Invalid game/data/catalog.json structure")
    return data


def item_spec(item_id: str) -> dict:
    return load_catalog()["items"].get(item_id, {})


def recipe_spec(recipe_id: str) -> dict | None:
    for recipe in load_catalog()["recipes"]:
        if recipe["id"] == recipe_id:
            return recipe
    return None
