"""THE SHIFT meeting attendees: the cast, shared by the mesh builder (build_attendees.py) and the texture painter
(make_attendee_textures.py) so paint lands on the features. Six ORIGINAL office workers (no lore implied):
each a face (facelib parameters), a skin tone, hair, clothing layers and a seated pose. The uncanny is in small things:
the smile that is a little too wide and stays, the eyes set a little too far apart, no eyebrows, sleep-bruised eyes.
Head space as facelib: origin = head centre, -Y forward, +Z up, +X the character's left."""
import facelib as F

CAST = {
    "manager": dict(
        face=dict(w=0.36, el=-0.43, smile=0.02, nose=1.05, socket=1.05, brow=1.2, cheek=0.5, rx=0.082, ry=0.097, rz=0.120, jaw=0.14),
        eyes=(0.37, 0.11, 0.0205), skin=(0.78, 0.64, 0.53), lips=(0.56, 0.33, 0.31), brows=(0.30, 0.25, 0.22), brow_w=1.1,
        iris=(0.30, 0.36, 0.42), under=0.25, stubble=0.15, lines=0.55, hair="side_part", hair_col=(0.36, 0.34, 0.32),
        shirt="shirt_white", outer=None, tie="tie", legs="trousers_charcoal", skin_cell="skin_light", hands="pen", lanyard=True),
    "tired": dict(
        face=dict(w=0.38, el=-0.44, smile=-0.02, nose=1.1, socket=1.35, brow=0.8, cheek=0.35, rx=0.084, ry=0.098, rz=0.118, jaw=0.18),
        eyes=(0.37, 0.10, 0.0210), skin=(0.74, 0.62, 0.52), lips=(0.50, 0.33, 0.32), brows=(0.20, 0.15, 0.12), brow_w=1.0,
        iris=(0.32, 0.25, 0.16), under=0.85, stubble=0.55, lines=0.35, hair="messy", hair_col=(0.20, 0.14, 0.10),
        shirt="shirt_blue", outer=None, tie="tie_loose", legs="trousers_brown", skin_cell="skin_light", hands="flat", rolled=True, lanyard=True),
    "smiling": dict(
        face=dict(w=0.47, el=-0.40, smile=0.19, nose=0.85, socket=0.9, brow=0.5, cheek=1.35, rx=0.079, ry=0.093, rz=0.115, jaw=0.20),
        eyes=(0.38, 0.12, 0.0200), skin=(0.62, 0.45, 0.35), lips=(0.48, 0.22, 0.22), brows=(0.10, 0.07, 0.06), brow_w=0.9,
        iris=(0.22, 0.14, 0.09), under=0.15, stubble=0.0, lines=0.15, hair="bob", hair_col=(0.08, 0.06, 0.05),
        shirt="shirt_white", outer="cardigan_green", tie=None, legs="skirt_navy", skin_cell="skin_medium", hands="flat", lanyard=True),
    "silent": dict(
        face=dict(w=0.33, el=-0.44, smile=-0.01, nose=1.15, socket=1.1, brow=1.0, cheek=0.4, rx=0.083, ry=0.099, rz=0.122, jaw=0.10),
        eyes=(0.36, 0.10, 0.0200), skin=(0.42, 0.29, 0.22), lips=(0.34, 0.20, 0.18), brows=(0.06, 0.05, 0.05), brow_w=1.0,
        iris=(0.12, 0.08, 0.06), under=0.3, stubble=0.25, lines=0.25, hair="short", hair_col=(0.05, 0.045, 0.04),
        shirt="shirt_white", outer="blazer_navy", tie="tie_dark", legs="trousers_charcoal", skin_cell="skin_deep", hands="folded", lanyard=False),
    "familiar": dict(
        face=dict(w=0.39, el=-0.43, smile=0.05, nose=1.0, socket=1.0, brow=0.9, cheek=0.6, rx=0.081, ry=0.096, rz=0.119, jaw=0.16),
        eyes=(0.37, 0.11, 0.0210), skin=(0.76, 0.62, 0.50), lips=(0.54, 0.32, 0.30), brows=(0.24, 0.18, 0.13), brow_w=1.0,
        iris=(0.26, 0.34, 0.30), under=0.4, stubble=0.3, lines=0.3, hair="short_brown", hair_col=(0.24, 0.17, 0.11),
        shirt="shirt_blue", outer="sweater_grey", tie=None, legs="trousers_brown", skin_cell="skin_light", hands="pen", lanyard=True),
    "unidentified": dict(
        face=dict(w=0.37, el=-0.43, smile=0.0, nose=0.9, socket=0.85, brow=0.2, cheek=0.3, rx=0.080, ry=0.096, rz=0.124, jaw=0.12),
        eyes=(0.43, 0.11, 0.0205), skin=(0.80, 0.73, 0.66), lips=(0.62, 0.46, 0.44), brows=None, brow_w=0.0,
        iris=(0.20, 0.20, 0.21), under=0.05, stubble=0.0, lines=0.0, hair="slick", hair_col=(0.15, 0.13, 0.11),
        shirt="shirt_white", outer="jacket_brown", tie="tie_dark", legs="trousers_charcoal", skin_cell="skin_light", hands="flat", lanyard=True),
    # R1: not an attendee. The Replay: the protagonist's own clothes (the grey jacket of the first-person sleeves, the
    # lanyard), an unremarkable tired face that is never shown clearly (always at range, from behind, or through glass).
    "self": dict(
        face=dict(w=0.38, el=-0.43, smile=0.0, nose=1.0, socket=1.15, brow=0.9, cheek=0.45, rx=0.082, ry=0.097, rz=0.120, jaw=0.15),
        eyes=(0.37, 0.11, 0.0205), skin=(0.70, 0.58, 0.49), lips=(0.50, 0.33, 0.31), brows=(0.22, 0.17, 0.13), brow_w=1.0,
        iris=(0.25, 0.25, 0.25), under=0.7, stubble=0.35, lines=0.3, hair="short", hair_col=(0.18, 0.14, 0.11),
        shirt="shirt_white", outer="blazer_grey", tie=None, legs="trousers_charcoal", skin_cell="skin_light", hands="flat", lanyard=True),
}

HAIRLINE = 0.60          # elevation of the front hairline (mesh and paint agree)

# body atlas cells (4x4 of the attendee_body texture), x, y from the top-left
BODY_CELLS = {
    "shirt_white": (0, 0), "shirt_blue": (1, 0), "blazer_navy": (2, 0), "blazer_grey": (3, 0),
    "sweater_beige": (0, 1), "cardigan_green": (1, 1), "jacket_brown": (2, 1), "sweater_grey": (3, 1),
    "trousers_charcoal": (0, 2), "trousers_brown": (1, 2), "skirt_navy": (2, 2), "shoes": (3, 2),
    "skin_light": (0, 3), "skin_medium": (1, 3), "skin_deep": (2, 3), "misc": (3, 3),
}
# the misc cell is split in quarters: tie (red-brown), tie_dark, lanyard (green), badge (card)
MISC = {"tie": (0, 0), "tie_loose": (0, 0), "tie_dark": (1, 0), "lanyard": (0, 1), "badge": (1, 1)}


def register():
    """adds the cast's faces to facelib (STYLES, EYES) for this process"""
    for k, c in CAST.items():
        F.STYLES["att_" + k] = c["face"]
        F.EYES["att_" + k] = c["eyes"]
