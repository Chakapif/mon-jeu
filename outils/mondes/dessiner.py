"""Un monde vu de dessus : l'image de la grande carte du jeu, et le plan annoté pour choisir."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

POLICES = "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf"
HERBE = np.array([138, 134, 98.0])
SOUS_BOIS = np.array([84, 96, 62.0])
TERRE = np.array([172, 150, 114.0])
ROCHE = np.array([128, 127, 130.0])
NEIGE = np.array([226, 232, 240.0])
EAU_CLAIRE = np.array([84, 122, 134.0])
EAU_PROFONDE = np.array([34, 60, 78.0])
FEUILLES = {"Tree_Bare": (92, 84, 72), "Tree": (46, 62, 42), "Rock": (120, 118, 116)}


def dessiner_carte(f, cote=1024):
    """La carte peinte, sans texte : relief éclairé du nord-ouest, matières, eau, arbres."""
    k = (cote - 1) / (f.n - 1)
    def grand(a, ordre=1):
        return ndimage.zoom(a, k, order=ordre, grid_mode=False, mode="nearest")[:cote, :cote]
    h = grand(f.h, 3)
    teinte = np.stack([grand(f.teinte[..., i]) for i in range(3)], -1)
    image = HERBE * teinte
    # Un chemin de 2 m ne se verrait pas à cette échelle : deux fois sa largeur.
    chemins = np.clip(2.4 - ndimage.zoom(f.sentiers, f.n / len(f.sentiers), order=1), 0, 1)
    for masque, couleur in ((f.vegetation, SOUS_BOIS), (np.maximum(f.terre, chemins), TERRE), (f.roche, ROCHE), (f.neige, NEIGE)):
        m = np.clip(grand(masque), 0, 1)[..., None]
        image = image * (1 - m) + couleur * m
    pas = f.cote / (cote - 1)
    dz, dx = np.gradient(ndimage.gaussian_filter(h, 1.0), pas)
    n = np.stack([-dx, np.ones_like(h), -dz], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    lumiere = n @ (np.array([-0.55, 0.62, -0.56]) / np.linalg.norm([0.55, 0.62, 0.56]))
    creux = np.clip((h - ndimage.gaussian_filter(h, 14 / pas)) / 14, -1, 1)
    image *= np.clip(0.5 + 0.72 * lumiere + 0.18 * creux, 0.42, 1.35)[..., None]
    image *= (1 + 0.05 * np.random.default_rng(4).normal(size=h.shape))[..., None]
    fond = np.clip((f.eau - h) / 3.5, 0, 1)[..., None]
    eau = EAU_CLAIRE * (1 - fond) + EAU_PROFONDE * fond
    m = np.clip((f.eau - h) / 0.15 + 0.5, 0, 1)[..., None]
    image = image * (1 - m) + eau * m
    photo = Image.fromarray(np.uint8(np.clip(image, 0, 255)))
    calque = ImageDraw.Draw(photo, "RGBA")
    e = cote / f.cote
    if f.voie is not None:  # des traverses, puis le ballast
        rails = [((x - f.x0) * e, (z - f.z0) * e) for x, z, _ in f.voie]
        for i in range(0, len(rails) - 1, 2):
            (ax, az), (bx, bz) = rails[i], rails[i + 1]
            k = 2.3 * e / max(np.hypot(bx - ax, bz - az), 1e-6)
            calque.line([ax - (bz - az) * k, az + (bx - ax) * k, ax + (bz - az) * k, az - (bx - ax) * k], fill=(44, 36, 32), width=max(1, round(1.1 * e)))
        calque.line(rails + rails[:1], fill=(58, 50, 48), width=max(1, round(1.3 * e)))
    # Les arbres : une ombre au sud-est, puis la cime.
    for nom, x, z, _, taille in f.decor:
        r = (0.6 if nom.startswith("Tree_Bare") else 1.2 if nom.startswith("Tree") else 0.8) * taille * e
        px, pz = (x - f.x0) * e, (z - f.z0) * e
        calque.ellipse([px - r + 1.3 * e, pz - r + 1.3 * e, px + r + 1.3 * e, pz + r + 1.3 * e], fill=(16, 18, 16, 90))
        couleur = next(c for debut, c in FEUILLES.items() if nom.startswith(debut))
        v = int(14 * np.sin(x * 12.9 + z * 78.2))
        calque.ellipse([px - r, pz - r, px + r, pz + r], fill=tuple(c + v for c in couleur) + (235,))
    return photo


GENRES = {
    "groupe": ((236, 214, 150), "existe ou s'essaie déjà"), "lieu": ((236, 214, 150), None), "repere": ((236, 214, 150), None),
    "portail": ((196, 150, 255), "portail d'un monde mythique"), "recolte": ((150, 214, 150), "lieu de récolte"),
    "gare": ((120, 206, 236), "arrêt du train"), "camp": ((235, 110, 90), "groupe d'ennemis"), "vide": ((225, 225, 225), "place gardée libre"), "depart": ((255, 232, 90), "départ"),
}


def _texte(d, xy, texte, police, couleur, ancre="mm"):
    d.text(xy, texte, font=police, fill=couleur, anchor=ancre, stroke_width=3, stroke_fill=(18, 18, 20))


def dessiner_plan(f, sortie, cadre=None, cote=2000):
    """Le plan annoté. [cadre] : x1, z1, x2, z2 à montrer (tout, sinon)."""
    x1, z1, x2, z2 = cadre or (f.x0, f.z0, f.x0 + f.cote, f.z0 + f.cote)
    grande = 2048
    e0 = grande / f.cote
    carte = dessiner_carte(f, grande).crop([round((x1 - f.x0) * e0), round((z1 - f.z0) * e0), round((x2 - f.x0) * e0), round((z2 - f.z0) * e0)])
    e = cote / max(x2 - x1, z2 - z1)
    carte = carte.resize([round((x2 - x1) * e), round((z2 - z1) * e)], Image.LANCZOS)
    marge = 640
    page = Image.new("RGB", (carte.width + marge, carte.height), (24, 25, 28))
    page.paste(carte, (0, 0))
    d = ImageDraw.Draw(page, "RGBA")
    p = {n: ImageFont.truetype(POLICES % g, t) for n, (g, t) in {
        "region": ("-Bold", 34), "nom": ("-Bold", 20), "titre": ("-Bold", 40), "texte": ("", 24), "petit": ("", 20)}.items()}
    def ici(x, z):
        return (x - x1) * e, (z - z1) * e
    for r in f.recette.get("regions", []):
        if r.get("nom"):
            x, y = ici(*r.get("etiquette", [r["x"], r["z"]]))
            _texte(d, (x, y), r["nom"].upper(), p["region"], (255, 255, 255, 235))
    for groupe in f.ennemis:
        x, y = ici(*groupe)
        d.ellipse([x - 9, y - 9, x + 9, y + 9], fill=GENRES["camp"][0], outline=(40, 10, 10), width=2)
    liste = []
    for l in f.lieux:
        if l["genre"] == "vide":
            x, y = ici(l["x"], l["z"])
            r = l["rayon_m"] * e
            for a in range(0, 360, 20):
                d.arc([x - r, y - r, x + r, y + r], a, a + 11, fill=(235, 235, 235, 200), width=3)
            continue
        if l.get("discret"):
            continue
        couleur = GENRES[l["genre"]][0]
        x, y = ici(l["x"], l["z"])
        if l["genre"] == "depart":
            branches = [(x + r * np.sin(a), y - r * np.cos(a)) for a, r in zip(np.arange(10) * np.pi / 5, [26, 11] * 5)]
            d.polygon(branches, fill=couleur, outline=(20, 20, 20))
            continue
        if l.get("rayon_m") and l["genre"] != "groupe" or l.get("rayon_m", 0) > 8:
            r = l["rayon_m"] * e
            d.ellipse([x - r, y - r, x + r, y + r], outline=couleur + (150,), width=2)
        feu = l["id"].startswith("feu_")
        if not feu:
            liste.append((l["nom"], couleur))
        n = "" if feu else str(len(liste))
        r = 8 if feu else 17
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 150, 60) if feu else (22, 22, 26), outline=couleur, width=3)
        if l["genre"] == "gare":
            d.rectangle([x - r, y - r, x + r, y + r], fill=(22, 22, 26), outline=couleur, width=3)
        if n:
            d.text((x, y), n, font=p["nom"], fill=couleur, anchor="mm")
    dep = next((l for l in f.lieux if l["genre"] == "depart"), None)
    if dep:
        x, y = ici(dep["x"], dep["z"])
        for s in (10, 20, 30):
            r = s * 10 * e
            for a in range(0, 360, 6):
                d.arc([x - r, y - r, x + r, y + r], a, a + 2.5, fill=(255, 232, 90, 170), width=3)
            if y - r > 20:
                _texte(d, (x, y - r), "%d s" % s, p["petit"], (255, 232, 90))
    d.line([(90, carte.height - 40), (90 + 100 * e, carte.height - 40)], fill=(255, 255, 255), width=5)
    _texte(d, (90 + 50 * e, carte.height - 62), "100 m = 10 s de course", p["petit"], (255, 255, 255))
    _texte(d, (40, 40), "N", p["region"], (255, 255, 255))
    d.polygon([(40, 62), (32, 84), (48, 84)], fill=(255, 255, 255))
    x, y = carte.width + 34, 34
    d.text((x, y), f.recette.get("titre", f.nom), font=p["titre"], fill=(255, 255, 255))
    y += 62
    for phrase in f.recette.get("resume", []):
        d.text((x, y), phrase, font=p["petit"], fill=(200, 202, 208))
        y += 29
    y += 14
    pas = min(33, (carte.height - y - 230) / max(len(liste), 1))
    for i, (nom, couleur) in enumerate(liste):
        d.text((x + 26, y), str(i + 1), font=p["nom"], fill=couleur, anchor="ra")
        d.text((x + 40, y), nom[:48], font=p["petit"], fill=(228, 228, 230))
        y += pas
    y = carte.height - 216
    for texte, couleur in [(t, c) for c, t in GENRES.values() if t] + [("feu d'alarme", (255, 150, 60))]:
        d.ellipse([x + 4, y + 4, x + 20, y + 20], outline=couleur, width=4)
        d.text((x + 34, y), texte, font=p["petit"], fill=couleur)
        y += 27
    page.save(sortie, quality=88)
