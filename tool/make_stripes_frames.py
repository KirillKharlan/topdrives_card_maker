"""Draws the frames of the "stripes" template. Card units 1338x828, frames 2400x1494."""
import json
from PIL import Image, ImageDraw
W, H, K, SS = 2400, 1494, 2400 / 1338, 2
KY = 1494 / 828  # the frame picture is stretched to the card
CLASSES = dict(S='legendary', A='epic', B='ultra_rare', C='super_rare', D='rare', E='uncommon', F='common')

def pts(p):
    return [(x * K * SS, y * KY * SS) for x, y in p]

def poly(img, p, color):
    layer = Image.new('RGBA', img.size)
    ImageDraw.Draw(layer).polygon(pts(p), fill=color)
    img.alpha_composite(layer)

def rect(img, x0, y0, x1, y1, color):
    poly(img, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], color)

def make(cls, old):
    base = Image.open(f'assets/frames/{old}.png').convert('RGBA') if old else None
    color = dict(S=(255, 207, 25), A=(182, 61, 255), B=(255, 50, 56)).get(cls)
    if cls == 'none':
        color = (110, 110, 110)
    elif color is None:
        color = base.getpixel((round(30 * K), round(560 * KY)))[:3]
    img = Image.new('RGBA', (W * SS, H * SS))
    # darkening behind the stars and the tyres
    for y in range(640, 828):
        rect(img, 0, y, 1062, y + 1, (0, 0, 0, int(215 * ((y - 640) / 188) ** 1.3)))
    rect(img, 0, 0, 139, 96, (20, 20, 22, 185))        # logo tile
    rect(img, 139, 0, 1062, 96, (20, 20, 22, 115))     # title
    rect(img, 1062, 0, 1338, 828, (12, 12, 14, 150))   # stats column
    poly(img, [(1209.5, 0), (1338, 0), (1338, 96), (1189, 96)], (255, 255, 255, 14))
    for y in (282, 464, 646):
        rect(img, 1062, y, 1338, y + 3, (215, 190, 140, 105))
    for x1, y0, y1, a in ((26, 574, 587, 170), (54, 594, 612, 215), (86, 617, 636, 255)):
        poly(img, [(0, y0), (x1, y0 + x1 * .19), (x1, y1 + x1 * .19), (0, y1)], color + (a,))
    poly(img, [(0, 646), (139, 672), (139, 828), (0, 828)], color + (255,))
    if old:
        # the RQ letters, taken from the standard frame and drawn dark
        box = (0, round(765 * KY), round(139 * K), round(820 * KY))
        letters = Image.open('assets/frames/epic.png').convert('RGBA')  # purple: nothing else matches it
        src = letters.crop(box)
        mask = Image.new('L', src.size)
        ref = letters.getpixel((round(30 * K), round(560 * KY)))[:3]
        mask.putdata([255 if sum(abs(src.getpixel((x, y))[i] - ref[i]) for i in range(3)) < 90 else 0
                      for y in range(src.height) for x in range(src.width)])
        big = (src.width * SS, src.height * SS)
        img.paste(Image.new('RGBA', big, (24, 20, 18, 255)), (0, box[1] * SS), mask.resize(big, Image.BICUBIC))
    d = ImageDraw.Draw(img)
    gray = (160, 160, 160, 170)
    def ring(cx, cy, r):
        d.ellipse(pts([(cx - r, cy - r), (cx + r, cy + r)]), outline=gray, width=int(5 * K * SS))
    d.arc(pts([(185, 693), (211, 719)]), 215, 145, fill=gray, width=int(5 * K * SS))  # open jaw
    ring(271, 706, 11)
    rect(img, 208, 701, 262, 711, gray)
    import math
    for cx in (210, 287, 364):
        star = [(cx + (29 if i % 2 == 0 else 12) * math.sin(i * math.pi / 5),
                 774 - (29 if i % 2 == 0 else 12) * math.cos(i * math.pi / 5)) for i in range(10)]
        poly(img, star, color + (255,))
    # rounded black corners, as on the other frames
    corner = Image.new('L', img.size, 255)
    ImageDraw.Draw(corner).rounded_rectangle([0, 0, W * SS - 1, H * SS - 1], int(18 * K * SS), fill=0)
    img.paste(Image.new('RGBA', img.size, (0, 0, 0, 255)), (0, 0), corner)
    img.resize((W, H), Image.LANCZOS).save(f'assets/frames/stripes/{cls}.png', optimize=True)

for cls, old in CLASSES.items():
    make(cls, old)
make('none', None)

t = json.load(open('assets/templates/standard.json'))
t.update(id='stripes', name='Stripes')
t['frames'] = {c: f'assets/frames/stripes/{c}.png' for c in [*CLASSES, 'none']}
t['fields']['rq'] = dict(x=0, y=678, w=132, h=90, size=100, align='center', baseline=759, color='#1A1614')
t['blurRegions'] = [dict(x=143, y=0, w=918, h=97), dict(x=1062, y=0, w=276, h=828)]
json.dump(t, open('assets/templates/stripes.json', 'w'), indent=2)
