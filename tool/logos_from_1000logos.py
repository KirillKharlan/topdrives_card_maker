#!/usr/bin/env python3
"""Takes the logo history out of saved 1000logos.net pages.

    pip install Pillow
    python tool/logos_from_1000logos.py pages/ --out history/
    python tool/make_logo_catalog.py --history history/

pages/  brand pages saved from the browser ("Save page as"), *.html.
Writes history/<slug>/<slug>_<from>-<to>.png and history/report_1000logos.csv (check it before building the catalog).
A page whose pictures were all saved moves to pages_done/, so it is not processed twice.
"""
import argparse, csv, io, json, os, re, shutil, time, urllib.parse, urllib.request
from html.parser import HTMLParser
from PIL import Image, ImageChops, ImageDraw, ImageFilter

HEADINGS = ('h2', 'h3', 'h4')
IMAGE = re.compile(r'\.(png|jpe?g|webp)$', re.I)
RANGE = re.compile(r'((?:18|19|20)\d\d)\s*[–—-]\s*((?:18|19|20)\d\d|today|present|now)?', re.I)
YEAR = re.compile(r'\b((?:18|19|20)\d\d)\b')


class Page(HTMLParser):
    def __init__(self):
        super().__init__()
        self.url, self.heading, self.text, self.link = '', None, '', None
        self.sections = []  # [heading, picture or None]

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == 'link' and a.get('rel') == 'canonical':
            self.url = a.get('href') or ''
        elif tag in HEADINGS:
            self.heading, self.text = tag, ''
        elif tag == 'a':
            self.link = a.get('href')
        elif tag == 'img' and self.sections and not self.sections[-1][1]:
            # the full-size file is usually the link around the picture; lazy pages keep it in data-src
            for src in (self.link, a.get('data-src'), a.get('data-lazy-src'), a.get('src')):
                if src and not src.startswith('data:') and IMAGE.search(src.split('?')[0]):
                    self.sections[-1][1] = src
                    break

    def handle_endtag(self, tag):
        if tag == self.heading:
            self.sections.append([' '.join(self.text.split()), None])
            self.heading = None
        elif tag == 'a':
            self.link = None

    def handle_data(self, data):
        if self.heading:
            self.text += data


def versions(sections):
    found = []
    for title, src in sections:
        m = RANGE.search(title)
        y = m or YEAR.search(title)
        if not y or not src:
            continue
        end = m.group(2) if m else None
        found.append({'title': title, 'src': src, 'from': int(y.group(1)),
                      'to': int(end) if end and end.isdigit() else None,
                      'open': bool(end) and not end.isdigit()})
    # a single year ("1933: second logo") lasts until the next version starts
    for i, v in enumerate(found):
        if v['to'] is None and not v['open']:
            later = [w['from'] for w in found[i + 1:] if w['from'] > v['from']]
            v['to'] = later[0] if later else None
    return found


def load(src, page_path, page_url):
    local = os.path.join(os.path.dirname(page_path), urllib.parse.unquote(src))
    if '://' not in src and os.path.isfile(local):
        return Image.open(local)
    url = urllib.parse.urljoin(page_url or 'https://1000logos.net/', src)
    request = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0 (personal logo archive)'})
    with urllib.request.urlopen(request, timeout=30) as r:
        data = r.read()
    time.sleep(1.5)  # be polite to the site
    return Image.open(io.BytesIO(data))


def remove_background(img, holes=False, tolerance=36):
    """Makes the one-colour background (white, as a rule) transparent.

    The colour is taken from the corners and spread in from the edges, so white that is
    enclosed by the logo (the white of a roundel, the inside of a letter) stays.
    holes=True also clears enclosed areas of the same colour (the inside of the Audi rings, but also
    white letters, so check the result).  A picture that already has transparency, or whose edge is
    not one colour (a photo), is returned unchanged.
    """
    rgba = img.convert('RGBA')
    w, h = rgba.size
    px = rgba.load()
    corners = [px[0, 0], px[w - 1, 0], px[0, h - 1], px[w - 1, h - 1]]
    if min(c[3] for c in corners) < 250:
        return rgba
    base = corners[0][:3]
    if any(max(abs(c[i] - base[i]) for i in range(3)) > 24 for c in corners):
        return rgba
    rgb = rgba.convert('RGB')
    if holes:
        close = ImageChops.difference(rgb, Image.new('RGB', rgb.size, base)).convert('L')
        mask = close.point(lambda d: 255 if d <= tolerance else 0)
    else:
        marker = (255, 0, 255) if base != (255, 0, 255) else (0, 255, 0)
        flooded = Image.new('RGB', (w + 2, h + 2), base)  # a frame lets the fill reach all four sides
        flooded.paste(rgb, (1, 1))
        ImageDraw.floodfill(flooded, (0, 0), marker, thresh=tolerance)
        flooded = flooded.crop((1, 1, w + 1, h + 1))
        mask = ImageChops.difference(flooded, Image.new('RGB', (w, h), marker)).convert('L')
        mask = mask.point(lambda d: 255 if d == 0 else 0)
    # a soft edge, pulled in a little so that no light fringe of the old background stays
    mask = mask.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.7))
    alpha = ImageChops.multiply(rgba.getchannel('A'), ImageChops.invert(mask))
    rgba.putalpha(alpha)
    return rgba


def save_png(img, path):
    """Writes to a temporary file, checks that it opens completely, then puts it in place.
    A write that is cut short can no longer leave half a logo under the real name."""
    tmp = path + '.tmp'
    img.save(tmp, 'PNG')
    with Image.open(tmp) as check:
        check.load()
    os.replace(tmp, path)


def trim(img, cutout=True):
    """Makes the background transparent and cuts the empty margins around the logo."""
    img = remove_background(img) if cutout else img.convert('RGBA')
    if img.getchannel('A').getextrema()[0] < 250:
        box = img.getchannel('A').point(lambda a: 255 if a > 8 else 0).getbbox()
    else:
        plain = Image.new('RGB', img.size, img.getpixel((0, 0))[:3])
        diff = ImageChops.difference(img.convert('RGB'), plain).convert('L')
        box = diff.point(lambda d: 255 if d > 16 else 0).getbbox()
    return img.crop(box) if box else img


def slug_of(url, path, known):
    name = urllib.parse.urlparse(url).path.strip('/').split('/')[0] or os.path.splitext(os.path.basename(path))[0]
    slug = re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-')
    slug = re.sub(r'-logo.*$', '', slug)
    if slug in known:
        return slug, True
    close = [k for k in known if k.startswith(slug + '-')]  # mercedes -> mercedes-benz
    return (close[0], True) if len(close) == 1 else (slug, False)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('pages')
    ap.add_argument('--out', default='history')
    ap.add_argument('--catalog', default='assets/brand_logos/catalog.json')
    ap.add_argument('--cutout', action='store_true', help='also make the one-colour background transparent (check the result)')
    a = ap.parse_args()
    known = set()
    if os.path.isfile(a.catalog):
        with open(a.catalog, encoding='utf-8') as f:
            known = {b['slug'] for b in json.load(f)['brands']}
    os.makedirs(a.out, exist_ok=True)
    rows = []
    for fn in sorted(os.listdir(a.pages)):
        if not fn.lower().endswith(('.html', '.htm')):
            continue
        path = os.path.join(a.pages, fn)
        page = Page()
        with open(path, encoding='utf-8', errors='replace') as f:
            page.feed(f.read())
        slug, ok = slug_of(page.url, path, known)
        found = versions(page.sections)
        if not found:
            rows.append([slug, '', '', '', 'NO VERSIONS FOUND: ' + fn])
        used = set()
        complete = bool(found)
        for v in found:
            stem = f"{slug}_{v['from']}-{v['to'] or ''}"
            n = 2
            name = stem
            while name in used:
                name, n = f'{stem}_{n}', n + 1
            used.add(name)
            try:
                folder = os.path.join(a.out, slug)
                os.makedirs(folder, exist_ok=True)
                save_png(trim(load(v['src'], path, page.url), a.cutout), os.path.join(folder, name + '.png'))
                status = 'ok' if ok else 'CHECK SLUG (would become a new brand)'
            except Exception as e:  # one broken picture must not stop the rest
                status = f'FAILED: {e}'
                complete = False
            rows.append([slug, name + '.png', v['title'], v['src'], status])
        if complete:
            done = os.path.normpath(a.pages) + '_done'
            os.makedirs(done, exist_ok=True)
            os.replace(path, os.path.join(done, fn))
            # "Save page complete" puts the pictures into a folder next to the page
            files = os.path.splitext(fn)[0] + '_files'
            source = os.path.join(a.pages, files)
            if os.path.isdir(source):
                shutil.rmtree(os.path.join(done, files), ignore_errors=True)
                shutil.move(source, os.path.join(done, files))
        print(f'{fn}: {slug}, {len(found)} logos' + ('' if complete else ' (page left in place, see the report)'))
    report = os.path.join(a.out, 'report_1000logos.csv')
    new = not os.path.exists(report)  # moved pages are not read again, so earlier rows are kept
    with open(report, 'a', newline='', encoding='utf-8-sig' if new else 'utf-8') as f:
        header = [['brand', 'file', 'heading', 'source', 'status']] if new else []
        csv.writer(f).writerows(header + rows)


if __name__ == '__main__':
    main()
