"""THE SHIFT office props (Stylized Cinematic Liminal Realism) -> assets/models/office_props.glb.
The playable office's furniture and equipment, replacing the greybox blocks. Separate from office.glb on purpose: the
comic prologue (and the runner's story mode) keep using office.glb, untouched.
Conventions (as build_office.py): metres; every piece stands on z = 0 unless noted; the FRONT faces -Y (Godot +Z);
one material, the office_props atlas (tools/art/make_office_textures.py), one cell per surface. Soft edges come from
superellipse tubes (rbox), so nothing reads as a raw cube under the ink pass.
Interaction-critical dimensions are fixed by the game code and noted where they are used (desk drawer, monitor glass,
printer output bin and exit slot, tray floors)."""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
import meshlib as ml
from meshlib import Part

ml.reset(); MAT = ml.material("office_props"); X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
CELLS = {"wood": (0, 0), "laminate": (1, 0), "powder": (2, 0), "charcoal": (3, 0), "steel": (0, 1), "fabric_olive": (1, 1),
         "fabric_char": (2, 1), "rubber": (3, 1), "green": (0, 2), "red": (1, 2), "card": (2, 2), "paper": (3, 2),
         "screen": (0, 3), "led": (1, 3), "door": (2, 3), "label": (3, 3)}
def R(name, p=.02):
    x, y = CELLS[name]; return (x / 4 + p / 4, 1 - (y + 1) / 4 + p / 4, (x + 1) / 4 - p / 4, 1 - y / 4 - p / 4)
WOOD, LAM, POW, CHAR, STEEL, FOLIVE, FCHAR, RUB = R("wood"), R("laminate"), R("powder"), R("charcoal"), R("steel"), R("fabric_olive"), R("fabric_char"), R("rubber")
GREEN, RED, CARD, PAPER, SCREEN, LABEL, DOOR = R("green"), R("red"), R("card"), R("paper"), R("screen"), R("label"), R("door")
LED_AMBER = (.25 + .01, .0 + .01, .25 + .11, .25 - .01)
LED_GREEN = (.25 + .14, .0 + .01, .5 - .01, .25 - .01)
PARTS = []


def rbox(p, c, size, reg, r=.25, M=None, segs=20):
    """a soft-edged box: a superellipse section swept along its longest axis, ends eased in. r = roundness 0..1."""
    M = M or Matrix.Identity(4); sx, sy, sz = size; c = Vector(c)
    ax = max(range(3), key=lambda i: size[i]); L = size[ax]
    a, u, v = [Vector(t) for t in ((X, Y, Z), (Y, X, Z), (Z, X, Y))[ax]]
    hu = (sx, sy, sz)[(ax + 1) % 3 if ax != 1 else 0] / 2; hv = (sx, sy, sz)[2 if ax != 2 else 1] / 2
    if ax == 0: hu, hv = sy / 2, sz / 2
    elif ax == 1: hu, hv = sx / 2, sz / 2
    else: hu, hv = sx / 2, sy / 2
    e = 2 + 16 * (1 - r)                                         # 2 = round, 18 = almost square
    ed = min(L / 2, min(hu, hv) * r * .6, .02)                   # how far the ends ease in
    rings = []
    for t, k in ((-1, 1 - .5 * r * .3), (-1 + 2 * ed / L if L > 0 else -1, 1), (1 - 2 * ed / L if L > 0 else 1, 1), (1, 1 - .5 * r * .3)):
        q = M @ (c + a * (t * L / 2)); R3 = M.to_3x3()
        rings.append(dict(c=q, u=R3 @ u, v=R3 @ v, ru=hu * k, rv=hv * k, w="x", e=e))
    p.tube(rings, reg, segs=segs, caps=(reg, reg), phase=math.pi / 4)     # the UV seam on a corner, not mid-face


def rod(p, pts, r, reg, segs=10):
    n = len(pts); rings = []
    for i, q in enumerate(pts):
        d = (Vector(pts[min(i + 1, n - 1)]) - Vector(pts[max(i - 1, 0)])).normalized(); u = d.cross(Z if abs(d.z) < .9 else X).normalized(); v = u.cross(d).normalized()
        rings.append(dict(c=q, u=u, v=v, ru=r, rv=r, w="x"))
    p.tube(rings, reg, segs=segs, caps=(reg, reg))


def disc(p, c, r, h, reg, segs=24, axis="z"):
    d = {"z": (X, Y, Z), "y": (X, Z, Y), "x": (Y, Z, X)}[axis]
    rings = [dict(c=Vector(c) + d[2] * z, u=d[0], v=d[1], ru=rr, rv=rr, w="x") for z, rr in ((0, r * .97), (h * .2, r), (h * .8, r), (h, r * .97))]
    p.tube(rings, reg, segs=segs, caps=(reg, reg))


def cushion(p, c, sx, sy, sz, reg, M=None):
    M = M or Matrix.Identity(4); rings = []
    for t, k in ((-1, .80), (-.92, .95), (-.6, 1), (.6, 1), (.92, .95), (1, .80)):
        rings.append(dict(c=M @ (Vector(c) + Vector((t * sx / 2, 0, 0))), u=M.to_3x3() @ Y, v=M.to_3x3() @ Z, ru=sy / 2 * k, rv=sz / 2 * k, w="x", e=4.5))
    p.tube(rings, reg, segs=20, caps=(reg, reg))


def done(p):
    PARTS.append(p.to_object(MAT))


def rotz(deg, at=(0, 0, 0)):
    return Matrix.Translation(at) @ Matrix.Rotation(math.radians(deg), 4, "Z")


def rotx(deg, at=(0, 0, 0)):
    return Matrix.Translation(at) @ Matrix.Rotation(math.radians(deg), 4, "X")


# =============================================================================================== DESKS
def desk(p, w, d, ped_x, ped_front, fronts=True, top=LAM):
    """an office desk: laminate top with a dark edge band at 0.74, a panel end on the left, a drawer pedestal on the right
    (ped_x = its centre; ped_front = its front face, -Y), a modesty panel at the back."""
    rbox(p, (0, 0, .721), (w, d, .03), CHAR, .35)                         # core + edge band
    rbox(p, (0, 0, .738), (w - .012, d - .012, .004), top, .1)            # the laminate skin (top surface at 0.74)
    rbox(p, (-w / 2 + .03, .0, .355), (.03, d - .07, .70), POW, .3)       # panel end
    rbox(p, (-w / 2 + .03, .0, .012), (.05, d - .05, .024), RUB, .5)     # its glide rail
    rbox(p, (0, d / 2 - .06, .47), (w - .12, .016, .44), POW, .2)         # modesty panel
    disc(p, (-w / 2 + .22, d / 2 - .1, .736), .028, .006, CHAR, 16)       # cable grommet
    pw, back = .44, d / 2 - .04
    depth = back - ped_front; cy = (back + ped_front) / 2
    for sx in (-1, 1):
        rbox(p, (ped_x + sx * (pw / 2 - .009), cy, .36), (.018, depth, .69), POW, .2)       # pedestal sides
    rbox(p, (ped_x, back - .009, .36), (pw - .02, .018, .69), POW, .2)                      # back
    rbox(p, (ped_x, cy, .035), (pw - .01, depth - .01, .05), RUB, .3)                        # plinth
    rbox(p, (ped_x, cy, .69), (pw - .02, depth, .03), POW, .2)                               # top rail
    rbox(p, (ped_x, cy + .02, .6), (pw - .04, depth - .03, .15), CHAR, .1)                  # the dark cavity behind the top drawer
    if fronts:                                                                               # the two lower drawers (static)
        for z0, z1 in ((.065, .325), (.335, .515)):
            zc, hz = (z0 + z1) / 2, z1 - z0
            rbox(p, (ped_x, ped_front - .01, zc), (pw - .02, .02, hz), POW, .25)
            rod(p, [(ped_x - .1, ped_front - .028, z1 - .035), (ped_x + .1, ped_front - .028, z1 - .035)], .006, STEEL, 8)
            for sx in (-1, 1): rod(p, [(ped_x + sx * .1, ped_front - .02, z1 - .035), (ped_x + sx * .1, ped_front - .028, z1 - .035)], .006, STEEL, 8)
            rbox(p, (ped_x, ped_front - .021, z1 - .07), (.07, .002, .022), LABEL, .1)     # label holder


p = Part("WorkDesk")          # the employee's desk 1.4 x 0.75 (DeskStation: pedestal front = the drawer front at Godot z 0.25)
desk(p, 1.40, .75, .43, -.25); done(p)

# the animated top drawer (DeskStation "Drawer" node = this origin; its front face at Godot z 0.27)
p = Part("DeskDrawer")
rbox(p, (0, -.26, 0), (.42, .02, .15), POW, .25)                                             # front
for sx in (-1, 1): rbox(p, (sx * .19, -.01, -.005), (.012, .48, .12), POW, .1)               # sides
rbox(p, (0, .225, -.005), (.37, .012, .12), POW, .1); rbox(p, (0, -.01, -.06), (.37, .47, .01), CHAR, .1)   # back, floor
rod(p, [(-.1, -.29, .04), (.1, -.29, .04)], .006, STEEL, 8)
for sx in (-1, 1): rod(p, [(sx * .1, -.27, .04), (sx * .1, -.29, .04)], .006, STEEL, 8)
rbox(p, (0, -.2705, -.02), (.07, .002, .022), LABEL, .1)
for i, (x, y) in enumerate(((-.12, .05), (-.1, .12), (.12, .1))):                            # a pen, a pencil, a paperclip box
    rod(p, [(x, y, -.05), (x + .1, y + .03, -.05)], .005, (CHAR, RED, LAM)[i], 6)
rbox(p, (-.02, .15, -.045), (.06, .04, .02), RED, .3)
done(p)

# a colleague's desk (GreyBlock "ColleagueDesk", 1.6 x 0.8): the same desk plus a sleeping monitor and work left behind
p = Part("ColleagueDesk")
desk(p, 1.60, .80, .53, -.27)
rbox(p, (.53, -.29, .6), (.42, .02, .15), POW, .25); rod(p, [(.43, -.305, .64), (.63, -.305, .64)], .006, STEEL, 8)
mon_at = Vector((0, .2, .74))
rbox(p, mon_at + Vector((0, .0, .006)), (.22, .16, .012), CHAR, .5); rbox(p, mon_at + Vector((0, .03, .17)), (.05, .025, .3), CHAR, .3)
rbox(p, mon_at + Vector((0, -.005, .31)), (.56, .035, .34), CHAR, .25); rbox(p, mon_at + Vector((0, -.024, .31)), (.52, .002, .30), SCREEN, .05)
rbox(p, (0, -.12, .752), (.44, .15, .022), POW, .3)
for i in range(4):
    for j in range(14): p.box((-.195 + j * .03, -.17 + i * .027, .766), (.024, .02, .008), LAM, "x")
for k in range(5): rbox(p, (-.45 + k * .004, .05 + k * .003, .743 + k * .0045), (.21, .297, .004), PAPER, .05, rotz(4 - 3 * k))
rbox(p, (-.62, .22, .79), (.08, .08, .1), CHAR, .7); rod(p, [(-.6, .22, .8), (-.57, .23, .9)], .004, RED, 6); rod(p, [(-.63, .21, .8), (-.65, .2, .89)], .004, STEEL, 6)
disc(p, (.33, -.05, .74), .04, .095, LAM, 16)
done(p)

# the manager's desk (Desk 3B): the centre kept clear for the tray the timesheet goes into; monitor and keyboard to one side
p = Part("ManagerDesk")
desk(p, 1.60, .80, .53, -.27)
rbox(p, (.53, -.29, .6), (.42, .02, .15), POW, .25); rod(p, [(.43, -.305, .64), (.63, -.305, .64)], .006, STEEL, 8)
mon_at = Vector((-.5, .2, .74))
rbox(p, mon_at + Vector((0, .0, .006)), (.22, .16, .012), CHAR, .5); rbox(p, mon_at + Vector((0, .03, .17)), (.05, .025, .3), CHAR, .3)
rbox(p, mon_at + Vector((0, -.005, .31)), (.5, .035, .31), CHAR, .25); rbox(p, mon_at + Vector((0, -.024, .31)), (.46, .002, .27), SCREEN, .05)
rbox(p, (-.5, -.17, .752), (.44, .15, .022), POW, .3)
for i in range(4):
    for j in range(14): p.box((-.695 + j * .03, -.22 + i * .027, .766), (.024, .02, .008), LAM, "x")
rbox(p, (.62, .25, .79), (.08, .08, .1), CHAR, .7); rod(p, [(.6, .25, .8), (.58, .27, .9)], .004, RED, 6)
rbox(p, (.6, -.2, .746), (.12, .08, .012), LABEL, .2)                                       # a nameplate
done(p)

# =============================================================================================== DESK EQUIPMENT
p = Part("Monitor24")         # Godot: the live screen quad is 0.55 x 0.32 at (0, 0.32, -0.026) from this origin: the glass is behind it
rbox(p, (0, .07, .006), (.25, .19, .012), CHAR, .6)                                          # base plate
rbox(p, (0, .095, .17), (.055, .03, .31), CHAR, .35, rotx(-6, (0, .095, .17)) @ Matrix.Translation((0, -.095, -.17)))
rbox(p, (0, .08, .32), (.13, .04, .1), CHAR, .4)                                             # VESA hinge
rbox(p, (0, .05, .32), (.60, .035, .37), CHAR, .25)                                          # panel (front face at y 0.0325)
rbox(p, (0, .07, .31), (.42, .04, .24), CHAR, .6)                                            # rear housing
rbox(p, (0, .0322, .32), (.556, .002, .324), SCREEN, .02)                                    # glass (under the live quad)
rbox(p, (.27, .031, .146), (.008, .002, .008), LED_GREEN, .3)                                # power light
rbox(p, (0, .031, .146), (.09, .001, .012), POW, .1)                                         # name plate
done(p)

p = Part("Keyboard104")       # same footprint as before (0.44 x 0.15): the hands' key columns are unchanged
rbox(p, (0, 0, .011), (.44, .15, .02), POW, .3, rotx(2.5, (0, 0, .011)) @ Matrix.Translation((0, 0, -.011)))
rows = [(-.058, 15, .024), (-.03, 14, .026), (-.003, 14, .026), (.024, 13, .028), (.051, 12, .03), (.068, 13, .022)]
for y, n, wk in rows:
    span = n * (wk + .004)
    for j in range(n):
        x = -span / 2 + (wk + .004) * (j + .5)
        p.box((x, y, .0255 + y * .04), (wk, .021 if y > .06 else .022, .009), LAM, "x")
p.box((0, -.058, .023), (.13, .022, .009), LAM, "x")                                        # space bar
for i, x in enumerate((.17, .19)): rbox(p, (x, .07, .022), (.006, .003, .002), LED_GREEN, .5)
done(p)

p = Part("Mouse")             # stands on z 0 (DeskStation moves it with the cursor)
p.ball((0, 0, .012), (.031, .055, .02), LAM, "x", segs=16, rows=9)
p.box((0, -.03, .031), (.002, .045, .004), CHAR, "x"); rbox(p, (0, -.025, .033), (.008, .014, .006), CHAR, .8)
rbox(p, (0, 0, .002), (.058, .1, .004), CHAR, .7)
done(p)

p = Part("MousePad")
rbox(p, (0, 0, .0015), (.23, .19, .003), FCHAR, .6); done(p)

p = Part("DeskLamp2")         # an articulated lamp; the shade is where DeskStation's warm spot light sits
disc(p, (0, 0, 0), .085, .028, CHAR, 24); rbox(p, (.04, -.05, .03), (.02, .012, .008), STEEL, .5)
rod(p, [(0, 0, .025), (0, .02, .12), (.01, .04, .28)], .009, STEEL, 8)
disc(p, (.01, .04, .275), .016, .02, CHAR, 12, "x")
rod(p, [(.01, .04, .285), (.04, -.06, .38), (.07, -.15, .40)], .009, STEEL, 8)
rod(p, [(.0, .03, .14), (.03, .07, .16)], .004, STEEL, 6)
p.tube([dict(c=(.07, -.17, .41 - z), u=X, v=Y, ru=r, rv=r, w="x") for z, r in ((-.02, .018), (0, .03), (.04, .06), (.10, .088), (.105, .09))], CHAR, segs=24, caps=(CHAR, None))
p.tube([dict(c=(.07, -.17, .31 + z), u=X, v=Y, ru=r, rv=r, w="x") for z, r in ((0, .07), (.006, .05), (.01, .02))], LED_AMBER, segs=20, caps=(None, LED_AMBER))
done(p)

p = Part("Mug2")              # stands on z 0, same size as the kit mug (the hands lift it)
p.tube([dict(c=(0, 0, z), u=X, v=Y, ru=r, rv=r, w="x") for z, r in ((0, .036), (.004, .04), (.09, .041), (.094, .039))], LAM, segs=20, caps=(LAM, None))
p.tube([dict(c=(0, 0, z), u=X, v=Y, ru=r, rv=r, w="x") for z, r in ((.094, .036), (.07, .036))], WOOD, segs=20, caps=(None, WOOD))
rod(p, [(.04, 0, .074), (.064, 0, .07), (.066, 0, .03), (.04, 0, .024)], .0075, LAM, 8)
done(p)

p = Part("DeskPhone")
rbox(p, (0, 0, .03), (.19, .21, .05), CHAR, .5, rotx(-10, (0, 0, .03)) @ Matrix.Translation((0, 0, -.03)))
rbox(p, (-.055, .0, .072), (.055, .19, .035), CHAR, .7)                                        # handset
for i in range(4):
    for j in range(3): rbox(p, (.025 + j * .026, -.05 + i * .024, .062 - i * .004), (.018, .016, .006), LAM, .5)
rbox(p, (.05, .07, .066), (.08, .03, .004), SCREEN, .1); rbox(p, (-.075, .09, .06), (.01, .01, .004), LED_AMBER, .5)
rod(p, [(-.08, -.08, .06), (-.1, -.1, .03), (-.09, -.12, .01), (-.06, -.11, .005)], .004, CHAR, 6)
done(p)

p = Part("PenCup")
p.tube([dict(c=(0, 0, z), u=X, v=Y, ru=.035, rv=.035, w="x") for z in (0, .1)], CHAR, segs=16, caps=(CHAR, None))
for i, (dx, dy, c) in enumerate(((.01, .0, STEEL), (-.012, .008, RED), (.004, -.014, CHAR), (-.01, -.01, LAM))):
    rod(p, [(dx, dy, .02), (dx * 2.5, dy * 2.5, .16 + i * .008)], .004, c, 6)
done(p)

p = Part("Stapler")
rbox(p, (0, 0, .012), (.04, .15, .024), CHAR, .5); rbox(p, (0, -.005, .033), (.036, .145, .02), RED, .6)
rbox(p, (0, .065, .03), (.03, .02, .02), STEEL, .4); done(p)

p = Part("Folders")           # three closed folders, a little askew
for k, c in enumerate((RED, CARD, GREEN)):
    rbox(p, (k * .006, k * .004, .006 + k * .012), (.24, .32, .01), c, .1, rotz(-3 + k * 4))
for k in range(2): rbox(p, (.01, -.002, .012 + k * .012), (.21, .297, .002), PAPER, .02, rotz(-1 + k * 3))
done(p)

p = Part("TentCard")          # a folded card (Godot rotates it); stands on z 0
rbox(p, (0, -.022, .068), (.105, .004, .14), LABEL, .1, rotx(-14, (0, 0, 0)))
rbox(p, (0, .022, .068), (.105, .004, .14), LABEL, .1, rotx(14, (0, 0, 0)))
done(p)

p = Part("IDBadge")           # lies flat; the clip at the top
rbox(p, (0, 0, .0015), (.054, .086, .003), LABEL, .4); rbox(p, (0, .046, .003), (.016, .012, .004), STEEL, .5)
rbox(p, (0, .018, .0032), (.03, .032, .0005), POW, .1)
rod(p, [(0, .05, .004), (.02, .09, .003), (.06, .12, .003), (.11, .1, .003)], .004, RED, 6)
done(p)

p = Part("AccessCard")
rbox(p, (0, 0, .0015), (.054, .086, .003), GREEN, .5); rbox(p, (0, -.02, .0032), (.04, .012, .0005), LABEL, .1)
done(p)

# =============================================================================================== CHAIRS
def task_chair(p, fab, arms=True, lever=True):
    """faces -Y (the sitter looks toward -Y); seat at 0.46 (the seated eye is 1.16)."""
    for k in range(5):
        a = k / 5 * 2 * math.pi + .3; e = Vector((math.sin(a) * .31, math.cos(a) * .31, .075))
        M = Matrix.Translation(Vector((0, 0, .09)) + (e - Vector((0, 0, .09))) / 2) @ rotz(-math.degrees(a)).to_3x3().to_4x4() @ Matrix.Rotation(math.atan2(-.015, .31), 4, "X")
        rbox(p, (0, 0, 0), (.045, .31, .03), CHAR, .6, M)
        p.ball(e + Vector((0, 0, -.045)), (.022, .028, .022), RUB, "x", segs=10, rows=6)        # caster
        rbox(p, e + Vector((0, 0, -.018)), (.02, .03, .03), CHAR, .6)
    disc(p, (0, 0, .055), .05, .06, CHAR, 16)
    rod(p, [(0, 0, .1), (0, 0, .26)], .032, CHAR, 14); rod(p, [(0, 0, .26), (0, 0, .41)], .022, STEEL, 12)
    rbox(p, (0, .02, .415), (.24, .26, .04), CHAR, .4)                                          # mechanism
    if lever:
        rod(p, [(.1, -.06, .41), (.22, -.12, .405)], .005, CHAR, 6); p.ball((.225, -.125, .405), (.014, .02, .012), CHAR, "x", segs=10, rows=6)
    rbox(p, (0, 0, .428), (.48, .46, .022), CHAR, .5)                                           # seat shell
    cushion(p, (0, 0, .465), .50, .48, .075, fab)
    rod(p, [(0, .17, .42), (0, .27, .45), (0, .29, .58)], .022, CHAR, 10)                      # spine
    M = Matrix.Translation((0, .27, .82)) @ Matrix.Rotation(math.radians(-9), 4, "X")
    cushion(p, (0, 0, 0), .46, .07, .52, fab, M)
    rbox(p, (0, .03, -.01), (.44, .03, .5), CHAR, .5, M)                                        # back shell
    if arms:
        for s in (1, -1):
            rbox(p, (s * .255, .03, .54), (.03, .05, .2), CHAR, .5)
            rbox(p, (s * .255, .0, .645), (.065, .25, .028), CHAR, .7)


p = Part("TaskChair"); task_chair(p, FOLIVE); done(p)            # the employee's (olive): recognisable all night
p = Part("TaskChairChar"); task_chair(p, FCHAR); done(p)          # everyone else's
p = Part("MeetingChair"); task_chair(p, FCHAR, arms=True, lever=False); done(p)

# =============================================================================================== TRAYS (floor at z 0)
def prism(p, prof, x0, x1, reg):
    """a convex profile [(y, z)...] (counter-clockwise seen from +x) extruded from x0 to x1"""
    u0, v0, u1, v1 = reg; ys = [q[0] for q in prof]; zs = [q[1] for q in prof]
    def uv(y, z): return (ml.lerp(u0, u1, .05 + .9 * (y - min(ys)) / (max(ys) - min(ys) or 1)), ml.lerp(v0, v1, .05 + .9 * (z - min(zs)) / (max(zs) - min(zs) or 1)))
    p.group += 1; a = [p.vert((x1, y, z), uv(y, z), "x") for y, z in prof]
    for i in range(1, len(a) - 1): p.f.append([a[0], a[i], a[i + 1]])
    p.group += 1; b = [p.vert((x0, y, z), uv(y, z), "x") for y, z in prof]
    for i in range(1, len(b) - 1): p.f.append([b[0], b[i + 1], b[i]])
    n = len(prof)
    for i in range(n):
        j = (i + 1) % n; p.group += 1
        y0, z0 = prof[i]; y1, z1 = prof[j]
        q = [p.vert((x0, y0, z0), (u0 + .01, v0 + .01), "x"), p.vert((x0, y1, z1), (u1 - .01, v0 + .01), "x"),
             p.vert((x1, y1, z1), (u1 - .01, v1 - .01), "x"), p.vert((x1, y0, z0), (u0 + .01, v1 - .01), "x")]
        p.f.append(q)


def tray(p, w, d, h, body, lip=.025, label=True):
    """a letter tray: floor at z 0, sides sloping from the low front lip up to the back, a label on the lip"""
    t = .007
    rbox(p, (0, 0, .004), (w, d, .008), body, .3)                                               # floor
    prof = [(-d / 2, 0), (d / 2, 0), (d / 2, h), (-d / 2 + .07, h * .78), (-d / 2, lip)]       # ccw seen from +x
    for sx in (-1, 1):
        x0 = sx * w / 2 - (t if sx > 0 else 0); prism(p, prof, x0, x0 + t, body)
    rbox(p, (0, d / 2 - .004, h / 2 + .002), (w, .008, h), body, .2)                              # back
    rbox(p, (0, -d / 2 + .004, lip / 2 + .002), (w, .008, lip), body, .2)                         # front lip
    if label:
        rbox(p, (0, -d / 2 - .002, lip / 2 + .002), (w * .45, .003, lip * .75), LABEL, .1)


p = Part("LetterTray"); tray(p, .34, .26, .06, LAM); done(p)                        # the employee's desk tray (beige)
p = Part("LetterTrayChar"); tray(p, .42, .32, .07, CHAR); done(p)                   # a manager's tray (Desk 3B)
p = Part("DeliveryTray"); tray(p, .42, .32, .09, RED, lip=.04)                      # the designated (confidential) delivery tray
rbox(p, (0, .19, .02), (.2, .04, .04), STEEL, .3); done(p)
p = Part("ArchiveTray"); tray(p, .42, .32, .08, POW, lip=.03)                        # archive trays A-E (steel, label card)
rbox(p, (0, -.17, .07), (.16, .01, .05), STEEL, .2, rotx(15, (0, -.17, .07)) @ Matrix.Translation((0, .17, -.07)))
rbox(p, (0, -.176, .07), (.13, .002, .038), LABEL, .1, rotx(15, (0, -.176, .07)) @ Matrix.Translation((0, .176, -.07)))
done(p)

p = Part("DeliveryStand")     # 0.5 x 0.9 x 0.36 (GreyBlock): a green enamel post with a top bracket for the tray
rbox(p, (0, 0, .015), (.42, .3, .03), CHAR, .4); rbox(p, (0, .06, .45), (.08, .08, .84), GREEN, .3)
rbox(p, (0, 0, .875), (.44, .32, .03), GREEN, .3); rbox(p, (0, -.04, .80), (.05, .2, .12), GREEN, .3)
rbox(p, (0, -.045, .6), (.24, .01, .12), LABEL, .1); done(p)

p = Part("ReportStack")       # one stapled report (a copy in a tray): 0.21 x 0.297, 4 mm; the paper cell on top
rbox(p, (0, 0, .002), (.21, .297, .004), PAPER, .02); rbox(p, (-.09, .135, .0045), (.012, .002, .0012), STEEL, .2); done(p)

# =============================================================================================== PRINTER (1.0 x 1.1 x 0.8)
# Godot: output bin centre (-0.17, 1.10, 0.06) floor 1.07 = Blender (-0.17, -0.06, 1.07); exit slot at Blender y 0.10, z 1.09;
# panel screen centre Godot (0.25, 1.06, 0.405) = Blender (0.25, -0.405, 1.06).
p = Part("Copier")
rbox(p, (0, 0, .03), (.92, .72, .05), RUB, .3)
for sx in (-1, 1):
    for sy in (-1, 1): p.ball((sx * .4, sy * .3, .012), (.02, .02, .015), RUB, "x", segs=8, rows=5)
rbox(p, (0, 0, .31), (.96, .76, .54), POW, .25)                                                     # paper deck
for i, (z0, z1) in enumerate(((.07, .23), (.24, .40), (.41, .565))):
    zc = (z0 + z1) / 2
    rbox(p, (0, -.385, zc), (.92, .02, z1 - z0 - .006), POW, .3)
    rbox(p, (0, -.398, z1 - .03), (.32, .012, .026), CHAR, .6)                                       # handle recess
    rbox(p, (.36, -.397, zc - .01), (.08, .003, .05), SCREEN, .2)                                     # paper-level window
    for k in range(3): rbox(p, (.335 + k * .025, -.399, zc - .01 - .015 + k * .008), (.012, .002, .004), LABEL, .1)
    rbox(p, (-.38, -.397, zc - .02), (.05, .002, .03), LABEL, .1)
rbox(p, (0, .02, .80), (.96, .72, .44), POW, .2)                                                    # engine body
rbox(p, (0, -.341, .80), (.88, .003, .38), POW, .15); rbox(p, (0, -.3425, .60), (.9, .003, .004), CHAR, .1)
rbox(p, (-.3, -.343, .95), (.12, .003, .03), CHAR, .3)                                                # front door latch
for k in range(7): rbox(p, (.481, .02 - .2 + k * .06, .8), (.004, .035, .24), CHAR, .4)               # side vents
rbox(p, (-.481, .0, .8), (.004, .5, .3), CHAR, .2)                                                    # side door seam
# top deck around the output bin
rbox(p, (.265, .02, 1.06), (.43, .72, .08), POW, .25)                                                 # right block
rbox(p, (-.215, .24, 1.09), (.53, .28, .14), POW, .25)                                               # exit housing (back left)
rbox(p, (-.215, .101, 1.088), (.46, .004, .014), RUB, .2)                                             # the exit slot
rbox(p, (-.475, -.12, 1.06), (.03, .48, .08), POW, .3)                                               # left wall
rbox(p, (-.215, -.37, 1.05), (.53, .02, .06), POW, .3)                                               # front lip
rbox(p, (-.215, -.13, 1.065), (.49, .46, .01), CHAR, .2)                                             # bin floor (1.07)
rbox(p, (-.215, -.13, 1.071), (.3, .3, .001), RUB, .2)
# the scanner lid and document feeder on the right
rbox(p, (.265, .06, 1.125), (.42, .56, .05), CHAR, .35)
rbox(p, (.265, .1, 1.17), (.3, .3, .04), CHAR, .5, rotx(10, (.265, .1, 1.17)) @ Matrix.Translation((-.265, -.1, -1.17)))
rbox(p, (.265, .26, 1.16), (.4, .06, .03), POW, .5)
# the control console (front right): vertical screen, keypad, status lights
rbox(p, (.27, -.335, 1.04), (.42, .13, .17), CHAR, .3)
rbox(p, (.25, -.4015, 1.06), (.21, .003, .075), SCREEN, .1)
for i in range(4):
    for j in range(3): rbox(p, (.39 + j * .022, -.4025, 1.1 - i * .022), (.016, .006, .015), LAM, .5)
rbox(p, (.42, -.403, 1.0), (.05, .008, .02), LED_GREEN, .4); rbox(p, (.12, -.4025, 1.0), (.012, .004, .012), LED_GREEN, .6)
rbox(p, (.15, -.4025, 1.0), (.012, .004, .012), LED_AMBER, .6)
rbox(p, (.25, -.402, .985), (.17, .002, .018), LABEL, .1)
done(p)

p = Part("Shredder")          # 0.5 x 0.8 x 0.4 (GreyBlock); the feed slot on top (the shredder receptacle)
rbox(p, (0, 0, .34), (.46, .36, .64), CHAR, .25)
rbox(p, (0, -.181, .32), (.3, .003, .34), SCREEN, .2)                                                # bin window
rbox(p, (0, -.182, .55), (.2, .003, .04), LABEL, .1)
rbox(p, (0, 0, .72), (.48, .38, .16), POW, .3)
rbox(p, (0, .02, .801), (.3, .012, .004), RUB, .1)                                                   # feed slot
rbox(p, (.17, -.191, .75), (.016, .006, .016), LED_GREEN, .6); rbox(p, (.13, -.191, .75), (.016, .006, .016), LED_AMBER, .6)
rbox(p, (-.15, -.191, .75), (.05, .01, .03), CHAR, .5)
for sx in (-1, 1):
    for sy in (-1, 1): p.ball((sx * .19, sy * .14, .015), (.018, .018, .015), RUB, "x", segs=8, rows=5)
done(p)

# =============================================================================================== ARCHIVE AND STORAGE
p = Part("ArchiveCounter")    # 5.6 x 0.9 x 0.6 (GreyBlock): the service counter the trays stand on
rbox(p, (0, 0, .875), (5.6, .6, .05), WOOD, .35)
rbox(p, (0, -.01, .45), (5.5, .55, .8), POW, .15)
rbox(p, (0, -.282, .45), (5.46, .01, .78), GREEN, .1)
for k in range(1, 7): rbox(p, (-2.75 + k * .786, -.29, .45), (.008, .006, .76), CHAR, .2)
rbox(p, (0, -.24, .03), (5.5, .04, .06), RUB, .3)
done(p)


def doc_box(p, c, w=.33, d=.26, h=.25, yaw=0):
    rbox(p, c + Vector((0, 0, h / 2)), (w, d, h), CARD, .12, rotz(yaw, c) @ Matrix.Translation(-c), segs=8)


p = Part("ArchiveShelving")   # 1.8 x 0.45 x 2.1 steel shelving, boxes and binders
for sx in (-1, 1):
    for sy in (-1, 1): rbox(p, (sx * .885, sy * .21, 1.05), (.03, .03, 2.1), POW, .2)
for k, z in enumerate((.08, .5, .92, 1.34, 1.76, 2.08)):
    rbox(p, (0, 0, z), (1.8, .45, .02), POW, .15)
    if z > 2: break
    x = -.85
    while x < .82:
        kind = (int(x * 7 + k * 3) % 5)
        if kind < 3:
            w = .33; doc_box(p, Vector((x + w / 2, .0, z + .01)), w, .3, .26 if k % 2 else .24, (k - 2) * .8); x += w + .015
        else:
            for b in range(4):
                c = (GREEN, CHAR, RED, GREEN)[(b + k) % 4]
                rbox(p, (x + .03 + b * .055, .0, z + .01 + .15), (.05, .28, .3), c, .2, segs=8); rbox(p, (x + .03 + b * .055, -.141, z + .21), (.03, .002, .06), LABEL, .1, segs=4)
            x += .24
done(p)

p = Part("FilingCabinet")     # 0.47 x 1.32 x 0.62, four drawers, institutional green
rbox(p, (0, 0, .67), (.47, .62, 1.30), GREEN, .2); rbox(p, (0, 0, .015), (.45, .6, .03), RUB, .3)
for i in range(4):
    zc = .17 + i * .31
    rbox(p, (0, -.315, zc), (.44, .015, .29), GREEN, .3)
    rbox(p, (0, -.325, zc + .07), (.1, .006, .035), STEEL, .3); rbox(p, (0, -.3255, zc + .07), (.08, .002, .022), LABEL, .1)
    rod(p, [(-.07, -.33, zc + .01), (.07, -.33, zc + .01)], .008, STEEL, 8)
disc(p, (.17, -.325, 1.28), .01, .01, STEEL, 10, "y")
done(p)

# =============================================================================================== MEETING ROOMS
def conf_table(p, L, D):
    rbox(p, (0, 0, .72), (L, D, .04), WOOD, .9)                                                   # rounded racetrack top
    rbox(p, (0, 0, .697), (L - .1, D - .1, .01), CHAR, .9)
    for sx in (-1, 1):
        rbox(p, (sx * L * .3, 0, .36), (.16, .5, .68), CHAR, .35)
        rbox(p, (sx * L * .3, 0, .02), (.5, D * .7, .04), CHAR, .5)
    rbox(p, (0, 0, .742), (.3, .12, .004), STEEL, .4)                                             # power box lid


p = Part("ConfTable32"); conf_table(p, 3.2, 1.4); done(p)
p = Part("ConfTable40"); conf_table(p, 4.0, 1.4); done(p)

p = Part("Projector")         # ceiling mount: the drop pole's top at z 0.5
rbox(p, (0, 0, .05), (.32, .26, .1), LAM, .5); disc(p, (.09, -.13, .05), .035, .03, CHAR, 16, "y")
p.ball((.09, -.162, .05), (.026, .004, .026), SCREEN, "x", segs=12, rows=6)
for k in range(5): rbox(p, (-.161, -.08 + k * .04, .05), (.002, .02, .06), CHAR, .3)
rbox(p, (0, 0, .11), (.12, .12, .02), CHAR, .3); rod(p, [(0, 0, .12), (0, 0, .5)], .018, STEEL, 10)
disc(p, (0, 0, .49), .07, .01, CHAR, 16)
rbox(p, (.12, -.13, .025), (.01, .002, .01), LED_GREEN, .5); done(p)

p = Part("ProjScreen")        # wall-mounted, 2.0 wide; the case's back at y 0 (the wall)
rod(p, [(-1.05, -.05, 0), (1.05, -.05, 0)], .045, LAM, 14)
for sx in (-1, 1): rbox(p, (sx * 1.07, -.05, 0), (.04, .1, .1), CHAR, .5)
rbox(p, (0, -.055, -.72), (1.9, .004, 1.4), LABEL, .02)
rod(p, [(-.95, -.055, -1.43), (.95, -.055, -1.43)], .012, CHAR, 8)
rbox(p, (0, -.06, -1.47), (.03, .006, .06), CHAR, .5); done(p)

# =============================================================================================== DOORS
p = Part("DoorLeaf")          # 1.06 x 2.18 x 0.05, origin at the bottom centre; hinge side -x, the lever at +x 0.43
rbox(p, (0, 0, 1.09), (1.06, .05, 2.18), DOOR, .2)
for sy in (-1, 1):
    rbox(p, (0, sy * .0255, .12), (.98, .002, .22), STEEL, .1)                                    # kick plates
    disc(p, (.43, sy * .025, 1.05), .028, sy * .012, STEEL, 16, "y")                            # roses
    rod(p, [(.43, sy * .037, 1.05), (.43, sy * .06, 1.05), (.31, sy * .065, 1.045)], .01, STEEL, 10)   # lever (toward the hinge)
    disc(p, (.43, sy * .025, .95), .012, sy * .008, STEEL, 12, "y")                             # key escutcheon
for z in (.25, 1.1, 1.95): rod(p, [(-.532, 0, z - .06), (-.532, 0, z + .06)], .01, STEEL, 10)
done(p)

p = Part("DoorFrame")         # for a 1.1 x 2.2 opening in a 0.12 wall: jambs and head 0.16 deep, institutional green
for sx in (-1, 1): rbox(p, (sx * .575, 0, 1.12), (.05, .16, 2.24), GREEN, .25)
rbox(p, (0, 0, 2.225), (1.2, .16, .05), GREEN, .25)
for sx in (-1, 1):
    for sy in (-1, 1): rbox(p, (sx * .605, sy * .085, 1.12), (.03, .012, 2.26), GREEN, .4)
rbox(p, (0, .085, 2.265), (1.24, .012, .05), GREEN, .4); rbox(p, (0, -.085, 2.265), (1.24, .012, .05), GREEN, .4)
done(p)

p = Part("Coat")              # a coat left over a chair's back (TaskChair: backrest top at about z 1.08, at y 0.27)
rbox(p, (0, .29, 1.085), (.46, .11, .06), LAM, .8)
rbox(p, (0, .335, .80), (.44, .03, .56), LAM, .4, rotx(4, (0, .335, .8)) @ Matrix.Translation((0, -.335, -.8)))
rbox(p, (0, .225, .97), (.42, .03, .22), LAM, .4, rotx(-8, (0, .225, .97)) @ Matrix.Translation((0, -.225, -.97)))
for sx in (-1, 1):
    rod(p, [(sx * .22, .30, 1.06), (sx * .25, .33, .86), (sx * .26, .35, .64)], .042, LAM, 10)
    rbox(p, (sx * .26, .35, .615), (.07, .07, .04), LAM, .8)
rbox(p, (0, .228, .9), (.012, .002, .16), CHAR, .2)
done(p)

p = Part("SignPlate")         # a wall sign backing, 1 x 0.25 (scaled per sign); the text is a Label3D in front
rbox(p, (0, 0, 0), (1.0, .012, .25), CHAR, .2); rbox(p, (0, -.0065, 0), (.96, .001, .21), POW, .05); done(p)

ml.export(os.path.join(ml.ROOT, "assets", "models", "office_props.glb"))
