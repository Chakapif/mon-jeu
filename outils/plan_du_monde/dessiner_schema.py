#!/usr/bin/env python3
"""Dessine le schéma du monde à partir de monde.geojson.

  python3 outils/plan_du_monde/dessiner_schema.py [dossier du plan] [largeur du PNG]

Écrit schema.svg et schema.png. Il faut Pillow, et librsvg pour le PNG (paquet librsvg2-2).
"""
import base64
import ctypes
import ctypes.util
import json
import math
import pathlib
import random
import sys
import textwrap
from xml.sax.saxutils import escape

from PIL import Image, ImageDraw

ICI = pathlib.Path(__file__).resolve().parent
PLAN = ICI.parents[1] / "carnet-du-monde/02-carte/plan"
M, ECH = 40, 0.25             # marge, et pixels par mètre
CARTE = 8192 * ECH
LARGE, BAS = CARTE + 2 * M, 462
HAUT = CARTE + 2 * M + BAS

APPARENCE = json.loads((ICI / "apparence.json").read_text(encoding="utf-8"))  # la page s'en sert aussi
GRIS, MER, EAU, ENCRE = (APPARENCE["fonds"][k] for k in ("gris", "mer", "eau", "encre"))
MATIERES, CHEMINS = APPARENCE["matieres"], APPARENCE["chemins"]

def tirets(p, dessin):
    """Pointillé si c'est proposé ; trait plein si c'est décidé, place comprise."""
    return "" if p["etat"] == "decide" and p.get("etat_place") != "propose" else f' stroke-dasharray="{dessin}"'


def px(c):
    return M + (c[0] + 4096) * ECH, M + (4096 - c[1]) * ECH


def trace(anneaux, ferme=True):
    return "".join("M" + "L".join("%.1f %.1f" % px(c) for c in a) + ("Z" if ferme else "") for a in anneaux)


def longueur(l):
    return sum(math.dist(a, b) for a, b in zip(l, l[1:]))


def ruban(l, largeurs):
    """Le contour d'un fleuve, dont la largeur change de la source à la mer."""
    total, s, gauche, droite = longueur(l) or 1, 0, [], []
    for i, p in enumerate(l):
        a, b = l[max(0, i - 1)], l[min(len(l) - 1, i + 1)]
        n = math.dist(a, b) or 1
        t = s / total * (len(largeurs) - 1)
        k = min(int(t), len(largeurs) - 2)
        w = max(largeurs[k] + (largeurs[k + 1] - largeurs[k]) * (t - k), 10) / 2
        dx, dy = -(b[1] - a[1]) / n * w, (b[0] - a[0]) / n * w
        gauche.append((p[0] + dx, p[1] + dy))
        droite.append((p[0] - dx, p[1] - dy))
        s += math.dist(p, l[i + 1]) if i + 1 < len(l) else 0
    return gauche + droite[::-1]


def limites(regions):
    """Sépare la côte (un seul voisin) des frontières (deux régions qui partagent les mêmes points)."""
    vues = {}
    for o in regions:
        a = [tuple(c) for c in o["geometry"]["coordinates"][0]]
        for p, q in zip(a, a[1:]):
            vues[frozenset((p, q))] = vues.get(frozenset((p, q)), 0) + 1
    cotes, frontieres, faits = [], [], set()
    for o in regions:
        a = [tuple(c) for c in o["geometry"]["coordinates"][0]]
        avant = None
        for p, q in zip(a, a[1:]):
            e = frozenset((p, q))
            genre = None if e in faits else (cotes if vues[e] == 1 else frontieres)
            faits.add(e)
            if genre is not None and genre is avant:
                genre[-1].append(q)
            elif genre is not None:
                genre.append([p, q])
            avant = genre
    return cotes, frontieres


def compter(objets, n=2048):
    """La part du carré : décidée, proposée (mer comprise), grise. Un lieu dont la place n'est pas choisie est « proposé »."""
    e = n / 8192
    im = Image.new("L", (n, n), 2)  # la mer
    d = ImageDraw.Draw(im)
    pts = lambda a: [((c[0] + 4096) * e, (4096 - c[1]) * e) for c in a]
    for o in objets:
        p, g = o["properties"], o["geometry"]
        if p["couche"] == "regions":
            d.polygon(pts(g["coordinates"][0]), fill=0)
    for o in objets:
        p, g = o["properties"], o["geometry"]
        if p["couche"] in ("cadre", "regions", "chemins", "notes", "sous-terre", "sans-region"):
            continue
        v = 3 if p["etat"] == "decide" and p.get("etat_place", "decide") == "decide" else 1
        if g["type"] == "Polygon" and p.get("matiere") != "ilot":
            m = Image.new("L", (n, n), 0)
            dm = ImageDraw.Draw(m)
            for k, a in enumerate(g["coordinates"]):
                dm.polygon(pts(a), fill=0 if k else 255)
            im.paste(v, mask=m)
        elif p.get("matiere") in ("fleuve", "ruisseau"):
            d.polygon(pts(ruban(g["coordinates"], p["largeurs"])), fill=v)
        elif p.get("contour"):
            d.polygon(pts([(g["coordinates"][0] + u, g["coordinates"][1] + w) for u, w in p["contour"]]), fill=v)
        elif g["type"] == "Point" and p.get("taille") and p["id"] != "ville-arvance":
            (x, y), t = pts([g["coordinates"]])[0], p["taille"] * e / 2
            d.rectangle((x - t, y - t, x + t, y + t), fill=v)
    h = im.histogram()
    return {"decide": h[3] / n / n, "terre_proposee": h[1] / n / n, "mer": h[2] / n / n, "gris": h[0] / n / n}


def arbres(anneaux, matiere, hasard):
    """Des petits signes d'arbres, semés dans la zone."""
    pts = [px(c) for c in anneaux[0]]
    x0, y0, x1, y1 = min(p[0] for p in pts), min(p[1] for p in pts), max(p[0] for p in pts), max(p[1] for p in pts)
    m = Image.new("1", (int(x1 - x0) + 2, int(y1 - y0) + 2))
    d = ImageDraw.Draw(m)
    for k, a in enumerate(anneaux):
        d.polygon([(x - x0, y - y0) for x, y in map(px, a)], fill=0 if k else 1)
    sortie, pas = [], 15
    for j in range(int((y1 - y0) / pas) + 1):
        for i in range(int((x1 - x0) / pas) + 1):
            x, y = (i + 0.5 * (j % 2)) * pas + hasard.uniform(-4, 4), j * pas + hasard.uniform(-4, 4)
            if all(0 <= x + u < m.width and 0 <= y + v < m.height and m.getpixel((int(x + u), int(y + v)))
                   for u, v in ((-4, 0), (4, 0), (0, -6), (0, 3))):
                sortie.append(f'<use href="#a-{matiere}" x="{x:.0f}" y="{y:.0f}"/>')
    return f'<g transform="translate({x0:.0f} {y0:.0f})">' + "".join(sortie) + "</g>"


def texte(x, y, t, taille, gras=400, couleur=ENCRE, ancre="middle", halo=None, plus=""):
    h = f' stroke="{halo}" stroke-width="{max(3.5, taille / 6):.1f}" stroke-linejoin="round" paint-order="stroke"' if halo else ""
    return f'<text x="{x:.0f}" y="{y:.0f}" font-size="{taille}" font-weight="{gras}" fill="{couleur}" text-anchor="{ancre}"{h}{plus}>{escape(t)}</text>'


def dessiner(plan):
    objets = json.loads((plan / "monde.geojson").read_text(encoding="utf-8"))["features"]
    par = lambda couche: [o for o in objets if o["properties"]["couche"] == couche]
    s, hasard = [], random.Random(5)
    a = s.append
    a(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {LARGE:.0f} {HAUT:.0f}" width="{LARGE:.0f}" height="{HAUT:.0f}" font-family="Lato, \'DejaVu Sans\', sans-serif">')
    a("<title>Le plan du monde de l'alpha : gris là où rien n'est défini, en couleur ce qui est proposé</title>")
    signes = "".join(f'<g id="{k}">{v}</g>' for k, v in APPARENCE["signes"].items())
    a(f'<defs>{signes}'
      f'<clipPath id="cadre"><rect x="{M}" y="{M}" width="{CARTE}" height="{CARTE}"/></clipPath></defs>')
    a(f'<rect width="{LARGE:.0f}" height="{HAUT:.0f}" fill="#f6f4ef"/><g clip-path="url(#cadre)">')
    a(f'<rect x="{M}" y="{M}" width="{CARTE}" height="{CARTE}" fill="{MER}"/>')
    cotes, frontieres = limites(par("regions"))
    terre = "".join(trace(o["geometry"]["coordinates"]) for o in par("regions"))
    a(f'<clipPath id="terre"><path d="{terre}"/></clipPath>')
    for o in par("regions"):
        a(f'<path d="{trace(o["geometry"]["coordinates"])}" fill="{GRIS}" stroke="{GRIS}" stroke-width="1"/>')
    for o in par("paysages") + par("forets"):
        g, m = o["geometry"]["coordinates"], o["properties"].get("matiere")
        f, c, _ = MATIERES.get(m, MATIERES["autre"])
        a(f'<path d="{trace(g)}" fill="{f}" fill-rule="evenodd" stroke="{c}" stroke-width="2.2"{tirets(o["properties"], "7 5")}/>')
        if m in ("foret", "foret-morte", "bambous"):
            a(arbres(g, m, hasard))
    if (plan / "relief.png").exists():
        b = base64.b64encode((plan / "relief.png").read_bytes()).decode()
        a(f'<image x="{M}" y="{M}" width="{CARTE}" height="{CARTE}" href="data:image/png;base64,{b}"/>')
    for o in par("relief"):
        if o["geometry"]["type"] == "Polygon":
            a(f'<path d="{trace(o["geometry"]["coordinates"])}" fill="{MATIERES["montagne"][0] if o["id"].startswith("perso-") else "none"}" stroke="#5d5145" stroke-width="1.8"{tirets(o["properties"], "6 5")}/>')
    a(f'<path d="{trace(frontieres, False)}" fill="none" stroke="#fff" stroke-opacity=".55" stroke-width="7"/>')
    a(f'<path d="{trace(frontieres, False)}" fill="none" stroke="#3a3632" stroke-width="3.2" stroke-dasharray="14 9"/>')
    for o in par("eau"):
        g, p = o["geometry"], o["properties"]
        if p["matiere"] == "ruisseau":
            a(f'<path d="{trace([g["coordinates"]], False)}" fill="none" stroke="{EAU}" stroke-width="1.8" stroke-dasharray="9 3"/>')
    a('<g clip-path="url(#terre)">')
    for passe in (0, 1):
        for o in par("eau"):
            g, p = o["geometry"], o["properties"]
            if p["matiere"] == "ruisseau":
                continue
            d = trace(g["coordinates"] if g["type"] == "Polygon" else [ruban(g["coordinates"], p["largeurs"])])
            a(f'<path d="{d}" fill="none" stroke="#24566f" stroke-width="3.4" stroke-dasharray="8 5"/>' if not passe else f'<path d="{d}" fill="{EAU}"/>')
    a("</g>")
    a(f'<path d="{trace(cotes, False)}" fill="none" stroke="#24566f" stroke-width="2.6" stroke-dasharray="9 5"/>')
    for o in par("chemins"):
        c, w, t = CHEMINS[o["properties"]["matiere"]]
        d = trace([o["geometry"]["coordinates"]], False)
        if o["properties"]["matiere"] in ("caravane", "chemin"):
            a(f'<path d="{d}" fill="none" stroke="#fffaf0" stroke-opacity=".75" stroke-width="{w + 3.5}"/>')
        a(f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{w}"{tirets(o["properties"], t)} stroke-linecap="{"round" if w < 3.2 else "butt"}"/>')

    noms, pris = [], []
    for o in par("lieux"):  # la place de chaque signe, pour qu'aucun nom ne le cache
        (x, y), t = px(o["geometry"]["coordinates"]), max(26, o["properties"].get("taille", 0) * ECH if "ville" in o["properties"]["genre"] else 0) / 2
        pris.append((x - t, y - t, x + t, y + t))

    def nommer(x, y, t, taille, ecart, ordre, **style):
        """Écrit un nom du premier côté libre : à droite, à gauche, au-dessus ou en dessous."""
        l = len(t) * taille * 0.53
        cotes = {"droite": (x + ecart, y + taille * .34, "start", x + ecart), "gauche": (x - ecart, y + taille * .34, "end", x - ecart - l),
                 "haut": (x, y - ecart, "middle", x - l / 2), "bas": (x, y + ecart + taille * .75, "middle", x - l / 2)}

        def gene(c):
            _, ty, _, gauche = cotes[c]
            b = (gauche, ty - taille * .8, gauche + l, ty + taille * .22)
            hors = max(0, M + 8 - b[0]) + max(0, b[2] - M - CARTE + 8)
            return hors * 1000 + sum(max(0, min(b[2], q[2]) - max(b[0], q[0])) * max(0, min(b[3], q[3]) - max(b[1], q[1])) for q in pris), b
        c = min(ordre, key=lambda c: gene(c)[0])
        pris.append(gene(c)[1])
        tx, ty, ancre, _ = cotes[c]
        noms.append(texte(tx, ty, t, taille, ancre=ancre, halo="#fffaf0", **style))
    LARGES, HAUTS = ("droite", "gauche", "haut", "bas"), ("haut", "bas", "droite", "gauche")
    for o in sorted(par("lieux"), key=lambda o: ("ville", "village").index(o["properties"]["genre"]) if o["properties"]["genre"] in ("ville", "village") else 2):
        p, (x, y) = o["properties"], px(o["geometry"]["coordinates"])
        g = p.get("genre")
        if g == "hameau":
            a(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="4.2" fill="#fffaf0" stroke="{ENCRE}" stroke-width="1.6" stroke-dasharray="2.4 1.8"/>')
        elif g == "village":
            a(f'<rect x="{x - 12:.0f}" y="{y - 12:.0f}" width="24" height="24" rx="3" fill="#f3d9a4" stroke="{ENCRE}" stroke-width="2.2"{tirets(p, "5 3")}/>')
            if p.get("peuple"):
                nommer(x, y, p["peuple"], 25, 20, HAUTS, gras=600, couleur="#5d2a16", plus=' font-style="italic"')
        elif g == "ville":
            t = p["taille"] * ECH
            centre = p["id"] == "ville-arvance"
            a(f'<rect x="{x - t / 2:.0f}" y="{y - t / 2:.0f}" width="{t:.0f}" height="{t:.0f}" rx="{t / 7:.0f}" fill="{"#b9b8b4" if centre else "#e2a184"}" stroke="#7a2f22" stroke-width="5"/>')
            if centre:
                noms.append(texte(x, y + 9, "à définir", 29, 400, "#4a4744", plus=' font-style="italic"'))
            nommer(x, y, p["nom"], 46 if centre else 40, t / 2 + 12, HAUTS, gras=900)
        elif g == "ville-cachee":
            a(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{p["taille"] * ECH / 2:.0f}" fill="#7fa9c0" stroke="#1f4a63" stroke-width="3" stroke-dasharray="8 6"/>')
            noms.append(texte(x, y + 7, p["nom"], 28, 700, "#173a4e"))
            noms.append(texte(x, y + 78, "au fond de la mer", 21, 400, "#173a4e", plus=' font-style="italic"'))
        elif g == "ile-pirate":
            q = o["geometry"]["coordinates"]
            a(f'<path d="{trace([[(q[0] + u, q[1] + v) for u, v in p["contour"]]])}" fill="#dcc592" stroke="#6b4f1d" stroke-width="2.4"{tirets(p, "6 4")}/>')
            a(f'<use href="#pavillon" x="{x:.0f}" y="{y:.0f}"/>')
            if p["taille"] > 300:
                nommer(x, y, p["nom"], 23, p["taille"] * ECH / 2 + 8, HAUTS, gras=700, plus=' font-style="italic"')
        elif g == "tombes":
            a(f'<use href="#tombes" x="{x:.0f}" y="{y:.0f}"/>')
            nommer(x, y, p["nom"], 23, 18, LARGES, gras=600, plus=' font-style="italic"')
        elif g == "sommet":
            a(f'<path d="M{x:.0f} {y - 12:.0f}l12 20h-24z" fill="#fffaf0" stroke="{ENCRE}" stroke-width="2.2" stroke-dasharray="5 3"/>')
        elif g == "port":
            a(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="8" fill="#2f5f7f" stroke="#fff" stroke-width="2.4"/>')
        else:
            a(f'<path d="M{x:.0f} {y - 11:.0f}l11 11l-11 11l-11 -11z" fill="#fffaf0" stroke="{ENCRE}" stroke-width="2.4"{tirets(p, "5 3")}/>')
            nommer(x, y, p["nom"], 23, 18, LARGES, gras=600, plus=' font-style="italic"')
    for o in par("sous-terre") + par("sans-region"):  # ici, un signe par endroit ; les salles et les galeries se voient sur la page
        g = o["properties"].get("genre")
        if o["properties"].get("principale") or g in ("salle-abandonnee", "ermites", "elfes", "trolls"):
            x, y = px(o["geometry"]["coordinates"])
            a(f'<use href="#{g}" x="{x:.0f}" y="{y:.0f}"/>')
    s += noms
    for o in par("notes"):
        (x, y), lignes = px(o["geometry"]["coordinates"]), textwrap.wrap(o["properties"].get("note", ""), 26)[:6]
        if lignes:
            l = max(map(len, lignes)) * 12 + 20
            a(f'<rect x="{x:.0f}" y="{y:.0f}" width="{l}" height="{len(lignes) * 27 + 14}" rx="6" fill="#fff6bf" stroke="#c9b45a" stroke-width="2"/>')
            s += [texte(x + 10, y + 28 + k * 27, t, 22, ancre="start") for k, t in enumerate(lignes)]
    a("</g>")
    a(f'<rect x="{M}" y="{M}" width="{CARTE}" height="{CARTE}" fill="none" stroke="{ENCRE}" stroke-width="5"/>')
    x, y = M + 72, M + 118
    a(f'<path d="M{x} {y - 62}l19 62l-19 -15l-19 15z" fill="{ENCRE}"/>' + texte(x, y + 32, "N", 30, 900))

    # La légende.
    haut, pc = CARTE + 2 * M + 6, compter(objets)
    pour_cent = lambda v: ("%.1f" % (100 * v) if 0 < v < 0.1 else "%.0f" % (100 * v)).replace(".", ",") + " %"
    a(texte(M, haut + 38, "Le plan du monde", 42, 900, ancre="start"))
    a(texte(M, haut + 72, "À corriger ensemble", 24, 400, "#5b5752", "start"))
    x, y, l = M, haut + 122, 2000 * ECH
    for k in range(4):
        a(f'<rect x="{x + k * l / 4:.0f}" y="{y}" width="{l / 4:.0f}" height="13" fill="{ENCRE if k % 2 == 0 else "#fff"}" stroke="{ENCRE}" stroke-width="2"/>')
    for k, t in enumerate(["0", "500 m", "1 km", "1,5 km", "2 km"]):
        a(texte(x + k * l / 4, y - 10, t, 21, ancre="start" if k == 0 else "middle"))
    for k, t in enumerate(["", "50 s", "1 min 40 s", "2 min 30 s", "3 min 20 s de course"]):
        a(texte(x + k * l / 4 + (55 if k == 4 else 0), y + 38, t, 21, couleur="#7a2f22"))
    y = haut + 220
    a(texte(M, y, "Où on en est, sur tout le carré", 24, 700, ancre="start"))
    parts = [(pc["decide"], "#7a2f22"), (pc["terre_proposee"], "#8fa86a"), (pc["mer"], MER), (pc["gris"], GRIS)]
    x = M
    for v, c in parts:
        a(f'<rect x="{x:.1f}" y="{y + 14}" width="{v * 640:.1f}" height="30" fill="{c}"/>')
        x += v * 640
    a(f'<rect x="{M}" y="{y + 14}" width="640" height="30" fill="none" stroke="{ENCRE}" stroke-width="2"/>')
    a(texte(M, y + 74, f'Place décidée : {pour_cent(pc["decide"])}   ·   Gris, rien de défini : {pour_cent(pc["gris"])}', 23, 700, ancre="start"))
    a(texte(M, y + 104, f'Proposé : {pour_cent(pc["terre_proposee"])} sur terre, et la mer {pour_cent(pc["mer"])}', 23, ancre="start"))

    x0, y0 = 760, haut + 34
    a(f'<path d="M{x0} {y0 - 8}h64" stroke="{ENCRE}" stroke-width="5"/>' + texte(x0 + 78, y0, "trait plein : décidé (le carré, sept villes)", 24, ancre="start"))
    a(f'<path d="M{x0} {y0 + 30}h64" stroke="{ENCRE}" stroke-width="4" stroke-dasharray="12 8"/>' + texte(x0 + 78, y0 + 38, "pointillé : proposé (la place des villes et des îles aussi)", 24, ancre="start"))
    a(f'<rect x="{x0}" y="{y0 + 56}" width="64" height="26" fill="{GRIS}" stroke="#8d8a84"/>' + texte(x0 + 78, y0 + 77, "gris : rien n'est encore défini", 24, ancre="start"))
    y = y0 + 122
    for k, (m, t) in enumerate([("caravane", "route des caravanes"), ("chemin", "grand chemin"), ("mer", "route de mer"), ("fantome", "navire fantôme")]):
        c, w, motif = CHEMINS[m]
        a(f'<path d="M{x0} {y + k * 36 - 8}h64" stroke="{c}" stroke-width="{w + 1}" stroke-dasharray="{motif}" stroke-linecap="{"round" if w < 3.2 else "butt"}"/>' + texte(x0 + 78, y + k * 36, t, 24, ancre="start"))
    x1 = x0 + 370
    a(f'<rect x="{x1 + 6}" y="{y - 22}" width="24" height="24" rx="3" fill="#f3d9a4" stroke="{ENCRE}" stroke-width="2.2" stroke-dasharray="5 3"/>' + texte(x1 + 46, y, "24 villages", 24, ancre="start"))
    a(f'<circle cx="{x1 + 18}" cy="{y + 28}" r="5" fill="#fffaf0" stroke="{ENCRE}" stroke-width="1.8"/>' + texte(x1 + 46, y + 36, "53 hameaux et fermes", 24, ancre="start"))
    a(f'<circle cx="{x1 + 18}" cy="{y + 64}" r="8" fill="#2f5f7f" stroke="#fff" stroke-width="2"/>' + texte(x1 + 46, y + 72, "port", 24, ancre="start"))
    a(f'<path d="M{x1 + 18} {y + 89}l11 11l-11 11l-11 -11z" fill="#fffaf0" stroke="{ENCRE}" stroke-width="2.4"/>' + texte(x1 + 46, y + 108, "autre lieu", 24, ancre="start"))
    a(f'<path d="M{x1 + 18} {y + 124}l12 20h-24z" fill="#fffaf0" stroke="{ENCRE}" stroke-width="2.2"/>' + texte(x1 + 46, y + 144, "sommet à gravir", 24, ancre="start"))
    a(f'<use href="#pavillon" x="{x0 + 32}" y="{y + 138}"/>' + texte(x0 + 78, y + 144, "île pirate", 24, ancre="start"))
    a(f'<use href="#porte" x="{x0 + 32}" y="{y + 180}"/>' + texte(x0 + 78, y + 186, "porte des nains", 24, ancre="start"))
    a(f'<use href="#elfes" x="{x0 + 32}" y="{y + 210}"/>' + texte(x0 + 78, y + 218, "elfes", 24, ancre="start"))
    a(f'<use href="#trolls" x="{x0 + 200}" y="{y + 210}"/>' + texte(x0 + 226, y + 218, "trolls", 24, ancre="start"))
    for k, (g, t) in enumerate([("salle-abandonnee", "salle abandonnée"), ("ermites", "ermites"), ("tombes", "tombes de géants")]):
        a(f'<use href="#{g}" x="{x1 + 18}" y="{y + 174 + k * 36}"/>' + texte(x1 + 46, y + 180 + k * 36, t, 24, ancre="start"))
    x2 = 1450
    vues = {o["properties"].get("matiere") for o in objets}
    cles = [m for m in ("montagne", "foret", "foret-morte", "bambous", "marais", "glace", "cerisiers", "herbes-rouges", "canyon", "clairiere", "laves", "rizieres", "roseaux", "vergers") if m in vues]
    for k, m in enumerate(cles):
        x, y = x2 + (k // 7) * 330, y0 + (k % 7) * 42
        f, c, t = MATIERES[m]
        a(f'<rect x="{x}" y="{y - 22}" width="44" height="28" fill="{f}" stroke="{c}" stroke-width="2.2" stroke-dasharray="7 5"/>' + texte(x + 58, y, t, 24, ancre="start"))
    a("</svg>")
    return "\n".join(s), pc


def en_png(svg, png, largeur):
    """Transforme le SVG en image, avec librsvg."""
    charger = lambda n: ctypes.CDLL(ctypes.util.find_library(n))
    rsvg, cairo, gobject = charger("rsvg-2"), charger("cairo"), charger("gobject-2.0")
    for f in (rsvg.rsvg_handle_new_from_file, cairo.cairo_image_surface_create, cairo.cairo_create):
        f.restype = ctypes.c_void_p

    class Rect(ctypes.Structure):
        _fields_ = [(n, ctypes.c_double) for n in ("x", "y", "l", "h")]
    hauteur = round(largeur * HAUT / LARGE)
    dessin = ctypes.c_void_p(rsvg.rsvg_handle_new_from_file(str(svg).encode(), None))
    if not dessin:
        raise SystemExit(f"{svg} : dessin illisible")
    surface = ctypes.c_void_p(cairo.cairo_image_surface_create(0, largeur, hauteur))
    pinceau = ctypes.c_void_p(cairo.cairo_create(surface))
    cadre = Rect(0, 0, largeur, hauteur)
    if not rsvg.rsvg_handle_render_document(dessin, pinceau, ctypes.byref(cadre), None):
        raise SystemExit("le dessin n'a pas pu être transformé en image")
    cairo.cairo_surface_write_to_png(surface, str(png).encode())
    cairo.cairo_destroy(pinceau)
    cairo.cairo_surface_destroy(surface)
    gobject.g_object_unref(dessin)


if __name__ == "__main__":
    plan = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else PLAN
    svg, pc = dessiner(plan)
    (plan / "schema.svg").write_text(svg + "\n", encoding="utf-8")
    en_png(plan / "schema.svg", plan / "schema.png", int(sys.argv[2]) if len(sys.argv) > 2 else 2128)
    print({k: round(100 * v, 1) for k, v in pc.items()})
