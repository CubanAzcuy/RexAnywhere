#!/usr/bin/env python3
"""Makes the app icons from docs/design/icon-source.jpeg (the dinosaur drawn in terminal characters).

    python3 tools/make-icon.py        # from the project folder; needs Pillow and numpy
"""
import numpy as np
from PIL import Image

SOURCE = "docs/design/icon-source.jpeg"
ANDROID = "platform/android/app/src/main/res/drawable-nodpi/icon_foreground.png"
APPLE = "platform/ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
ANDROID_SHARE = 0.60   # the drawing's width as a share of the layer: Android only promises to show the middle 61%
APPLE_SHARE = 0.74

def drawing_box(pixels):
    green = (pixels[:, :, 1] > 150) & (pixels[:, :, 1].astype(int) - pixels[:, :, 0] > 60)
    rows, columns = np.where(green)
    return columns.min(), columns.max(), rows.min(), rows.max()

def square(pixels, share):
    left, right, top, bottom = drawing_box(pixels)
    side = int(max(right - left, bottom - top) / share)
    reach = side  # more room than any crop needs; the edge colour is repeated outwards
    padded = np.pad(pixels, ((reach, reach), (reach, reach), (0, 0)), mode="edge")
    x = (left + right) // 2 + reach - side // 2
    y = (top + bottom) // 2 + reach - side // 2
    return Image.fromarray(padded[y:y + side, x:x + side])

pixels = np.asarray(Image.open(SOURCE).convert("RGB"))
square(pixels, ANDROID_SHARE).resize((432, 432), Image.LANCZOS).save(ANDROID)
square(pixels, APPLE_SHARE).resize((1024, 1024), Image.LANCZOS).save(APPLE)
print("wrote", ANDROID, "and", APPLE)
