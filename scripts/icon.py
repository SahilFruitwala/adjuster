"""Draws assets/Adjuster.icns: two offset sliding panes on a teal tile. Needs Pillow."""
import pathlib
from PIL import Image, ImageDraw

S = 1024
tile = Image.new("RGBA", (S, S))
grad = Image.new("RGBA", (S, S))
g = ImageDraw.Draw(grad)
for y in range(S):
    t = y / S
    g.line([(0, y), (S, y)], fill=(int(20 + 6 * t), int(150 - 70 * t), int(140 - 50 * t), 255))
mask = Image.new("L", (S, S))
ImageDraw.Draw(mask).rounded_rectangle((100, 100, 924, 924), 185, fill=255)
tile.paste(grad, (0, 0), mask)
d = ImageDraw.Draw(tile)
d.rounded_rectangle((230, 270, 480, 660), 44, fill=(255, 255, 255, 255))
d.rounded_rectangle((544, 364, 794, 754), 44, fill=(255, 196, 92, 255))
d.rounded_rectangle((230, 710, 480, 754), 22, fill=(255, 255, 255, 130))
d.rounded_rectangle((544, 270, 794, 314), 22, fill=(255, 196, 92, 130))
tile.save(pathlib.Path(__file__).parent.parent / "assets/Adjuster.icns")
