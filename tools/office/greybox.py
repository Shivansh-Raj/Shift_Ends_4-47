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
 "lift": "res://src/office/world/elevator.gd",
 "tclock": "res://src/office/world/time_clock.gd", "secdesk": "res://src/office/world/security_desk.gd", "rdoor": "res://src/office/world/revolving_door.gd",
 "switch": "res://src/office/world/switch.gd", "inspect": "res://src/office/world/inspectable.gd", "lamp": "res://src/office/world/state_lamp.gd", "stamp": "res://src/office/world/stamp_pad.gd", "signin": "res://src/office/world/sign_in_book.gd", "coffee": "res://src/office/world/coffee_machine.gd", "coatpile": "res://src/office/world/coat_pile.gd", "seat": "res://src/office/world/seat.gd",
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
def room(name, pos, rid, disp, tags, size, walls, openings=(), floor=1):
    kw = {"floor_no": floor, "light_color": "=Color(1.0, 0.94, 0.84, 1)", "light_energy": 0.95} if floor != 1 else {}
    node(name, "Node3D", "Rooms", "room", pos=pos, room_id="&" + rid, display_name=disp, tags=list(tags), **kw)
    sk = {"wall_kind": "wall_admin", "floor_kind": "carpet_admin"} if floor != 1 else {}
    node("Shell", "Node3D", "Rooms/" + name, "shell", size=size, walls=list(walls), openings=list(openings), **sk)
    return "Rooms/" + name
def block(parent, name, pos, size, sign="", rot=None, kind="concrete", model="", fit=False, collide=True):
    kw = dict(size=size, kind=kind, sign_text=sign)
    if model: kw["model"] = model                      # a modelled piece (OfficeProps / kit:); the collision stays `size`
    if fit: kw["model_fit"] = True
    if not collide: kw["collide"] = False
    node(name, "StaticBody3D", parent, "block", pos=pos, rot=rot, **kw)
def switch(parent, name, pos, rot, room_id, key="lights", what="lights"):   # T2: a wall switch (world state)
    node(name, "Area3D", parent, "switch", pos=pos, rot=rot, object_id="&obj.sw_%s_%s" % (room_id.split(".")[1], key), room="&" + room_id, key=key, what=what, default_on=(key == "lights"))
def chair(parent, name, x, z, rot, model="MeetingChair"):
    block(parent, name, (x, 0.5, z), (0.5, 1.0, 0.5), rot=rot, model=model)
def plate(parent, name, pos, w, rot=None, h=0.22):      # a sign's backing plate (the text is the Label3D in front of it)
    block(parent, name, pos, (w, h, 0.012), rot=rot, model="SignPlate", fit=True, collide=False)
def rcpt(parent, name, pos, oid, disp, serves, tags, rot=None, size=None):
    kw = dict(object_id="&" + oid, display_name=disp, serves_room="&" + serves, tags=list(tags))
    if size: kw["size"] = size
    node(name, "Area3D", parent, "rcpt", pos=pos, rot=rot, **kw)

# Desk pod: x -12..0, z -6..6. Opens onto Corridor A (z 0..3) through its east wall.
r = room("DeskPod", (-6, 0, 0), "room.desk_pod", "Desk pod", ["open_plan"], (12.0, 3.0, 12.0), "nsew", ["e:open:1.5:3:3"])
# Phase 5: the employee's desk (DeskStation: the comic's desk pieces, live monitor, chair = seat.desk_0447, desk tray)
node("YourDesk", "Node3D", r, "desk", pos=(2, 0, 1.5), desk_id="&desk_0447")
node("DeskWake", "Marker3D", r, pos=(2.0, 0.05, 2.75))        # H5: where Lights Out's capture leaves you (facing your desk)
# colleagues' desks (modelled; the collision is the same 1.6 x 0.8 block). Desks 2 and 3B face the north wall, so Desk 3B's tray
# is reached from the room side; each has its chair tucked in on the sitter's side.
for i, (x, z, rot, model) in enumerate([(-2.5, -3, 180, "ColleagueDesk"), (0.5, -3, 180, "ManagerDesk"), (-2.5, 1.5, 0, "ColleagueDesk"),
                                         (-2.5, 4.5, 0, "ColleagueDesk"), (2, 4.5, 0, "ColleagueDesk")]):
    block(r, "Desk%d" % (i + 2), (x, 0.37, z), (1.6, 0.74, 0.8), rot=rot, model=model)
    chair(r, "Chair%d" % (i + 2), x, z + (0.62 if rot == 0 else -0.62), 180 if rot == 0 else 0, "TaskChairChar")
for k, z in enumerate((-0.6, 0.05)):
    block(r, "Cabinet%d" % (k + 1), (-5.62, 0.66, z), (0.47, 1.32, 0.62), rot=90, model="FilingCabinet")
# T2 (ATT-2330): the colleagues' workstations you check (who is logged in tonight: flags set by the HR mail)
for name, pos, rot, flag, person in [("WsDesk2", (-2.5, 1.05, -2.8), 180, "att_desk2", "M. Okonjo"), ("WsDesk3B", (1.0, 1.05, -2.8), 180, "att_desk3b", "R. Hale"),
                                     ("WsDesk4", (-2.5, 1.05, 1.3), 0, "att_desk4", "S. Pell"), ("WsDesk5", (-2.5, 1.05, 4.3), 0, "att_desk5", "T. Adeyemi"),
                                     ("WsDesk6", (2.0, 1.05, 4.3), 0, "att_desk6", "L. Brandt")]:
    node(name, "Area3D", r, "inspect", pos=pos, rot=rot, object_id="&obj.ws_" + flag.split("_")[1], display_name=person + "'s workstation",
         what="%s's workstation" % person, flag_name=flag, person=person, screen=True)
# the manager's tray on Desk 3B (the 23:00 timesheet goes here)
rcpt(r, "Tray3B", (0.5, 0.79, -3.0), "rcpt.tray_desk_3b", "DESK 3B · MANAGER", "room.desk_pod", ["desk_tray"])
node("Board", "Label3D", r, "board", pos=(-3, 2.4, -5.93))

# Corridor A: x 0..32, z 0..3. Owns its north and south walls (all the doors and glass onto it).
r = room("CorridorA", (16, 0, 1.5), "room.corridor_a", "Corridor A", ["corridor"], (32.0, 3.0, 3.0), "ns", [
    "n:open:-11:3:2.6",          # kitchenette alcove (x 3.5..6.5)
    "n:open:-7.5:2.6:2.6",       # expansion: the lift lobby (x 7.2..9.8)
    "n:door:-4.5:1.1:2.2",       # Room 204 door (x 11.5)
    "n:glass:-1:4:2.6",          # Room 204 glass wall (x 13..17)
    "s:door:-10.5:1.1:2.2",      # Copy Room door (x 5.5)
    "s:glass:-6.75:3.5:2.4:0.9", # Copy Room window onto the corridor (x 7.5..11)
    "s:door:1:1.1:2.2",          # Archive door (x 17)
    "n:open:10:3:2.6",           # H2: reception (x 24.5..27.5)
])
block(r, "TrayStand204", (-3.65, 0.45, -1.2), (0.5, 0.9, 0.36), model="DeliveryStand")
rcpt(r, "Tray204Ext", (-3.65, 0.95, -1.2), "rcpt.tray_204_ext", "DELIVERY TRAY · ROOM 204", "room.conf_204", ["external_tray"])
node("FirePanel", "Area3D", r, "inspect", pos=(-12.5, 1.45, 1.43), rot=180, object_id="&obj.fire_panel", display_name="Fire panel",
     what="the fire panel", static_text="FIRE PANEL · NORMAL. No faults. Last test: last Tuesday.", size=(0.4, 0.5, 0.2))
block(r, "FirePanelBox", (-12.5, 1.45, 1.47), (0.36, 0.46, 0.06), "FIRE", kind="hazard", collide=False)
node("FirePanelText", "Label3D", r, pos=(-12.5, 1.5, 1.435), rot=180, text="FIRE ALARM\nPANEL\n\u25cf NORMAL", pixel_size=0.0016, outline_size=6)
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
switch(r, "LightSwitch", (-1.92, 1.3, 0.6), 90, "room.kitchenette")
# H5: the coffee machine (the front of the vending unit) and the Coat Pile on the corner chair, behind you while you pour
node("CoffeeMachine", "Area3D", r, "coffee", pos=(0, 1.05, -0.68), object_id="&obj.coffee_machine", display_name="Coffee machine")
chair(r, "CornerChair", 1.45, 0.55, -90, "MeetingChair")
node("CoatPile", "Node3D", r, "coatpile", pos=(1.45, 0, 0.55), rot=-90)

r = room("Conf204", (14, 0, -3), "room.conf_204", "Conference Room 204", ["meeting_room", "glass_walls"], (8.0, 3.0, 6.0), "new")
block(r, "Table", (0, 0.37, -0.2), (3.2, 0.74, 1.4), model="ConfTable32")
for k, (x, z, rot) in enumerate([(-1.1, -1.25, 0), (0, -1.25, 0), (1.1, -1.25, 0), (-1.1, 0.85, 180), (1.1, 0.85, 180), (-2.0, -0.2, 90)]):
    chair(r, "Chair%d" % (k + 1), x, z, rot)            # where the meeting sits (the stand-ins take these seats)
switch(r, "LightSwitch", (-1.75, 1.3, 2.92), 180, "room.conf_204")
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
switch(r, "LightSwitch", (-1.75, 1.3, -2.92), 0, "room.copy")
node("NoticeFAC022", "Area3D", r, "notice", pos=(-0.25, 1.65, 2.93), rot=180, object_id="&obj.notice_fac_022", display_name="FAC-022",
     policy_id="&pol.fac_022")
rcpt(r, "Shredder", (3.3, 0.85, 2.3), "rcpt.shredder", "SHREDDER", "", ["shredder"], rot=180, size=(0.4, 0.06, 0.3))
# T3 (PRN-0305): the printer manual, a binder on the wall shelf between the printers (E reads it)
block(r, "ManualShelf", (-0.25, 1.18, 2.82), (0.7, 0.03, 0.3), collide=False)
node("PrinterManual", "Area3D", r, "notice", pos=(-0.25, 1.36, 2.78), rot=180, object_id="&obj.printer_manual", display_name="Printer manual",
     size=(0.26, 0.33, 0.05), face_text="PRINTER MANUAL\n\nERROR CODES\nE-14 · E-23 · E-31", sign_text="PRINTER MANUAL · ERROR CODES\n\nE-14  TONER LOW\nOpen the front door, replace the toner cartridge, close the door.\n\nE-23  PAPER JAM · PATH A\n1. Open cover A (front of the printer).\n2. Pull out the jammed sheet.\n3. Close cover A.\n4. Press RESET on the panel.\nDo the steps in this order. When the display reads READY, print a test page.\n\nE-31  TRAY EMPTY\nLoad paper into the tray, press RESET.")

r = room("Archive", (20, 0, 6.5), "room.archive", "Archive", ["archive"], (8.0, 3.0, 7.0), "sew")
block(r, "Counter", (0, 0.45, 2.3), (5.6, 0.9, 0.6), rot=180, model="ArchiveCounter")
switch(r, "LightSwitch", (-2.25, 1.3, -3.42), 0, "room.archive")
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
# T2 (FAC-0200): the room's switches, the projector's light on the screen, one agenda place per seat
switch(r, "LightSwitch", (-3.92, 1.3, 0.75), 90, "room.conf_307")
switch(r, "ProjectorSwitch", (-3.92, 1.3, 1.05), 90, "room.conf_307", key="projector", what="projector")
node("ProjectorLight", "Node3D", r, "lamp", pos=(3.86, 1.9, 0), rot=-90, fact_path="room.conf_307.projector")
for k, (x, z) in enumerate([(1.0, -1.3), (1.0, 0.0), (1.0, 1.3), (0.0, -1.3), (0.0, 1.3), (0.5, 1.75), (0.5, -1.75)]):
    node("Seat%dPlace" % (k + 1), "Area3D", r, "rcpt", pos=(x, 0.76, z), object_id="&rcpt.307_seat_%d" % (k + 1), display_name="PLACE %d" % (k + 1),
         serves_room="&room.conf_307", tags=["agenda_place"], look="", size=(0.3, 0.04, 0.34), label_px=0.0011)
block(r, "Screen", (3.93, 2.65, 0), (2.2, 0.1, 0.2), rot=-90, model="ProjScreen", collide=False)
# playtest F5: the people in 307's meetings (1:00 AM sync, 3:00 AM review): six of the seven chairs (one is left for you),
# placed only while you cannot see the seats (content/events/conf_307_*.json)
node("Occupants307", "Node3D", r, "occupancy", room_id="&room.conf_307", appear_unseen=True, id_suffix="_307", table_center="=Vector3(0.5, 0, 0)",
     seats="=PackedVector3Array(1.55, 0, -1.3, 1.55, 0, 0, 1.55, 0, 1.3, -0.55, 0, -1.3, -0.55, 0, 1.3, 0.5, 0, -2.35)",
     facings="=PackedFloat32Array(-90, -90, -90, 90, 90, 0)")
# H8: the free chair is yours: sit in it during the 1:00 AM sync and you take part (content/meetings/sync_0100.json play)
node("YouSeat307", "Area3D", r, "seat", pos=(0.5, 0, 2.35), object_id="&seat.307_you", display_name="Chair", tags=["seat", "meeting"])

# ===================================================================== H2: RECEPTION (the way out; docs/office/horror_direction.md)
# Reception: x 20..32, z -9..0, off Corridor A's north wall. The revolving door is in its north wall; the time clock by it; Security desk.
r = room("Reception", (26, 0, -4.5), "room.reception", "Reception", ["lobby", "reception"], (12.0, 3.0, 9.0), "new")
node("ReceptionInside", "Marker3D", r, pos=(0, 0.05, -2.9), rot=180)
block(r, "DoorPostL", (-1.15, 1.3, -4.15), (0.3, 2.6, 0.9), kind="concrete")
block(r, "DoorPostR", (1.15, 1.3, -4.15), (0.3, 2.6, 0.9), kind="concrete")
block(r, "DoorLintel", (0, 2.45, -4.15), (2.6, 0.3, 0.9), kind="concrete")
block(r, "Outside", (0, 1.3, -4.45), (2.0, 2.6, 0.1), kind="concrete")            # the night, behind the glass: nothing yet
node("RevolvingDoor", "Area3D", r, "rdoor", pos=(0, 0.0, -3.85), object_id="&obj.revolving_door", display_name="Revolving door", tags=["exit_door"])
node("PlateReception", "Label3D", r, pos=(0, 2.0, -4.38), text="RECEPTION", pixel_size=0.004, outline_size=8)
node("TimeClock", "Area3D", r, "tclock", pos=(2.2, 1.4, -4.37), object_id="&obj.time_clock", display_name="Time clock", tags=["time_clock"])
block(r, "SecurityDeskBody", (-3.0, 0.45, -1.2), (2.2, 0.9, 0.8), "SECURITY", model="ArchiveCounter", fit=True)
node("SecurityTerminal", "Area3D", r, "secdesk", pos=(-3.0, 1.15, -1.2), object_id="&obj.security_desk", display_name="Security desk", tags=["security_desk"])
node("SignInBook", "Area3D", r, "signin", pos=(-2.25, 0.92, -1.05), rot=180, object_id="&obj.signin_book", display_name="Sign-in book")
for k, z in enumerate((-0.6, 0.6, 1.8)):
    chair(r, "WaitingChair%d" % (k + 1), 5.2, z, -90, "MeetingChair")

# ===================================================================== EXPANSION (docs/office/expansion_floors.md)
# Floor 1 lift lobby (x 7.06..10, z -4..0): lifts A (passenger) and S (service) in its north wall
r = room("Lobby1", (8.53, 0, -2), "room.lobby_1", "Lift lobby", ["lobby"], (2.94, 3.0, 4.0), "nw", ["n:door:-0.83:0.95:2.15", "n:door:0.6:0.95:2.15"])
plate(r, "FloorSign1Back", (-1.40, 2.0, 0.6), 0.9, 90)
node("FloorSign1", "Label3D", r, pos=(-1.39, 2.0, 0.6), rot=90, text="1 · OPERATIONS", pixel_size=0.0034, outline_size=6)
plate(r, "Directory1Back", (-1.40, 1.45, 0.6), 1.15, 90, 0.42)
node("Directory1", "Label3D", r, pos=(-1.39, 1.45, 0.6), rot=90, pixel_size=0.0017, outline_size=4,
     text="2  HUMAN RESOURCES · MANAGEMENT\n    EMPLOYEE RECORDS · BOARDROOM\n1  DESK POD · COPY ROOM · ARCHIVE\n    CONFERENCE 204 · CONFERENCE 307")
node("NoticeFAC031", "Area3D", r, "notice", pos=(-1.40, 1.5, -1.0), rot=90, object_id="&obj.notice_fac_031", display_name="FAC-031",
     policy_id="&pol.fac_031")
node("NoticeSEC014", "Area3D", r, "notice", pos=(-1.40, 1.5, -1.55), rot=90, object_id="&obj.notice_sec_014", display_name="SEC-014",
     policy_id="&pol.sec_014")

F2 = 4.0
r = room("Lobby2", (8.53, F2, -2), "room.lobby_2", "Lift lobby", ["lobby"], (2.94, 3.0, 4.0), "nw", ["n:door:-0.83:0.95:2.15", "n:door:0.6:0.95:2.15"], floor=2)
plate(r, "FloorSign2Back", (-1.40, 2.0, 0.6), 0.9, 90)
node("FloorSign2", "Label3D", r, pos=(-1.39, 2.0, 0.6), rot=90, text="2 · ADMINISTRATION", pixel_size=0.0034, outline_size=6)
plate(r, "Directory2Back", (-1.40, 1.45, 0.6), 1.15, 90, 0.42)
node("Directory2", "Label3D", r, pos=(-1.39, 1.45, 0.6), rot=90, pixel_size=0.0017, outline_size=4,
     text="2  HUMAN RESOURCES · MANAGEMENT\n    EMPLOYEE RECORDS · BOARDROOM\n1  DESK POD · COPY ROOM · ARCHIVE\n    CONFERENCE 204 · CONFERENCE 307")
node("NoticeSEC014b", "Area3D", r, "notice", pos=(-1.40, 1.5, -1.3), rot=90, object_id="&obj.notice_sec_014b", display_name="SEC-014",
     policy_id="&pol.sec_014")

# Corridor B: x 0..24, z 0..3 (the administration spine)
r = room("CorridorB", (12, F2, 1.5), "room.corridor_b", "Corridor B", ["corridor"], (24.0, 3.0, 3.0), "nsew", [
    "n:open:-3.5:2.6:2.6",       # the lift lobby
    "n:door:0:1.1:2.2",          # HR (x 12)
    "n:door:8:1.1:2.2",          # Management (x 20)
    "s:door:-6:1.1:2.2",         # Boardroom (x 6)
    "s:door:3:1.1:2.2",          # Employee Records (x 15)
], floor=2)
plate(r, "WaySignBack", (0.0, 2.35, -1.434), 2.3)
node("WaySign", "Label3D", r, pos=(0.0, 2.35, -1.42), text="◄ BOARDROOM · LIFTS        HUMAN RESOURCES · RECORDS · MANAGEMENT ►", pixel_size=0.0022, outline_size=4)
node("PlateHR", "Label3D", r, pos=(1.0, 2.0, -1.42), text="HUMAN RESOURCES", pixel_size=0.003, outline_size=6)
node("PlateMgmt", "Label3D", r, pos=(9.0, 2.0, -1.42), text="MANAGEMENT", pixel_size=0.003, outline_size=6)
node("PlateBoard", "Label3D", r, pos=(-7.0, 2.0, 1.42), rot=180, text="BOARDROOM", pixel_size=0.003, outline_size=6)
node("PlateRecords", "Label3D", r, pos=(4.0, 2.0, 1.42), rot=180, text="EMPLOYEE RECORDS · RESTRICTED", pixel_size=0.003, outline_size=6)

r = room("HR", (14, F2, -3), "room.hr", "Human Resources", ["office", "hr"], (8.0, 3.0, 6.0), "new", floor=2)
for k, (x, z) in enumerate(((-2.2, -1.6), (1.8, -1.6))):
    block(r, "HRDesk%d" % (k + 1), (x, 0.37, z), (1.6, 0.74, 0.8), model="ColleagueDesk")
    chair(r, "HRChair%d" % (k + 1), x, z + 0.62, 180, "TaskChairChar")
for k, z in enumerate((-2.2, -1.5, -0.8)):
    block(r, "HRCabinet%d" % (k + 1), (3.62, 0.66, z), (0.47, 1.32, 0.62), rot=-90, model="FilingCabinet")
block(r, "IntakeCounter", (-3.6, 0.45, 1.3), (1.8, 0.9, 0.6), rot=90, model="ArchiveCounter", fit=True)   # playtest F8: along the west wall, clear of the door
node("HRStamp", "Area3D", r, "stamp", pos=(-1.75, 0.79, -1.45), object_id="&obj.stamp_hr", display_name="HR duty stamp", office="hr", office_name="HR")
rcpt(r, "HRIntake", (-3.6, 0.95, 1.3), "rcpt.hr_intake", "HR INTAKE", "room.hr", ["intake_tray"], rot=90)

r = room("Mgmt", (21, F2, -3), "room.mgmt", "Management", ["office", "management"], (6.0, 3.0, 6.0), "ne", floor=2)
block(r, "MgmtDesk", (0.3, 0.37, -1.2), (1.6, 0.74, 0.8), model="ManagerDesk")
node("MgmtStamp", "Area3D", r, "stamp", pos=(0.85, 0.79, -1.05), object_id="&obj.stamp_mgmt", display_name="Management duty stamp", office="mgmt", office_name="Management")
chair(r, "MgmtChair", 0.3, -1.82, 0, "TaskChair")
block(r, "MgmtCabinet", (2.62, 0.66, -2.2), (0.47, 1.32, 0.62), rot=-90, model="FilingCabinet")

r = room("Boardroom", (6, F2, 6), "room.boardroom", "Boardroom", ["meeting_room"], (8.0, 3.0, 6.0), "sew", floor=2)
block(r, "BoardTable", (0, 0.37, 0.2), (4.0, 0.74, 1.4), model="ConfTable40")
for k, (x, z, rot) in enumerate([(-1.3, -0.85, 0), (0, -0.85, 0), (1.3, -0.85, 0), (-1.3, 1.25, 180), (0, 1.25, 180), (1.3, 1.25, 180), (-2.45, 0.2, 90), (2.45, 0.2, -90)]):
    chair(r, "BoardChair%d" % (k + 1), x, z, rot)

r = room("Records", (16, F2, 6), "room.records", "Employee Records", ["archive", "records", "restricted"], (12.0, 3.0, 6.0), "se", floor=2)
for k, x in enumerate((-3.6, -1.6, 0.4, 2.4)):
    block(r, "RecShelf%d" % (k + 1), (x, 1.05, 2.5), (1.8, 2.1, 0.45), rot=180, model="ArchiveShelving")
for k, z in enumerate((-1.0, -0.2, 0.6)):
    block(r, "RecCabinet%d" % (k + 1), (5.62, 0.66, z), (0.47, 1.32, 0.62), rot=-90, model="FilingCabinet")
block(r, "RecCounter", (-3.0, 0.45, -0.6), (1.8, 0.9, 0.6), model="ArchiveCounter", fit=True)
node("RecordsDesk", "Area3D", r, "pile", pos=(-3.0, 0.91, -0.6), object_id="&rcpt.records_desk", display_name="RECORDS COUNTER",
     tags=["records_desk"])

node("Lifts", "Node3D", ".")
node("LiftA", "Node3D", "Lifts", "lift", pos=(7.7, 0, -4.83), object_id="&obj.lift_a", display_name="LIFT A", kind="passenger")
node("LiftS", "Node3D", "Lifts", "lift", pos=(9.13, 0, -4.83), object_id="&obj.lift_s", display_name="SERVICE LIFT", kind="service")

node("Doors", "Node3D", ".")
node("Door204", "Node3D", "Doors", "door", pos=(11.5, 0, 0), object_id="&obj.door_204", room_a="&room.corridor_a", room_b="&room.conf_204", swing=-1.0)
node("DoorCopy", "Node3D", "Doors", "door", pos=(5.5, 0, 3), object_id="&obj.door_copy", room_a="&room.corridor_a", room_b="&room.copy", swing=1.0)
node("DoorArchive", "Node3D", "Doors", "door", pos=(17, 0, 3), object_id="&obj.door_archive", room_a="&room.corridor_a", room_b="&room.archive", swing=1.0)
node("Door307", "Node3D", "Doors", "door", pos=(32, 0, 1.5), rot=-90, object_id="&obj.door_307", room_a="&room.corridor_a", room_b="&room.conf_307", swing=-1.0)
node("DoorHR", "Node3D", "Doors", "door", pos=(12, 4.0, 0), object_id="&obj.door_hr", room_a="&room.corridor_b", room_b="&room.hr", swing=-1.0)
node("DoorMgmt", "Node3D", "Doors", "door", pos=(20, 4.0, 0), object_id="&obj.door_mgmt", room_a="&room.corridor_b", room_b="&room.mgmt", swing=-1.0)
node("DoorBoard", "Node3D", "Doors", "door", pos=(6, 4.0, 3), object_id="&obj.door_boardroom", room_a="&room.corridor_b", room_b="&room.boardroom", swing=1.0)
node("DoorRecords", "Node3D", "Doors", "door", pos=(15, 4.0, 3), object_id="&obj.door_records", room_a="&room.corridor_b", room_b="&room.records", swing=1.0)

head = ['[gd_scene load_steps=%d format=3]' % (len(SCRIPTS) + 1), '']
for k, path in SCRIPTS.items():
    head.append('[ext_resource type="Script" path="%s" id="%s"]' % (path, ids[k]))
sys.stdout.write("\n".join(head) + "\n" + "\n".join(out) + "\n")
