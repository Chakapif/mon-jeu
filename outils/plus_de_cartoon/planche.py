"""planche.py <dossier> <sortie> : range les photos en planches légères et numérotées (12 par planche)."""
import sys, glob, os
from PIL import Image, ImageDraw
photos = sorted(glob.glob(os.path.join(sys.argv[1], "*.jpg")))
par = 12
for p in range(0, len(photos), par):
    lot = photos[p:p + par]
    planche = Image.new("RGB", (4 * 330, 3 * 206), "#202020")
    trait = ImageDraw.Draw(planche)
    for i, f in enumerate(lot):
        x, y = (i % 4) * 330, (i // 4) * 206
        planche.paste(Image.open(f).resize((326, 184)), (x + 2, y + 20))
        trait.text((x + 6, y + 4), os.path.basename(f)[:-4][:52], fill="white")
    for q in (80, 70, 60, 50, 40):
        planche.save(f"{sys.argv[2]}-{p // par + 1:02d}.jpg", quality=q)
        if os.path.getsize(f"{sys.argv[2]}-{p // par + 1:02d}.jpg") < 150000: break
print("planches :", (len(photos) + par - 1) // par)
