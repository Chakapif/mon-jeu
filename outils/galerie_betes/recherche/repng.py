# Remplace les vues jpg des paquets par les PNG d'origine de Cap3D (fond transparent), mêmes angles.
import sys, os, json, glob, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vues import rendus
from concurrent.futures import ThreadPoolExecutor
cap = {}
for l in open(sys.argv[1]):
    r = json.loads(l); cap[r["uid"]] = r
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
def un(dm):
    f = json.load(open(os.path.join(dm, "fiche_objaverse.json")))
    r = rendus(cap[f["uid"]])
    for k, i in enumerate(quatre(r)):
        open(os.path.join(dm, "vue_%d.png" % k), "wb").write(r["%05d.png" % i])
        j = os.path.join(dm, "vue_%d.jpg" % k)
        if os.path.exists(j): os.remove(j)
    f["vues"] = "PNG d'origine des rendus Cap3D, fond transparent, 512 px"
    json.dump(f, open(os.path.join(dm, "fiche_objaverse.json"), "w"), ensure_ascii=False, indent=1)
    return f["uid"]
dirs = [d for p in sys.argv[2:] for d in glob.glob(os.path.join(p, "*", "*")) if os.path.isdir(d)]
with ThreadPoolExecutor(8) as ex:
    n = len(list(ex.map(un, dirs)))
print("png", n)
