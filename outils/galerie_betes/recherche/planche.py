# Tire quatre vues Cap3D par modèle et compose une planche par sujet.
import sys, json, io, os, math
sys.path.insert(0, __file__.rsplit("/", 1)[0])
from vues import rendus
from PIL import Image, ImageDraw
from concurrent.futures import ThreadPoolExecutor
choix = json.load(open(sys.argv[1])); dossier = sys.argv[2]; planches = sys.argv[3]
os.makedirs(planches, exist_ok=True)
def quatre(r):
    cands = []
    for i in range(20):
        j = json.loads(r["%05d.json" % i]); x, y, z = j["origin"]; d = math.sqrt(x*x+y*y+z*z) or 1
        cands.append((i, math.atan2(y, x), z / d))
    bons = [c for c in cands if -0.2 <= c[2] <= 0.75]
    if len(bons) < 4: bons = cands
    pris = [min(bons, key=lambda c: abs(c[2] - 0.25))]
    while len(pris) < 4 and len(pris) < len(bons):
        def ecart(c): return min(abs(math.atan2(math.sin(c[1]-p[1]), math.cos(c[1]-p[1]))) for p in pris)
        pris.append(max((c for c in bons if c not in pris), key=ecart))
    return [p[0] for p in pris]
def note(d):
    if not all(os.path.exists(os.path.join(d, "v%d.png" % v)) for v in range(4)): return False
    # part de l'image occupée et couleur : écarte les rendus minuscules, vides ou sans texture
    import statistics
    occ = []; sat = []
    for v in range(4):
        im = Image.open(os.path.join(d, "v%d.png" % v)).convert("RGB").resize((64, 64))
        px = [p for p in im.getdata() if abs(p[0]-235) + abs(p[1]-235) + abs(p[2]-230) > 30]
        occ.append(len(px) / 4096.0)
        if px:
            hsv = Image.new("RGB", (len(px), 1)); hsv.putdata(px); h = list(hsv.convert("HSV").getdata())
            sat.append(statistics.mean(x[1] for x in h)); 
            lum = [sum(p) / 3 for p in px]; sat.append(statistics.pstdev(lum) if len(lum) > 1 else 0)
    if min(occ) < 0.03 or max(occ) > 0.85: return False
    if not sat or (statistics.mean(sat[0::2]) < 18 and statistics.mean(sat[1::2]) < 18): return False
    return True
def un(a):
    d = os.path.join(dossier, a["uid"])
    if os.path.exists(os.path.join(d, "v3.png")): return a, d
    os.makedirs(d, exist_ok=True)
    try:
        r = rendus(a["cap3d"])
        for k, i in enumerate(quatre(r)):
            im = Image.open(io.BytesIO(r["%05d.png" % i])).convert("RGBA")
            bg = Image.new("RGBA", im.size, (235, 235, 230, 255)); bg.alpha_composite(im)
            bg.convert("RGB").save(os.path.join(d, "v%d.png" % k))
    except Exception as e:
        print("RATE", a["uid"], e, file=sys.stderr); return a, None
    return a, d
C = 128
MAX = int(sys.argv[4]) if len(sys.argv) > 4 else 20
with ThreadPoolExecutor(12) as ex:
    for s, L in choix.items():
        res = []
        for k in range(0, len(L), 12):
            for a, d in ex.map(un, L[k:k+12]):
                if d and note(d): res.append((a, d))
            if len(res) >= MAX: break
        res = res[:MAX]
        json.dump([a for a, d in res], open(os.path.join(planches, s + ".json"), "w"), ensure_ascii=False)
        n = len(res); cols = 5; rows = max(1, math.ceil(n / cols))
        pl = Image.new("RGB", (cols * 2 * C, rows * (2 * C + 28)), "white"); dr = ImageDraw.Draw(pl)
        for k, (a, d) in enumerate(res):
            x0 = (k % cols) * 2 * C; y0 = (k // cols) * (2 * C + 28)
            if d:
                for v in range(4):
                    im = Image.open(os.path.join(d, "v%d.png" % v)).resize((C, C))
                    pl.paste(im, (x0 + (v % 2) * C, y0 + (v // 2) * C))
            dr.text((x0 + 2, y0 + 2 * C + 1), "%d %s" % (k, a["nom"][:34]), fill="black")
            dr.text((x0 + 2, y0 + 2 * C + 14), "%s %s %dk %da" % (a["lic"], a["auteur"][:18], a["tri"] // 1000, a["anim"]), fill="gray")
        pl.save(os.path.join(planches, s + ".jpg"), quality=85)
        print("planche", s, n, flush=True)
