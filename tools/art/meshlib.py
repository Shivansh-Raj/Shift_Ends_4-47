"""Small mesh/rig/animation toolkit on top of bpy. Characters face -Y in Blender (= +Z in Godot)."""
import bpy, math, os
import numpy as np
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
REG = {"jacket": (0, 0, .5, .5), "trousers": (.5, 0, 1, .5), "bib": (.5, .5, .75, .78), "sleeve": (0, .5, .5, .75),
       "glove": (0, .75, .25, 1), "shoe": (.25, .75, .375, .875), "shirt": (.375, .75, .5, .875), "stuff": (.25, .875, .375, 1), "ticket": (.375, .875, .5, 1),
       "bibback": (.75, .5, 1, .78)}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def lerp(a, b, t): return a + (b - a) * t


def wmix(a, b, t):
    """blend two weight dicts"""
    out = {}
    for k, v in a.items(): out[k] = out.get(k, 0) + v * (1 - t)
    for k, v in b.items(): out[k] = out.get(k, 0) + v * t
    return {k: v for k, v in out.items() if v > 1e-4}


class Part:
    """one exported mesh object"""
    def __init__(self, name):
        self.name = name; self.v = []; self.uv = []; self.w = []; self.f = []; self.g = []; self.group = 0

    def vert(self, p, uv, w):
        self.v.append(tuple(p)); self.uv.append(uv); self.w.append(w if isinstance(w, dict) else {w: 1.0}); self.g.append(self.group)
        return len(self.v) - 1

    def grid(self, P, UV, W, flip=False):
        """P[i][j]; i = up, j = right, seen from outside"""
        self.group += 1
        n, m = len(P), len(P[0])
        idx = [[self.vert(P[i][j], UV[i][j], W[i][j]) for j in range(m)] for i in range(n)]
        for i in range(n - 1):
            for j in range(m - 1):
                q = [idx[i][j], idx[i][j + 1], idx[i + 1][j + 1], idx[i + 1][j]]
                pts = {tuple(round(c, 6) for c in self.v[k]) for k in q}
                if len(pts) < 3: continue
                self.f.append(q[::-1] if flip else q)
        return idx

    def tube(self, rings, reg, segs=14, caps=(None, None), wrinkle=0.0, seed=0, vspan=(0, 1), phase=0.0):
        """rings: dicts c, u, v, ru, rv, w, [e superellipse exponent]. u = 'right', v = 'front' seen from the front."""
        u0, v0, u1, v1 = reg; n = len(rings); P, UV, W = [], [], []
        pad = 0.012
        for i, r in enumerate(rings):
            c, U, V = Vector(r["c"]), Vector(r["u"]), Vector(r["v"]); e = r.get("e", 2.0); row, ru, rw = [], [], []
            t = r.get("t", i / max(1, n - 1)); t = vspan[0] + (vspan[1] - vspan[0]) * t
            for j in range(segs + 1):
                a = (j / segs * 2 - 1) * math.pi + phase; s, k = math.sin(a), math.cos(a)   # phase: where the UV seam lies
                sx = math.copysign(abs(s) ** (2 / e), s); cx = math.copysign(abs(k) ** (2 / e), k)
                wr = 1.0 + wrinkle * r.get("wr", 1.0) * (math.sin(i * 1.9 + a * 2 + seed) * 0.6 + math.sin(i * 3.1 - a * 3 + seed * 2) * 0.4)
                row.append(c + U * (r["ru"] * sx * wr) + V * (r["rv"] * cx * wr))
                ru.append((lerp(u0 + pad * (u1 - u0), u1 - pad * (u1 - u0), j / segs), lerp(v0 + pad * (v1 - v0), v1 - pad * (v1 - v0), t))); rw.append(r["w"])
            P.append(row); UV.append(ru); W.append(rw)
        d = Vector(rings[-1]["c"]) - Vector(rings[0]["c"])
        flip = Vector(rings[0]["u"]).cross(d).dot(Vector(rings[0]["v"])) < 0
        self.grid(P, UV, W, flip)
        for end, cap in ((0, caps[0]), (-1, caps[1])):
            if cap is None: continue
            self.group += 1
            cu0, cv0, cu1, cv1 = cap; r = rings[end]; bul = r.get("bulge", 0.0); dn = (Vector(rings[end]["c"]) - Vector(rings[1 if end == 0 else -2]["c"])).normalized()
            cc = self.vert(Vector(r["c"]) + dn * bul, ((cu0 + cu1) / 2, (cv0 + cv1) / 2), r["w"]); ids = []
            for j in range(segs + 1):
                a = j / segs * 2 * math.pi
                ids.append(self.vert(P[end][j], ((cu0 + cu1) / 2 + math.sin(a) * (cu1 - cu0) * .46, (cv0 + cv1) / 2 + math.cos(a) * (cv1 - cv0) * .46), r["w"]))
            for j in range(segs):
                t = [cc, ids[j + 1], ids[j]] if (end == 0) else [cc, ids[j], ids[j + 1]]
                self.f.append(t[::-1] if flip else t)

    def box(self, c, size, reg, w, mat=None, bevel=0.0):
        """axis box, optional 3x3/4x4 matrix"""
        M = mat or Matrix.Identity(4); hx, hy, hz = [s / 2 for s in size]; u0, v0, u1, v1 = reg
        for n, a, b in (((1, 0, 0), (0, 1, 0), (0, 0, 1)), ((-1, 0, 0), (0, -1, 0), (0, 0, 1)), ((0, 1, 0), (-1, 0, 0), (0, 0, 1)), ((0, -1, 0), (1, 0, 0), (0, 0, 1)), ((0, 0, 1), (1, 0, 0), (0, 1, 0)), ((0, 0, -1), (1, 0, 0), (0, -1, 0))):
            self.group += 1; n, a, b = Vector(n), Vector(a), Vector(b); H = Vector((hx, hy, hz)); ids = []
            for sa, sb in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                k = n + a * sa + b * sb; p = Vector((k.x * hx, k.y * hy, k.z * hz)) + Vector(c)
                ids.append(self.vert(M @ p, (lerp(u0, u1, .06 + .88 * (sa + 1) / 2), lerp(v0, v1, .06 + .88 * (sb + 1) / 2)), w))
            self.f.append(ids)

    def ball(self, c, r, reg, w, segs=14, rows=9, look=(0, -1, 0), iris=False):
        """ellipsoid; with iris=True the swatch centre faces `look` (a texture eye)"""
        r = (r, r, r) if not hasattr(r, "__len__") else r; L = Vector(look).normalized(); up = Vector((0, 0, 1)) if abs(L.z) < .9 else Vector((0, 1, 0))
        R = up.cross(L).normalized(); R = -R; Uu = R.cross(-L).normalized() * 1.0
        Uu = L.cross(R).normalized(); Uu = Uu if Uu.z > 0 else -Uu
        u0, v0, u1, v1 = reg; P, UV, W = [], [], []
        for i in range(rows + 1):
            ph = i / rows * math.pi; row, ruv, rw = [], [], []
            for j in range(segs + 1):
                a = j / segs * 2 * math.pi; d = L * math.cos(ph) + (R * math.cos(a) + Uu * math.sin(a)) * math.sin(ph)
                row.append(Vector(c) + Vector((d.x * r[0], d.y * r[1], d.z * r[2]))); k = ph / math.pi
                rr = min(k * 1.25, .97) / 2 if iris else .4
                ruv.append((lerp(u0, u1, .5 + rr * math.cos(a)), lerp(v0, v1, .5 + rr * math.sin(a)))); rw.append(w)
            P.append(row); UV.append(ruv); W.append(rw)
        t = (P[2][1] - P[2][0]).cross(P[3][0] - P[2][0]).dot(P[2][0] - Vector(c))
        self.grid(P, UV, W, flip=t < 0)

    def normals(self):
        acc = {}; key = [(g,) + tuple(round(c, 5) for c in p) for p, g in zip(self.v, self.g)]
        for f in self.f:
            n = Vector((0, 0, 0)); ps = [Vector(self.v[i]) for i in f]
            for a in range(1, len(ps) - 1): n += (ps[a] - ps[0]).cross(ps[a + 1] - ps[0])
            for i in f: acc[key[i]] = acc.get(key[i], Vector((0, 0, 0))) + n
        return [(acc.get(k, Vector((0, 0, 1)))).normalized() if acc.get(k, Vector()).length > 0 else Vector((0, 0, 1)) for k in key]

    def to_object(self, mat, arm=None, parent=None):
        me = bpy.data.meshes.new(self.name); me.from_pydata(self.v, [], self.f); uvl = me.uv_layers.new(name="UVMap")
        for lp in me.loops: uvl.data[lp.index].uv = self.uv[lp.vertex_index]
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); me.materials.append(mat)
        me.normals_split_custom_set_from_vertices(self.normals()); me.update()
        # REST POSITION in a colour attribute (Godot space: x, height, -y; mapped to 0..1). The character shader pins
        # wounds and cut planes to it, so they stick to the body however it animates (skinning runs before the shader).
        ca = me.color_attributes.new("rest", "FLOAT_COLOR", "POINT")
        for i, p in enumerate(self.v):
            ca.data[i].color = ((p[0] + 1) / 2, (p[2] + .2) / 2.4, (-p[1] + 1) / 2, 1.0)
        me.color_attributes.active_color = ca
        ob = bpy.data.objects.new(self.name, me); bpy.context.scene.collection.objects.link(ob)
        if arm:
            groups = {}
            for i, w in enumerate(self.w):
                tot = sum(w.values())
                for b, x in w.items():
                    if b not in groups: groups[b] = ob.vertex_groups.new(name=b)
                    groups[b].add([i], x / tot, "REPLACE")
            ob.parent = arm; m = ob.modifiers.new("arm", "ARMATURE"); m.object = arm
        tris = sum(len(f) - 2 for f in self.f); print(f"  {self.name}: {len(self.v)} verts, {tris} tris"); return ob


def material(name):
    m = bpy.data.materials.new(name); m.use_nodes = True; return m


def armature(name, bones):
    """bones: list of (name, parent, head, tail)"""
    a = bpy.data.armatures.new(name); ob = bpy.data.objects.new(name, a); bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob; bpy.ops.object.mode_set(mode="EDIT")
    for n, p, h, t in bones:
        b = a.edit_bones.new(n); b.head = h; b.tail = t
        if p: b.parent = a.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT"); return ob


class Clips:
    """Poses are euler degrees in CHARACTER space (X = its left, -Y = forward, Z = up), relative to the rest pose and to the
    parent: +x leans upright bones forward and swings hanging limbs back, +z turns to its left. A 'loc' is metres."""
    def __init__(self, arm, fps=30):
        self.arm = arm; self.fps = fps; bpy.context.scene.render.fps = fps; arm.animation_data_create()
        for pb in arm.pose.bones: pb.rotation_mode = "QUATERNION"
        self.names = [pb.name for pb in arm.pose.bones]

    def add(self, name, keys, interp=None):
        """keys: {frame: {bone: (rx, ry, rz) or ((rot), (loc))}}. Bones missing from a key keep their last value."""
        act = bpy.data.actions.new(name); self.arm.animation_data.action = act
        cur = {b: ((0, 0, 0), (0, 0, 0)) for b in self.names}; last = {}
        for fr in sorted(keys):
            for b, val in keys[fr].items():
                if b not in cur: raise KeyError(b)
                cur[b] = (val if len(val) == 2 else (val, cur[b][1]))
            for b in self.names:
                pb = self.arm.pose.bones[b]; M = pb.bone.matrix_local.to_3x3(); rot, loc = cur[b]
                R = Euler([math.radians(a) for a in rot], "XYZ").to_matrix(); q = (M.inverted() @ R @ M).to_quaternion()
                if b in last and last[b].dot(q) < 0: q.negate()
                last[b] = q.copy(); pb.rotation_quaternion = q; pb.location = M.inverted() @ Vector(loc)
                pb.keyframe_insert("rotation_quaternion", frame=fr)
                if b in ("hips", "root", "head", "arm"): pb.keyframe_insert("location", frame=fr)
        for fc in act.fcurves:
            for kp in fc.keyframe_points:
                kp.interpolation = (interp or {}).get(int(kp.co.x), "BEZIER"); kp.handle_left_type = kp.handle_right_type = "AUTO_CLAMPED"
            fc.update()
        tr = self.arm.animation_data.nla_tracks.new(); tr.name = name; tr.strips.new(name, 0, act).name = name
        self.arm.animation_data.action = None
        for pb in self.arm.pose.bones: pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)


def export(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animation_mode="NLA_TRACKS", export_materials="PLACEHOLDER", export_tangents=True,
                              export_force_sampling=True, export_optimize_animation_size=False, export_yup=True, export_apply=False, export_skins=True, export_def_bones=False,
                              export_vertex_color="ACTIVE")
    print("exported", path, os.path.getsize(path) // 1024, "KB")
