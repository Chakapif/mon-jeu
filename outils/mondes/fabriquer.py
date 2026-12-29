#!/usr/bin/env python3
"""Fabrique les images d'un monde d'après relief.json et lieux.json.

    python3 outils/mondes/fabriquer.py nord              relief.exr, matieres.png, teintes.png, carte.webp, decor.json
    python3 outils/mondes/fabriquer.py nord --plan x.jpg  en plus, le plan annoté, vu de dessus

Même recette, même résultat, au bit près. Il est inutile à qui apporte ses propres hauteurs.
Mode d'emploi des formes : outils/mondes/README.md
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

from images import ecrire_matieres, ecrire_relief

RACINE = Path(__file__).resolve().parents[2]
DONNEES = RACINE / "scripts/bdd/data/mondes"
IMAGES = RACINE / "assets/mondes"


GUE = 0.35  # m d'eau sur un gué


def fondu(x):
    """0 en dessous de 0, 1 au-dessus de 1, sans cassure entre les deux."""
    x = np.clip(x, 0.0, 1.0)
    return x * x * x * (x * (x * 6 - 15) + 10)


def courbe(points, pas=3.0):
    """Une ligne souple qui passe par tous les points (x, z, puis d'autres nombres)."""
    p = np.array(points, float)
    if len(p) < 3:
        n = max(2, int(np.hypot(*(p[-1] - p[0])[:2]) / pas))
        return p[0] + (p[-1] - p[0]) * np.linspace(0, 1, n)[:, None]
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    morceaux = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        n = max(2, int(np.hypot(*(c - b)[:2]) / pas))
        t = np.linspace(0, 1, n, endpoint=False)[:, None]
        morceaux.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    return np.vstack(morceaux + [p[-2:-1]])


PIERRES = ["Rock_1_A", "Rock_2_A", "Rock_3_A"]


class Fabrique:
    def __init__(self, nom):
        self.nom = nom
        self.monde = json.loads((DONNEES / nom / "monde.json").read_text())
        self.recette = json.loads((DONNEES / nom / "relief.json").read_text())
        self.lieux = json.loads((DONNEES / nom / "lieux.json").read_text())
        postes = DONNEES / nom / "postes_ennemis.json"
        groupes = {}
        for p in json.loads(postes.read_text()) if postes.exists() else []:
            groupes.setdefault(p["groupe"], []).append((p["x"], p["z"]))
        self.ennemis = [tuple(np.mean(g, axis=0)) for g in groupes.values()]
        t = self.monde["terrain"]
        self.pas, self.cote = float(t["pas_m"]), float(t["cote_m"])
        self.n = round(self.cote / self.pas) + 1
        cx, cz = t["centre"]
        self.x0, self.z0 = cx - self.cote / 2, cz - self.cote / 2
        self.X, self.Z = np.meshgrid(self.x0 + np.arange(self.n) * self.pas, self.z0 + np.arange(self.n) * self.pas)
        self.eau = t.get("niveau_eau", -0.6)
        self.graine = self.recette.get("graine", 1)
        self.terre = np.zeros_like(self.X)
        self.lits = np.full_like(self.X, 1e9)  # distance à l'eau douce
        self.routes = np.full_like(self.X, 1e9)
        self.sentiers = np.full((min(2048, int(self.cote * 2)),) * 2, 4.0)  # chemins.png : un point tous les 50 cm
        self.voie, self.lignes = None, []
        self.niveaux = {}  # lieux plats : leur hauteur

    # --- Matériel de dessin
    def bruit(self, taille, graine, dx=0.0, dz=0.0):
        """Bruit de Perlin, de -1 à 1 environ ; [taille] : la largeur d'une bosse, en mètres."""
        u = (self.X - self.x0 + dx) / taille + 64
        v = (self.Z - self.z0 + dz) / taille + 64
        i, j = np.floor(u).astype(int), np.floor(v).astype(int)
        fu, fv = u - i, v - j
        angles = np.random.default_rng(self.graine * 1000 + graine).uniform(0, 2 * np.pi, (256, 256))
        def coin(a, b):
            t = angles[(j + b) & 255, (i + a) & 255]
            return np.cos(t) * (fu - a) + np.sin(t) * (fv - b)
        su, sv = fondu(fu), fondu(fv)
        haut = coin(0, 0) * (1 - su) + coin(1, 0) * su
        bas = coin(0, 1) * (1 - su) + coin(1, 1) * su
        return (haut * (1 - sv) + bas * sv) * 1.5

    def usure(self, taille, octaves, graine, cretes=False):
        """Relief usé par l'eau : les pentes déjà raides reçoivent moins de détail. De -1 à 1."""
        total = np.zeros_like(self.X)
        gx, gz = np.zeros_like(self.X), np.zeros_like(self.X)
        amplitude, somme = 1.0, 0.0
        for o in range(octaves):
            if taille < 2.5 * self.pas:
                break
            b = self.bruit(taille, graine + o * 7, o * 31.7, o * 17.3)
            if cretes and o < 3:
                b = 1 - 2.2 * np.sqrt(b * b + 0.012)  # l'arête d'une crête, un peu émoussée
            dz, dx = np.gradient(b, self.pas / taille)
            gx, gz = gx + dx * amplitude, gz + dz * amplitude
            total += amplitude * b / (1 + 0.12 * (gx**2 + gz**2))
            somme += amplitude
            amplitude *= 0.47
            taille *= 0.5
        return total / somme

    def distance(self, points):
        """Distance à une ligne souple, et les nombres en plus de ses points (hauteur…)."""
        c = courbe(points, 0.5)
        loin, i = cKDTree(c[:, :2]).query(np.column_stack([self.X.ravel(), self.Z.ravel()]))
        return loin.reshape(self.X.shape), c[i, 2:].reshape(self.X.shape + (-1,))

    def en(self, image, x, z):
        return float(ndimage.map_coordinates(image, [[(z - self.z0) / self.pas], [(x - self.x0) / self.pas]], order=1, mode="nearest")[0])

    # --- Les formes de relief.json, dans l'ordre du fichier
    def forme_bruit(self, h, f):
        return h + f["hauteur"] * self.usure(f["taille"], f.get("octaves", 4), f.get("graine", 3))

    def forme_massif(self, h, f):
        """Une chaîne : sa ligne de faîte (x, z, hauteur), des éperons et des ravins sur ses flancs."""
        d, plus = self.distance(f["ligne"])
        g = f.get("graine", 11)
        flou = d + self.bruit(f["largeur"] * 0.7, g) * f["largeur"] * 0.35
        k = np.clip(1 - flou / f["largeur"], 0, 1)
        k = k * k * (3 - 2 * k) * 0.6 + k * 0.4 * fondu(k * 5)  # du pied au faîte, presque droit
        cretes = self.usure(f.get("taille", 130), 6, g, True)
        r = f.get("rugosite", 0.5)
        return h + plus[..., 0] * k * np.clip(1 - r + r * (0.9 + 1.1 * cretes), 0.12, 1.6)

    def forme_colline(self, h, f):
        d = np.hypot(self.X - f["x"], self.Z - f["z"])
        d = d * (1 + 0.18 * self.bruit(f["rayon"] * 1.2, f.get("graine", 5)))
        return h + f["hauteur"] * fondu(1 - d / f["rayon"]) ** f.get("raideur", 1.0)

    def forme_plateau(self, h, f):
        if "ligne" in f:
            d = self.distance(f["ligne"])[0] - f["rayon"]
        else:
            d = np.hypot((self.X - f["x"]) / f.get("ovale", 1.0), self.Z - f["z"]) - f["rayon"]
        d = d + self.bruit(f["fondu"] * 1.5, f.get("graine", 23)) * f["fondu"] * f.get("irregulier", 0.3)
        k = fondu(1 - d / f["fondu"])
        cible = f["hauteur"] + f.get("houle", 0.0) * self.usure(60, 4, f.get("graine", 23))
        return h + (cible - h) * k * f.get("force", 1.0)

    def forme_mer(self, h, f):
        c = np.array(f["cote"], float)
        bord = np.interp(self.Z[:, 0], c[:, 1], c[:, 0])[:, None]
        d = self.X - bord + self.bruit(70, 41) * 22 + self.bruit(23, 42) * 6
        fond = np.maximum(self.eau + d * f.get("pente", 0.14), f.get("fond", -11.0))
        plage = f.get("plage", 45.0)
        self.terre = np.maximum(self.terre, fondu(1 - (d - plage * 0.35) / (plage * 0.5)))
        return np.where(d < 0, np.minimum(fond, h), h + (np.minimum(fond, h) - h) * fondu(1 - d / plage))

    def forme_lac(self, h, f):
        angle = np.arctan2(self.Z - f["z"], self.X - f["x"])
        rayon = f["a"] * f["b"] / np.hypot(f["b"] * np.cos(angle), f["a"] * np.sin(angle))
        rayon = rayon * (1 + 0.055 * np.cos(3 * angle + 0.7) + 0.032 * np.cos(5 * angle - 0.4))
        d = np.hypot(self.X - f["x"], self.Z - f["z"]) - rayon
        self.lits = np.minimum(self.lits, d)
        return self._creuser(h, d, f["fond"], f.get("berge", 12.0))

    def forme_riviere(self, h, f):
        d, plus = self.distance(f["ligne"])  # points : x, z, largeur
        d = d - plus[..., 0] / 2 + self.bruit(26, f.get("graine", 51)) * 1.2
        fond = np.full_like(h, f["fond"])
        for x, z, r in f.get("gues", []):  # un gué reste sous l'eau : on y marche, elle passe
            fond = np.maximum(fond, f["fond"] + (self.eau - GUE - f["fond"]) * fondu(1.4 - np.hypot(self.X - x, self.Z - z) / r))
        self.lits = np.minimum(self.lits, d)
        return self._creuser(h, d, fond, f.get("berge", 14.0), 0.15, 3.5)

    def _creuser(self, h, d, fond, berge, rebord=0.35, talus=7.0):
        # Dans l'eau, le fond descend en pente douce ; au bord, la rive rejoint le terrain.
        bord = np.minimum(h, self.eau + rebord)
        rive = bord + (h - bord) * fondu(d / berge)
        lit = self.eau + rebord + (fond - self.eau - rebord) * fondu(-d / talus)
        return np.where(d < 0, np.minimum(lit, h), rive)

    def forme_ancien(self, h, f):
        """Recolle un morceau du relief de la carte d'essai (outils/mondes/ancien_relief.exr)."""
        from images import lire_relief
        ancien = lire_relief(Path(__file__).parent / "ancien_relief.exr")
        dx, dz = f.get("vers", [0, 0])
        x1, z1, x2, z2 = f["emprise"]
        ax, az = self.X - dx, self.Z - dz
        releve = ndimage.map_coordinates(ancien, [(az + 250) / 2.5, (ax + 250) / 2.5], order=1, mode="nearest")
        dehors = np.hypot(np.maximum(np.maximum(x1 - ax, ax - x2), 0), np.maximum(np.maximum(z1 - az, az - z2), 0))
        k = fondu(1 - dehors / f.get("fondu", 30.0))
        releve = np.maximum(releve + f.get("y", 0.0), f.get("plancher", -99.0))
        return h + (releve - h) * k

    # --- Lieux et routes
    def aplanir(self, h, l, niveau=None):
        r = float(l["rayon_m"])
        d = np.hypot(self.X - l["x"], self.Z - l["z"])
        if niveau is None:
            niveau = max(l.get("hauteur_sol", float(np.median(h[d < r]))), self.eau + 0.7)
        self.niveaux[l["id"]] = niveau
        tenue = np.where(d < r, 1.0, self.sec)  # hors de chez lui, il ne comble pas l'eau
        return h + (niveau - h) * fondu(1 - (d - r) / max(r * 0.8, 12.0)) * tenue

    @staticmethod
    def en_pente_douce(y, c, pente, plancher=None, boucle=False, plats=None, fixes=()):
        """Les hauteurs d'une route le long de sa ligne, jamais plus raides que [pente] degrés.
        Une route entaille ce qui dépasse ; une boucle, la voie, partage entre talus et tranchée.
        [plats] : là où elle reste de niveau. [fixes] : (rang, hauteur) déjà décidés."""
        pas = np.hypot(*np.diff(c[:, :2], axis=0).T) * np.tan(np.radians(pente))
        if plats is not None:
            pas = np.where(plats[1:] & plats[:-1], 0.0, pas)
        if boucle:
            pas = np.tile(np.append(pas, pas[-1]), 3)[:-1]
            y, plancher = np.tile(y, 3), np.tile(plancher, 3)
        def enveloppe(v, sens):
            v = v * sens
            for ordre in (range(1, len(v)), range(len(v) - 2, -1, -1)):
                for i in ordre:
                    j = i - ordre.step
                    v[i] = min(v[i], v[j] + pas[min(i, j)])
            return v * sens
        y = (enveloppe(y, 1) + enveloppe(y, -1)) / 2 if boucle else enveloppe(y, 1)
        if plancher is not None:
            y = enveloppe(np.maximum(y, plancher), -1)
        parcouru = np.concatenate([[0], np.cumsum(pas)])
        for i, hauteur in fixes:
            ecart = np.abs(parcouru[:len(y)] - parcouru[i])
            y = np.clip(y, hauteur - ecart, hauteur + ecart)
        return y[len(y) // 3:2 * len(y) // 3] if boucle else y

    def tracer(self, h):
        """Routes et voie ferrée : le sol monte ou s'ouvre pour elles. L'eau garde son lit."""
        voie = self.recette.get("voie")
        if voie:
            h = self._poser_la_voie(h, voie)
        self.lignes = []
        plats = [l for l in self.lieux if l.get("sol") == "plat"]
        decides = {l["id"] for l in plats if "hauteur_sol" in l}
        for route in self.recette.get("routes", []):
            largeur = route.get("largeur", 4.0)
            c = courbe(route["points"], self.pas)
            doux = ndimage.gaussian_filter(h, 7.0 / self.pas)
            y = np.array([self.en(doux, *p[:2]) for p in c])
            y = np.maximum(ndimage.gaussian_filter1d(y, 10.0 / self.pas, mode="nearest"), self.eau + 0.5)
            # Elle part de la hauteur d'une route déjà tracée, et reste de niveau dans un lieu plat.
            fixes = [(i, self.en(h, *c[i][:2])) for i in (0, len(c) - 1) if self.en(self.routes, *c[i][:2]) < 1]
            if "depart_m" in route:  # elle entre par le bord de la carte, à une hauteur imposée
                fixes.append((0, route["depart_m"]))
            if self.voie is not None:  # et passe la voie ferrée à niveau
                fixes += [(i, self.en(h, *c[i][:2])) for i in range(len(c)) if self.en(self.rails, *c[i][:2]) < 2]
            de_niveau, touches = np.zeros(len(c), bool), []
            for l in plats:
                dedans = np.hypot(c[:, 0] - l["x"], c[:, 1] - l["z"]) < l["rayon_m"] + 2
                if dedans.any():
                    de_niveau |= dedans
                    touches.append((l, int(np.argmax(dedans))))
                    if l["id"] in decides:
                        fixes.append((touches[-1][1], self.niveaux[l["id"]]))
            y = self.en_pente_douce(y, c, route.get("pente_max", 14.0), plats=de_niveau, fixes=fixes)
            for l, i in touches:  # le lieu se pose à la hauteur de la première route qui y vient
                if l["id"] not in decides:
                    decides.add(l["id"])
                    h = self.aplanir(h, l, y[i])
            self.lignes.append((route.get("_", "route"), np.column_stack([c[:, :2], y])))
            d, plus = self.distance(self.lignes[-1][1][::2])
            cote = d + self.bruit(9, 61) * 0.7
            # Ce qui est déjà tracé garde sa hauteur : elle le rejoint sans le creuser.
            tenue = route.get("terrassement", 1.0) * self.sec * fondu(self.routes / 4)
            # Plus la tranchée est profonde, plus ses bords s'écartent : une gorge, pas une fente.
            bords = largeur * 1.6 + 4 + 0.7 * np.abs(h - plus[..., 0])
            h = h + (plus[..., 0] - h) * fondu(1 - (d - largeur * 0.8) / bords) * tenue
            chemin = route.get("chemin", largeur)
            self.terre = np.maximum(self.terre, fondu(1.25 - cote / (chemin * 0.8)) * route.get("trace", 1.0))
            self.tracer_le_chemin(self.lignes[-1][1][:, :2], chemin, route.get("trace", 1.0))
            self.routes = np.minimum(self.routes, d - largeur / 2)
        return h

    def tracer_le_chemin(self, ligne, largeur, trace):
        """La distance à l'axe, en demi-largeurs, de 0 à 4 : le nuanceur en tire bords, ornières et flaques."""
        n = len(self.sentiers)
        pas = self.cote / n
        portee = 2.0 * largeur
        fine = courbe(ligne, 0.2)
        i0, j0 = (np.floor((fine.min(0) - portee - [self.x0, self.z0]) / pas).astype(int)).clip(0, n)
        i1, j1 = (np.ceil((fine.max(0) + portee - [self.x0, self.z0]) / pas).astype(int)).clip(0, n)
        x, z = np.meshgrid(self.x0 + (np.arange(i0, i1) + 0.5) * pas, self.z0 + (np.arange(j0, j1) + 0.5) * pas)
        d, _ = cKDTree(fine).query(np.column_stack([x.ravel(), z.ravel()]), distance_upper_bound=portee)
        d = np.minimum(d.reshape(x.shape) / (largeur / 2), 4.0) + 0.6 * (1 - trace)
        self.sentiers[j0:j1, i0:i1] = np.minimum(self.sentiers[j0:j1, i0:i1], d)

    def _poser_la_voie(self, h, voie):
        """La voie ferrée, une boucle : presque plate, et bien au-dessus de l'eau qu'elle passe."""
        points = voie["points"]
        c = courbe(points[-2:] + points + points[:3], self.pas)
        debut, fin = (int(np.argmin(np.hypot(*(c[a:b, :2] - points[0][:2]).T))) + a for a, b in ((0, len(c) // 2), (len(c) // 2, len(c))))
        c = c[debut:fin]
        doux = ndimage.gaussian_filter(h, 12.0 / self.pas)
        y = ndimage.gaussian_filter1d(np.array([self.en(doux, *p[:2]) for p in c]), 20.0 / self.pas, mode="wrap")
        eau = np.array([self.en(self.lits, *p[:2]) for p in c]) < 7
        y = self.en_pente_douce(y, c, np.degrees(np.arctan(voie.get("pente_max", 0.04))), np.where(eau, self.eau + 1.8, self.eau + 0.9), True)
        self.voie = np.column_stack([c[:, :2], y])
        d, plus = self.distance(np.vstack([self.voie[::2], self.voie[:1]]))
        largeur = voie.get("largeur", 5.0)
        self.rails = d
        self.routes = np.minimum(self.routes, d - largeur / 2)
        return h + (plus[..., 0] - h) * fondu(1 - (d - largeur * 0.7) / (largeur * 1.4 + 4)) * self.sec

    def controler(self):
        """Ce qu'on ne voit pas sur le plan : eau coupée, route noyée, voie trop près d'un lieu."""
        fautes = []
        nappes, _ = ndimage.label(self.h < self.eau - 0.02, np.ones((3, 3)))
        def nappe(x, z):
            d = np.where(nappes > 0, np.hypot(self.X - x, self.Z - z), 1e9)
            return nappes.flat[np.argmin(d)]
        for f in self.recette["formes"]:
            if f["forme"] == "riviere" and not f.get("a_part"):
                if len({nappe(*p[:2]) for p in f["ligne"]}) > 1:
                    fautes.append("%s : coupée" % f["_"])
        for nom, c in self.lignes:
            y = np.array([self.en(self.h, *p[:2]) for p in c])
            pente = np.degrees(np.arctan(np.abs(np.diff(y)) / np.hypot(*np.diff(c[:, :2], axis=0).T)))
            if pente.max() > 32:
                fautes.append("%s : %.0f° de pente vers (%.0f, %.0f)" % (nom, pente.max(), *c[int(pente.argmax())][:2]))
        ponts = [l for l in self.lieux if l.get("pont")]
        for nom, c in self.lignes:
            noyes = [p for p in c if self.en(self.h, *p[:2]) < self.eau - GUE - 0.25
                     and all(np.hypot(p[0] - l["x"], p[1] - l["z"]) > l["rayon_m"] for l in ponts)]
            if noyes:
                fautes.append("%s : dans l'eau profonde vers (%.0f, %.0f), ni gué ni pont" % (nom, *noyes[len(noyes) // 2][:2]))
        if self.voie is not None:
            for l in self.lieux:
                loin = np.hypot(self.voie[:, 0] - l["x"], self.voie[:, 1] - l["z"]).min()
                if l["genre"] == "gare" and loin > 12:
                    fautes.append("%s : à %.0f m de la voie" % (l["id"], loin))
                elif l["genre"] != "gare" and loin < l.get("rayon_m", 9) + 5:
                    fautes.append("%s : la voie passe à %.0f m de son milieu" % (l["id"], loin))
        for c in self.recette.get("vues", []):
            for cote in (-0.45, 0.0, 0.45):
                cache = self.cache(c, cote * c["large_m"])
                if cache > 5:
                    fautes.append("%s : le sol en cache %.0f m, à %+.0f m du milieu" % (c["_"], cache, cote * c["large_m"]))
        return fautes

    @staticmethod
    def dans_la_vue(c, x, z):
        """Où tombe un point dans une vue à garder : 0 à l'œil, 1 au but ; puis l'écart de côté, en mètres."""
        vers = np.array(c["vers"], float) - c["de"]
        loin = np.hypot(*vers)
        dx, dz = x - c["de"][0], z - c["de"][1]
        return (dx * vers[0] + dz * vers[1]) / loin ** 2, (dz * vers[0] - dx * vers[1]) / loin

    def cache(self, c, cote):
        """Combien de mètres du but le sol cache à l'œil (2,2 m au-dessus du sol), « cote » mètres à côté du milieu."""
        vers = np.array(c["vers"], float) - c["de"]
        loin = np.hypot(*vers)
        but = np.array(c["vers"]) + np.array([-vers[1], vers[0]]) / loin * cote
        oeil = self.en(self.h, *c["de"]) + 2.2
        pas = np.linspace(0.02, 0.9, 300)
        sol = np.array([self.en(self.h, *(c["de"] + (but - c["de"]) * s)) for s in pas])
        return ((sol - oeil) / pas).max() + oeil - self.en(self.h, *but)

    def fabriquer(self):
        h = np.full_like(self.X, self.recette.get("hauteur", 1.5))
        for f in self.recette["formes"]:
            h = getattr(self, "forme_" + f["forme"])(h, f)
        self.sec = fondu((self.lits + 1) / 4)
        for l in self.lieux:
            if l.get("sol") == "plat":
                h = self.aplanir(h, l)
        # Au bord de l'eau, une marche se verrait en dents de scie : la berge est adoucie.
        h = h + (ndimage.gaussian_filter(h, 3.0 / self.pas) - h) * fondu(1.6 - np.abs(self.lits - 1) / 6)
        self.h = self.tracer(h)
        if self.voie is not None:  # en dernier : rien ne la soulève
            self.h = self._poser_la_voie(self.h, {**self.recette["voie"], "largeur": 3.0})
        dz, dx = np.gradient(self.h, self.pas)
        self.pente = np.degrees(np.arctan(np.hypot(dx, dz)))
        self._regions()
        return self

    # --- Matières
    def _regions(self):
        """Végétation, neige et teinte de chaque région, avec des bords qui se mêlent."""
        poids = np.full_like(self.X, 0.35)
        self.vegetation = np.zeros_like(self.X)
        teinte = np.ones(self.X.shape + (3,)) * 0.35
        self.region = np.full(self.X.shape, -1)
        fort = np.full_like(self.X, 0.35)
        for i, r in enumerate(self.recette.get("regions", [])):
            d = np.hypot((self.X - r["x"]) / r.get("ovale", 1.0), self.Z - r["z"]) + self.bruit(80, 71) * 30
            k = fondu(1.35 - d / r["rayon"])
            poids += k
            self.vegetation += k * r.get("vegetation", 0.0)
            teinte += k[..., None] * np.array(r.get("teinte", [1, 1, 1]))
            self.region = np.where(k > fort, i, self.region)
            fort = np.maximum(fort, k)
        self.vegetation = np.clip(self.vegetation / poids * (0.8 + 0.5 * self.bruit(22, 72)), 0, 1)
        self.teinte = teinte / poids[..., None]
        n = self.recette.get("neige")
        self.neige = np.zeros_like(self.X)
        if n:
            limite = n["altitude"] + (self.Z - n.get("z", 0)) * n.get("vers_le_sud", 0.0) + self.bruit(45, 73) * n.get("flou", 12)
            self.neige = fondu((self.h - limite) / n.get("flou", 12)) * fondu((58 - self.pente) / 20)
        rive = ndimage.distance_transform_edt(self.h > self.eau) * self.pas
        berge = fondu(1 - (self.h - self.eau - 0.25) / 0.7) * fondu(1.6 - rive / 7)
        self.terre = np.maximum(self.terre, berge * 0.9)
        self.roche = fondu((self.pente - 26) / 14)
        self.vegetation *= (1 - self.roche) * (1 - fondu(self.terre)) * (1 - self.neige)

    # --- Arbres et rochers
    def semer(self):
        """Le décor : [nom, x, z, angle, taille], semé par région, jamais sur une route ni un lieu."""
        hasard = np.random.default_rng(self.graine + 99)
        pas = 4.0
        n = int(self.cote / pas)
        gx, gz = np.meshgrid(np.arange(n), np.arange(n))
        x = (self.x0 + (gx + hasard.uniform(0.1, 0.9, gx.shape)) * pas).ravel()
        z = (self.z0 + (gz + hasard.uniform(0.1, 0.9, gz.shape)) * pas).ravel()
        def lire(image, ordre=1):
            return ndimage.map_coordinates(image, [(z - self.z0) / self.pas, (x - self.x0) / self.pas], order=ordre, mode="nearest")
        h, pente, touffes = lire(self.h), lire(self.pente), lire(self.bruit(38, 81))
        libre = (lire(self.routes) > 2.5) & (h > self.eau + 0.5) & (lire(self.lits) > 5) & (pente < 38)
        bord = np.minimum(np.minimum(x - self.x0, self.x0 + self.cote - x), np.minimum(z - self.z0, self.z0 + self.cote - z))
        libre &= bord > 12
        for l in self.lieux:
            r = l.get("rayon_m", 9 if l["genre"] == "portail" else 0) * l.get("clairiere", 1.0)
            libre &= np.hypot(x - l["x"], z - l["z"]) > r
        for c in self.recette.get("clairieres", []):
            libre &= np.hypot(x - c["x"], z - c["z"]) > c["rayon"]
        sans_arbre = np.zeros_like(libre)
        for c in self.recette.get("vues", []):
            long, cote = self.dans_la_vue(c, x, z)
            sans_arbre |= (long > 0) & (long < 1) & (np.abs(cote) < c["large_m"] / 2 * np.maximum(long, 0.04))
        region = lire(self.region.astype(float), 0).astype(int)
        neige = lire(self.neige)
        tirage, choix, angle, taille = (hasard.uniform(size=x.size) for _ in range(4))
        self.decor = []
        for i, r in enumerate(self.recette.get("regions", [])):
            debut = 0.0
            for semis in r.get("semis", []):
                chance = semis["par_hectare"] * pas * pas / 1e4 * np.clip(1 + semis.get("bosquets", 1.0) * touffes * 1.6, 0, 3)
                if semis["noms"][0].startswith("Tree"):
                    chance = chance * (1 - 0.8 * neige) * ~sans_arbre
                ici = libre & (region == i) & (tirage >= debut) & (tirage < debut + chance)
                debut = debut + chance
                a, b = semis.get("tailles", [0.8, 1.3])
                for k in np.flatnonzero(ici):
                    self.decor.append([semis["noms"][int(choix[k] * len(semis["noms"]))], round(x[k], 2), round(z[k], 2),
                                       round(angle[k] * 360), round(a + (b - a) * taille[k], 2)])
        self.border_les_chemins()
        return self

    def border_les_chemins(self):
        """Des pierres au bord des chemins, par poignées : celles qu'on a ôtées du passage."""
        hasard = np.random.default_rng(self.graine + 7)
        for route, (_, ligne) in zip(self.recette.get("routes", []), self.lignes):
            demi = route.get("chemin", route.get("largeur", 4.0)) / 2
            fine = courbe(ligne[:, :2], 1.0)
            sens = np.gradient(fine, axis=0)
            sens /= np.linalg.norm(sens, axis=1, keepdims=True) + 1e-9
            for i in np.flatnonzero(hasard.uniform(size=len(fine)) < route.get("pierres", 0.1)):
                cote = hasard.choice([-1, 1])
                for _ in range(hasard.integers(1, 5)):
                    ecart = cote * demi * hasard.uniform(0.85, 1.9)
                    x, z = fine[i] + [-sens[i][1] * ecart, sens[i][0] * ecart] + sens[i] * hasard.normal(0, 0.7)
                    if self.en(self.h, x, z) > self.eau + 0.2:
                        self.decor.append([str(hasard.choice(PIERRES)), round(x, 2), round(z, 2), int(hasard.integers(360)),
                                           round(0.18 + 0.4 * hasard.uniform() ** 2, 2)])

    def ecrire(self):
        d = IMAGES / self.nom
        d.mkdir(parents=True, exist_ok=True)
        ecrire_relief(d / "relief.exr", self.h)
        ecrire_matieres(d / "matieres.png", self.terre, self.roche * 0.6, self.vegetation, self.neige)
        (DONNEES / self.nom / "decor.json").write_text("[\n" + ",\n".join(json.dumps(e) for e in self.decor) + "\n]\n")
        if self.voie is not None:
            v = self.voie[::6]
            (DONNEES / self.nom / "voie.json").write_text(json.dumps({
                "_": "Écrit par outils/mondes/fabriquer.py : la voie ferrée, une boucle, [x, hauteur, z] tous les 12 m.",
                "boucle": True, "points": [[round(x, 1), round(y, 2), round(z, 1)] for x, z, y in v.tolist()]}, ensure_ascii=False) + "\n")
        Image.fromarray(np.uint8(self.sentiers.clip(0, 4) * 63.75 + 0.5)).save(d / "chemins.png", optimize=True)
        Image.fromarray(np.uint8(np.clip(self.teinte * 127.5, 0, 255))).resize((256, 256), Image.LANCZOS).save(d / "teintes.png")


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("nom")
    a.add_argument("--plan")
    a.add_argument("--cadre", type=float, nargs=4, help="ce que montre le plan : ouest, nord, est, sud")
    o = a.parse_args()
    fabrique = Fabrique(o.nom).fabriquer().semer()
    fabrique.ecrire()
    from dessiner import dessiner_carte, dessiner_plan
    dessiner_carte(fabrique).save(IMAGES / o.nom / "carte.webp", quality=88)
    if o.plan:
        dessiner_plan(fabrique, o.plan, o.cadre)
    print("%s : hauteurs de %.1f à %.1f m ; pentes de plus de 45° sur %.1f %% du sol ; %d arbres et rochers" % (
        o.nom, fabrique.h.min(), fabrique.h.max(), 100 * np.mean(fabrique.pente > 45), len(fabrique.decor)))
    if fabrique.voie is not None:
        print("voie ferrée : %.0f m" % np.hypot(*np.diff(fabrique.voie[:, :2], axis=0).T).sum())
    fautes = fabrique.controler()
    if fautes:
        sys.exit("À corriger :\n  " + "\n  ".join(fautes))
