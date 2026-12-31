"""Draws the frames of the "stripes" template. Card units 1338x828, frames 2400x1494."""
import json
from PIL import Image, ImageDraw, ImageFilter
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

def standard_shape(frame, box):
    """Where the standard frame differs from its plain background inside box (card units)."""
    src = Image.open(f'assets/frames/{frame}.png').convert('RGBA')
    x0, y0, x1, y1 = box
    x0, x1, y0, y1 = round(x0 * K), round(x1 * K), round(y0 * KY), round(y1 * KY)
    mask = Image.new('L', (x1 - x0, y1 - y0))
    for y in range(y0, y1):
        bg = src.getpixel((round(560 * K), y))
        for x in range(x0, x1):
            p = src.getpixel((x, y))
            diff = max(abs(p[3] - bg[3]), *(abs(p[i] * p[3] - bg[i] * bg[3]) // 255 for i in range(3)))
            mask.putpixel((x - x0, y - y0), min(255, diff))
    return src, mask, (x0, y0)


def wrench_and_stars(img, frame, colour):
    # wrench: same shape and place, light and see-through
    _, mask, at = standard_shape(frame, (170, 682, 300, 728))
    peak = mask.getextrema()[1]
    layer = Image.new('RGBA', img.size)
    layer.paste(Image.new('RGBA', mask.size, (215, 215, 215, 255)), at,
                mask.point(lambda v: 0 if v < 6 else min(215, v * 260 // peak)))
    img.alpha_composite(layer)
    # stars: the standard shape, fill and outline both in the class colour
    _, mask, at = standard_shape(frame, (165, 736, 420, 824))
    layer = Image.new('RGBA', img.size)
    layer.paste(Image.new('RGBA', mask.size, colour + (255,)), at,
                mask.point(lambda v: 0 if v < 7 else 150).filter(ImageFilter.GaussianBlur(.8)))  # quiet
    img.alpha_composite(layer)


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
    # Header and stats column touch each other; the only gaps are the three thin ones
    # between the stats, as on the reference.
    rect(img, 0, 0, 139, 96, (20, 18, 20, 190))        # logo tile
    rect(img, 139, 0, 1062, 96, (20, 18, 20, 125))     # title
    rect(img, 1062, 0, 1338, 96, (16, 14, 16, 175))    # year and flag
    poly(img, [(1209.5, 0), (1338, 0), (1338, 96), (1189, 96)], (255, 255, 255, 12))
    for y0, y1 in ((96, 282.5), (285.5, 464), (467, 646), (649, 828)):
        rect(img, 1062, y0, 1338, y1, (14, 12, 14, 175))
    # measured on the reference pictures: same slope as the block, growing thickness
    for x1, y0, y1, a in ((27, 587, 596, 170), (55, 601, 614, 215), (86, 620, 636, 255)):
        poly(img, [(0, y0), (x1, y0 + x1 * .2), (x1, y1 + x1 * .2), (0, y1)], color + (a,))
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
        img.paste(Image.new('RGBA', big, (24, 20, 18, 255)), (0, (box[1] + round(8 * KY)) * SS),
                  mask.resize(big, Image.BICUBIC))
    # rounded black corners, as on the other frames
    corner = Image.new('L', img.size, 255)
    ImageDraw.Draw(corner).rounded_rectangle([0, 0, W * SS - 1, H * SS - 1], int(18 * K * SS), fill=0)
    img.paste(Image.new('RGBA', img.size, (0, 0, 0, 255)), (0, 0), corner)
    img = img.resize((W, H), Image.LANCZOS)
    wrench_and_stars(img, old or 'common', color)
    img.save(f'assets/frames/stripes/{cls}.png', optimize=True)

for cls, old in CLASSES.items():
    make(cls, old)
make('none', None)

t = json.load(open('assets/templates/standard.json'))
t.update(id='stripes', name='Stripes')
t['frames'] = {c: f'assets/frames/stripes/{c}.png' for c in [*CLASSES, 'none']}
t['fields']['rq'] = dict(x=0, y=678, w=132, h=90, size=100, align='center', baseline=759, color='#1A1614')
t['blurRegions'] = [dict(x=0, y=0, w=1338, h=96), dict(x=1062, y=96, w=276, h=732)]
json.dump(t, open('assets/templates/stripes.json', 'w'), indent=2)
