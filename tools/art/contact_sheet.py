"""Contact sheet: tools/art/contact_sheet.py <out.png> <cols> <width> [crop=0.4] <files...>  (crop: keep the centre fraction, slightly low)  (labels each tile with its file name)"""
import sys
from PIL import Image, ImageDraw
out, cols, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); files = sys.argv[4:]
crop = 1.0
if files and files[0].startswith("crop="): crop = float(files[0][5:]); files = files[1:]
def cut(im):
    if crop >= 1.0: return im
    W, H = im.size; cw, ch = int(W * crop), int(H * crop); x0 = (W - cw) // 2; y0 = min(H - ch, int(H * 0.56 - ch / 2))
    return im.crop((x0, y0, x0 + cw, y0 + ch))
ims = [cut(Image.open(f).convert("RGB")) for f in files]
h = int(w * ims[0].height / ims[0].width); rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (cols * w, rows * h), (0, 0, 0)); d = ImageDraw.Draw(sheet)
for i, (im, f) in enumerate(zip(ims, files)):
    x, y = (i % cols) * w, (i // cols) * h
    sheet.paste(im.resize((w, h), Image.LANCZOS), (x, y))
    d.rectangle([x, y, x + w, y + 18], fill=(0, 0, 0)); d.text((x + 4, y + 3), f.split("/")[-1][:-4], fill=(255, 255, 255))
sheet.save(out); print(out, sheet.size)
