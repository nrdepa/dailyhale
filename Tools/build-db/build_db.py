#!/usr/bin/env python3
"""Build Dailyhale's bundled nutrition database from USDA FoodData Central.

Sources (all public domain, U.S. Department of Agriculture):
  * Foundation Foods     – lab-analyzed whole foods
  * SR Legacy            – ~7,800 classic reference foods
  * FNDDS (Survey foods) – ~5,400 foods *as eaten*, including mixed dishes from many cuisines
Plus `recipes.csv`: Dailyhale-authored dishes computed from USDA ingredients.

Usage:
    python3 Tools/build-db/build_db.py            # downloads to Tools/build-db/.cache, writes Dailyhale/Resources/foods.sqlite
    python3 Tools/build-db/build_db.py --offline  # reuse the cache only
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import io
import re
import sqlite3
import sys
import urllib.request
import zipfile
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
CACHE = HERE / ".cache"
OUT = ROOT / "Dailyhale" / "Resources" / "foods.sqlite"
FDC = "https://fdc.nal.usda.gov"
DATASETS = {  # key -> (zip name prefix, data_type in food.csv, source tag, priority: lower wins dedupe)
    "foundation": ("FoodData_Central_foundation_food_csv_", "foundation_food", "usda_foundation", 0),
    "sr": ("FoodData_Central_sr_legacy_food_csv_", "sr_legacy_food", "usda_sr", 1),
    "fndds": ("FoodData_Central_survey_food_csv_", "survey_fndds_food", "usda_fndds", 2),
}

# FDC nutrient ids -> column
NUTRIENTS = {
    1003: "protein_g", 1004: "fat_g", 1005: "carbs_g", 1079: "fiber_g", 2000: "sugar_g", 1063: "sugar_g",
    1258: "sat_fat_g", 1093: "sodium_mg", 1253: "cholesterol_mg", 1092: "potassium_mg", 1087: "calcium_mg",
    1089: "iron_mg", 1162: "vit_c_mg", 1057: "caffeine_mg", 1018: "alcohol_g",
}
ENERGY_IDS = (1008, 2048, 2047)  # preference order
COLUMNS = ["kcal", "protein_g", "carbs_g", "fat_g", "fiber_g", "sugar_g", "sat_fat_g", "sodium_mg",
           "cholesterol_mg", "potassium_mg", "calcium_mg", "iron_mg", "vit_c_mg", "caffeine_mg"]

SCHEMA = """
CREATE TABLE foods(id INTEGER PRIMARY KEY, name TEXT NOT NULL, brand TEXT, category TEXT, cuisine TEXT,
  source TEXT NOT NULL, source_id TEXT, kcal REAL NOT NULL, protein_g REAL NOT NULL, carbs_g REAL NOT NULL,
  fat_g REAL NOT NULL, fiber_g REAL, sugar_g REAL, sat_fat_g REAL, sodium_mg REAL, cholesterol_mg REAL,
  potassium_mg REAL, calcium_mg REAL, iron_mg REAL, vit_c_mg REAL, caffeine_mg REAL,
  popularity INTEGER NOT NULL DEFAULT 0, aliases TEXT);
CREATE TABLE portions(food_id INTEGER NOT NULL REFERENCES foods(id), label TEXT NOT NULL, grams REAL NOT NULL);
CREATE INDEX portions_food ON portions(food_id);
CREATE TABLE recipe_items(food_id INTEGER NOT NULL REFERENCES foods(id), position INTEGER NOT NULL,
  ingredient TEXT NOT NULL, usda_name TEXT NOT NULL, grams REAL NOT NULL);
CREATE INDEX recipe_items_food ON recipe_items(food_id);
CREATE VIRTUAL TABLE foods_fts USING fts5(name, aliases, category, cuisine, content='foods', content_rowid='id',
  tokenize='unicode61 remove_diacritics 2');
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
"""

# ---------------------------------------------------------------- download


def latest_zip_urls() -> dict[str, list[str]]:
    html = urllib.request.urlopen(f"{FDC}/download-datasets", timeout=60).read().decode("utf-8", "replace")
    links = sorted(set(re.findall(r'/fdc-datasets/[^"\']+?\.zip', html)))
    out = {}
    for key, (prefix, *_rest) in DATASETS.items():
        found = [l for l in links if l.split("/")[-1].replace("%20", "").startswith(prefix)]
        out[key] = [FDC + l for l in sorted(found, reverse=True)]  # newest first
    return out


def dataset_dir(key: str, offline: bool) -> Path:
    """Return a directory holding food.csv for the newest complete release of `key`."""
    prefix = DATASETS[key][0]
    CACHE.mkdir(parents=True, exist_ok=True)
    candidates = [] if offline else latest_zip_urls()[key]
    for url in candidates:
        name = url.split("/")[-1].replace("%20", "")
        target = CACHE / name
        if not target.exists():
            print(f"  downloading {name}")
            data = urllib.request.urlopen(url, timeout=300).read()
            target.write_bytes(data)
        with zipfile.ZipFile(target) as z:
            if not any(n.endswith("/food.csv") or n == "food.csv" for n in z.namelist()):
                print(f"  skipping {name}: incomplete release (no food.csv)")
                continue
            dest = CACHE / name.removesuffix(".zip")
            if not dest.exists():
                z.extractall(dest)
        return next(dest.rglob("food.csv")).parent
    # offline or nothing usable online: newest extracted folder in cache
    for d in sorted(CACHE.glob(prefix + "*"), reverse=True):
        if d.is_dir() and list(d.rglob("food.csv")):
            return next(d.rglob("food.csv")).parent
    sys.exit(f"No usable dataset for {key}")


def read_csv(path: Path):
    with open(path, newline="", encoding="utf-8") as f:
        yield from csv.DictReader(f)


# ---------------------------------------------------------------- names, cuisines, popularity

NOISE = [
    r"\(Includes foods for USDA's Food Distribution Program\)", r"\bbroilers or fryers,?\s*", r"\bmeat only,?\s*",
    r"\bseparable lean (and fat|only),?\s*", r"\ball grades,?\s*", r"\btrimmed to \S+ fat,?\s*", r"\bchoice,?\s*",
    r"\bselect,?\s*", r"\bmature seeds,?\s*", r"\bwithout salt\b", r"\bwith salt\b", r"\bunenriched\b",
    r"\bcommercially prepared\b", r"\bnot further specified\b", r"\bfrom fresh\b",
]
NOISE_RE = [re.compile(p, re.I) for p in NOISE]


RENAMES = [
    (re.compile(r"^Eggs, Grade A, Large, egg (whole|white|yolk)$", re.I), lambda m: f"Egg {m.group(1).lower()}, large"),
]


def clean_portion(label: str) -> str:
    label = re.sub(r"^1(\.0)? ", "1 ", label.strip())
    for noise in (" whole without shell", " without shell"):
        label = label.replace(noise, "")
    return label


def clean_name(raw: str) -> str:
    for rx, fn in RENAMES:
        m = rx.match(raw.strip())
        if m:
            return fn(m)
    name = raw.strip()
    if name.isupper():
        name = name.title()
    for rx in NOISE_RE:
        name = rx.sub("", name)
    name = re.sub(r",\s*NFS\b", "", name)
    name = re.sub(r"\s*,\s*,+", ", ", name)
    name = re.sub(r"\s{2,}", " ", name).strip(" ,;")
    parts = [p.strip() for p in name.split(",") if p.strip()]
    # "Chicken, breast, roasted" -> "Chicken breast, roasted"; "Rice, white, cooked" -> "White rice, cooked"
    if len(parts) >= 2:
        head, second = parts[0], parts[1]
        adjectives = {"white", "brown", "wild", "whole", "skim", "lowfat", "nonfat", "red", "green", "black",
                      "yellow", "sweet", "dried", "fresh", "frozen", "canned", "plain", "baby", "ground", "lean"}
        cuts = {"breast", "thigh", "wing", "drumstick", "leg", "loin", "tenderloin", "ribs", "chop", "chops",
                "fillet", "steak", "roast", "liver", "egg", "whole", "juice", "sauce", "soup", "salad",
                "sandwich", "bread", "noodles", "pasta"}
        sl = second.lower()
        if sl in adjectives and len(second.split()) == 1:
            parts = [f"{second.capitalize()} {head.lower()}"] + parts[2:]
        elif sl.split()[0] in cuts and len(second.split()) <= 2 and len(head.split()) <= 2:
            parts = [f"{head} {sl}"] + parts[2:]
    name = ", ".join(parts)
    return name[:1].upper() + name[1:]


CUISINES = {
    "Indian": ["curry", "biryani", "dal", "masala", "paneer", "naan", "samosa", "tikka", "chapati", "roti", "idli",
               "dosa", "korma", "vindaloo", "pakora", "chutney", "raita", "lassi", "tandoori", "palak", "chana",
               "aloo", "saag", "paratha", "upma", "poha", "sambar", "khichdi", "halwa", "gulab", "kheer", "puri"],
    "Chinese": ["lo mein", "chow mein", "fried rice", "general tso", "kung pao", "egg roll", "wonton", "sweet and sour",
                "mapo", "moo shu", "chop suey", "egg foo", "dim sum", "bao", "szechuan", "hunan", "orange chicken",
                "sesame chicken", "dumpling", "bok choy", "hoisin"],
    "Mexican": ["taco", "burrito", "enchilada", "quesadilla", "tamale", "salsa", "guacamole", "nachos", "fajita",
                "tortilla", "chile relleno", "pozole", "mole", "tostada", "chimichanga", "menudo", "elote", "churro",
                "horchata", "carnitas", "barbacoa", "refried"],
    "Japanese": ["sushi", "teriyaki", "tempura", "miso", "ramen", "udon", "sashimi", "edamame", "yakisoba", "soba",
                 "katsu", "onigiri", "gyoza", "mochi", "matcha", "tofu"],
    "Thai": ["pad thai", "thai", "tom yum", "satay", "green curry", "red curry", "larb", "pad see ew"],
    "Korean": ["kimchi", "bulgogi", "bibimbap", "korean", "galbi", "japchae", "tteok"],
    "Vietnamese": ["pho", "banh mi", "spring roll", "vietnamese", "bun bo"],
    "Italian": ["lasagna", "spaghetti", "pizza", "risotto", "ravioli", "gnocchi", "pesto", "parmigiana", "alfredo",
                "minestrone", "calzone", "manicotti", "tortellini", "cannoli", "tiramisu", "bruschetta", "fettuccine",
                "penne", "marinara", "carbonara", "focaccia"],
    "Middle Eastern": ["hummus", "falafel", "tabbouleh", "shawarma", "gyro", "baba ghanoush", "kibbeh", "pita",
                       "tahini", "kebab", "kabob", "shakshuka", "fattoush", "baklava", "dolma", "halva"],
    "Greek": ["moussaka", "tzatziki", "spanakopita", "souvlaki", "greek"],
    "French": ["crepe", "quiche", "croissant", "souffle", "ratatouille", "brioche", "eclair"],
    "Latin American": ["plantain", "empanada", "arepa", "pupusa", "ceviche", "mofongo", "tostones", "pastelito",
                       "arroz con", "feijoada", "chimichurri", "dominican", "puerto rican", "cuban"],
    "African": ["injera", "jollof", "fufu", "egusi", "suya", "tagine", "couscous", "berbere", "ethiopian"],
    "Caribbean": ["jerk", "callaloo", "roti, caribbean", "ackee", "plantain"],
}


def guess_cuisine(name: str) -> str | None:
    low = name.lower()
    for cuisine, words in CUISINES.items():
        if any(re.search(r"\b" + re.escape(w) + r"\b", low) for w in words):
            return cuisine
    return None


STAPLES = [
    "egg", "banana", "apple", "rice", "chicken breast", "milk", "bread", "oatmeal", "oats", "yogurt", "cheese",
    "butter", "olive oil", "avocado", "potato", "sweet potato", "salmon", "tuna", "beef", "pork", "turkey",
    "pasta", "spaghetti", "broccoli", "spinach", "carrot", "tomato", "onion", "orange", "strawberries", "blueberries",
    "grapes", "almonds", "peanut butter", "coffee", "tea", "orange juice", "tofu", "lentils", "chickpeas",
    "black beans", "quinoa", "pizza", "hamburger", "sandwich", "salad", "soup", "cereal", "pancakes", "bagel",
    "tortilla", "chocolate", "ice cream", "cookie", "latte", "cappuccino", "protein", "whey", "shrimp", "cucumber",
    "lettuce", "mango", "pineapple", "watermelon", "peach", "pear", "honey", "sugar", "flour", "corn", "peas",
]


def popularity(name: str, source: str) -> int:
    low = name.lower()
    score = {"usda_foundation": 30, "usda_sr": 10, "usda_fndds": 25, "dailyhale_recipe": 35}[source]
    first = low.split(",")[0]
    for i, staple in enumerate(STAPLES):
        if first == staple or first == staple + "s":
            score += 120 - i // 2
            break
        if re.search(r"\b" + re.escape(staple) + r"\b", first):
            score += 40
            break
    if "raw" in low and any(w in low for w in ("fruit", "banana", "apple", "berries", "orange", "mango", "grapes")):
        score += 15
    if any(w in low for w in ("infant", "baby food", "formula", "babyfood", "toddler")):
        score -= 120
    if any(w in low for w in ("industrial", "dehydrated", "freeze-dried", "imitation", "school lunch")):
        score -= 30
    score -= len(name) // 6
    return score


# ---------------------------------------------------------------- build


def load_dataset(key: str, folder: Path) -> list[dict]:
    _, data_type, source, priority = DATASETS[key]
    foods = {r["fdc_id"]: r for r in read_csv(folder / "food.csv") if r["data_type"] == data_type}
    print(f"  {key}: {len(foods)} foods in {folder.name}")

    categories = {}
    if (folder / "food_category.csv").exists():
        categories.update({r["id"]: r["description"] for r in read_csv(folder / "food_category.csv")})
    if (folder / "wweia_food_category.csv").exists():
        categories.update({r["wweia_food_category"]: r["wweia_food_category_description"]
                           for r in read_csv(folder / "wweia_food_category.csv")})

    # Some releases (FNDDS) put the legacy nutrient number (e.g. 203) in nutrient_id instead of the id (1003).
    known_ids, nbr_to_id = set(), {}
    for r in read_csv(folder / "nutrient.csv"):
        known_ids.add(int(r["id"]))
        if r.get("nutrient_nbr"):
            nbr_to_id[r["nutrient_nbr"].removesuffix(".0")] = int(r["id"])

    nut = defaultdict(dict)
    for r in read_csv(folder / "food_nutrient.csv"):
        if r["fdc_id"] not in foods or not r["amount"]:
            continue
        nid = int(r["nutrient_id"])
        if nid not in known_ids and str(nid) in nbr_to_id:
            nid = nbr_to_id[str(nid)]
        if nid in NUTRIENTS or nid in ENERGY_IDS:
            nut[r["fdc_id"]][nid] = float(r["amount"])

    portions = defaultdict(list)
    units = {}
    if (folder / "measure_unit.csv").exists():
        units = {r["id"]: r["name"] for r in read_csv(folder / "measure_unit.csv")}
    if (folder / "food_portion.csv").exists():
        for r in read_csv(folder / "food_portion.csv"):
            if r["fdc_id"] not in foods:
                continue
            grams = float(r["gram_weight"] or 0)
            if grams <= 0:
                continue
            label = (r.get("portion_description") or "").strip()
            if not label or label.lower() == "quantity not specified":
                amount = (r.get("amount") or "").strip()
                unit = units.get(r.get("measure_unit_id", ""), "")
                unit = "" if unit == "undetermined" else unit
                modifier = (r.get("modifier") or "").strip()
                if modifier.isdigit():
                    modifier = ""
                label = " ".join(x for x in (amount, unit, modifier) if x).strip()
            if label and label.lower() != "quantity not specified":
                portions[r["fdc_id"]].append((clean_portion(label)[:60], round(grams, 1)))

    rows = []
    for fdc_id, f in foods.items():
        n = nut.get(fdc_id, {})
        kcal = next((n[i] for i in ENERGY_IDS if i in n), None)
        protein, fat, carbs = n.get(1003), n.get(1004), n.get(1005)
        if protein is None or fat is None:
            continue
        if carbs is None:
            carbs = 0.0
        if kcal is None:
            kcal = protein * 4 + carbs * 4 + fat * 9 + n.get(1018, 0) * 7
        row = {c: None for c in COLUMNS}
        row.update(kcal=kcal, protein_g=protein, carbs_g=carbs, fat_g=fat)
        for nid, col in NUTRIENTS.items():
            if nid in n and col in row and row[col] is None:
                row[col] = n[nid]
        raw = f["description"]
        row.update(
            raw=raw,
            name=clean_name(raw),
            category=categories.get(f["food_category_id"], ""),
            source=source,
            source_id=fdc_id,
            priority=priority,
            alcohol=n.get(1018, 0.0),
            portions=sorted(set(portions.get(fdc_id, [])), key=lambda p: p[1])[:8],
        )
        rows.append(row)
    return rows


def atwater_ok(r: dict) -> bool:
    computed = r["protein_g"] * 4 + r["carbs_g"] * 4 + r["fat_g"] * 9 + r["alcohol"] * 7
    if max(computed, r["kcal"]) < 40:
        return True
    fiber = r["fiber_g"] or 0
    alt = computed - fiber * 2  # fiber at ~2 kcal/g
    best = min(abs(r["kcal"] - computed), abs(r["kcal"] - alt))
    return best / max(r["kcal"], computed) <= 0.25


def norm_key(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", name.lower()).strip()


INGREDIENTS = {
    "rice": "Rice, white, long-grain, regular, enriched, cooked",
    "goat": "Game meat, goat, cooked, roasted",
    "chicken_thigh": "Chicken, broilers or fryers, thigh, meat only, cooked, roasted",
    "chicken_breast": "Chicken, broilers or fryers, breast, meat only, cooked, roasted",
    "chicken_fried": "Chicken, broilers or fryers, breast, meat only, cooked, fried",
    "lamb_mince": "Lamb, ground, cooked, broiled",
    "pork": "Pork, fresh, shoulder, whole, separable lean and fat, cooked, roasted",
    "pork_mince": "Pork, fresh, ground, cooked",
    "beef_mince": "Beef, ground, 85% lean meat / 15% fat, patty, cooked, broiled",
    "beef_steak": 'Beef, top sirloin, steak, separable lean and fat, trimmed to 1/8" fat, choice, cooked, broiled',
    "shrimp": "Crustaceans, shrimp, cooked",
    "fish": "Fish, tilapia, cooked, dry heat",
    "pomfret": "Fish, pompano, baked or broiled",
    "cod": "Fish, cod, Atlantic, cooked, dry heat",
    "duck": "Duck, domesticated, meat and skin, cooked, roasted",
    "egg": "Egg, whole, cooked, hard-boiled",
    "egg_scrambled": "Egg, whole, cooked, scrambled",
    "egg_fried": "Egg, whole, cooked, fried",
    "paneer": "Cheese, paneer",
    "cottage": "Cheese, cottage, creamed, large or small curd",
    "mozzarella": "Cheese, mozzarella, whole milk",
    "cheddar": "Cheese, cheddar",
    "yogurt": "Yogurt, plain, whole milk",
    "milk": "Milk, whole, 3.25% milkfat, with added vitamin D",
    "milk_powder": "Milk, dry, whole, with added vitamin D",
    "cream": "Cream, fluid, heavy whipping",
    "butter": "Butter, salted",
    "ghee": "Ghee, clarified butter",
    "oil": "Oil, canola",
    "coconut_oil": "Oil, coconut",
    "palm_oil": "Oil, palm",
    "onion": "Onions, raw",
    "tomato": "Tomatoes, red, ripe, raw, year round average",
    "tomato_sauce": "Tomato products, canned, sauce",
    "garlic": "Garlic, raw",
    "ginger": "Ginger root, raw",
    "chili": "Peppers, hot chili, green, raw",
    "mint": "Spearmint, fresh",
    "coriander": "Coriander (cilantro) leaves, raw",
    "lemon": "Lemon juice, raw",
    "potato": "Potatoes, boiled, cooked in skin, flesh, with salt",
    "fries": "Potatoes, french fried, all types, salt added in processing, frozen, oven-heated",
    "peas": "Peas, green, frozen, cooked, boiled, drained, with salt",
    "carrot": "Carrots, raw",
    "cauliflower": "Cauliflower, raw",
    "cabbage": "Cabbage, raw",
    "spinach": "Spinach, raw",
    "eggplant": "Eggplant, raw",
    "okra": "Okra, cooked, boiled, drained, with salt",
    "pepper": "Peppers, sweet, red, raw",
    "cucumber": "Cucumber, with peel, raw",
    "zucchini": "Squash, summer, zucchini, includes skin, raw",
    "mushrooms": "Mushrooms, white, raw",
    "pineapple": "Pineapple, raw",
    "chickpeas": "Chickpeas (garbanzo beans, bengal gram), mature seeds, cooked, boiled, with salt",
    "kidney_beans": "Beans, kidney, red, mature seeds, cooked, boiled, with salt",
    "black_beans": "Beans, black, mature seeds, cooked, boiled, with salt",
    "baked_beans": "Beans, baked, canned, plain or vegetarian",
    "lentils": "Lentils, mature seeds, cooked, boiled, with salt",
    "urad": "Mungo beans, mature seeds, cooked, boiled, with salt",
    "moong": "Mung beans, mature seeds, cooked, boiled, with salt",
    "toor": "Pigeon peas (red gram), mature seeds, cooked, boiled, with salt",
    "besan": "Chickpea flour (besan)",
    "atta": "Wheat flour, whole-grain",
    "maida": "Wheat flour, white, all-purpose, enriched, bleached",
    "rice_flour": "Rice flour, white, unenriched",
    "semolina": "Semolina, enriched",
    "bulgur": "Bulgur, cooked",
    "couscous": "Couscous, cooked",
    "cornmeal": "Cornmeal, whole-grain, white",
    "masa": "Corn flour, masa, enriched, white",
    "noodles": "Noodles, egg, cooked, enriched, with added salt",
    "rice_noodles": "Rice noodles, cooked",
    "naan": "Bread, naan",
    "chapati": "Bread, chapati or roti, plain, commercially prepared",
    "roti_wheat": "Bread, chapati or roti, whole wheat, commercially prepared, frozen",
    "paratha": "Bread, paratha",
    "puri": "Bread, puri",
    "pav": "Rolls, dinner, plain, commercially prepared",
    "bread_white": "Bread, white, commercially prepared (includes soft bread crumbs)",
    "tortilla_corn": "Tortillas, ready-to-bake or -fry, corn",
    "coconut": "Nuts, coconut meat, raw",
    "coconut_milk": "Coconut milk, used in cooking",
    "tamarind": "Tamarinds, raw",
    "peanuts": "Peanuts, all types, dry-roasted, with salt",
    "cashew": "Nuts, cashew nuts, raw",
    "pumpkin_seeds": "Seeds, pumpkin and squash seed kernels, dried",
    "raisins": "Raisins",
    "sugar": "Sugars, granulated",
    "cardamom": "Spices, cardamom",
    "turmeric": "Spices, turmeric, ground",
    "soy": "Soy sauce",
    "ketchup": "Catsup",
    "hoisin": "Sauce, hoisin, ready-to-serve",
    "gravy": "Gravy, beef",
    "bacon": "Pork, cured, bacon, cooked, baked",
    "sausage": "Sausage, pork and turkey, pre-cooked",
    "water": "Beverages, water, tap, drinking",
    "coffee": "Beverages, coffee, brewed, prepared with tap water",
}


def read_dishes() -> tuple[dict, dict]:
    """Returns (dishes, extra_aliases). dishes: name -> {cuisine, serving, aliases, items[(label, fragment, grams)]}."""
    dishes: dict[str, dict] = {}
    extra: dict[str, list[str]] = {}
    path = HERE / "recipes.csv"
    if path.exists():
        for rec in read_csv(path):
            d = dishes.setdefault(rec["dish"].strip(), {"cuisine": "", "serving": "1 serving", "aliases": [], "items": []})
            d["cuisine"] = rec["cuisine"].strip()
            d["serving"] = rec["serving"].strip() or "1 serving"
            frag = rec["ingredient"].strip()
            d["items"].append((frag, frag, float(rec["grams"])))
    path = HERE / "dishes.txt"
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("="):
                name, aliases = (part.strip() for part in line[1:].split("|", 1))
                extra.setdefault(name, []).extend(a.strip() for a in aliases.split(";") if a.strip())
                continue
            name, cuisine, serving, aliases, items = (part.strip() for part in line.split("|"))
            parsed = []
            for item in items.split(","):
                key, grams = item.strip().rsplit(" ", 1)
                parsed.append((key.replace("_", " "), INGREDIENTS.get(key, key), float(grams)))
            dishes[name] = {"cuisine": cuisine, "serving": serving,
                            "aliases": [a.strip() for a in aliases.split(";") if a.strip()], "items": parsed}
    return dishes, extra


def load_recipes(rows: list[dict]) -> tuple[list[dict], list[str], dict]:
    """Builds dish rows from recipes.csv and dishes.txt, computing nutrition from USDA ingredients."""
    index = [(r, norm_key(r["raw"]), r["raw"].lower()) for r in rows if r["source"] in ("usda_sr", "usda_foundation", "usda_fndds")]

    def resolve(fragment: str) -> dict | None:
        frag = fragment.lower().strip()
        exact = [r for r, _, raw in index if raw == frag]
        if exact:
            return min(exact, key=lambda r: r["priority"])
        tokens = norm_key(frag).split()
        hits = [(r, raw) for r, key, raw in index if all(re.search(r"\b" + re.escape(t), key) for t in tokens)]
        if not hits:
            return None
        hits.sort(key=lambda h: (not h[1].startswith(frag), len(h[1]), h[0]["priority"]))
        return hits[0][0]

    dishes, extra = read_dishes()
    out, log = [], []
    for dish, d in dishes.items():
        total = defaultdict(float)
        grams_total = 0.0
        missing, items = [], []
        for label, frag, grams in d["items"]:
            r = resolve(frag)
            if not r:
                missing.append(frag)
                continue
            log.append(f"    {dish:32s} {label:24s} -> {r['raw'][:70]}")
            items.append((label, r["raw"], grams))
            grams_total += grams
            for c in COLUMNS:
                if r[c] is not None:
                    total[c] += r[c] * grams / 100
            total["alcohol"] += r["alcohol"] * grams / 100
        if missing or grams_total <= 0:
            log.append(f"  !! {dish}: unresolved {missing}")
            continue
        row = {c: round(total[c] * 100 / grams_total, 3) for c in COLUMNS}
        row.update(raw=dish, name=dish, category=f"{d['cuisine']} dish", source="dailyhale_recipe", source_id=None,
                   priority=-1, alcohol=total["alcohol"] * 100 / grams_total,
                   portions=[(d["serving"], round(grams_total, 1))], cuisine=d["cuisine"],
                   aliases=list(d["aliases"]) + extra.get(dish, []), items=items)
        out.append(row)
    return out, log, extra


def build(offline: bool) -> None:
    print("Loading USDA datasets…")
    rows: list[dict] = []
    versions = {}
    for key in DATASETS:
        folder = dataset_dir(key, offline)
        versions[key] = folder.name
        rows += load_dataset(key, folder)

    before = len(rows)
    rows = [r for r in rows if atwater_ok(r)]
    print(f"Atwater check dropped {before - len(rows)} of {before} rows")

    recipes, recipe_log, extra_aliases = load_recipes(rows)
    print(f"Recipes: {len(recipes)} dishes")
    if "-v" in sys.argv:
        print("\n".join(recipe_log))
    else:
        for line in recipe_log:
            if line.startswith("  !!"):
                print(line)
    rows += recipes

    # Dedupe on cleaned name, prefer recipe > Foundation > SR > FNDDS.
    best: dict[str, dict] = {}
    for r in sorted(rows, key=lambda r: r["priority"]):
        best.setdefault(norm_key(r["name"]), r)
    rows = list(best.values())
    print(f"After dedupe: {len(rows)} foods")
    by_name = {r["name"]: r for r in rows}
    for name, aliases in extra_aliases.items():
        if name in by_name:
            by_name[name].setdefault("aliases", [])
            by_name[name]["aliases"] = list(dict.fromkeys(by_name[name]["aliases"] + aliases))
        else:
            print(f"  !! alias target not found: {name}")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    tmp = OUT.with_suffix(".tmp")
    tmp.unlink(missing_ok=True)
    db = sqlite3.connect(tmp)
    db.executescript(SCHEMA)
    rows.sort(key=lambda r: -popularity(r["name"], r["source"]))
    for i, r in enumerate(rows, start=1):
        cuisine = r.get("cuisine") or guess_cuisine(r["name"])
        # keep the original USDA wording searchable by appending it to category when it differs
        category = r["category"] or ""
        if norm_key(r["raw"]) != norm_key(r["name"]):
            category = f"{category} · {r['raw']}" if category else r["raw"]
        values = [round(r[c], 3) if r[c] is not None else None for c in COLUMNS]
        db.execute(
            f"INSERT INTO foods(id,name,brand,category,cuisine,source,source_id,{','.join(COLUMNS)},popularity,aliases) "
            f"VALUES (?,?,?,?,?,?,?,{','.join('?' * len(COLUMNS))},?,?)",
            [i, r["name"], None, category, cuisine, r["source"], r["source_id"], *values, popularity(r["name"], r["source"]),
             "; ".join(r.get("aliases") or []) or None],
        )
        db.executemany("INSERT INTO recipe_items(food_id,position,ingredient,usda_name,grams) VALUES (?,?,?,?,?)",
                       [(i, n, label, usda, g) for n, (label, usda, g) in enumerate(r.get("items") or [])])
        portions = list(r["portions"])
        if not any(p[1] == 100 for p in portions):
            portions.append(("100 g", 100.0))
        db.executemany("INSERT INTO portions(food_id,label,grams) VALUES (?,?,?)", [(i, l, g) for l, g in portions])

    db.execute("INSERT INTO foods_fts(foods_fts) VALUES ('rebuild')")
    meta = {
        "schema_version": "2",
        "built_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "food_count": str(len(rows)),
        "attribution": "U.S. Department of Agriculture, Agricultural Research Service. FoodData Central. fdc.nal.usda.gov (public domain).",
        **{f"dataset_{k}": v for k, v in versions.items()},
    }
    db.executemany("INSERT INTO meta VALUES (?,?)", meta.items())
    db.commit()
    db.execute("VACUUM")
    db.close()
    tmp.replace(OUT)
    print(f"Wrote {OUT} ({OUT.stat().st_size / 1e6:.1f} MB, {len(rows)} foods)")
    smoke()


def smoke() -> None:
    db = sqlite3.connect(OUT)
    for q in ["hyderabadi mutton biryani", "mutton biryani", "biryani", "murgh makhani", "chole", "chicken breast", "pad thai", "oatmeal", "latte", "banana"]:
        fts = " ".join(f'"{t}"*' for t in q.split())
        res = db.execute(
            "SELECT f.name, round(f.kcal), f.source FROM foods_fts JOIN foods f ON f.id = foods_fts.rowid "
            "WHERE foods_fts MATCH ? ORDER BY bm25(foods_fts, 10.0, 6.0, 1.0, 2.0) - f.popularity / 40.0 "
            "- (CASE WHEN lower(f.name) LIKE ? THEN 4 ELSE 0 END) LIMIT 3",
            (fts, q.lower() + "%"),
        ).fetchall()
        print(f"  {q!r:22} -> " + " | ".join(f"{n} ({k:.0f} kcal, {s})" for n, k, s in res))


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--offline", action="store_true")
    p.add_argument("-v", action="store_true", help="print recipe ingredient resolution")
    build(p.parse_args().offline)
