"""Les matières du Ver, calculées et sans couture : écailles, chair, os.

    python3 outils/ver/matieres.py [taille] [noms…]

Quatre étapes, dans cet ordre : matieres.py, fabriquer.py, rochers.py, exporter.py. Toutes
travaillent dans le dossier donné par la variable ATELIER : « telecharges/ » (les fichiers de
Poly Haven, voir assets/boss_final/ver/License.txt) et « sorties/ ». Il faut numpy, scipy
et Pillow ; Blender en module Python (bpy 5) pour rochers.py seulement.
"""
import sys, os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
N = int(sys.argv[1]) if len(sys.argv) > 1 else 1024
S = os.path.join(os.environ["ATELIER"], "sorties", ""); H = np.random.default_rng(7)
Y, X = np.mgrid[0:N, 0:N] / N
def doux(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def bruit(ech, pente=1.0, graine=0, etire=(1, 1)):
    """Bruit en nuages qui se répète : ech, le nombre de motifs par image."""
    g = np.random.default_rng(graine); f = np.fft.fft2(g.standard_normal((N, N))); k = np.fft.fftfreq(N, 1 / N)
    r = np.hypot(k[None, :] * etire[0], k[:, None] * etire[1]); r[0, 0] = 1; f *= np.where(r < ech, 0.0, r ** -(pente + 1)) * np.exp(-(r / (N * .4)) ** 2); f[0, 0] = 0
    b = np.real(np.fft.ifft2(f)); return b / b.std()
def cellules(points, etire=(1, 1), tordu=None):
    """Pour chaque pixel : les deux plus proches points (sur un tore), leur numéro et le vecteur vers le premier."""
    from scipy.spatial import cKDTree
    n = len(points); P = np.concatenate([points + (i, j) for i in (-1, 0, 1) for j in (-1, 0, 1)]) * etire
    x, y = (X, Y) if tordu is None else (X + tordu[0], Y + tordu[1])
    d, i = cKDTree(P).query(np.stack([x * etire[0], y * etire[1]], -1).reshape(-1, 2), k=2, workers=1)
    v = np.stack([x * etire[0], y * etire[1]], -1).reshape(-1, 2) - P[i[:, 0]]
    return d[:, 0].reshape(N, N), d[:, 1].reshape(N, N), (i[:, 0] % n).reshape(N, N), v.reshape(N, N, 2)
def normale(h, force):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * N / 2 * force; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * N / 2 * force
    n = np.stack([-gx, gy, np.ones_like(h)], -1); return n / np.linalg.norm(n, axis=-1, keepdims=True)
def creux(h, r): return np.clip((h - nd.gaussian_filter(h, r, mode="wrap")), None, 0)
def ecrire(nom, couleur, h, force, rugueux, ombre):
    enr = lambda a, s: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype("u1")).save(S + f"{nom}_{s}.png")
    enr(couleur, "couleur"); enr(normale(h, force) * .5 + .5, "relief"); enr(np.stack([ombre, rugueux, np.zeros_like(h)], -1), "orm"); np.save(S + nom + "_h.npy", h.astype("f2"))
def rgb(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
def mele(a, b, t): return a * (1 - t[..., None]) + b * t[..., None]

def grain(nom, r=60):
    """Le grain d'une vraie photo de pierre (Poly Haven, CC0), sans ses grandes taches, entre -1 et 1."""
    im = Image.open(os.path.join(os.environ["ATELIER"], "telecharges", nom)).convert("L").resize((N, N), Image.LANCZOS); g = np.asarray(im) / 255.0; g = g - nd.gaussian_filter(g, N / r, mode="wrap"); return np.clip(g / (g.std() * 2.5), -1, 1)

def ecailles():
    # X : le tour du corps. Y : la longueur, la queue en bas. Des écailles en rangées, chacune couvre la suivante, la pointe libre vers la queue.
    cols, rangs, L = 16, 12, 1.75; g1 = grain("sandstone_cracks/Diffuse.jpg"); fin, moyen, gros = bruit(60, .7, 3), bruit(18, 1.1, 4), bruit(4, 1.4, 5)
    jx, jy, tl, lg, ton, casse, bisc = [H.normal(0, e, (rangs, cols)) for e in (.10, .13, .10, .14, 1.0, 1.0, .12)]; rang_fin = H.permutation(rangs * cols).reshape(rangs, cols) * 1e-4
    x = X * cols + bruit(5, 1.6, 1) * .10; y = Y * rangs + bruit(5, 1.6, 2) * .10; rag = moyen * .035 + fin * .022
    h = np.full((N, N), -.25); num = np.zeros((N, N), int); V_ = np.zeros((N, N)); U_ = np.zeros((N, N)); dedans = np.zeros((N, N), bool); prio = np.full((N, N), -1e9)
    for dr in (1, 0, -1, -2, -3):  # de la queue vers la tête : la dernière posée couvre
        for dc in (-1, 0, 1, 2):
            r0 = np.floor(y).astype(int) + dr; r = r0 % rangs; dec = .5 * (r0 % 2); c0 = np.floor(x - dec).astype(int) + dc; c = c0 % cols
            u = x - dec - c0 - .5 - jx[r, c]; v = (y - r0 - jy[r, c]); u = u + bisc[r, c] * (v - .8); long = L + lg[r, c] - .5 * np.clip(casse[r, c] - 1.1, 0, .8); t = np.clip(v / long, 0, 1)
            w = (.60 + tl[r, c] * .5) * (1 - np.clip(t, 0, 1) ** 2.6) ** .62 + rag; m = (v > 0) & (v < long + rag) & (np.abs(u) < w); q = -r0 * 1.0 + rang_fin[r, c]; m &= q > prio
            bombe = 1 - (np.abs(u) / np.maximum(w, .05)) ** 2.2; hh = .10 + .62 * t ** .8 + .20 * bombe + .10 * np.exp(-(u / .07) ** 2) * (1 - t * .5) + .05 * ton[r, c]
            h = np.where(m, hh, h); num = np.where(m, r * cols + c, num); V_ = np.where(m, t, V_); U_ = np.where(m, u / np.maximum(w, .05), U_); prio = np.where(m, q, prio); dedans |= m
    ton = ton.reshape(-1)[num]; bout = doux(.62, .97, np.maximum(V_, np.abs(U_) * .93)) * dedans; h = h + moyen * .022 + g1 * .05 + fin * .006
    # Des éclats partis, quelques écailles arrachées, et de longues cicatrices.
    eclats = dedans * doux(1.0, 1.7, bruit(9, 1.0, 8) + moyen * .3); h -= eclats * .14
    nu = nd.gaussian_filter(np.isin(num, H.choice(rangs * cols, 9, replace=False)).astype(float), N / 300, mode="wrap"); h = h * (1 - nu * .9) + nu * (moyen * .05 - .05)
    cic = np.zeros((N, N)); levre = np.zeros((N, N))
    for x0, y0, a, l, e in [(.22, .3, 1.15, .34, .012), (.30, .34, 1.1, .27, .009), (.38, .37, 1.2, .19, .007), (.74, .72, -.5, .28, .011), (.6, .1, 2.6, .15, .008)]:
        dx = (X - x0 + .5) % 1 - .5; dy = (Y - y0 + .5) % 1 - .5; u = dx * np.cos(a) + dy * np.sin(a); w = -dx * np.sin(a) + dy * np.cos(a) + .03 * np.sin(u * 9) + bruit(12, 1.4, 11) * .0025
        larg = e * np.sqrt(np.clip(1 - (2 * u / l) ** 2, 0, 1)); f = np.where(larg > 0, np.exp(-(w / np.maximum(larg, 1e-4)) ** 2), 0); cic = np.maximum(cic, f); levre = np.maximum(levre, np.where(larg > 0, np.exp(-((np.abs(w) - larg * 1.7) / np.maximum(larg * .8, 1e-4)) ** 2), 0))
    h = h * (1 - cic * .85) + levre * .16 - cic * .12
    # Le sable : il comble les creux et enterre des plaques entières.
    lisse = nd.gaussian_filter(h, N / 40, mode="wrap"); voile = doux(.35, 2.1, bruit(4, 1.3, 9) + fin * .08 + moyen * .35); niveau = lisse - .11 + .40 * voile + moyen * .012; sable = doux(-.05, .09, niveau - h) * (1 - .7 * cic); h = h * (1 - sable) + np.maximum(h, niveau) * sable
    ombre = np.clip(1 + creux(h, N / 60) * 2.2, .3, 1) * (1 - .25 * doux(.28, 0, V_) * dedans * (1 - sable))
    corne = mele(rgb("5a4633"), rgb("7d674c"), np.clip(.5 + .22 * ton + .16 * gros + .12 * moyen + .20 * g1, 0, 1)); corne = mele(corne, rgb("3f342b"), np.clip(.7 * doux(.2, 1.6, gros + .3 * moyen + .3 * ton), 0, 1))
    c = mele(corne, rgb("a58e6c"), bout * np.clip(.55 + .25 * moyen, 0, 1)); c = mele(c, rgb("9a8263"), eclats * .6); c = mele(c, rgb("33241b"), (~dedans) * .7); c = mele(c, rgb("6e4236"), nu * .7); c = mele(c, rgb("8a5b4b"), np.clip(cic + levre * .5, 0, 1) * .75)
    c = mele(c, rgb("ab8a58") * (1 + .07 * fin[..., None] + .05 * g1[..., None]), sable * .8); c = c * (1 + .14 * g1[..., None])
    rug = np.clip(.70 - .16 * bout + .24 * sable - .2 * cic - .14 * nu + fin * .03 + .08 * g1, .3, 1)
    ecrire("ecailles", c * (.5 + .5 * ombre[..., None]), h, .029, rug, ombre)

def chair():
    # X : le tour, Y : la hauteur. Des plis mous qui courent en travers, des veines, du mucus.
    tord = bruit(2, 1.9, 21) * .050 + bruit(7, 1.7, 22) * .006
    ph = (Y + tord) * 4; pli = 1 - np.abs(np.mod(ph, 1) * 2 - 1); pli = doux(0, .85, pli); petit = 1 - np.abs(np.mod(ph * 3 + bruit(6, 1.4, 23) * .22, 1) * 2 - 1)
    pts = H.random((260, 2)); d1, d2, num, _ = cellules(pts, (1, 1.0), (bruit(8, 1.5, 24) * .01, bruit(8, 1.5, 25) * .01)); bosse = doux(0, .035, d2 - d1)
    moyen, fin = bruit(14, 1.2, 26), bruit(50, .9, 27); h = pli * 1.1 + petit * .12 * pli + bosse * .07 + moyen * .035 + fin * .004
    # Veines : les bords de grandes cellules tordues.
    e1, e2, _, _ = cellules(H.random((26, 2)), (1, 1), (bruit(4, 1.4, 28) * .03, bruit(4, 1.4, 29) * .03)); g1, g2, _, _ = cellules(H.random((90, 2)), (1, 1), (bruit(6, 1.3, 30) * .02, bruit(6, 1.3, 31) * .02))
    veine = np.maximum(np.exp(-((e2 - e1) / .007) ** 2), .55 * np.exp(-((g2 - g1) / .004) ** 2)) * doux(-1, .6, bruit(5, 1.4, 32)); h += veine * .16
    ombre = np.clip(1 + creux(h, N / 45) * 1.3, .22, 1); gros = bruit(3, 1.5, 33)
    c = mele(rgb("451c19"), rgb("83443a"), np.clip(pli * .75 + gros * .12 + moyen * .05, 0, 1)); c = mele(c, rgb("a97761"), .4 * doux(.75, 1, pli) * doux(-.5, 1.2, gros)); c = mele(c, rgb("3c1326"), veine * .7)
    mucus = doux(.3, 1.5, bruit(6, 1.3, 34, (1.6, .5))); c = mele(c, rgb("a08a4a"), mucus * .22)
    ecrire("chair", c * (.5 + .5 * ombre[..., None]), h, .030, np.clip(.36 - .2 * mucus + .16 * (1 - pli) + fin * .03, .08, 1), ombre)

def os_():
    """L'émail et l'os : lisse et ivoire, des taches brunes, de fines craquelures, quelques piqûres."""
    long, fin, moyen, gros = bruit(6, 1.7, 41, (1, .25)), bruit(70, .7, 42), bruit(14, 1.2, 48), bruit(3, 1.5, 43)
    e1, e2, _, _ = cellules(H.random((70, 2)), (1, 2.2), (bruit(6, 1.4, 45) * .03, bruit(6, 1.4, 46) * .02)); fissure = np.exp(-((e2 - e1) / .006) ** 2) * doux(.1, 1.5, bruit(4, 1.4, 49)); trous = doux(2.0, 2.9, bruit(34, .7, 44) + gros * .3)
    h = moyen * .03 + long * .015 + fin * .004 - trous * .10 - fissure * .12; ombre = np.clip(1 + creux(h, N / 80) * 3, .4, 1)
    c = mele(rgb("b9a67f"), rgb("dfd4b8"), np.clip(.60 + .12 * long + .22 * gros + .10 * moyen, 0, 1)); c = mele(c, rgb("7c5c3a"), .45 * doux(.5, 2.0, bruit(5, 1.4, 47) + .25 * moyen)); c = mele(c, rgb("4a3322"), np.clip(trous * .55 + fissure * .55, 0, 1))
    ecrire("os", c * (.7 + .3 * ombre[..., None]), h, .016, np.clip(.46 + fin * .03 + .12 * moyen + .2 * fissure, .25, 1), ombre)

if __name__ == "__main__":
    voulu = sys.argv[2:] or ["ecailles", "chair", "os"]
    for nom, faire in (("ecailles", ecailles), ("chair", chair), ("os", os_)):
        if nom in voulu: faire()
    G = Image.new("RGB", (3 * 700, 2 * 700))
    for i, n in enumerate(("ecailles", "chair", "os")):
        for j, s in enumerate(("couleur", "relief")): G.paste(Image.open(S + f"{n}_{s}.png").convert("RGB").resize((700, 700)), (i * 700, j * 700))
    G.save(S + "matieres.jpg", quality=88); print("fini")
