# Food Classifier and Nutrition Data Licenses

This directory contains the on-device food photo model, its label list and text embeddings, and the calorie table for Repsilon's food recognition and calorie estimation feature. `tools/food-eval/ship.py` writes every file here except this one.

---

## 1. Food photo model (`model.tflite`)

* **Model:** the image encoder of PE-Core-T16-384 (Perception Encoder, Core, Tiny, patch 16, 384 px)
* **Publisher / Author:** Meta Platforms, Inc. and affiliates
* **Source:** `https://github.com/facebookresearch/perception_models` (licence file `LICENSE.PE`); weights as published at `https://huggingface.co/timm/PE-Core-T-16-384` (`license: apache-2.0`)
* **Changes:** converted to TensorFlow Lite by `tools/food-eval/convert.py`, with the model's mean and std normalisation built in and the output L2-normalised, then quantised to int8 weights with dynamic-range compute. Only the image encoder ships.
* **Input Tensor:** `[1, 384, 384, 3]` FLOAT32 (RGB pixel values 0–255)
* **Output Tensor:** `[1, 512]` FLOAT32 (L2-normalised image embedding)
* **License:** Apache License, Version 2.0

```text
                                 Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

   Copyright Meta Platforms, Inc. and affiliates

   Licensed under the Apache License, Version 2.0 (the "License");
   you may not use this file except in compliance with the License.
   You may obtain a copy of the License at

       http://www.apache.org/licenses/LICENSE-2.0

   Unless required by applicable law or agreed to in writing, software
   distributed under the License is distributed on an "AS IS" BASIS,
   WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
   See the License for the specific language governing permissions and
   limitations under the License.
```

---

## 2. Food labels (`labels.txt`)

* **Source:** Written for this app (`tools/food-eval/labels_plain.txt`): 312 plain foods and dishes, one per row of `text.bin`.
* **License:** Same as this repository.

---

## 3. Label text embeddings (`text.bin`)

* **Source:** Each label in `labels.txt`, put in the sentence "a photo of {label}, a type of food.", embedded by the text encoder of the same PE-Core-T16-384 checkpoint as `model.tflite` (`tools/food-eval/text_embed.py`). The text encoder itself does not ship.
* **Format:** 312 rows of 512 float16 values, little-endian, each row L2-normalised.
* **License:** Apache License, Version 2.0, as a derivative of PE-Core-T16-384 (section 1).

---

## 4. Calorie Range Table (`calories.json`)

* **Source:** Written for this app. Each label is assigned a rough per-serving calorie bucket by food category (`tools/food-eval/calories_plain.py` for the 312 labels in `labels.txt`).
* **Checked against USDA FoodData Central** only for the two lowest buckets: coffee, tea and water without milk or sugar (0–10 kcal) and plain vegetables (5–60 kcal). `calories_plain.py` lists the FDC ID and serving behind each of those 21 labels (SR Legacy, April 2018, public domain). Every other range is a coarse guess the user confirms or edits.
* **Older labels:** The table also keeps the rows for the labels of the app's earlier food model, Google AIY Vision Classifier Food V1, so meals logged with those labels still resolve. Those label names come from its label map (Copyright Google LLC, Apache License, Version 2.0, `https://www.kaggle.com/models/google/aiy/tfLite/vision-classifier-food-v1`). Nothing else of that model ships.
* **License:** Same as this repository, apart from the older label names above.
* **Serving Methodology:** Each label maps to a lower and upper bound (`kcalLow` to `kcalHigh`), never a single exact number.

---

## 5. Runtime

`model.tflite` runs on LiteRT (`com.google.ai.edge.litert:litert`, Copyright Google LLC, Apache License, Version 2.0, `https://github.com/google-ai-edge/LiteRT`), a library dependency rather than a file in this directory.
