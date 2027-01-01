import os, sys
from PIL import Image, ImageChops, ImageDraw
# planche.py avant/ apres/ sortie.jpg : paires de mêmes noms, et la différence dix fois plus forte
a, b, s = sys.argv[1:4]
N = sorted(f for f in os.listdir(a) if f.endswith(".png") and os.path.exists(f"{b}/{f}"))
L = []
for n in N:
    x, y = (Image.open(f"{d}/{n}").convert("RGB") for d in (a, b))
    d = ImageChops.difference(x, y)
    h = d.convert("L").histogram(); tot = sum(h)
    print(f"IMAGE {n} : écart moyen {sum(i*c for i, c in enumerate(h))/tot:.3f} sur 255, {100*sum(h[16:])/tot:.2f} % des points changent de plus de 16")
    L.append((n, x, y, d.point(lambda v: min(255, v * 10))))
w, h = 480, 270
P = Image.new("RGB", (w * 3, (h + 18) * len(L)), "white"); D = ImageDraw.Draw(P)
for i, (n, *t) in enumerate(L):
    D.text((4, i * (h + 18) + 3), n + "   avant | apres | difference x10", fill="black")
    for j, im in enumerate(t):
        P.paste(im.resize((w, h)), (j * w, i * (h + 18) + 18))
P.save(s, quality=80)
