"""THE NIGHT SHIFT office kit (doc 18) -> assets/models/office.glb. Same atlas and conventions as build_props.py:
every piece stands on z=0, faces -Y (Godot +Z), and uses the 'props' material regions. Text (emails, posters, the board,
the clocks' faces) is added in Godot with Label3D, so it stays editable data."""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
import meshlib as ml
from meshlib import Part
ml.reset(); MAT = ml.material("props"); X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
def c4(x, y, w=1, h=1, p=.012): return (x / 4 + p, 1 - (y + h) / 4 + p, (x + w) / 4 - p, 1 - y / 4 - p)
VINYL, METAL, WOOD, CLOCK, COAT, SIGN, NOTE, BLACK, GLOW = c4(0, 0, 2, 2), c4(2, 0), c4(3, 0), c4(2, 1), c4(3, 1), c4(0, 2, 2, 1), c4(2, 2), c4(3, 2), c4(0, 3)
def rod(p, pts, r, reg, segs=8):
    n = len(pts); rings = []
    for i, q in enumerate(pts):
        d = (Vector(pts[min(i + 1, n - 1)]) - Vector(pts[max(i - 1, 0)])).normalized(); u = d.cross(Z if abs(d.z) < .9 else X).normalized(); v = u.cross(d).normalized(); rings.append(dict(c=q, u=u, v=v, ru=r, rv=r, w="x"))
    p.tube(rings, reg, segs=segs, caps=(reg, reg))
def cushion(p, c, sx, sy, sz, reg, M=None):
    M = M or Matrix.Identity(4); rings = []
    for t, k in ((-1, .80), (-.92, .95), (-.6, 1), (.6, 1), (.92, .95), (1, .80)): rings.append(dict(c=M @ (Vector(c) + Vector((t * sx / 2, 0, 0))), u=M.to_3x3() @ Y, v=M.to_3x3() @ Z, ru=sy / 2 * k, rv=sz / 2 * k, w="x", e=4.5))
    p.tube(rings, reg, segs=20, caps=(reg, reg))
def disc(p, c, r, h, reg, segs=24):
    p.tube([dict(c=(c[0], c[1], c[2] + z), u=X, v=Y, ru=rr, rv=rr, w="x") for z, rr in ((0, r * .96), (h * .3, r), (h, r * .97))], reg, segs=segs, caps=(reg, reg))

# DESK: the sitter is on -Y. 1.4 x 0.75 top at 0.74, a drawer pedestal on the right, a modesty panel at the back
p = Part("Desk"); p.box((0, 0, .725), (1.4, .75, .03), WOOD, "x")
p.box((-.67, 0, .36), (.035, .7, .72), METAL, "x"); p.box((0, .33, .45), (1.3, .02, .5), METAL, "x")
p.box((.47, 0, .36), (.40, .66, .70), METAL, "x")
for z in (.58, .36, .14): p.box((.47, -.335, z), (.37, .012, .19), BLACK, "x"); p.box((.47, -.345, z + .04), (.12, .02, .015), METAL, "x")
p.to_object(MAT)
p = Part("Monitor"); p.box((0, .06, .005), (.24, .18, .012), BLACK, "x"); rod(p, [(0, .08, .01), (0, .09, .2)], .02, BLACK)
p.box((0, .05, .32), (.60, .04, .37), BLACK, "x"); p.box((0, .08, .32), (.3, .04, .2), BLACK, "x"); p.to_object(MAT)
p = Part("Keyboard"); p.box((0, 0, .01), (.44, .15, .02), BLACK, "x")
for i in range(5):
    for j in range(14): p.box((-.195 + j * .03, -.055 + i * .027, .024), (.022, .02, .008), METAL, "x")
p.to_object(MAT)
p = Part("OfficeChair")
for k in range(5):
    a = k / 5 * 2 * math.pi; e = Vector((math.sin(a) * .30, math.cos(a) * .30, .06)); rod(p, [(0, 0, .09), tuple(e)], .022, BLACK, 7); disc(p, (e.x, e.y, 0), .025, .03, BLACK, 10)
rod(p, [(0, 0, .08), (0, 0, .42)], .03, METAL, 10)
cushion(p, (0, 0, .46), .50, .48, .08, VINYL)
M = Matrix.Translation((0, .25, .80)) @ Matrix.Rotation(math.radians(-8), 4, "X"); cushion(p, (0, 0, 0), .46, .07, .55, VINYL, M)
rod(p, [(0, .2, .44), (0, .27, .56)], .02, BLACK)
for s in (1, -1): rod(p, [(s * .25, .1, .44), (s * .26, .05, .63), (s * .26, -.18, .63)], .016, BLACK, 7)
p.to_object(MAT)
p = Part("DeskLamp"); disc(p, (0, 0, 0), .08, .025, BLACK)
rod(p, [(0, 0, .02), (.02, .03, .26), (.05, .02, .30)], .011, METAL, 7); rod(p, [(.05, .02, .30), (.07, -.16, .40)], .011, METAL, 7)
p.tube([dict(c=(.07, -.18, .40 - z * .9), u=X, v=Y, ru=r, rv=r, w="x") for z, r in ((0, .02), (.03, .045), (.10, .085), (.11, .085))], BLACK, segs=20, caps=(BLACK, None))
p.tube([dict(c=(.07, -.18, .30), u=X, v=Y, ru=.07, rv=.07, w="x"), dict(c=(.07, -.18, .31), u=X, v=Y, ru=.02, rv=.02, w="x")], GLOW, segs=20)
p.to_object(MAT)
p = Part("Notepad"); p.box((0, 0, .004), (.15, .21, .008), NOTE, "x"); p.box((0, .1, .01), (.15, .012, .006), BLACK, "x"); p.to_object(MAT)
p = Part("Mug"); p.tube([dict(c=(0, 0, z), u=X, v=Y, ru=.04, rv=.04, w="x") for z in (0, .09)], VINYL, segs=16, caps=(VINYL, None)); rod(p, [(.04, 0, .07), (.065, 0, .065), (.065, 0, .025), (.04, 0, .02)], .008, VINYL, 6); p.to_object(MAT)
p = Part("Bin"); p.tube([dict(c=(0, 0, z), u=X, v=Y, ru=r, rv=r, w="x") for z, r in ((0, .13), (.32, .16))], METAL, segs=18, caps=(METAL, None)); p.to_object(MAT)
# PRINTER: a floor copier. Output tray at the front (-Y), scanner lid, a lit panel
p = Part("Printer"); p.box((0, 0, .45), (.62, .58, .9), METAL, "x"); p.box((0, .02, .93), (.6, .52, .06), BLACK, "x")
p.box((-.12, -.30, .62), (.34, .1, .015), NOTE, "x"); p.box((-.12, -.29, .70), (.38, .02, .03), BLACK, "x")
p.box((.2, -.25, .9), (.16, .1, .03), GLOW, "x")
for z in (.15, .35): p.box((0, -.292, z), (.56, .01, .16), BLACK, "x")
p.to_object(MAT)
p = Part("Sheet"); p.box((0, 0, .001), (.21, .297, .002), NOTE, "x"); p.to_object(MAT)
# VENDING MACHINE: glass front with coils, a coin panel, a lit header, the drop slot
p = Part("Vending")
p.box((0, .38, .93), (.92, .02, 1.86), METAL, "x"); p.box((-.45, 0, .93), (.02, .78, 1.86), METAL, "x"); p.box((.45, 0, .93), (.02, .78, 1.86), METAL, "x")
p.box((0, 0, 1.85), (.92, .78, .02), METAL, "x"); p.box((0, 0, .01), (.92, .78, .02), METAL, "x")
p.box((-.42, -.38, 1.05), (.06, .03, 1.3), METAL, "x"); p.box((.215, -.38, 1.05), (.03, .03, 1.3), METAL, "x"); p.box((0, -.38, .36), (.92, .03, .2), METAL, "x"); p.box((0, -.38, 1.72), (.92, .03, .1), METAL, "x")
p.box((0, .3, 1.05), (.8, .14, 1.3), BLACK, "x")
for r in range(5):
    for c in range(4): rod(p, [(-.34 + c * .16, .2, .58 + r * .24), (-.34 + c * .16, .05, .58 + r * .24)], .022, METAL, 6)
p.box((.335, -.38, 1.05), (.21, .03, 1.3), METAL, "x"); p.box((.34, -.395, 1.1), (.14, .02, .5), BLACK, "x"); p.box((.34, -.41, 1.25), (.04, .02, .07), METAL, "x"); p.box((.34, -.41, .95), (.07, .02, .04), BLACK, "x")
p.box((0, -.395, 1.80), (.86, .03, .1), GLOW, "x"); p.box((-.1, -.39, .2), (.5, .03, .14), BLACK, "x")
p.to_object(MAT)
p = Part("VendingGlass"); p.box((-.1, -.37, 1.05), (.6, .01, 1.26), BLACK, "x"); p.to_object(MAT)
p = Part("Coin"); disc(p, (0, 0, 0), .012, .003, METAL, 12); p.to_object(MAT)
p = Part("Partition"); p.box((0, 0, .62), (1.6, .05, 1.2), VINYL, "x"); p.box((0, 0, 1.235), (1.62, .07, .03), METAL, "x")
for x in (-.79, .79): p.box((x, 0, .62), (.03, .07, 1.24), METAL, "x")
p.to_object(MAT)
# LIFT: frame, two doors, call buttons. 1.3 wide x 2.3 high
p = Part("Lift"); p.box((0, 0, 2.35), (1.5, .12, .14), METAL, "x"); p.box((-.7, 0, 1.15), (.1, .12, 2.3), METAL, "x"); p.box((.7, 0, 1.15), (.1, .12, 2.3), METAL, "x")
for s in (-1, 1): p.box((s * .325, -.02, 1.14), (.64, .03, 2.26), METAL, "x"); p.box((s * .005, -.04, 1.14), (.01, .01, 2.26), BLACK, "x")
p.box((.95, -.02, 1.15), (.1, .03, .25), BLACK, "x"); disc(p, (.95, -.05, 1.20), .018, .01, GLOW, 10); disc(p, (.95, -.05, 1.10), .018, .01, GLOW, 10)
p.to_object(MAT)
p = Part("Frame"); p.box((0, 0, 0), (.64, .03, .88), BLACK, "x"); p.box((0, -.016, 0), (.58, .01, .82), SIGN, "x"); p.to_object(MAT)
# MATCHBOOK (open) and one MATCH
p = Part("Matchbook"); p.box((0, 0, .003), (.045, .06, .006), COAT, "x"); M = Matrix.Translation((0, .03, .006)) @ Matrix.Rotation(math.radians(-110), 4, "X"); p.box((0, .03, 0), (.045, .06, .003), COAT, "x", M)
for i in range(8): p.box((-.018 + i * .005, -.005, .012), (.003, .04, .002), NOTE, "x"); p.box((-.018 + i * .005, -.026, .012), (.004, .007, .004), COAT, "x")
p.to_object(MAT)
p = Part("Match"); p.box((0, 0, .025), (.003, .003, .05), NOTE, "x"); p.box((0, 0, .053), (.005, .005, .008), COAT, "x"); p.to_object(MAT)
# THE GUARD: tall, stooped, long coat, peaked cap, a torch held at the chest (a silhouette; the torch is a light in Godot)
p = Part("Guard"); P, UV, W = [], [], []
for i in range(13):
    t = i / 12; z = .12 + 1.48 * t; lean = .16 * t * t; row, ru, rw = [], [], []
    for j in range(19):
        a = (j / 18 * 2 - 1) * math.pi; wd = .26 - .04 * t + (.03 if t > .8 else 0); dp = .17 - .02 * t
        row.append(Vector((math.sin(a) * wd, -lean - math.cos(a) * dp, z))); ru.append((ml.lerp(COAT[0], COAT[2], j / 18), ml.lerp(COAT[1], COAT[3], t))); rw.append("x")
    P.append(row); UV.append(ru); W.append(rw)
p.grid(P, UV, W)
for s in (1, -1): rod(p, [(s * .1, .0, .0), (s * .1, .0, .15)], .06, BLACK, 8)
for s in (1, -1): rod(p, [(s * .27, -.15, 1.56), (s * .3, -.22, 1.3), (s * .14, -.42, 1.18)], .05, COAT, 9)
p.ball((0, -.24, 1.82), (.11, .12, .13), BLACK, "x"); p.tube([dict(c=(0, -.26, 1.92 + z), u=X, v=Y, ru=r, rv=r * 1.05, w="x") for z, r in ((0, .125), (.03, .12), (.07, .1))], BLACK, segs=18, caps=(BLACK, BLACK))
p.box((0, -.38, 1.925), (.18, .1, .012), BLACK, "x")
p.tube([dict(c=(0, -.44 - y, 1.2), u=X, v=Z, ru=r, rv=r, w="x") for y, r in ((0, .028), (.16, .028), (.19, .045), (.22, .045))], METAL, segs=14, caps=(METAL, GLOW))
p.to_object(MAT)
ml.export(os.path.join(ml.ROOT, "assets", "models", "office.glb"))
