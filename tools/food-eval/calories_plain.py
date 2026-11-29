"""Give every label in labels_plain.txt a calorie range, reusing calories.json's buckets.

python3 -I calories_plain.py   writes build/calories_plain.json, prints what needed a new bucket,
                               and checks the USDA values when build/usda holds the CSV

Each label takes its food group's bucket unless named in OVERRIDE. Every bucket is one the app's
calories.json already uses, except two that no existing bucket fits: DRINK_ZERO (coffee, tea and
water without milk or sugar) and PLAIN_VEG (plain leafy and watery vegetables). Those two are
checked against USDA FoodData Central, SR Legacy release 2018-04: USDA below holds the FDC ID,
serving and kcal for each of their labels, and check_usda() recomputes every kcal from the
downloaded CSV (build/usda, see README) and asserts it lies inside the label's range.
"""
import csv
import json
from pathlib import Path

HERE = Path(__file__).parent
TABLE = HERE / "../../app/src/main/assets/food/calories.json"
SR = HERE / "build" / "usda" / "FoodData_Central_sr_legacy_food_csv_2018-04"

DRINK_ZERO = [0, 10]  # USDA: 0 to 3 kcal a cup or a shot; 10 allows a large mug or a double shot
PLAIN_VEG = [5, 60]  # USDA: 5 kcal (a cup of lettuce) to 45 (a whole cucumber) a serving, raw or boiled
# label -> (FDC ID, serving as USDA names it, kcal in that serving), all SR Legacy 2018-04
USDA = {
    "coffee": (171890, "1 cup (8 fl oz)", 2), "espresso": (171891, "1 fl oz", 3),
    "tea": (173227, "1 cup (8 fl oz)", 2), "green tea": (171917, "1 cup", 2),
    "water": (173647, "1 serving 8 fl oz", 0),
    "lettuce": (169249, "1 cup shredded", 5), "spinach": (168463, "1 cup", 41),
    "kale": (169238, "1 cup", 42), "cucumber": (168409, "1 cucumber (8-1/4\")", 45),
    "celery": (169988, "1 cup chopped", 14), "tomato": (170457, "1 cup, chopped or sliced", 32),
    "radish": (169276, "1 cup slices", 19), "bok choy": (170391, "1 cup, shredded", 20),
    "cabbage": (169975, "1 cup, chopped", 22), "red cabbage": (169977, "1 cup, chopped", 28),
    "zucchini": (169291, "1 medium", 33), "bell pepper": (170108, "1 large", 43),
    "mushrooms": (169252, "1 cup pieces", 44), "asparagus": (168389, "1 cup", 27),
    "lemon": (167746, "1 fruit (2-3/8\" dia)", 24), "kimchi": (170392, "1 cup", 22),
}
# bucket per "# group" header in labels_plain.txt; all from calories.json
GROUP = {
    "beef": [500, 800], "pork and lamb": [350, 650], "poultry": [350, 650],
    "fish and seafood": [250, 500], "eggs": [200, 400], "grains, bread and pasta": [250, 500],
    "vegetables": [80, 200], "starchy roots and tubers": [150, 300], "legumes, nuts and seeds": [150, 300],
    "fruit": [80, 200], "dairy": [150, 300], "soups and stews": [200, 400],
    "dishes from many cuisines": [450, 750], "drinks": [80, 200], "snacks and sweets": [250, 500],
}
OVERRIDE = {
    # beef
    "ground beef": [250, 500], "beef jerky": [80, 220], "beef stew": [300, 550], "meatballs": [300, 550],
    "hamburger": [450, 750], "cheeseburger": [450, 750], "hot dog": [300, 450], "meatloaf": [300, 550],
    # pork, poultry
    "bacon": [80, 220], "ham": [150, 300], "sausages": [300, 450], "chicken nuggets": [300, 450],
    "chicken salad": [250, 500], "chicken soup": [150, 300], "turkey breast": [200, 400],
    # fish
    "canned tuna": [80, 220], "sardines": [150, 300], "shrimp": [80, 220], "oysters": [80, 200],
    "mussels": [150, 300], "scallops": [80, 220], "fish and chips": [550, 850], "poke bowl": [450, 750],
    # eggs
    "boiled egg": [80, 200], "poached egg": [80, 200], "fried egg": [80, 200], "eggs benedict": [450, 750],
    "egg sandwich": [350, 650],
    # grains
    "white rice": [200, 400], "brown rice": [200, 400], "fried rice": [450, 750], "rice and beans": [350, 650],
    "breakfast cereal": [150, 300], "bread": [150, 300], "whole wheat bread": [150, 300], "toast": [150, 300],
    "rice cakes": [80, 200], "crackers": [80, 220], "tortilla": [80, 220], "croissant": [200, 400],
    "spaghetti": [450, 750], "spaghetti bolognese": [450, 750], "macaroni and cheese": [450, 750],
    "lasagna": [450, 750], "penne pasta": [450, 750], "noodles": [300, 550], "udon": [300, 550],
    "soba noodles": [300, 550], "pancakes": [350, 600], "waffles": [350, 600], "french toast": [350, 600],
    # vegetables
    "lettuce": PLAIN_VEG, "spinach": PLAIN_VEG, "kale": PLAIN_VEG, "cucumber": PLAIN_VEG, "celery": PLAIN_VEG,
    "tomato": PLAIN_VEG, "radish": PLAIN_VEG, "bok choy": PLAIN_VEG, "cabbage": PLAIN_VEG, "red cabbage": PLAIN_VEG,
    "zucchini": PLAIN_VEG, "bell pepper": PLAIN_VEG, "mushrooms": PLAIN_VEG, "asparagus": PLAIN_VEG,
    "green salad": [200, 450], "caesar salad": [200, 450], "corn on the cob": [80, 220],
    # roots
    "mashed potatoes": [200, 400], "french fries": [300, 500], "roast potatoes": [200, 400],
    "hash browns": [200, 400], "potato salad": [250, 500], "ube halaya": [250, 500],
    "fried plantain": [250, 400],
    # legumes and nuts: a handful of nuts is about 160-200 kcal
    "lentil soup": [200, 400], "baked beans": [200, 400], "hummus": [150, 300], "falafel": [250, 500],
    "peanut butter": [150, 300], "tofu": [80, 220], "edamame": [80, 220],
    # fruit
    "lemon": PLAIN_VEG, "avocado": [200, 400], "coconut": [250, 500], "dates": [150, 300],
    "raisins": [80, 220], "watermelon": [80, 200],
    # dairy
    "milk": [80, 220], "butter": [80, 200], "ice cream": [200, 400], "frozen yogurt": [200, 400],
    "milkshake": [350, 650], "cream cheese": [80, 200], "cottage cheese": [150, 300], "greek yogurt": [80, 220],
    # dishes
    "sandwich": [350, 650], "sub sandwich": [350, 650], "grilled cheese sandwich": [350, 650],
    "club sandwich": [350, 650], "wrap": [350, 650], "burrito": [550, 850], "pizza": [500, 800],
    "guacamole": [150, 300], "kimchi": PLAIN_VEG, "spring rolls": [200, 400], "samosa": [250, 500],
    "dal": [200, 400], "onigiri": [150, 350], "yakitori": [200, 400], "miso soup": [80, 200],
    "greek salad": [200, 450], "tempura": [350, 650], "dim sum": [300, 550], "dumplings": [300, 550],
    "bao buns": [300, 550], "shakshuka": [300, 550], "banh mi": [450, 750], "kebab": [450, 750],
    # drinks
    "coffee": DRINK_ZERO, "espresso": DRINK_ZERO, "tea": DRINK_ZERO, "green tea": DRINK_ZERO, "water": DRINK_ZERO,
    "latte": [150, 300], "cappuccino": [80, 200], "iced coffee": [80, 220], "bubble tea": [250, 500],
    "smoothie": [200, 400], "protein shake": [150, 300], "soda": [80, 200], "beer": [150, 300],
    "wine": [80, 200], "orange juice": [80, 220], "apple juice": [80, 220],
    # snacks
    "chocolate chip cookies": [250, 500], "candy": [80, 220], "jelly": [80, 200], "granola bar": [80, 220],
    "protein bar": [150, 300], "chocolate bar": [200, 400], "pretzels": [150, 300], "popcorn": [80, 220],
    "pudding": [150, 300], "trail mix": [150, 300], "donut": [250, 400], "cupcake": [200, 400],
    "brownie": [200, 400], "potato chips": [150, 300], "tortilla chips": [150, 300],
}


def mapping():
    """{plain label: [low, high]} in labels_plain.txt order."""
    out, group = {}, None
    for line in (HERE / "labels_plain.txt").read_text().splitlines():
        if line.startswith("# ") and line[2:] in GROUP:
            group = line[2:]
        elif line and not line.startswith("#"):
            out[line] = OVERRIDE.get(line, GROUP[group])
    assert not set(OVERRIDE) - set(out), set(OVERRIDE) - set(out)  # no typo'd override
    return out


def check_usda(out):
    """Every DRINK_ZERO and PLAIN_VEG label has a USDA serving, inside its range, that the CSV confirms."""
    new = {l for l, r in out.items() if r in (DRINK_ZERO, PLAIN_VEG)}
    assert new == set(USDA), new ^ set(USDA)
    for label, (_, _, kcal) in USDA.items():
        assert out[label][0] <= kcal <= out[label][1], (label, kcal, out[label])
    if not SR.exists():
        return "USDA CSV not downloaded; kcal taken from the table above"
    per100 = {r["fdc_id"]: float(r["amount"]) for r in csv.DictReader(open(SR / "food_nutrient.csv"))
              if r["nutrient_id"] == "1008"}  # Energy, kcal
    units = {r["id"]: r["name"] for r in csv.DictReader(open(SR / "measure_unit.csv"))}
    grams = {}
    for r in csv.DictReader(open(SR / "food_portion.csv")):
        unit = units.get(r["measure_unit_id"], "")
        name = f"{float(r['amount']):g} {'' if unit == 'undetermined' else unit + ' '}{r['modifier']}".replace("  ", " ").strip()
        grams[(int(r["fdc_id"]), name)] = float(r["gram_weight"])
    for label, (fdc, serving, kcal) in USDA.items():
        # a serving named here may stop before USDA's parenthesised detail, as "1 large" does
        g = next(w for (f, n), w in grams.items() if f == fdc and (n == serving or n.startswith(serving + " ")))
        assert round(per100[str(fdc)] * g / 100) == kcal, (label, per100[str(fdc)] * g / 100, kcal)
    return f"USDA kcal for {len(USDA)} labels match the SR Legacy CSV"


def main():
    buckets = {tuple(v) for v in json.loads(TABLE.read_text()).values()}
    out = mapping()
    new = [l for l, r in out.items() if tuple(r) not in buckets]
    print(check_usda(out))
    (HERE / "build" / "calories_plain.json").write_text(json.dumps(out, indent=0))
    print(len(out), "labels;", len(new), "in buckets calories.json did not have:", ", ".join(new))


if __name__ == "__main__":
    main()
