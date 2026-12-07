# food-eval

Measures on-device food photo models on one public test set: the app's first model (Google
AIY Vision Food V1) and the candidates that replaced it. The app now runs PE-Core (step 9).
Nothing here ships in the app. Models, photos and results live under `build/`, which git
ignores.

## Setup (CPU only)

```sh
cd tools/food-eval
uv venv -p 3.11 build/conv && uv pip install -p build/conv/bin/python \
  torch==2.14.1 --index-url https://download.pytorch.org/whl/cpu
uv pip install -p build/conv/bin/python open-clip-torch==4.2.2 timm transformers \
  litert-torch==0.10.0 ai-edge-quantizer==0.10.1
uv venv -p 3.11 build/rt && uv pip install -p build/rt/bin/python \
  tflite-runtime==2.14.0 "numpy<2" pillow opencv-python-headless==4.10.0.84
uv venv -p 3.11 build/rtnew && uv pip install -p build/rtnew/bin/python \
  ai-edge-litert opencv-python-headless
```

`build/rt` is TFLite 2.14, the app's runtime before LiteRT. `build/rtnew` is current LiteRT,
the app's runtime now, needed here only for the `-dq8` files.

## Steps

1. `python3 -I fetch_testset.py fetch` downloads the photos listed in `testset.json`.
   (`candidates` is how they were found: Openverse and Wikimedia Commons, CC BY, CC BY-SA,
   CC0 and public domain only, then picked by hand.)
2. `build/conv/bin/python convert.py pe-t16-224 hf-hub:timm/PE-Core-T-16-384 224` exports a
   model's image half to `build/models/<name>-{f32,wo8,dq8}.tflite`. The others:
   `pe-t16-384 ... 384`, `pe-s16-{224,384} hf-hub:timm/PE-Core-S-16-384`,
   `pe-b16-224 hf-hub:timm/PE-Core-B-16 224`,
   `tinyclip-8m hf:wkcn/TinyCLIP-ViT-8M-16-Text-3M-YFCC15M 224`.
3. `build/conv/bin/python text_embed.py <name> <source>` embeds the label lists.
   The 224 px variants reuse the 384 px text tables (same text tower).
4. `build/rt/bin/python -I evaluate.py wo8`, then `f32`, then
   `build/rtnew/bin/python -I evaluate.py dq8` score every photo.
5. `build/rt/bin/python -I bench.py wo8` (and `f32`; `build/rtnew/bin/python -I bench.py dq8`)
   times one photo on one pinned CPU thread and records peak memory.
6. `python3 -I hosted_haiku.py` scores a 100-photo sample with Claude Haiku through the
   `claude` CLI. `python3 -I pricing.py` prints the hosted cost per photo.
7. `build/rt/bin/python -I report.py` writes `build/results/report.md`;
   `grid.py` draws the review cards.
8. `python3 -I calories_plain.py` maps the plain labels to calorie ranges. It also checks the
   two lowest buckets against USDA FoodData Central when the SR Legacy CSV is unpacked in
   `build/usda` (`curl -L -o build/usda/sr.zip https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_csv_2018-04.zip`,
   then `unzip` it there).
9. `build/rt/bin/python -I ship.py` writes the app's `assets/food`: `model.tflite` (the
   `pe-t16-384-dq8` file), `labels.txt`, `text.bin` (the label embeddings as float16) and
   `calories.json`. The app runs the model on LiteRT; on TFLite 2.14 the dq8 file returns zeros.

`labels_plain.txt` (312 plain foods) and `keys.json` (which labels count as right for each
test class) were written before any model was scored.
