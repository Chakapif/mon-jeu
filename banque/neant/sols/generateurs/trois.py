"""trois.py <sortie> <poly haven> <ages|verre|cendre>... : trois matières d'un seul tenant, sur 52 m.

<sortie> contient déjà parvis.png et parvis_relief.png (parvis.py). <poly haven> : un dossier par texture,
avec Diffuse.jpg, nor_gl.jpg et Displacement.jpg."""
import sys, os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../../outils/neant"))
from bruits import bruit, cellules, semis, octets
S = sys.argv[1]; PH = sys.argv[2] + "/"
M = 2048; L = 52.0; PAS = L / M
YY, XX = (np.mgrid[0:M, 0:M] + 0.5) * PAS - L / 2                      # z, x en mètres
U, V = XX / L + .5, YY / L + .5
R, A = np.hypot(XX, YY), np.arctan2(YY, XX)
def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def ecrire(nom, *c): Image.fromarray(octets(np.stack(c, -1)), "RGBA").save(f"{S}/{nom}.png")
def pentes(h, pas=PAS):
    p = np.pad(h, 1, mode="edge"); return (p[1:-1, 2:] - p[1:-1, :-2]) / (2 * pas), (p[2:, 1:-1] - p[:-2, 1:-1]) / (2 * pas)
def en_normale(gx, gz):
    l = np.sqrt(gx ** 2 + gz ** 2 + 1); return -gx / l * .5 + .5, -gz / l * .5 + .5
def photo(nom, n=1024):
    c = np.asarray(Image.open(f"{PH}{nom}/Diffuse.jpg").convert("RGB").resize((n, n), Image.LANCZOS)) / 255.
    k = np.asarray(Image.open(f"{PH}{nom}/nor_gl.jpg").convert("RGB").resize((n, n), Image.LANCZOS)) / 255. * 2 - 1
    h = np.asarray(Image.open(f"{PH}{nom}/Displacement.jpg").convert("L").resize((n, n), Image.LANCZOS)) / 255.
    return c, k, h
def prendre(im, x, y, carreau):
    n = im.shape[0]; q = [(y / carreau * n) % n, (x / carreau * n) % n]
    return np.stack([map_coordinates(im[..., k], q, order=1, mode="grid-wrap") for k in range(im.shape[2])], -1) if im.ndim == 3 else map_coordinates(im, q, order=1, mode="grid-wrap")

def ages():
    """Des morceaux de sols et de murs de plusieurs époques, arrachés puis soudés."""
    r = np.random.default_rng(7)
    b = lambda o, base, p, g: bruit(M, o, base, p, g) - .5
    gx, gy = b(5, 9, .6, 71) * .085, b(5, 9, .6, 72) * .085             # des bords déchiquetés
    joint, num = cellules(semis(6, .47, 75), U + gx, V + gy); joint = joint * L
    k = 36
    fonds = [("medieval_blocks_05", 6.4), ("floor_pattern_02", 5.0), ("monastery_stone_floor", 5.6), ("large_sandstone_blocks_01", 8.0), ("castle_brick_broken_06", 8.5), ("dark_rock", 6.0)]
    ordre = []
    while len(ordre) < k: ordre += list(r.permutation(6))
    ordre = np.array(ordre[:k]); ordre[r.choice(k, 5, replace=False)] = 6     # 6 : un morceau du grand cercle gravé
    couleur, nx, nz, haut = np.zeros((M, M, 3)), np.zeros((M, M)), np.zeros((M, M)), np.zeros((M, M))
    grave = np.zeros((M, M))
    teintes = np.array([[.97, .97, 1.0], [.90, .95, 1.06], [1.02, .99, .97], [1.03, 1.0, .95], [1.06, .97, .94], [.93, .95, 1.05], [1.0, 1.0, 1.0]])
    pc = np.asarray(Image.open(f"{S}/parvis.png")) / 255.; pr = np.asarray(Image.open(f"{S}/parvis_relief.png")) / 255.
    rc, rk, rh = photo("dark_rock")
    for m in range(7):
        ou = ordre[num] == m
        if m < 6: c, kk, h = photo(fonds[m][0]); carreau = fonds[m][1]
        for i in np.where(ordre == m)[0]:
            ici = num == i
            if not ici.any(): continue
            a = r.uniform(0, 2 * np.pi); ca, sa = np.cos(a), np.sin(a); dx, dy = r.uniform(0, 9, 2)
            x, y = XX[ici], YY[ici]; px, py = ca * x + sa * y + dx, -sa * x + ca * y + dy
            if m < 6:
                cc = prendre(c, px, py, carreau); q = prendre(kk, px, py, carreau); hh = prendre(h, px, py, carreau)
                g = cc @ np.array([.3, .5, .2]); g = g / max(np.mean(g), .01) * .30
                cc = (cc / np.maximum(cc.max(1, keepdims=True), .02) * .22 + .78) * (g * ((.62 if m == 4 else .30) + (.42 if m == 4 else .95) * lisse(np.percentile(hh, 4), np.percentile(hh, 45), hh)))[:, None]
                qx, qz = q[:, 0] * 1.5, -q[:, 1] * 1.5
            else:                                                       # un arc du parvis, à une autre place
                mx, my = x.mean(), y.mean(); ang = r.uniform(0, 2 * np.pi); ray = r.uniform(9, 17)
                qx_, qy_ = ca * (x - mx) + sa * (y - my) + ray * np.cos(ang), -sa * (x - mx) + ca * (y - my) + ray * np.sin(ang)
                f = [np.clip((qy_ / L + .5) * M, 0, M - 1), np.clip((qx_ / L + .5) * M, 0, M - 1)]
                va = lambda im, k: map_coordinates(im[..., k], f, order=1)
                pier = prendre(rc, px, py, 5.0) @ np.array([.3, .5, .2]); pier = pier / pier.mean() * .30
                j = va(pc, 0) * .4; gr = va(pc, 2); grave[ici] = gr
                cc = (pier * (.65 + .6 * va(pr, 3)) * lisse(.01, .07, j) * (1 - .6 * gr))[:, None] * np.ones(3)
                qx, qz, hh = (va(pr, 0) - .5) * 2.4, (va(pr, 1) - .5) * 2.4, va(pr, 2)
            couleur[ici] = cc * teintes[m] * r.uniform(.66, 1.12)
            nx[ici] = ca * qx - sa * qz + r.normal(0, .07); nz[ici] = sa * qx + ca * qz + r.normal(0, .07); haut[ici] = hh
    # la soudure : une coulée noire et vitreuse, bombée, où les bords ont fondu
    large = .16 + .34 * np.clip(b(4, 7, .5, 77) + .5, 0, 1)
    soude = 1 - lisse(large * .75, large, joint)
    fonte = np.exp(-np.clip(joint - large, 0, None) / .35)              # à côté, la pierre est noircie
    fil = np.exp(-(joint / .035) ** 2) * lisse(.42, .62, bruit(M, 4, 12, .5, 78))
    bombe = np.clip(joint / large, 0, 1); hb = np.sqrt(1 - np.clip(1 - bombe, 0, 1) ** 2) * -.0 + (1 - bombe ** 2) * .10
    sx, sz = pentes(gaussian_filter(np.where(joint < large, hb, 0) + .03 * bruit(M, 5, 30, .55, 79) * soude, .8))
    couleur = couleur * (1 - .62 * fonte)[..., None]
    usure = lisse(.25, .7, bruit(M, 5, 11, .55, 80))[..., None]; couleur *= .78 + .34 * usure
    couleur = couleur * (1 - soude)[..., None] + np.array([.030, .031, .042]) * soude[..., None]
    lx, lz = nx * (1 - soude) - sx * soude * 1.2, nz * (1 - soude) - sz * soude * 1.2
    ecrire("ages", *(np.clip(couleur[..., i], 0, 1) ** (1 / 2.2) for i in range(3)), soude)
    ecrire("ages_relief", np.clip(lx * .5 + .5, 0, 1), np.clip(lz * .5 + .5, 0, 1), np.clip(fil + grave * .55, 0, 1), haut)

def verre():
    """Une pierre fondue par une explosion partie du milieu : vitrifiée, avec des veines éteintes."""
    b = lambda o, base, p, g: bruit(M, o, base, p, g)
    n1, n2, n3 = b(5, 5, .55, 91), b(5, 5, .55, 92), b(6, 12, .55, 93)
    # des coulées parties du milieu
    ang = A + (n1 - .5) * 1.1 + .12 * np.sin(R * .35)
    lr = np.log(R + 1.4)
    ray = np.stack([np.cos(ang), np.sin(ang)])
    coul = np.zeros((M, M))
    for k, (f, p) in enumerate(((9, 1.0), (21, .55), (47, .32), (101, .16))):
        r = np.random.default_rng(100 + k); tab = gaussian_filter(r.normal(0, 1, (64, f)), (2.2, .6), mode="wrap"); tab /= tab.std()
        coul += p * map_coordinates(tab, [(lr * 16 + (n2 - .5) * 6) % 64, (ang / (2 * np.pi) % 1) * f], order=3, mode="grid-wrap")
    coul = (coul - coul.min()) / (coul.max() - coul.min())
    # des cassures en éventail, plus serrées au milieu
    gx, gy = (n1 - .5) * .10, (n2 - .5) * .10
    ur, ua = lr / 3.4 * 1.1, ang / (2 * np.pi)
    pts = np.random.default_rng(97).uniform(0, 1, (170, 2))
    joint, num = cellules(pts, (ua + gx * .25) % 1, (ur + gy * .5) % 1)
    met = joint * (R + 1.4) * 2.6                                       # à peu près des mètres
    petit, _ = cellules(semis(26, .48, 98), U + gx * .3, V + gy * .3); petit *= L
    fondu = 1 - lisse(13.5, 22.5, R + (n3 - .5) * 9 + (n1 - .5) * 6)    # 1 : verre, 0 : roche brute au bord
    veine = np.exp(-(met / (.035 + .085 * lisse(.35, .8, n2))) ** 2) * lisse(.28, .5, n3 + .12)
    fine = np.exp(-(petit / .045) ** 2) * lisse(.52, .70, n1)
    bulles = np.zeros((M, M)); r = np.random.default_rng(99)
    for _ in range(900):
        t = r.uniform(.06, .34) * r.uniform(.4, 1); d, a = 6 + 15 * r.random() ** .7, r.uniform(0, 2 * np.pi)
        x, y = d * np.cos(a), d * np.sin(a); i0, i1 = int((y - t + L / 2) / PAS), int((y + t + L / 2) / PAS) + 1; j0, j1 = int((x - t + L / 2) / PAS), int((x + t + L / 2) / PAS) + 1
        q = np.hypot(XX[i0:i1, j0:j1] - x, YY[i0:i1, j0:j1] - y) / t
        bulles[i0:i1, j0:j1] = np.maximum(bulles[i0:i1, j0:j1], np.where(q < 1, .5 + .5 * np.cos(q * np.pi), 0) * t)
    creste = np.abs(2 * ((coul * 5.0) % 1) - 1)                          # des ondes de choc, à crêtes vives
    h = (.34 * coul + .055 * creste) * fondu + .10 * (1 - np.exp(-met / .12)) * (.3 + .7 * fondu) + .03 * (1 - np.exp(-petit / .05)) * lisse(.45, .7, n1) - .55 * bulles * fondu + .05 * n3 - .9 * np.exp(-(R / 2.6) ** 2) + .22 * np.exp(-((R - 3.6) / .8) ** 2)
    gx, gz = pentes(gaussian_filter(h, .55)); nx, nz = en_normale(gx * 1.1, gz * 1.1)
    r = np.random.default_rng(5); pen = r.normal(0, .035, (170, 2)); nx, nz = np.clip(nx + pen[num, 0], 0, 1), np.clip(nz + pen[num, 1], 0, 1)
    cendre = np.clip((gaussian_filter(h, 7) - h) * 9, 0, 1) * lisse(.3, .7, n2) + .55 * lisse(.60, .82, n3) * lisse(3, 9, R)
    ecrire("verre", fondu, np.clip(veine + .5 * fine, 0, 1), np.clip(cendre, 0, 1), np.random.default_rng(6).uniform(0, 1, 170)[num])
    ecrire("verre_relief", nx, nz, coul, n1)

def cendre():
    """Une pierre de cendre, en strates, rongée : elle s'effrite vers les trous."""
    b = lambda o, base, p, g: bruit(M, o, base, p, g)
    n1, n2, n3 = b(6, 4, .52, 111), b(6, 9, .55, 112), b(5, 24, .55, 113)
    relief = n1 * .75 + n2 * .25
    marches = relief * 13; bas = np.floor(marches); part = marches - bas
    doux = lisse(.0, .16, part)                                         # la contremarche, puis le plat
    etage = (bas + doux + .25 * part) / 13
    grains, num = cellules(semis(96, .48, 115), U + (n2 - .5) * .02, V + (n1 - .5) * .02); grains *= L       # des miettes de 50 cm
    joint, gros = cellules(semis(17, .47, 116), U + (n2 - .5) * .05, V + (n3 - .5) * .03); joint *= L
    fente = np.exp(-(joint / .05) ** 2) * lisse(.40, .62, n3 * .5 + n1 * .5)
    h = 1.5 * etage + .06 * n3 - .10 * fente + .02 * n2
    gx, gz = pentes(gaussian_filter(h, .8)); nx, nz = en_normale(gx, gz)
    contre = np.exp(-(part / .10) ** 2)
    ecrire("cendre", np.clip(grains / .30, 0, 1), np.random.default_rng(8).uniform(0, 1, 96 * 96)[num], np.clip(contre * .7 + fente, 0, 1), (bas * .37) % 1)
    ecrire("cendre_relief", nx, nz, n2, n3)

for nom in sys.argv[3:]: globals()[nom](); print(nom)
