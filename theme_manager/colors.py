"""Dominant color extraction."""

from PIL import Image


def dominant_color(path: str) -> str:
    """Return the average color of an image as a ``#rrggbb`` hex string."""
    with Image.open(path) as img:
        img = img.convert("RGB")
        img.thumbnail((50, 50))
        pixels = list(img.getdata())
    n = len(pixels)
    r = sum(p[0] for p in pixels) // n
    g = sum(p[1] for p in pixels) // n
    b = sum(p[2] for p in pixels) // n
    return f"#{r:02x}{g:02x}{b:02x}"
