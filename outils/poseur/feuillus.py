# feuillus.py : fait les feuillus du jeu à partir des photos de feuillus_vues.py.
# Une image (1024 points, écorce + panneaux + loin) et quatre maillages par arbre : <nom>, <nom>_leger
# (tronc plus léger, deux panneaux par touffe), <nom>_loin (deux panneaux croisés), <nom>_ombre (silhouette pleine).
#   python3 feuillus.py <travail> <sortie> <nom> <hauteur dans le jeu, m>
import sys, os, json
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "nature"))
from glb import ecrire

TRAVAIL, SORTIE, NOM, HAUT = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])
ECH = 2.35  # échelle moyenne des arbres de la carte, comme outils/nature/arbres.py
T = 1024; ECORCE = 256; G = 8
W = os.path.join(TRAVAIL, NOM); J = json.load(open(os.path.join(W, "cartes.json")))
f = HAUT / J["haut"] / ECH  # natif -> maillage
gl = lambda P: np.c_[P[:, 0], P[:, 2], -P[:, 1]]  # Blender (z en haut) -> glTF (y en haut)
rng = np.random.default_rng(len(NOM) * 7 + 3)

# --- l'image : écorce en haut à gauche, puis photos rangées par ligne d'horizon ---
atlas = np.zeros((T, T, 4), np.float32)
b = Image.open(J["ecorce"]).convert("RGB").resize((ECORCE, ECORCE), Image.LANCZOS)
atlas[:ECORCE, :ECORCE, :3] = np.asarray(b, np.float32) / 255; atlas[:ECORCE, :ECORCE, 3] = 1
blocs = [("carte", c, os.path.join(W, "carte_%d_%d.png" % (c["touffe"], c["axe"]))) for c in J["cartes"]]
blocs += [("loin", c, os.path.join(W, "loin_%d.png" % i)) for i, c in enumerate(J["loin"])]
ims = {p: Image.open(p).convert("RGBA") for _, _, p in blocs}

def poser(den):
    n = T // G; ciel = np.zeros(n, int); ciel[:ECORCE // G] = ECORCE // G; r = []
    taille = lambda g, c: (int(c["lu"] * den * (0.35 if g == "loin" else 1)), int(c["lv"] * den * (0.35 if g == "loin" else 1)))
    for g, c, p in sorted(blocs, key=lambda t: -taille(t[0], t[1])[1]):
        w, h = taille(g, c); gw, gh = (w + 4 + G - 1) // G, (h + 4 + G - 1) // G
        if gw > n: return None
        y, x = min((ciel[x:x + gw].max(), x) for x in range(n - gw + 1))
        if y + gh > T // G: return None
        ciel[x:x + gw] = y + gh; r.append((x * G + 2, y * G + 2, w, h, g, c, p))
    return r
den = 200.0
while (place := poser(den)) is None: den -= 2
print("DENSITE", NOM, round(den / f, 1), round(den * 0.35 / f, 1))  # « densite » des matières : points par mètre de maillage
for x, y, w, h, g, c, p in place:
    a = np.asarray(ims[p], np.float32) / 255; a[..., :3] *= a[..., 3:]
    q = np.dstack([np.asarray(Image.fromarray(a[..., k]).resize((w, h), Image.LANCZOS)) for k in range(4)])
    al = np.clip(q[..., 3], 0, 1); co = np.clip(q[..., :3] / np.maximum(al, 0.02)[..., None], 0, 1)
    ok = al > 0.3
    if ok.any():
        i = distance_transform_edt(~ok, return_distances=False, return_indices=True); co = co[i[0], i[1]]
    al = np.clip((al - 0.1) * 1.4, 0, 1); al[:1] = 0; al[-1:] = 0; al[:, :1] = 0; al[:, -1:] = 0
    atlas[y:y + h, x:x + w, :3] = co; atlas[y:y + h, x:x + w, 3] = al
    c["uv"] = (x / T, y / T, (x + w) / T, (y + h) / T)
vide = atlas[..., 3] == 0
moy = atlas[~vide & (np.arange(T)[:, None] > ECORCE)][..., :3].mean(0) if (~vide).any() else np.array([0.2, 0.25, 0.15])
atlas[vide & (atlas[..., :3].sum(2) == 0), :3] = moy
Image.fromarray((atlas * 255).astype(np.uint8)).save(os.path.join(SORTIE, NOM + ".webp"), quality=88, method=6)

# --- maillages ---
class Maille:
    def __init__(s): s.P, s.N, s.UV, s.C, s.F, s.n = [], [], [], [], [], 0
    def aj(s, P, N, UV, C, F):
        s.P.append(np.asarray(P, np.float32)); s.N.append(np.asarray(N, np.float32)); s.UV.append(np.asarray(UV, np.float32))
        s.C.append(np.asarray(C, np.float32)); s.F.append(np.asarray(F) + s.n); s.n += len(P)
    def surf(s): return dict(P=np.concatenate(s.P), N=np.concatenate(s.N), UV=np.concatenate(s.UV), C=np.concatenate(s.C), F=np.concatenate(s.F), nom="arbre")

Z = np.load(os.path.join(W, "tronc.npz"))
def tronc(m, leger):
    P, N, U = (Z["P_leger"], Z["N_leger"], Z["UV_leger"]) if leger else (Z["P"], Z["N"], Z["UV"])
    # pas de socle : les triangles à plat au ras du sol (la terre du modèle d'origine) s'en vont
    t = np.arange(len(P)).reshape(-1, 3); plat = (P[t, 2].mean(1) < 0.08) & (np.abs(N[t, 2]).mean(1) > 0.8)
    garde = np.repeat(~plat, 3); P, N, U = P[garde], N[garde], U[garde]
    if U.min() < -0.01 or U.max() > 1.01: print("ATTENTION : l'écorce se répète, uv de", U.min(), "à", U.max())
    U = np.clip(U, 0, 1); uv = np.c_[U[:, 0] * ECORCE / T, (1 - U[:, 1]) * ECORCE / T]
    ao = np.clip(0.55 + 0.45 * P[:, 2] / max(1.0, J["haut"] * 0.5), 0.55, 1.0)
    m.aj(gl(P) * f, gl(N), uv, np.c_[ao, np.zeros(len(P)), np.full(len(P), 0.5), np.ones(len(P))], np.arange(len(P)).reshape(-1, 3))

centre = np.array([0, 0, np.mean([c[2] for c in J["centres"]])])
large = max(np.hypot(c[0], c[1]) for c in J["centres"]) + 0.5
def panneau(m, c, feuille=True):
    ce, u, v = np.array(c["centre"]), np.array(c["u"]), np.array(c["v"]); hu, hv = c["lu"] / 2, c["lv"] / 2
    P = np.array([ce - u * hu + v * hv, ce + u * hu + v * hv, ce - u * hu - v * hv, ce + u * hu - v * hv])
    u0, v0, u1, v1 = c["uv"]; UV = [(u0, v0), (u1, v0), (u0, v1), (u1, v1)]
    if feuille:
        N = P - centre; N /= np.linalg.norm(N, axis=1, keepdims=True); N = N * 0.75 + np.array([0, 0, 0.45]); N /= np.linalg.norm(N, axis=1, keepdims=True)
        sou = 0.12 + 0.45 * np.clip(np.hypot(P[:, 0], P[:, 1]) / large, 0, 1); ao = np.clip(0.75 + 0.25 * P[:, 2] / J["haut"], 0.75, 1.0)
        C = np.c_[ao, sou, np.full(4, rng.random()), np.ones(4)]
    else:
        n = np.array(c["n"]); N = np.tile(n * 0.55 + np.array([0, 0, 0.75]), (4, 1)); N /= np.linalg.norm(N, axis=1, keepdims=True)
        C = np.c_[np.ones(4), np.full(4, 0.05), np.full(4, 0.5), np.ones(4)]
    m.aj(gl(P) * f, gl(N), UV, C, [[0, 2, 1], [1, 2, 3]])

for leger in (False, True):
    m = Maille(); tronc(m, leger)
    for c in J["cartes"]:
        if not leger or c["axe"] < 2: panneau(m, c)
    s = m.surf(); ecrire(os.path.join(SORTIE, NOM + ("_leger" if leger else "") + ".glb"), [s], NOM)
    print(NOM + ("_leger" if leger else ""), "triangles", len(s["F"]), "haut %.2f" % s["P"][:, 1].max())
m = Maille()
for c in J["loin"]: panneau(m, c, False)
ecrire(os.path.join(SORTIE, NOM + "_loin.glb"), [m.surf()], NOM + "_loin")
# l'ombre : le tronc léger et une boule à huit faces par touffe, sans image
m = Maille(); tronc(m, True)
for k, cc in enumerate(J["centres"]):
    cs = [c for c in J["cartes"] if c["touffe"] == k]; ce = np.array(cc)
    ax = [np.array(c["n"]) * min(c["lu"], c["lv"]) * 0.35 for c in cs]
    P = np.array([ce + ax[i] * s for i in range(3) for s in (1, -1)])
    F = [[0, 2, 4], [2, 1, 4], [1, 3, 4], [3, 0, 4], [2, 0, 5], [1, 2, 5], [3, 1, 5], [0, 3, 5]]
    m.aj(gl(P) * f, np.tile([0, 1.0, 0], (6, 1)), np.zeros((6, 2)), np.ones((6, 4)), F)
s = m.surf(); s["nom"] = "ombre"; ecrire(os.path.join(SORTIE, NOM + "_ombre.glb"), [s], NOM + "_ombre")
print(NOM + "_ombre", "triangles", len(s["F"]))
