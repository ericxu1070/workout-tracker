"""Give every label in labels_plain.txt a calorie range, reusing calories.json's buckets.

python3 -I calories_plain.py   writes build/calories_plain.json and prints what needed a new bucket

Each label takes its food group's bucket unless named in OVERRIDE. Every bucket is one the app's
calories.json already uses, except LOW_NEW (drinks without sugar, plain leafy and watery
vegetables), which no existing bucket fits: its numbers are per-serving values for those foods
in USDA FoodData Central (fdc.nal.usda.gov), rounded out to a range, and they would need the
owner's sign-off before shipping.
"""
import json
from pathlib import Path

HERE = Path(__file__).parent
TABLE = HERE / "../../app/src/main/assets/food/calories.json"

LOW_NEW = [0, 60]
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
    "lettuce": LOW_NEW, "spinach": LOW_NEW, "kale": LOW_NEW, "cucumber": LOW_NEW, "celery": LOW_NEW,
    "tomato": LOW_NEW, "radish": LOW_NEW, "bok choy": LOW_NEW, "cabbage": LOW_NEW, "red cabbage": LOW_NEW,
    "zucchini": LOW_NEW, "bell pepper": LOW_NEW, "mushrooms": LOW_NEW, "asparagus": LOW_NEW,
    "green salad": [200, 450], "caesar salad": [200, 450], "corn on the cob": [80, 220],
    # roots
    "mashed potatoes": [200, 400], "french fries": [300, 500], "roast potatoes": [200, 400],
    "hash browns": [200, 400], "potato salad": [250, 500], "ube halaya": [250, 500],
    "fried plantain": [250, 400],
    # legumes and nuts: a handful of nuts is about 160-200 kcal
    "lentil soup": [200, 400], "baked beans": [200, 400], "hummus": [150, 300], "falafel": [250, 500],
    "peanut butter": [150, 300], "tofu": [80, 220], "edamame": [80, 220],
    # fruit
    "lemon": LOW_NEW, "avocado": [200, 400], "coconut": [250, 500], "dates": [150, 300],
    "raisins": [80, 220], "watermelon": [80, 200],
    # dairy
    "milk": [80, 220], "butter": [80, 200], "ice cream": [200, 400], "frozen yogurt": [200, 400],
    "milkshake": [350, 650], "cream cheese": [80, 200], "cottage cheese": [150, 300], "greek yogurt": [80, 220],
    # dishes
    "sandwich": [350, 650], "sub sandwich": [350, 650], "grilled cheese sandwich": [350, 650],
    "club sandwich": [350, 650], "wrap": [350, 650], "burrito": [550, 850], "pizza": [500, 800],
    "guacamole": [150, 300], "kimchi": LOW_NEW, "spring rolls": [200, 400], "samosa": [250, 500],
    "dal": [200, 400], "onigiri": [150, 350], "yakitori": [200, 400], "miso soup": [80, 200],
    "greek salad": [200, 450], "tempura": [350, 650], "dim sum": [300, 550], "dumplings": [300, 550],
    "bao buns": [300, 550], "shakshuka": [300, 550], "banh mi": [450, 750], "kebab": [450, 750],
    # drinks
    "coffee": LOW_NEW, "espresso": LOW_NEW, "tea": LOW_NEW, "green tea": LOW_NEW, "water": LOW_NEW,
    "latte": [150, 300], "cappuccino": [80, 200], "iced coffee": [80, 220], "bubble tea": [250, 500],
    "smoothie": [200, 400], "protein shake": [150, 300], "soda": [80, 200], "beer": [150, 300],
    "wine": [80, 200], "orange juice": [80, 220], "apple juice": [80, 220],
    # snacks
    "chocolate chip cookies": [250, 500], "candy": [80, 220], "jelly": [80, 200], "granola bar": [80, 220],
    "protein bar": [150, 300], "chocolate bar": [200, 400], "pretzels": [150, 300], "popcorn": [80, 220],
    "pudding": [150, 300], "trail mix": [150, 300], "donut": [250, 400], "cupcake": [200, 400],
    "brownie": [200, 400], "potato chips": [150, 300], "tortilla chips": [150, 300],
}


def main():
    buckets = {tuple(v) for v in json.loads(TABLE.read_text()).values()}
    out, group, new = {}, None, []
    for line in (HERE / "labels_plain.txt").read_text().splitlines():
        if line.startswith("# ") and line[2:] in GROUP:
            group = line[2:]
        elif line and not line.startswith("#"):
            out[line] = OVERRIDE.get(line, GROUP[group])
            if tuple(out[line]) not in buckets:
                new.append(line)
    assert not set(OVERRIDE) - set(out), set(OVERRIDE) - set(out)  # no typo'd override
    (HERE / "build" / "calories_plain.json").write_text(json.dumps(out, indent=0))
    print(len(out), "labels;", len(new), "need the new bucket", LOW_NEW, ":", ", ".join(new))


if __name__ == "__main__":
    main()
