"""THE SHIFT office props atlas (Stylized Cinematic Liminal Realism) -> assets/textures/office_props_{albedo,normal,orm}.png.
A 4x4 atlas of 512 px cells, one MATERIAL per cell; build_office_props.py maps every surface into one cell. Muted corporate
palette: institutional green, olive, aged beige, office grey, charcoal, muted wood, restrained warning red. Subtle wear:
edge-free noise, scuffs, fine grain; nothing glossy except the screen. numpy + Pillow only (same helpers as make_textures).
usage: .engine/venv/bin/python tools/art/make_office_textures.py"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(__file__))
from make_textures import noise, save, mix, font

S = 2048
K = S // 4
# cell order (x, y) -> name; build_office_props.py has the same table
CELLS = {
    "wood": (0, 0), "laminate": (1, 0), "powder": (2, 0), "charcoal": (3, 0),
    "steel": (0, 1), "fabric_olive": (1, 1), "fabric_char": (2, 1), "rubber": (3, 1),
    "green": (0, 2), "red": (1, 2), "card": (2, 2), "paper": (3, 2),
    "screen": (0, 3), "led": (1, 3), "door": (2, 3), "label": (3, 3),
}


def cell(seed, col, var=.06, cells=(6, 6), scuff=0.0, grain=None, speck=0.0):
    """albedo + height for one cell: base colour, low-frequency variation, optional grain, scuffs and specks."""
    n = noise(K, K, cells, 5, seed)
    rgb = np.ones((K, K, 3)) * np.asarray(col, float)
    rgb *= (1 - var / 2 + var * n)[..., None]
    h = n * .5
    if grain is not None:                                   # long fibres (wood, brushed metal, fabric)
        g = noise(K, K, grain, 3, seed + 1)
        rgb *= (.9 + .2 * g)[..., None]; h += g * .8
    if scuff > 0:                                            # pale wear patches and fine scratches
        s = np.clip((noise(K, K, (3, 3), 4, seed + 2) - .62) * 4, 0, 1) * scuff
        rgb = mix(rgb, np.clip(np.asarray(col) * 1.25 + .04, 0, 1), s)
    if speck > 0:
        sp = (np.random.default_rng(seed + 3).random((K, K)) > 1 - speck).astype(float)
        rgb *= (1 - .25 * sp)[..., None]; h -= sp * .4
    return rgb, h


def weave(seed, col):
    yy, xx = np.mgrid[0:K, 0:K]
    w = (np.sin(xx * .9) * np.sin(yy * .9) * .5 + .5)
    rgb, h = cell(seed, col, .08, (5, 5))
    rgb *= (.88 + .2 * w)[..., None]; h += w * .45
    return rgb, h


def build():
    rgb = np.zeros((S, S, 3)); h = np.zeros((S, S)); ro = np.full((S, S), .8); me = np.zeros((S, S)); em = np.zeros((S, S))

    def put(name, c, hh, r, m=0.0, e=0.0):
        x, y = CELLS[name]; a = slice(y * K, (y + 1) * K); b = slice(x * K, (x + 1) * K)
        rgb[a, b] = c; h[a, b] = hh; ro[a, b] = r; me[a, b] = m; em[a, b] = e

    # muted walnut veneer: long grain along U, darker figure
    c, hh = cell(701, [.30, .21, .15], .10, (4, 4), grain=(160, 6)); fig = noise(K, K, (2, 14), 4, 702)
    put("wood", c * (.85 + .3 * fig)[..., None], hh, .62)
    # aged beige / olive laminate desktop with fine speckle
    c, hh = cell(711, [.56, .53, .43], .07, (5, 5), scuff=.35, speck=.004); put("laminate", c, hh * .4, .72)
    # warm office-grey powder coat (orange peel)
    c, hh = cell(721, [.50, .50, .47], .05, (40, 40), scuff=.25); put("powder", c, hh * .7, .66)
    # charcoal textured plastic
    c, hh = cell(731, [.10, .10, .11], .08, (60, 60)); put("charcoal", c, hh * .6, .58)
    # brushed steel
    c, hh = cell(741, [.62, .62, .60], .06, (6, 6), grain=(400, 3)); put("steel", c, hh * .3, .42, .85)
    # chair fabric: olive (the assigned chair) and charcoal
    c, hh = weave(751, [.40, .42, .25]); put("fabric_olive", c, hh, .95)
    c, hh = weave(761, [.15, .15, .16]); put("fabric_char", c, hh, .95)
    # black rubber
    c, hh = cell(771, [.05, .05, .05], .05, (30, 30)); put("rubber", c, hh * .4, .9)
    # institutional green enamel (cabinets, door frames)
    c, hh = cell(781, [.25, .33, .26], .06, (6, 6), scuff=.45); put("green", c, hh * .5, .55)
    # restrained warning red plastic (confidential)
    c, hh = cell(791, [.40, .12, .10], .06, (30, 30), scuff=.2); put("red", c, hh * .5, .6)
    # archive cardboard with a printed label panel and a hand-holes
    c, hh = cell(801, [.55, .44, .30], .1, (5, 5), grain=(80, 80))
    im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im)
    d.rectangle((K * .2, K * .2, K * .8, K * .55), fill=(214, 206, 184), outline=(70, 60, 50), width=4)
    for i in range(4): d.line((K * .25, K * (.28 + i * .07), K * .75, K * (.28 + i * .07)), fill=(90, 85, 78), width=3)
    d.rounded_rectangle((K * .38, K * .66, K * .62, K * .76), 30, fill=(25, 20, 16))
    put("card", np.asarray(im) / 255., hh * .5, .9)
    # paper: off-white with faint typed lines (reads as a document, not a white block)
    c, hh = cell(811, [.88, .87, .82], .04, (8, 8))
    im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im)
    d.rectangle((K * .12, K * .08, K * .6, K * .13), fill=(70, 70, 72))
    for i in range(22):
        w = K * (.76 if i % 6 != 5 else .45)
        d.line((K * .12, K * (.2 + i * .033), K * .12 + w, K * (.2 + i * .033)), fill=(150, 150, 150), width=2)
    put("paper", np.asarray(im) / 255., hh * .2, .85)
    # dark screen glass (the live UI is its own quad in front of it)
    c, hh = cell(821, [.03, .035, .04], .05, (4, 4)); put("screen", c, hh * 0, .18, 0, 0)
    # LED / indicator: warm amber left half, green right half (emissive)
    led = np.zeros((K, K, 3)); led[:, :K // 2] = [1.0, .62, .25]; led[:, K // 2:] = [.45, .95, .55]
    put("led", led, np.zeros((K, K)), .4, 0, 1.0)
    # door leaf: muted dark wood veneer, vertical grain
    c, hh = cell(831, [.27, .20, .15], .1, (4, 4), grain=(6, 160), scuff=.2); put("door", c, hh, .6)
    # label card: cream with a thin border (text is Label3D in Godot)
    c, hh = cell(841, [.86, .82, .70], .05, (5, 5))
    im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im)
    d.rectangle((10, 10, K - 11, K - 11), outline=(60, 55, 48), width=8)
    put("label", np.asarray(im) / 255., hh * .2, .8)
    save("office_props", rgb, h, ro, me, em, 1.2)


if __name__ == "__main__":
    build()
