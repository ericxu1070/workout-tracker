# 12. The food model is chosen by an offline evaluation that sees what the phone sees

Status: Accepted

## Context

`tools/food-eval` fetches a test set, evaluates candidate models, prices hosted alternatives, and ships the chosen model's labels, embeddings and calorie table into the app.

## Decision

- The evaluation decodes images as the phone does: `BitmapFactory.decodeFile` ignores EXIF orientation, so cv2 is told to ignore it too. Embeddings are cached per model so a rerun after a crash reuses them, valid only when the row count matches.
- The test set: the two foods the current model fails on (steak, purple yam) get more queries and photos. Openverse finds few purple yam photos, so whole Commons categories are also fetched. Downloads use curl, not urllib, because Wikimedia's robot policy answers urllib with 429 for the same User-Agent, and sleep 1 s between files because Wikimedia throttles bursts.
- The "classes" list holds only the 61 test classes and is an optimistic upper bound; the longer lists also hold AIY's dish names, so a hit on one counts as correct.
- Conversion: `set_input_size` lets a timm trunk run at a non-native size by resampling its position embedding. Only fully connected, conv and depthwise conv weights are quantised, because a quantised `BATCH_MATMUL` fails to prepare in the TFLite runtime. FLOP counting must not run under `no_grad` because its module tracker needs grad hooks; the MobileNet v1 count is pinned to the paper's 569M multiply-adds at 224 px.
- With transformers 5, `get_text_features` returns an output object whose `pooler_output` is the projected embedding.
- Shipping: `plain.txt` order must equal the row order of the `.npy` text embeddings. float16 embeddings must keep each test photo's top guess and its set of three (near-ties of about 1e-5 may swap second and third, so only the set is asserted). Proper nouns are cased as the current model cases them. `calories.json` is written by hand one entry per line to keep its layout. `ship.py` inserts its own folder on `sys.path` because it runs under `python -I`.
- Calorie ranges: plain foods come from USDA FDC SR Legacy 2018-04 (FDC id, serving name, kcal), checked against the CSV, where nutrient 1008 is energy in kcal and a serving name may stop before USDA's parenthesised detail. Drinks with no calories are 0 to 10 kcal; plain vegetables 5 to 60; nuts and legumes assume a handful is about 160 to 200 kcal; group buckets are reused from the app's `calories.json`.
- Pricing of hosted models uses each vendor's documented image-token rule (Claude: ceil(w/28) times ceil(h/28), checked against the docs' own examples of 1521 and 1296 tokens; Gemini: 258 tokens up to 384 px, else per 768 px tile; OpenAI nano: 32 px patches times 1.2). Hosted inputs are cached under a name that includes the class, since every class has a `001.jpg`.

## Consequences

A model change ships only through `ship.py`, which re-checks the assertions above.

## Code paths

- `tools/food-eval/calories_plain.py`
- `tools/food-eval/convert.py`
- `tools/food-eval/evaluate.py`
- `tools/food-eval/fetch_testset.py`
- `tools/food-eval/flops.py`
- `tools/food-eval/hosted_haiku.py`
- `tools/food-eval/pricing.py`
- `tools/food-eval/report.py`
- `tools/food-eval/ship.py`
- `tools/food-eval/text_embed.py`
