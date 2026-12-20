"""First-person arms (player R/L, the Usher's) and both weapons -> assets/models/fp_arms.glb
Arm space (after export to Godot): wrist at the origin, fingers along -Z, back of the hand +Y. Right thumb points -X.
Weapons: grip centre at the origin. APPEAL's blade runs along +Y; FINAL NOTICE's barrel runs along -Z."""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector, Matrix
import meshlib as ml, handlib as hl
from meshlib import Part

ml.reset()
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
def r8(x0, y0, x1, y1, pad=.06): p = pad / 8; return (x0 / 8 + p, 1 - y1 / 8 + p, x1 / 8 - p, 1 - y0 / 8 - p)
GLOVE, WHITE, SLEEVE, USLEEVE, CUFF = r8(0, 0, 3, 3), r8(3, 0, 6, 3), r8(0, 3, 4, 6), r8(4, 3, 8, 6), r8(6, 0, 8, 1)
STEEL, BRASS, DARK, LEATHER, WALNUT, PAPER, GLOW, BLACK, TRIM = r8(0, 6, 4, 7), r8(4, 6, 6, 7), r8(6, 6, 8, 7), r8(0, 7, 2, 8), r8(2, 7, 4, 8), r8(4, 7, 6, 8), r8(6, 7, 7, 8), r8(7, 7, 8, 8), r8(6, 1, 8, 3)
MAT = ml.material("fp")
FN = ["f0", "f1", "f2", "f3", "th"]


def arm(name, s, long, scale, glove, sleeve, usher):
    """s = +1 right hand (thumb to -X), -1 left"""
    M = Matrix(((0, -s, 0, 0), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1))); T = lambda p: M @ Vector(p)
    js = hl.joints(scale, long)
    bones = [("arm", None, T((-.30, 0, 0)), T((0, 0, 0))), ("hand", "arm", T((0, 0, 0)), T((.095 * scale, 0, 0)))]
    for f, n in enumerate(FN):
        bones += [(n + "a", "hand", T(js[f][0]), T(js[f][1])), (n + "b", n + "a", T(js[f][1]), T(js[f][2])), (n + "c", n + "b", T(js[f][2]), T(js[f][3]))]
    rig = ml.armature("Rig" + name, bones); p = Part("Arm" + name)
    hl.build(p, M, glove, lambda f, k: "hand" if f == "hand" else FN[f] + "abc"[k], scale=scale, long=long, segs=14, fat=1.0 if not usher else .88)
    def tube(prof, reg, w, segs=22, wr=0.0, seed=0, caps=(None, None), span=(0, 1)):
        p.tube([dict(c=T((x, 0, dz)), u=T((0, 1, 0)), v=T((0, 0, 1)), ru=a, rv=b, w=w(x) if callable(w) else w) for x, a, b, dz in prof], reg, segs=segs, wrinkle=wr, seed=seed, caps=caps, vspan=span)
    q = scale
    both = lambda x: {"hand": max(0, min(1, (x + .045) / .05)), "arm": 1 - max(0, min(1, (x + .045) / .05))}
    tube([(-.062, .0335, .0275, 0), (-.058, .0370, .0310, 0), (-.040, .0355, .0295, 0), (-.018, .0325, .0265, 0), (.004, .0300, .0230, 0)], glove, both, span=(.0, .12))         # glove gauntlet, rolled edge
    tube([(-.066, .0385, .0325, 0), (-.052, .0385, .0325, 0)], glove, "arm", span=(.01, .05))
    tube([(-.115, .0400, .0360, 0), (-.060, .0420, .0375, 0), (-.052, .0425, .0380, 0), (-.050, .0380, .0335, 0)], CUFF, "arm")                                                # shirt cuff
    if usher:
        tube([(-.95, .080, .080, -.02), (-.60, .066, .066, -.01), (-.30, .058, .058, 0), (-.16, .054, .052, 0), (-.085, .056, .052, 0), (-.080, .049, .046, 0)], sleeve, "arm", wr=.02, seed=4)
        tube([(-.135, .0565, .0535, 0), (-.120, .0580, .0550, 0), (-.105, .0565, .0535, 0)], TRIM, "arm")                                                                     # braid
        for k in range(3): p.ball(T((-.150 - k * .030, .0, .0560)), .0085, TRIM, "arm", 10, 7)
    else:
        tube([(-.62, .070, .070, -.02), (-.40, .062, .062, -.01), (-.25, .056, .055, 0), (-.14, .051, .048, 0), (-.085, .053, .049, 0), (-.079, .054, .050, 0), (-.081, .045, .041, 0)], sleeve, "arm", wr=.035, seed=2 + s)
        for k in range(3): p.ball(T((-.105 - k * .022, -.030, .0400)), .0065, BLACK, "arm", 8, 6)
        p.box(T((-.060, .0, .0400)), (.010, .016, .005), BRASS, "arm")                                                                                                             # cufflink
    # glove darts: three raised seams on the back of the hand
    for yk in (-.018, .0, .018):
        pts = [(.030, .0205), (.050, .0200), (.070, .0190), (.085, .0178)]
        p.tube([dict(c=T((x * q, yk * q * (1 + x * 3), z * q * (1.0 if not usher else .88) - abs(yk) * .12)), u=T((0, 1, 0)), v=Z, ru=.0016, rv=.0014, w="hand") for x, z in pts], glove, segs=6, vspan=(.2, .4))
    return p.to_object(MAT, rig)


arm("R", 1, 1.0, 1.0, GLOVE, SLEEVE, False); arm("L", -1, 1.0, 1.0, GLOVE, SLEEVE, False); arm("U", 1, 1.42, 1.12, WHITE, USLEEVE, True)


def flat(p, quad, uv):
    p.group += 1; p.f.append([p.vert(v, t, "x") for v, t in zip(quad, uv)])


# ------------------------------------------------------------------ APPEAL: a letter opener grown to the size of a sword
p = Part("Appeal"); u0, v0, u1, v1 = STEEL
prof = [(.070, .0210, .0055), (.10, .0185, .0062), (.20, .0235, .0058), (.40, .0230, .0052), (.60, .0205, .0042), (.74, .0160, .0032), (.83, .0085, .0022), (.875, .0004, .0004)]
for i in range(len(prof) - 1):
    z0, w0, t0 = prof[i]; z1, w1, t1 = prof[i + 1]; a0 = ml.lerp(u0, u1, (z0 - .07) / .81); a1 = ml.lerp(u0, u1, (z1 - .07) / .81)
    for sx in (1, -1):
        for sy in (1, -1):                                                      # four long facets
            A, B, C, D = Vector((0, sy * w0, z0)), Vector((sx * t0, 0, z0)), Vector((sx * t1, 0, z1)), Vector((0, sy * w1, z1)); ve = v0 if sy < 0 else v1; vm = (v0 + v1) / 2
            q, t = [A, B, C, D], [(a0, ve), (a0, vm), (a1, vm), (a1, ve)]
            n = (B - A).cross(D - A)
            if n.dot(Vector((sx, sy * .3, 0))) < 0: q, t = q[::-1], t[::-1]
            flat(p, q, t)
axis = lambda prof, reg, segs=16, e=2.0, caps=(None, None), wr=0: p.tube([dict(c=(0, 0, z), u=X, v=Vector((0, -1, 0)), ru=a, rv=b, w="x", e=e) for z, a, b in prof], reg, segs=segs, caps=caps, wrinkle=wr)
axis([(-.058, .0115, .0135), (-.030, .0130, .0155), (.0, .0125, .0150), (.030, .0120, .0145), (.050, .0110, .0130)], LEATHER, wr=.03)
axis([(.048, .016, .020), (.054, .019, .024), (.062, .017, .021), (.074, .010, .016)], BRASS)
for sy in (1, -1):                                                              # scroll guard: one quillon curls up, one down
    pts = [(sy * (.012 + .060 * t + .0), .058 + sy * .030 * t * t, .0075 * (1 - t * .55)) for t in [k / 8 for k in range(9)]]
    p.tube([dict(c=(0, y, z), u=X, v=Vector((0, -.2, 1)).normalized(), ru=r * .8, rv=r, w="x") for y, z, r in pts], BRASS, segs=9); p.ball((0, pts[-1][0] + sy * .003, pts[-1][1] + sy * .004), .0078, BRASS, "x", 10, 7)
axis([(-.060, .0135, .0155), (-.066, .0165, .0185), (-.078, .0185, .0205), (-.088, .014, .016), (-.092, .004, .005)], BRASS, caps=(None, None))
tag = Matrix.Translation((0.004, .030, .030)) @ Matrix.Rotation(math.radians(18), 4, "X"); p.box((0, 0, -.03), (.0012, .026, .050), PAPER, "x", tag)     # a paper tag on the guard
p.to_object(MAT)

# ------------------------------------------------------------------ FINAL NOTICE: chunky, too big, stamped like an envelope
K = 1.12; p = Part("Notice"); S = lambda *v: Vector(v) * K
def bar(y0, y1, z, a, b, reg, segs=8, e=2.0, caps=True, part=None):
    (part or p).tube([dict(c=S(0, y, z), u=Vector((-1, 0, 0)), v=Z, ru=a * K, rv=b * K, w="x", e=e) for y in (y0, y1)], reg, segs=segs, caps=(reg, reg) if caps else (None, None))
p.tube([dict(c=S(0, y, z), u=X, v=Vector((0, 1, .25)).normalized(), ru=a * K, rv=b * K, w="x", e=2.5) for y, z, a, b in ((-.038, -.066, .0165, .022), (-.036, -.056, .0170, .0225), (-.026, -.032, .0155, .0195), (-.016, -.006, .0145, .0185), (-.006, .024, .0135, .0200), (.0, .040, .012, .018))], WALNUT, segs=16, caps=(BRASS, None))
p.box(S(0, .028, .0365), S(.026, .092, .016), DARK, "x"); p.box(S(0, .028, .1015), S(.020, .098, .011), DARK, "x"); p.box(S(0, -.012, .068), S(.028, .026, .062), DARK, "x"); p.box(S(0, .078, .066), S(.026, .012, .074), DARK, "x")
bar(.080, .262, .0835, .0175, .0180, DARK, 8, caps=True); bar(.084, .236, .0585, .0100, .0100, DARK, 8); bar(.2615, .2635, .0835, .0098, .0098, BLACK, 12)
p.box(S(0, .252, .1065), S(.005, .016, .012), BRASS, "x"); p.box(S(0, -.018, .1095), S(.016, .008, .008), BRASS, "x")
p.tube([dict(c=S(0, .030 + .030 * math.cos(a), .016 + .024 * math.sin(a)), u=X, v=Vector((0, math.cos(a), math.sin(a))), ru=.0055 * K, rv=.003 * K, w="x") for a in [math.pi * (1.02 + k / 10 * .98) for k in range(11)]], BRASS, segs=7)
p.box(S(0, .022, .018), S(.005, .005, .024), BRASS, "x", Matrix.Rotation(math.radians(-8), 4, "X"))
p.box(S(.0150, .028, .1015), S(.0012, .070, .009), PAPER, "x"); p.box(S(-.0185, .160, .0835), S(.0012, .085, .020), PAPER, "x"); p.box(S(.0185, .160, .0835), S(.0012, .085, .020), PAPER, "x")
p.to_object(MAT)
c = Part("Cylinder"); n = 48; prof = []
for y in (-.030, -.027, .020, .030):                                            # fluted; origin on its own axis so it can spin
    rr = .0275 if y > -.029 else .025; ring = []
    for j in range(n + 1):
        a = (j / n * 2 - 1) * math.pi; fl = max(0, math.cos(a * 6)) ** 3 * (.0065 if y > -.01 else 0); ring.append(Vector((-math.sin(a) * (rr - fl), y, math.cos(a) * (rr - fl))) * K)
    prof.append(ring)
u0, v0, u1, v1 = BRASS
c.grid(prof, [[(ml.lerp(u0, u1, j / n), ml.lerp(v0, v1, i / 3)) for j in range(n + 1)] for i in range(4)], [["x"] * (n + 1)] * 4)
for end, sgn in ((0, -1), (3, 1)):
    c.group += 1; m = c.vert((0, prof[end][0].y, 0), ((u0 + u1) / 2, (v0 + v1) / 2), "x"); ids = [c.vert(q, (ml.lerp(u0, u1, .5 + .4 * math.sin(j / n * 6.283)), ml.lerp(v0, v1, .5 + .4 * math.cos(j / n * 6.283))), "x") for j, q in enumerate(prof[end])]
    for j in range(n): c.f.append([m, ids[j], ids[j + 1]] if sgn > 0 else [m, ids[j + 1], ids[j]])
for k in range(6):
    a = k / 6 * 2 * math.pi + math.pi / 6; q = Vector((math.sin(a) * .0165, 0, math.cos(a) * .0165)) * K
    for y, r in ((.0302, .0062), (-.0302, .0062)): c.tube([dict(c=q + Vector((0, yy, 0)), u=Vector((-1, 0, 0)), v=Z, ru=r * K, rv=r * K, w="x") for yy in (y * K - .0006, y * K + .0006)], BLACK if y > 0 else BRASS, segs=10, caps=(BLACK if y > 0 else BRASS,) * 2)
c.to_object(MAT)
h = Part("Hammer"); h.box((0, -.004, .012), (.008, .010, .030), DARK, "x"); h.box((0, -.015, .026), (.010, .018, .006), DARK, "x", Matrix.Rotation(math.radians(-25), 4, "X")); h.to_object(MAT)
ml.export(os.path.join(ml.ROOT, "assets", "models", "fp_arms.glb"))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ml.ROOT, "assets", "models", "src", "fp_arms.blend"))
