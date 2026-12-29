"""Le désert autour du Ver : les images du sable et le relief des dunes, calculés d'avance.

    python3 outils/monde_terre/terrain.py <sources> <sortie>

<sources> : Ground055S_1K-JPG.zip et Ground093C_1K-JPG.zip (ambientCG, CC0), sand_03_diff_1k.jpg
(Poly Haven, CC0). <sortie> : assets/boss_final/terre. Il faut numpy, scipy et Pillow.

Ce qui en sort :
  sable_grain.webp    la couleur du sable, sans ses grandes taches (moyenne : gris moyen)
  sable_rides.webp    les rides du vent :   relief en rouge et vert, hauteur en bleu
  sable_meuble.webp   le sable mou, tassé : relief en rouge et vert, hauteur en bleu
  dunes_relief.webp   vu de dessus, COTE_M de côté : relief (rouge, vert), creux (bleu)
  dunes.glb           le terrain, plat jusqu'à PLAT_M, et « embruns » : ce que le vent
                      arrache aux crêtes, des bandes debout le long de chacune
"""
import json, struct, sys, zipfile, io, os
import numpy as np
from PIL import Image
from scipy import ndimage as nd

PLAT_M = 29.0        # l'arène : rien ne dépasse, le sol est celui des collisions
RAYON_M = 430.0      # jusqu'où va le terrain
COTE_M = 600.0       # ce que couvre dunes_relief.webp
VENT = np.radians(24.0)
N = 2048
M = 2 * RAYON_M / N


def doux(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bruit(metres, graine):
    """Des bosses rondes, larges de « metres », d'écart type 1."""
    b = nd.gaussian_filter(np.random.default_rng(graine).standard_normal((N, N)), metres / M / 2.4, mode="wrap")
    return b / b.std()


def crete(phase, monte=0.74):
    """Une dune : longue pente au vent, arête vive, talus raide sous le vent. De 0 à 1."""
    t = phase - np.floor(phase)
    s = np.clip(t / monte, 0, 1)
    sous = np.clip((t - monte) / (1 - monte), 0, 1)
    return np.where(t < monte, s ** 1.35 * (1.12 - 0.12 * s), (1 - sous) ** 1.2), t


def dunes():
    axe = (np.arange(N) + 0.5) * M - RAYON_M
    x, z = np.meshgrid(axe, axe)
    r = np.hypot(x, z)
    u = x * np.cos(VENT) + z * np.sin(VENT)
    w = x * np.cos(VENT + 0.3) + z * np.sin(VENT + 0.3)
    grande, _ = crete((u + 26 * bruit(110, 3) + 5 * bruit(34, 4)) / 104 + 0.32)
    petite, _ = crete((w + 9 * bruit(40, 5) + 1.6 * bruit(12, 6)) / 27)
    force = np.clip(0.72 + 0.3 * bruit(170, 7), 0.25, 1.3)
    h = 17 * grande * force * doux(34, 105, r) ** 1.1
    h += 2.1 * petite * np.clip(0.6 + 0.4 * bruit(60, 8), 0, 1.3) * doux(30, 58, r) * (1 - 0.5 * grande)
    h += 0.5 * bruit(18, 9) * doux(29.5, 44, r) * 0.6
    # Au bord de l'arène, le sable remonte : on voit d'un coup d'œil où elle s'arrête.
    h += 0.75 * doux(29, 37, r) + 4 * doux(70, 210, r) + 10 * doux(210, 420, r)
    h = nd.gaussian_filter(h, 0.35 / M)
    return np.where(r < PLAT_M, 0.0, np.maximum(h, 0.0) * doux(PLAT_M, PLAT_M + 4, r)), x, z, r


def lire(h, x, z):
    return nd.map_coordinates(h, [(z + RAYON_M) / M - 0.5, (x + RAYON_M) / M - 0.5], order=1, mode="nearest")


def normales(h):
    gz, gx = np.gradient(h, M)
    n = np.stack([-gx, np.ones_like(h), -gz], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def anneaux():
    """Des anneaux de plus en plus espacés : la finesse va là où l'on regarde."""
    r, pas, liste = 0.0, 0.0, [0.0, 10.0, 20.0, PLAT_M]
    r = PLAT_M
    while r < RAYON_M - 4:
        r += 0.75 + 0.021 * (r - PLAT_M)
        liste.append(min(r, RAYON_M - 2))
    return liste


def terrain(h, n):
    tours, cotes = anneaux(), 224
    points = [[0, 0, 0]]
    for i, r in enumerate(tours[1:]):
        a = (np.arange(cotes) + 0.5 * (i % 2)) / cotes * 2 * np.pi
        points += np.stack([np.sin(a) * r, np.zeros(cotes), np.cos(a) * r], -1).tolist()
    p = np.array(points)
    p[:, 1] = lire(h, p[:, 0], p[:, 2])
    nn = np.stack([lire(n[..., k], p[:, 0], p[:, 2]) for k in range(3)], -1)
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    t = [[0, 1 + j, 1 + (j + 1) % cotes] for j in range(cotes)]
    for i in range(len(tours) - 2):
        a, b = 1 + i * cotes, 1 + (i + 1) * cotes
        for j in range(cotes):
            k = (j + 1) % cotes
            if i % 2 == 0:
                t += [[a + j, b + j, a + k], [a + k, b + j, b + k]]
            else:
                t += [[a + j, b + j, b + k], [a + j, b + k, a + k]]
    return p, nn, np.array(t)


def embruns(h):
    """Le long des crêtes, des bandes debout de 9 m : le shader y fait filer le sable."""
    sens = np.array([np.cos(VENT), np.sin(VENT)])
    travers = np.array([-sens[1], sens[0]])
    hasard = np.random.default_rng(12)
    p, uv, t, pris = [], [], [], []
    essais = 0
    while len(pris) < 46 and essais < 6000:
        essais += 1
        a, r = hasard.uniform(0, 2 * np.pi), hasard.uniform(52, 250)
        ici = np.array([np.sin(a), np.cos(a)]) * r
        # On grimpe la dune jusqu'à son arête, le long du vent.
        pas = np.arange(-45, 45, 0.5)[:, None] * sens + ici
        haut = lire(h, pas[:, 0], pas[:, 1])
        k = int(haut.argmax())
        c = pas[k]
        if k in (0, len(pas) - 1) or haut[k] < 6 or np.hypot(*c) < 48 or any(np.hypot(*(c - q)) < 20 for q in pris):
            continue
        pris.append(c)
        long, morceaux = hasard.uniform(26, 44), 10
        base = len(p)
        for i in range(morceaux + 1):
            la = c + travers * (i / morceaux - 0.5) * long
            pas = np.arange(-14, 14, 0.4)[:, None] * sens + la
            haut = lire(h, pas[:, 0], pas[:, 1])
            m = int(haut.argmax())
            q = pas[m]
            for j, (monte, file) in enumerate([(-0.5, -0.6), (2.6, 8.5)]):
                p.append([q[0] + sens[0] * file, haut[m] + monte, q[1] + sens[1] * file])
                uv.append([i / morceaux * long / 30 + len(pris) * 0.37, j])
        for i in range(morceaux):
            a0 = base + 2 * i
            t += [[a0, a0 + 2, a0 + 1], [a0 + 1, a0 + 2, a0 + 3]]
    # Le bout de chaque bande s'éteint : part du milieu, en seconde lecture.
    bouts = np.tile(np.repeat(1 - np.abs(np.linspace(-1, 1, 11)) ** 2, 2), len(pris))
    return np.array(p), np.array(uv), np.array(t), bouts


def glb(chemin, morceaux):
    """[(nom, positions, normales ou None, uv ou None, couleurs ou None, triangles)]"""
    binaire, vues, acces, mailles, noeuds = b"", [], [], [], []

    def poser(a, cible, genre, compte):
        nonlocal binaire
        a = np.ascontiguousarray(a)
        vues.append(dict(buffer=0, byteOffset=len(binaire), byteLength=a.nbytes, target=cible))
        fiche = dict(bufferView=len(vues) - 1, componentType=5125 if a.dtype == np.uint32 else 5126, count=compte, type=genre)
        if genre == "VEC3":
            fiche.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        acces.append(fiche)
        binaire += a.tobytes() + b"\0" * (-a.nbytes % 4)
        return len(acces) - 1

    for nom, p, n, uv, c, t in morceaux:
        attributs = {"POSITION": poser(p.astype("f4"), 34962, "VEC3", len(p))}
        if n is not None: attributs["NORMAL"] = poser(n.astype("f4"), 34962, "VEC3", len(p))
        if uv is not None: attributs["TEXCOORD_0"] = poser(uv.astype("f4"), 34962, "VEC2", len(p))
        if c is not None: attributs["COLOR_0"] = poser(np.repeat(c[:, None], 4, 1).astype("f4"), 34962, "VEC4", len(p))
        mailles.append(dict(name=nom, primitives=[dict(attributes=attributs, indices=poser(t.astype("u4").ravel(), 34963, "SCALAR", t.size))]))
        noeuds.append(dict(name=nom, mesh=len(mailles) - 1))
    j = json.dumps(dict(asset=dict(version="2.0"), scene=0, scenes=[dict(nodes=list(range(len(noeuds))))], nodes=noeuds, meshes=mailles,
                        accessors=acces, bufferViews=vues, buffers=[dict(byteLength=len(binaire))])).encode()
    j += b" " * (-len(j) % 4)
    with open(chemin, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(binaire)) + struct.pack("<II", len(j), 0x4E4F534A) + j
                + struct.pack("<II", len(binaire), 0x004E4942) + binaire)


def image(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype("u1"))


def matiere(archive, nom, but, doucit=0.0):
    z = zipfile.ZipFile(archive)
    ouvrir = lambda suite: np.asarray(Image.open(io.BytesIO(z.read(f"{nom}_1K-JPG_{suite}.jpg"))).convert("RGB").resize((1024, 1024), Image.LANCZOS)) / 255.0
    relief, haut = ouvrir("NormalGL"), ouvrir("Displacement")[..., 0]
    haut = (haut - np.percentile(haut, 1)) / (np.percentile(haut, 99) - np.percentile(haut, 1))
    if doucit: relief = nd.gaussian_filter(relief, (doucit, doucit, 0), mode="wrap")
    image(np.dstack([relief[..., 0], relief[..., 1], haut])).save(but, quality=92, method=6)


if __name__ == "__main__":
    sources, sortie = sys.argv[1], sys.argv[2]
    os.makedirs(sortie, exist_ok=True)
    matiere(f"{sources}/Ground055S_1K-JPG.zip", "Ground055S", f"{sortie}/sable_rides.webp")
    matiere(f"{sources}/Ground093C_1K-JPG.zip", "Ground093C", f"{sortie}/sable_meuble.webp")
    g = np.asarray(Image.open(f"{sources}/sand_03_diff_1k.jpg").convert("RGB")) / 255.0
    g = g - nd.gaussian_filter(g, (90, 90, 0), mode="wrap")
    image(0.5 + g * 0.5 / (g.std() * 3.2)).save(f"{sortie}/sable_grain.webp", quality=88, method=6)
    h, x, z, r = dunes()
    n = normales(h)
    # Dans les creux, moins de ciel : plus sombre.
    creux = np.clip(0.5 + 0.11 * (h - nd.gaussian_filter(h, 7 / M)) + 0.02 * (h - nd.gaussian_filter(h, 30 / M)), 0, 1)
    la = (np.arange(1024) + 0.5) / 1024 * COTE_M - COTE_M / 2
    lx, lz = np.meshgrid(la, la)
    image(np.dstack([lire(n[..., 0], lx, lz) * 0.5 + 0.5, lire(n[..., 2], lx, lz) * 0.5 + 0.5, lire(creux, lx, lz)])).save(
        f"{sortie}/dunes_relief.webp", quality=93, method=6)
    p, nn, t = terrain(h, n)
    ep, euv, et, bouts = embruns(h)
    glb(f"{sortie}/dunes.glb", [("terrain", p, nn, None, None, t), ("embruns", ep, None, euv, bouts, et)])
    print(f"terrain {len(t)} triangles, {len(anneaux())} anneaux ; embruns {len(et)} ; plus haut {h.max():.1f} m")
    # Une vue de dessus, pour juger sans ouvrir le jeu : soleil à 13 degrés.
    s = np.array([-np.cos(VENT) * np.cos(np.radians(13)), np.sin(np.radians(13)), -np.sin(VENT) * np.cos(np.radians(13))])
    image(np.clip(n @ s, 0, 1) * 1.6 + 0.08).resize((1000, 1000)).save(os.environ.get("VUE", "dunes_vue.jpg"), quality=88)
