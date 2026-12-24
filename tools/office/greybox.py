# Generates scenes/office/greybox/office_greybox.tscn (THE SHIFT greybox; layout = docs/office/PLAN.md 5.1).
# Usage: python3 tools/office/greybox.py > scenes/office/greybox/office_greybox.tscn   (edit the layout below, regenerate)
import sys
SCRIPTS = {
 "world": "res://src/office/world/office_world.gd", "room": "res://src/office/world/room.gd",
 "shell": "res://src/office/world/room_shell.gd", "block": "res://src/office/world/grey_block.gd",
 "rcpt": "res://src/office/world/receptacle.gd", "pile": "res://src/office/world/doc_pile.gd",
 "door": "res://src/office/world/door.gd", "board": "res://src/office/world/serving_board.gd",
 "printer": "res://src/office/world/printer.gd", "notice": "res://src/office/world/notice.gd",
 "desk": "res://src/office/world/desk_station.gd", "occupancy": "res://src/office/world/occupancy.gd",
}
ids = {k: f"{i+1}_{k}" for i, k in enumerate(SCRIPTS)}
out = []
def v3(v): return "Vector3(%s, %s, %s)" % tuple(repr(float(x)) for x in v)
def psa(a): return "PackedStringArray(%s)" % ", ".join('"%s"' % s for s in a)
def node(name, typ, parent, script=None, pos=None, rot=None, **props):
    p = "" if parent is None else ' parent="%s"' % parent
    out.append('\n[node name="%s" type="%s"%s]' % (name, typ, p))
    if pos is not None: out.append("position = " + v3(pos))
    if rot is not None: out.append("rotation_degrees = " + v3((0, rot, 0)))
    if script: out.append('script = ExtResource("%s")' % ids[script])
    for k, v in props.items():
        if isinstance(v, bool): s = "true" if v else "false"
        elif isinstance(v, (int, float)): s = repr(v)
        elif isinstance(v, tuple): s = v3(v)
        elif isinstance(v, list): s = psa(v)
        elif isinstance(v, str) and v.startswith("&"): s = '&"%s"' % v[1:]
        elif isinstance(v, str) and v.startswith("="): s = v[1:]          # a raw Godot literal
        else: s = '"%s"' % str(v).replace("\n", "\\n")
        out.append("%s = %s" % (k, s))

node("OfficeGreybox", "Node3D", None, "world")
node("PlayerSpawn", "Marker3D", ".", pos=(-4, 0.05, 2.6), rot=-90)
node("Rooms", "Node3D", ".")
def room(name, pos, rid, disp, tags, size, walls, openings=()):
    node(name, "Node3D", "Rooms", "room", pos=pos, room_id="&" + rid, display_name=disp, tags=list(tags))
    node("Shell", "Node3D", "Rooms/" + name, "shell", size=size, walls=list(walls), openings=list(openings))
    return "Rooms/" + name
def block(parent, name, pos, size, sign="", rot=None, kind="concrete", model="", fit=False, collide=True):
    kw = dict(size=size, kind=kind, sign_text=sign)
    if model: kw["model"] = model                      # a modelled piece (OfficeProps / kit:); the collision stays `size`
    if fit: kw["model_fit"] = True
    if not collide: kw["collide"] = False
    node(name, "StaticBody3D", parent, "block", pos=pos, rot=rot, **kw)
def chair(parent, name, x, z, rot, model="MeetingChair"):
    block(parent, name, (x, 0.5, z), (0.5, 1.0, 0.5), rot=rot, model=model)
def plate(parent, name, pos, w, rot=None):              # a sign's backing plate (the text is the Label3D in front of it)
    block(parent, name, pos, (w, 0.22, 0.012), rot=rot, model="SignPlate", fit=True, collide=False)
def rcpt(parent, name, pos, oid, disp, serves, tags, rot=None, size=None):
    kw = dict(object_id="&" + oid, display_name=disp, serves_room="&" + serves, tags=list(tags))
    if size: kw["size"] = size
    node(name, "Area3D", parent, "rcpt", pos=pos, rot=rot, **kw)

# Desk pod: x -12..0, z -6..6. Opens onto Corridor A (z 0..3) through its east wall.
r = room("DeskPod", (-6, 0, 0), "room.desk_pod", "Desk pod", ["open_plan"], (12.0, 3.0, 12.0), "nsew", ["e:open:1.5:3:3"])
# Phase 5: the employee's desk (DeskStation: the comic's desk pieces, live monitor, chair = seat.desk_0447, desk tray)
node("YourDesk", "Node3D", r, "desk", pos=(2, 0, 1.5), desk_id="&desk_0447")
# colleagues' desks (modelled; the collision is the same 1.6 x 0.8 block). Desks 2 and 3B face the north wall, so Desk 3B's tray
# is reached from the room side; each has its chair tucked in on the sitter's side.
for i, (x, z, rot, model) in enumerate([(-2.5, -3, 180, "ColleagueDesk"), (0.5, -3, 180, "ManagerDesk"), (-2.5, 1.5, 0, "ColleagueDesk"),
                                         (-2.5, 4.5, 0, "ColleagueDesk"), (2, 4.5, 0, "ColleagueDesk")]):
    block(r, "Desk%d" % (i + 2), (x, 0.37, z), (1.6, 0.74, 0.8), rot=rot, model=model)
    chair(r, "Chair%d" % (i + 2), x, z + (0.62 if rot == 0 else -0.62), 180 if rot == 0 else 0, "TaskChairChar")
for k, z in enumerate((-0.6, 0.05)):
    block(r, "Cabinet%d" % (k + 1), (-5.62, 0.66, z), (0.47, 1.32, 0.62), rot=90, model="FilingCabinet")
# the manager's tray on Desk 3B (the 23:00 timesheet goes here)
rcpt(r, "Tray3B", (0.5, 0.79, -3.0), "rcpt.tray_desk_3b", "DESK 3B · MANAGER", "room.desk_pod", ["desk_tray"])
node("Board", "Label3D", r, "board", pos=(-3, 2.4, -5.93))

# Corridor A: x 0..32, z 0..3. Owns its north and south walls (all the doors and glass onto it).
r = room("CorridorA", (16, 0, 1.5), "room.corridor_a", "Corridor A", ["corridor"], (32.0, 3.0, 3.0), "ns", [
    "n:open:-11:3:2.6",          # kitchenette alcove (x 3.5..6.5)
    "n:door:-4.5:1.1:2.2",       # Room 204 door (x 11.5)
    "n:glass:-1:4:2.6",          # Room 204 glass wall (x 13..17)
    "s:door:-10.5:1.1:2.2",      # Copy Room door (x 5.5)
    "s:glass:-6.75:3.5:2.4:0.9", # Copy Room window onto the corridor (x 7.5..11)
    "s:door:1:1.1:2.2",          # Archive door (x 17)
])
block(r, "TrayStand204", (-3.65, 0.45, -1.2), (0.5, 0.9, 0.36), model="DeliveryStand")
rcpt(r, "Tray204Ext", (-3.65, 0.95, -1.2), "rcpt.tray_204_ext", "DELIVERY TRAY · ROOM 204", "room.conf_204", ["external_tray"])
node("Plate204", "Label3D", r, pos=(-5.3, 2.0, -1.42), text="ROOM 204", pixel_size=0.004, outline_size=8)
# Phase 4: the 204 sign (decor) and the handwritten note under it (unverified instruction, content/policies)
node("Sign204", "Area3D", r, "notice", pos=(-3.45, 1.62, -1.43), object_id="&obj.sign_204", display_name="Room 204 sign",
     sign_text="ROOM 204\nMEETING IN PROGRESS\nPLEASE DO NOT DISTURB\nDELIVERY TRAY: RIGHT SIDE")
node("Note204", "Area3D", r, "notice", pos=(-3.45, 1.22, -1.43), object_id="&obj.note_204", display_name="Handwritten note",
     policy_id="&note.204_inside", size=(0.36, 0.32, 0.01))
# gate fix: the delivery rule in force at the start of the shift, posted where you deliver (POL-0117 supersedes it at 00:34)
node("NoticePOL0098", "Area3D", r, "notice", pos=(-2.7, 1.45, -1.43), object_id="&obj.notice_pol_0098", display_name="POL-0098",
     policy_id="&pol.0098")
node("PlateCopy", "Label3D", r, pos=(-11.3, 2.0, 1.42), rot=180, text="COPY ROOM", pixel_size=0.004, outline_size=8)
node("PlateArchive", "Label3D", r, pos=(1.8, 2.0, 1.42), rot=180, text="ARCHIVE", pixel_size=0.004, outline_size=8)
node("Plate307", "Label3D", r, pos=(15.92, 2.45, 0), rot=-90, text="CONFERENCE 307", pixel_size=0.004, outline_size=8)

plate(r, "Plate204Back", (-5.3, 2.0, -1.434), 0.62)
plate(r, "PlateCopyBack", (-11.3, 2.0, 1.434), 0.72, 180)
plate(r, "PlateArchiveBack", (1.8, 2.0, 1.434), 0.62, 180)
plate(r, "Plate307Back", (15.934, 2.45, 0), 1.05, -90)

r = room("Kitchenette", (5, 0, -1.5), "room.kitchenette", "Kitchenette", ["break"], (4.0, 3.0, 3.0), "new")
block(r, "Vending", (0, 1.0, -1.05), (1.0, 2.0, 0.7), "COFFEE · WATER", model="kit:Vending+kit:VendingGlass")

r = room("Conf204", (14, 0, -3), "room.conf_204", "Conference Room 204", ["meeting_room", "glass_walls"], (8.0, 3.0, 6.0), "new")
block(r, "Table", (0, 0.37, -0.2), (3.2, 0.74, 1.4), model="ConfTable32")
for k, (x, z, rot) in enumerate([(-1.1, -1.25, 0), (0, -1.25, 0), (1.1, -1.25, 0), (-1.1, 0.85, 180), (1.1, 0.85, 180), (-2.0, -0.2, 90)]):
    chair(r, "Chair%d" % (k + 1), x, z, rot)            # where the meeting sits (the stand-ins take these seats)
rcpt(r, "Table204", (0, 0.765, 0.3), "rcpt.table_204", "TABLE · ROOM 204", "room.conf_204", ["inside_table"], size=(0.6, 0.05, 0.4))
# Phase 6: the meeting in 204 (shown while room.conf_204.occupied; content/events/conf_204_meeting.json)
node("Occupants204", "Node3D", r, "occupancy", room_id="&room.conf_204",
     seats="=PackedVector3Array(-1.1, 0, -1.25, 0, 0, -1.25, 1.1, 0, -1.25, -1.1, 0, 0.85, 1.1, 0, 0.85, -2.0, 0, -0.2)")

r = room("CopyRoom", (8, 0, 6), "room.copy", "Copy Room", ["copy_room"], (8.0, 3.0, 6.0), "sew")
# Phase 3: real printers (panel + output tray) and a shredder. Fronts face the room (-z in world: rot 180).
node("Printer01", "Node3D", r, "printer", pos=(-2, 0, 2.2), rot=180, object_id="&obj.printer_01", output_id="&rcpt.printer_01_out",
     sign_text="PRINTER 01\nSTANDARD", tags=["printer", "standard"])
node("Printer02", "Node3D", r, "printer", pos=(1.5, 0, 2.2), rot=180, object_id="&obj.printer_02", output_id="&rcpt.printer_02_out",
     sign_text="PRINTER 02\nSPECIAL DISTRIBUTION", tags=["printer", "special_distribution"])
block(r, "ShredderBody", (3.3, 0.4, 2.3), (0.5, 0.8, 0.4), rot=180, model="Shredder")
node("NoticeFAC022", "Area3D", r, "notice", pos=(-0.25, 1.65, 2.93), rot=180, object_id="&obj.notice_fac_022", display_name="FAC-022",
     policy_id="&pol.fac_022")
rcpt(r, "Shredder", (3.3, 0.85, 2.3), "rcpt.shredder", "SHREDDER", "", ["shredder"], rot=180, size=(0.4, 0.06, 0.3))

r = room("Archive", (20, 0, 6.5), "room.archive", "Archive", ["archive"], (8.0, 3.0, 7.0), "sew")
block(r, "Counter", (0, 0.45, 2.3), (5.6, 0.9, 0.6), rot=180, model="ArchiveCounter")
for k, x in enumerate((-2.0, 0.0, 2.0)):                 # the archive itself, behind the counter
    block(r, "Shelving%d" % (k + 1), (x, 1.05, 3.2), (1.8, 2.1, 0.45), rot=180, model="ArchiveShelving")
for k, z in enumerate((0.0, 1.0)):
    block(r, "Cabinet%d" % (k + 1), (-3.62, 0.66, z), (0.47, 1.32, 0.62), rot=90, model="FilingCabinet")
for i, letter in enumerate("ABCDE"):
    rcpt(r, "Tray" + letter, (-2.1 + 1.05 * i, 0.95, 2.3), "rcpt.archive_tray_" + letter.lower(), "TRAY " + letter, "room.archive", ["archive_tray"], rot=180)

r = room("Conf307", (36, 0, 1.5), "room.conf_307", "Conference Room 307", ["meeting_room"], (8.0, 3.0, 9.0), "nsew", ["w:door:0:1.1:2.2"])
block(r, "Table", (0.5, 0.37, 0), (4.0, 0.74, 1.4), rot=90, model="ConfTable40")   # same footprint, turned
for k, (x, z, rot) in enumerate([(1.55, -1.3, -90), (1.55, 0, -90), (1.55, 1.3, -90), (-0.55, -1.3, 90), (-0.55, 1.3, 90), (0.5, 2.35, 180), (0.5, -2.35, 0)]):
    chair(r, "Chair%d" % (k + 1), x, z, rot)
block(r, "Projector", (0.5, 2.75, 0), (0.4, 0.5, 0.4), model="Projector", collide=False)
block(r, "Screen", (3.93, 2.65, 0), (2.2, 0.1, 0.2), rot=-90, model="ProjScreen", collide=False)

node("Doors", "Node3D", ".")
node("Door204", "Node3D", "Doors", "door", pos=(11.5, 0, 0), object_id="&obj.door_204", room_a="&room.corridor_a", room_b="&room.conf_204", swing=-1.0)
node("DoorCopy", "Node3D", "Doors", "door", pos=(5.5, 0, 3), object_id="&obj.door_copy", room_a="&room.corridor_a", room_b="&room.copy", swing=1.0)
node("DoorArchive", "Node3D", "Doors", "door", pos=(17, 0, 3), object_id="&obj.door_archive", room_a="&room.corridor_a", room_b="&room.archive", swing=1.0)
node("Door307", "Node3D", "Doors", "door", pos=(32, 0, 1.5), rot=-90, object_id="&obj.door_307", room_a="&room.corridor_a", room_b="&room.conf_307", swing=-1.0)

head = ['[gd_scene load_steps=%d format=3]' % (len(SCRIPTS) + 1), '']
for k, path in SCRIPTS.items():
    head.append('[ext_resource type="Script" path="%s" id="%s"]' % (path, ids[k]))
sys.stdout.write("\n".join(head) + "\n" + "\n".join(out) + "\n")
