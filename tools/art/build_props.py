"""Waiting Room kit pieces -> assets/models/props.glb. Every piece stands on z=0 and faces -Y (Godot +Z)."""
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
    """soft box"""
    M = M or Matrix.Identity(4); rings = []
    for t, k in ((-1, .80), (-.92, .95), (-.6, 1), (.6, 1), (.92, .95), (1, .80)): rings.append(dict(c=M @ (Vector(c) + Vector((t * sx / 2, 0, 0))), u=M.to_3x3() @ Y, v=M.to_3x3() @ Z, ru=sy / 2 * k, rv=sz / 2 * k, w="x", e=4.5))
    p.tube(rings, reg, segs=20, caps=(reg, reg))
# chair unit: two seats back to back, 0.6 m wide, 1.4 m deep, 0.95 m high (exactly the bench collider)
p = Part("ChairPair")
for s in (1, -1):
    cushion(p, (0, -s * .40, .44), .56, .50, .09, VINYL); M = Matrix.Translation((0, -s * .115, .70)) @ Matrix.Rotation(math.radians(-s * 9), 4, "X"); cushion(p, (0, 0, 0), .56, .075, .46, VINYL, M)
    for x in (-.26, .26): rod(p, [(x, -s * .62, .0), (x, -s * .60, .40), (x, -s * .14, .40), (x, -s * .07, .92)], .014, METAL, 7)
    rod(p, [(-.285, -s * .18, .62), (-.285, -s * .58, .62), (-.285, -s * .60, .42)], .016, METAL, 7); p.box((-.285, -s * .40, .645), (.045, .34, .025), WOOD, "x")
for s in (1, -1): cushion(p, (0, -s * .64, .215), .595, .045, .37, VINYL)        # solid front: you can jump it, you cannot slide under it
rod(p, [(-.30, 0, .36), (.30, 0, .36)], .025, METAL); p.to_object(MAT)
p = Part("Coat"); P, UV, W = [], [], []                                                     # an overcoat sitting in a chair with nobody in it
for i in range(11):
    t = i / 10; row, ru, rw = [], [], []; z = .52 + .48 * t; y0 = -.26 + .14 * t
    for j in range(17):
        a = (j / 16 * 2 - 1) * math.pi; w = (.25 - .05 * t) * (1 if t < .85 else 1 - (t - .85) * 4); dd = .13 * (1 - .35 * t); f = 1 + .10 * math.sin(a * 5 + i * .7); row.append(Vector((math.sin(a) * w * f, y0 - math.cos(a) * dd * f, z))); ru.append((ml.lerp(COAT[0], COAT[2], j / 16), ml.lerp(COAT[1], COAT[3], t))); rw.append("x")
    P.append(row); UV.append(ru); W.append(rw)
p.grid(P, UV, W)
for s in (1, -1): rod(p, [(s * .21, -.14, .94), (s * .27, -.22, .74), (s * .25, -.44, .62), (s * .20, -.58, .58)], .055, COAT, 10); rod(p, [(s * .12, -.30, .53), (s * .13, -.56, .50), (s * .13, -.64, .20)], .075, COAT, 10)
p.to_object(MAT)
p = Part("Clock"); p.tube([dict(c=(0, y, 0), u=X, v=Z, ru=r, rv=r, w="x") for y, r in ((0, .40), (-.06, .42), (-.09, .41), (-.085, .37))], WOOD, segs=28)
p.group += 1; m = p.vert((0, -.07, 0), ((CLOCK[0] + CLOCK[2]) / 2, (CLOCK[1] + CLOCK[3]) / 2), "x"); ids = [p.vert((math.sin(a) * .375, -.07, math.cos(a) * .375), ((CLOCK[0] + CLOCK[2]) / 2 + math.sin(a) * .118, (CLOCK[1] + CLOCK[3]) / 2 + math.cos(a) * .118), "x") for a in [k / 28 * 2 * math.pi for k in range(29)]]
for j in range(28): p.f.append([m, ids[j + 1], ids[j]])
p.to_object(MAT)
for n, l, w in (("HandHour", .18, .022), ("HandMin", .30, .014)):
    q = Part(n); q.box((0, -.082, l / 2 - .03), (w, .006, l), BLACK, "x"); q.to_object(MAT)
p = Part("Radiator")
for i in range(9): rod(p, [(-.60 + i * .15, -.10, .10), (-.60 + i * .15, -.10, .78)], .055, METAL, 10)
for z in (.16, .72): rod(p, [(-.70, -.10, z), (.70, -.10, z)], .030, METAL)
p.to_object(MAT)
p = Part("Troffer"); p.box((0, 0, .06), (2.3, 5.1, .10), METAL, "x")
for x in (-.70, 0, .70): rod(p, [(x, -2.4, -.03), (x, 2.4, -.03)], .045, GLOW, 8)
for x in (-1.12, 1.12): p.box((x, 0, -.02), (.05, 5.1, .10), METAL, "x")
for y in (-2.52, 2.52): p.box((0, y, -.02), (2.3, .05, .10), METAL, "x")
p.to_object(MAT)
p = Part("NowServing"); p.box((0, -.10, 0), (2.2, .18, 1.1), BLACK, "x"); p.box((0, -.195, 0), (2.08, .012, .98), SIGN, "x"); p.to_object(MAT)
p = Part("Notice"); p.box((0, -.03, 0), (1.0, .05, 1.0), WOOD, "x"); p.box((0, -.06, 0), (.90, .01, .90), NOTE, "x"); p.to_object(MAT)
ml.export(os.path.join(ml.ROOT, "assets", "models", "props.glb"))
