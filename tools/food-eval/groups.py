"""Coarse food groups of AIY labels, shared by evaluate.py and report.py without cv2.

STEAK_DISHES are named steak dishes that are a plain grilled or broiled steak on the plate.
"""

STEAK_DISHES = {"london broil", "churrasco", "delmonico steak", "steak diane", "steak de burgo"}


def group(label):
    """Coarse group of an AIY label: its head noun, so 'Neapolitan pizza' becomes 'pizza'."""
    l = label.lstrip('"').lower()
    if l in STEAK_DISHES:
        return "steak"
    head = l.split()[-1]
    if head.endswith("burger"):
        return "burger"
    return head[:-1] if head.endswith("s") and not head.endswith("ss") else head


assert [group(x) for x in ("Neapolitan pizza", "London broil", "cheeseburger", "dumplings", "bass")] == ["pizza", "steak", "burger", "dumpling", "bass"]
