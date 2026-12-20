"""One glove generator for everybody (Queue Jumper, player, Usher). Canonical hand space:
origin = wrist, +X = toward the fingertips, +Y = thumb side, +Z = back of the hand."""
import math
from mathutils import Vector, Matrix
from meshlib import wmix

KN = [(.098, .030), (.102, .010), (.098, -.011), (.090, -.031)]      # knuckles (x, y): index..little
LEN = [.074, .084, .078, .060]


def joints(scale=1.0, long=1.0):
    """joint points in canonical space -> {finger: [p0, p1, p2, p3]}"""
    out = {}
    for i, (x, y) in enumerate(KN):
        L = LEN[i] * long; d = Vector((1, (y - 0.0) * 1.6, -0.06)).normalized(); p = Vector((x, y, .002))
        out[i] = [p * scale, (p + d * L * .42) * scale, (p + d * L * .74) * scale, (p + d * L) * scale]
    p = Vector((.026, .034, -.004)); d = Vector((.68, .70, -.22)).normalized(); L = .088 * (1 + (long - 1) * .6)
    out[4] = [p * scale, (p + d * L * .42) * scale, (p + d * L * .74) * scale, (p + d * L) * scale]
    return out


def build(part, M, reg, bone, scale=1.0, long=1.0, segs=10, fat=1.0):
    """bone(finger or 'hand', joint 0..2) -> bone name. M: canonical -> model space (4x4, may mirror)."""
    R = M.to_3x3(); T = lambda p: M @ Vector(p)
    hand = bone("hand", 0)
    # palm
    rings = []
    for x, wy, wz, cy in ((-.012, .029, .024, 0), (.004, .031, .023, 0), (.030, .040, .020, .001), (.060, .044, .018, 0), (.088, .044, .016, 0), (.106, .040, .012, -.001), (.114, .030, .007, -.001)):
        rings.append(dict(c=T((x * scale, cy * scale, 0)), u=R @ Vector((0, 1, 0)), v=R @ Vector((0, 0, 1)), ru=wy * scale * (1 + (fat - 1) * .4), rv=wz * scale * fat, w={hand: 1}, e=2.7))
    part.tube(rings, reg, segs=segs + 6, vspan=(0.02, .50), caps=(None, reg))
    js = joints(scale, long)
    for f, js_ in js.items():
        rad = [.0125, .0118, .0108, .0092, .0055] if f != 4 else [.0170, .0145, .0125, .0105, .006]
        pts = [js_[0] - (js_[1] - js_[0]).normalized() * .012 * scale] + js_; rings = []; d = (js_[3] - js_[0]).normalized()
        side = d.cross(Vector((0, 0, 1))).normalized(); back = side.cross(d).normalized(); side = -side
        bn = [bone(f, k) for k in range(3)]; total = (js_[3] - js_[0]).length
        # parameter along the finger with soft weights at each joint
        for s in (-.14, -.02, .10, .24, .36, .42, .48, .60, .70, .74, .80, .90, .96, 1.0):
            p = js_[0] + d * total * s; r = (rad[0] + (rad[3] - rad[0]) * max(0, s)) * scale * fat
            if s > .9: r *= math.sqrt(max(.02, 1 - ((s - .9) / .104) ** 2))
            if s in (.42, .74): r *= 1.05
            soft = lambda a: max(0, min(1, (s - a) / .12 + .5))
            w = wmix({bn[0]: 1}, {bn[1]: 1}, soft(.42)); w = wmix(w, {bn[2]: 1}, soft(.74)); w = wmix({hand: 1}, w, max(0, min(1, (s + .10) / .16)))
            rings.append(dict(c=T(p), u=R @ side, v=R @ back, ru=r, rv=r * .96, w=w))
        part.tube(rings, reg, segs=segs, vspan=(.42, .99), caps=(None, None))
    return js
