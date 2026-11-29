"""Export the image half of a CLIP-style model to TFLite.

The exported graph takes [1, S, S, 3] float32 RGB in 0..255 (what a Bitmap gives),
does the model's own mean/std normalisation and returns an L2-normalised embedding.

Writes three files under build/models/:
  <name>-f32.tflite   float32, reference
  <name>-wo8.tflite   int8 weights, float compute; loads on the app's TFLite 2.14
  <name>-dq8.tflite   int8 weights, per-channel dynamic-range compute; needs LiteRT
                      (TFLite 2.14 runs it but returns all zeros)

build/conv/bin/python convert.py <name> <source> <size>
  source: hf-hub:<id> for OpenCLIP checkpoints, hf:<id> for transformers CLIP.
"""
import sys
from pathlib import Path

import torch
import torch.nn.functional as F

OUT = Path(__file__).parent / "build" / "models"


class ImageHalf(torch.nn.Module):
    def __init__(self, encode, mean, std):
        super().__init__()
        self.encode = encode
        self.register_buffer("mean", torch.tensor(mean).view(1, 3, 1, 1) * 255.0)
        self.register_buffer("std", torch.tensor(std).view(1, 3, 1, 1) * 255.0)

    def forward(self, x):
        x = (x.permute(0, 3, 1, 2) - self.mean) / self.std
        return F.normalize(self.encode(x), dim=-1)


class HfImage(torch.nn.Module):
    def __init__(self, model):
        super().__init__()
        self.model = model

    def forward(self, x):
        return self.model(pixel_values=x).image_embeds


def image_half(source, size):
    if source.startswith("hf:"):
        from transformers import CLIPImageProcessor, CLIPVisionModelWithProjection

        hub = source[3:]
        proc = CLIPImageProcessor.from_pretrained(hub)
        model = CLIPVisionModelWithProjection.from_pretrained(hub).eval()
        return ImageHalf(HfImage(model), proc.image_mean, proc.image_std).eval()
    import open_clip

    model = open_clip.create_model(source).eval()
    trunk = getattr(model.visual, "trunk", None)
    if trunk is not None and size != model.visual.image_size[0]:
        trunk.set_input_size(img_size=size)  # timm resamples the position embedding
    cfg = model.visual.preprocess_cfg
    return ImageHalf(model.visual, cfg["mean"], cfg["std"]).eval()


def main():
    name, source, size = sys.argv[1], sys.argv[2], int(sys.argv[3])
    import litert_torch
    from ai_edge_quantizer import quantizer, recipe

    OUT.mkdir(parents=True, exist_ok=True)
    half = image_half(source, size)
    sample = (torch.rand(1, size, size, 3) * 255,)
    f32 = OUT / f"{name}-f32.tflite"
    litert_torch.convert(half, sample).export(str(f32))

    q = quantizer.Quantizer(str(f32))
    q.load_quantization_recipe(recipe.weight_only_wi8_afp32())
    (OUT / f"{name}-wo8.tflite").write_bytes(q.quantize().quantized_model)

    q = quantizer.Quantizer(str(f32))
    # Weight matmuls and convs only: a quantised BATCH_MATMUL fails to prepare.
    for op in ("FULLY_CONNECTED", "CONV_2D", "DEPTHWISE_CONV_2D"):
        q.add_dynamic_config(regex=".*", operation_name=op, num_bits=8)
    (OUT / f"{name}-dq8.tflite").write_bytes(q.quantize().quantized_model)
    print(name, {p.name: p.stat().st_size for p in sorted(OUT.glob(f"{name}-*.tflite"))})


if __name__ == "__main__":
    main()
