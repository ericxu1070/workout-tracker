"""Multiply-adds per photo for each candidate's image half, the device-independent cost.

build/conv/bin/python flops.py
AIY's MobileNet V1 has no PyTorch copy here, so mobilenet_v1_macs() counts it from the
paper's layer table.
"""
import torch
from torch.utils.flop_counter import FlopCounterMode

from convert import image_half

MODELS = {
    "pe-t16-224": ("hf-hub:timm/PE-Core-T-16-384", 224), "pe-t16-384": ("hf-hub:timm/PE-Core-T-16-384", 384),
    "pe-s16-224": ("hf-hub:timm/PE-Core-S-16-384", 224), "pe-s16-384": ("hf-hub:timm/PE-Core-S-16-384", 384),
    "tinyclip-8m": ("hf:wkcn/TinyCLIP-ViT-8M-16-Text-3M-YFCC15M", 224), "pe-b16-224": ("hf-hub:timm/PE-Core-B-16", 224),
}


def mobilenet_v1_macs(size=192, alpha=1.0):
    """MobileNet V1 (Howard et al. 2017, table 1) multiply-adds at a given input size."""
    c = lambda n: int(n * alpha)
    s, macs, cin = size // 2, 3 * 3 * 3 * c(32) * (size // 2) ** 2, c(32)
    for cout, stride in [(64, 1), (128, 2), (128, 1), (256, 2), (256, 1), (512, 2)] + [(512, 1)] * 5 + [(1024, 2), (1024, 1)]:
        s //= stride
        macs += 9 * cin * s * s + cin * c(cout) * s * s
        cin = c(cout)
    return macs


if __name__ == "__main__":
    assert abs(mobilenet_v1_macs(224) / 1e6 - 569) < 5  # the paper's 569M at 224 px
    print(f"aiy-food-v1 (MobileNet V1 192, without the 2024-way head): {mobilenet_v1_macs(192) / 1e9:.2f} GMAC")
    for name, (src, size) in MODELS.items():
        half = image_half(src, size).eval()
        with FlopCounterMode(display=False) as fc:  # not under no_grad: its module tracker needs grad hooks
            half(torch.rand(1, size, size, 3) * 255)
        print(f"{name}: {fc.get_total_flops() / 2e9:.2f} GMAC", flush=True)
