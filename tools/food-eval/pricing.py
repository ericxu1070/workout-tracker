"""Per-photo and per-user cost of sending the photo to a hosted model, from published prices.

python3 -I pricing.py
Assumes the phone uploads a 1024x768 JPEG, a 300-token text prompt, and a 40-token answer.
Prices and image-token rules were read on 2026-11-29 from the pages linked in the PR.
"""
from math import ceil

W, H, PROMPT, ANSWER = 1024, 768, 300, 40


def claude_tokens(w, h):  # platform.claude.com/docs/en/build-with-claude/vision
    return ceil(w / 28) * ceil(h / 28)


def gemini_tokens(w, h):  # 258 tokens if both sides <= 384, else 258 per 768x768 tile
    return 258 if max(w, h) <= 384 else 258 * ceil(w / 768) * ceil(h / 768)


def openai_nano_tokens(w, h):  # 32 px patches, times 1.2 for the nano model
    return ceil(ceil(w / 32) * ceil(h / 32) * 1.2)


# name: (image tokens, $ per M input, $ per M output)
MODELS = {
    "Claude Haiku 5.5": (claude_tokens(W, H), 0.10, 0.50),
    "Claude Haiku 5.5, batch": (claude_tokens(W, H), 0.05, 0.25),
    "Gemini 3.5 Flash-Lite": (gemini_tokens(W, H), 0.30, 2.50),
    "Gemini 3.8 Flash (to 2026-12-31)": (gemini_tokens(W, H), 0.75, 3.75),
    "OpenAI gpt-5.4-nano": (openai_nano_tokens(W, H), 0.20, 1.25),
}

if __name__ == "__main__":
    assert claude_tokens(1092, 1092) == 1521 and claude_tokens(1000, 1000) == 1296  # docs' own examples
    for name, (img, pin, pout) in MODELS.items():
        per = ((img + PROMPT) * pin + ANSWER * pout) / 1e6
        print(f"{name}: {img} image tokens, ${per:.6f}/photo, ${per * 90:.4f}/user-month at 3/day, "
              f"${per * 180:.4f} at 6/day")
