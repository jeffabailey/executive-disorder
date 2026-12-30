"""Move one costume colour of a pose sheet to its shade on the move sheet.

Sheets are drawn one at a time, so the same cloth can come back in another shade.
Colours outside the hue range, and very dark, pale, or grey pixels, stay as drawn.
"""
import numpy as np


def to_hsv(rgb):
    high = rgb.max(-1)
    spread = high - rgb.min(-1)
    safe = np.maximum(spread, 1e-9)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    hue = np.where(high == r, ((g - b) / safe) % 6, np.where(high == g, (b - r) / safe + 2, (r - g) / safe + 4)) / 6
    return np.where(spread > 0, hue, 0), spread / np.maximum(high, 1e-9), high


def to_rgb(hue, saturation, value):
    def channel(n):
        k = (n + hue * 6) % 6
        return value * (1 - saturation * np.clip(np.minimum(k, 4 - k), 0, 1))

    return np.stack([channel(5), channel(3), channel(1)], -1)


def offsets(hue, span):
    """Return hue as a signed distance from the middle of the span, and half its width. Reds may wrap past 1."""
    half = ((span[1] - span[0]) % 1) / 2
    return (hue - span[0] - half + 0.5) % 1 - 0.5, half


def median_shade(images, span):
    """Return the median (hue offset, saturation, value) of the colour, or None if it is absent."""
    found = []
    for image in images:
        pixels = np.asarray(image.convert("RGBA"))
        hue, saturation, value = to_hsv(pixels[..., :3] / 255.0)
        offset, half = offsets(hue, span)
        cloth = (pixels[..., 3] > 200) & (np.abs(offset) < half) & (saturation > 0.5) & (value > 0.3) & (value < 0.85)
        found.append(np.stack([offset[cloth], saturation[cloth], value[cloth]], -1))
    found = np.concatenate(found)
    return np.median(found, axis=0) if len(found) else None


def shift(image, span, shade, wanted):
    """Return the RGBA pixels with the colour moved from shade to wanted, fading out at the edges of the range."""
    pixels = np.asarray(image.convert("RGBA")).copy()
    hue, saturation, value = to_hsv(pixels[..., :3] / 255.0)
    offset, half = offsets(hue, span)
    weight = np.clip((offset + half + 0.015) / 0.02, 0, 1) * np.clip((half + 0.03 - offset) / 0.03, 0, 1)
    weight = weight * np.clip((saturation - 0.35) / 0.15, 0, 1) * np.clip((0.95 - value) / 0.1, 0, 1)
    hue = (hue + weight * (wanted[0] - shade[0])) % 1
    saturation = np.clip(saturation * (1 + weight * (wanted[1] / shade[1] - 1)), 0, 1)
    value = np.clip(value * (1 + weight * (wanted[2] / shade[2] - 1)), 0, 1)
    pixels[..., :3] = np.round(to_rgb(hue, saturation, value) * 255)
    return pixels
