"""A sheet of close-ups of one part of a film, a frame every so often.

    python close.py out/Badge-building.mp4 8 652 200 150 --every 0.12 --count 12

x, y, w, h are in the film's points (the film is drawn at 2x). The whole-frame
contact sheet shows layout; a 22-point piece on a phone screen needs this.
Writes out/close-<name>.png and prints its path.
"""
import argparse, os, subprocess, tempfile
from PIL import Image

p = argparse.ArgumentParser()
p.add_argument('film')
p.add_argument('x', type=float); p.add_argument('y', type=float)
p.add_argument('w', type=float); p.add_argument('h', type=float)
p.add_argument('--every', type=float, default=0.12)
p.add_argument('--count', type=int, default=12)
p.add_argument('--start', type=float, default=0.0)
p.add_argument('--zoom', type=float, default=1.5)
a = p.parse_args()

shots = []
with tempfile.TemporaryDirectory() as tmp:
    for i in range(a.count):
        t = a.start + i * a.every
        out = os.path.join(tmp, f'{i:03d}.png')
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-ss', f'{t}', '-i', a.film,
                        '-vframes', '1', out], check=True)
        im = Image.open(out).convert('RGB')
        box = tuple(int(v * 2) for v in (a.x, a.y, a.x + a.w, a.y + a.h))
        im = im.crop(box)
        shots.append(im.resize((int(im.width * a.zoom), int(im.height * a.zoom)), Image.LANCZOS))

cols = min(4, len(shots))
rows = -(-len(shots) // cols)
tw, th = shots[0].size
sheet = Image.new('RGB', (cols * (tw + 6) - 6, rows * (th + 6) - 6), (70, 70, 70))
for i, im in enumerate(shots):
    sheet.paste(im, ((i % cols) * (tw + 6), (i // cols) * (th + 6)))
name = os.path.splitext(os.path.basename(a.film))[0]
path = os.path.join(os.path.dirname(a.film), f'close-{name}.png')
sheet.save(path)
print(path, sheet.size)
