#!/usr/bin/env python3
"""lire_partie.py — Ce qui est arrivé dans une partie : ennemis, objets, blocages, combats, essais faits.

Lit les fichiers écrits par le jeu lancé avec --debug, dans son dossier « logs » :
partie_<date>.log et, à côté, deplacements_<date>.csv, combat_<date>.jsonl et
mobs_<date>.jsonl. N'écrit rien dedans.

  python3 outils/lire_partie.py blocages partie_1.log [partie_2.log ...]
      Le classement des endroits, par cases de 3 m.
  python3 outils/lire_partie.py trajet 37 partie_1.log
      Tout ce qui est arrivé à l'ennemi n° 37, puis ses positions.
  python3 outils/lire_partie.py image partie_1.log [--ennemi 37] [--sortie plan.svg]
      Vue de dessus (nord en haut), à ouvrir dans un navigateur : trajets des
      ennemis, trajet du joueur, points de blocage. Une image par carte jouée.
  python3 outils/lire_partie.py combat partie_1.log [--lignes]
      Dégâts donnés et reçus par sort, soins, vie la plus basse, morts ; sorts
      lancés, prêts sans servir, refusés, coupés ; effets ; attaques des boss.
      --lignes : chaque coup, un par ligne.
  python3 outils/lire_partie.py boss partie_1.log
      Les combats de boss : début, étapes, fin, durée, et ce qui a tué le joueur.
  python3 outils/lire_partie.py essais partie_1.log
      Pour chaque fiche d'essai : utilisée (combien de fois, la dernière), ou sans trace.

  python3 outils/lire_partie.py mob 37 mobs_1.jsonl
      La fiche de l'ennemi n° 37 : d'où il vient, toute son histoire, sa fin.
  python3 outils/lire_partie.py mobs mobs_1.jsonl [--sorte squelette_hache]
          [--vague 3] [--pres 12,-30] [--rayon 10] [--vivants]
      Une ligne par ennemi. --pres : mort ou apparu près de ce point (x,z).

  python3 outils/lire_partie.py objet 104 sauvegarde_objets.json
      La fiche de l'objet n° 104, même perdu ou vendu : tout ce qui lui est arrivé.
  python3 outils/lire_partie.py objets sauvegarde_objets.json
          [--sorte epee] [--lieu coffre] [--finis]
      Une ligne par objet que le joueur a encore ; --finis : ceux qu'il n'a plus.
      Ces fichiers sont à côté de la sauvegarde, avec ou sans --debug.

À la place d'un fichier, on peut donner le dossier : la partie la plus récente.
Une longue partie tient en plusieurs fichiers (_2, _3...) : ils sont lus ensemble.
Aucune dépendance. Formats : scripts/README_debug.md.
"""
import argparse
import collections
import csv
import datetime
import html
import json
import math
import pathlib
import re
import sys

CASE = 3.0  # mètres
POINT = r"\((-?[\d.]+), (-?[\d.]+), (-?[\d.]+)\)"
PARTIE = re.compile(r"^(partie_\d+_\d+)(?:_(\d+))?$")
LIGNE = re.compile(r"^\[PARTIE\] \[(\d+):(\d+\.\d+)\] \[\w+\] \[([^\]]+)\] (.*)$")
COINCE = re.compile(rf"^coincé : (\S+) en {POINT}, voulait aller en {POINT}, joueur en (.+), contre (.+)$")
DEGAGE = re.compile(rf"^dégagé : (\S+) en {POINT}, après ([\d.]+) s, (.+)$")
FICHES = pathlib.Path(__file__).resolve().parent.parent / "scripts/bdd/data/fiches_essais"
CARTE = re.compile(r"^ouverte : (.+)$")
# La liste d'essais à l'écran : ce que le joueur, le journal ou l'assistant y coche.
COCHE = re.compile(r"^(coché|décoché) : (\w+), (par le journal|au clic|par l'assistant)"
                   r"(?:, fiche (\w+))?, à (\d\d:\d\d:\d\d)$")


class Blocage:
    def __init__(self, partie, carte, temps, ennemi, ou, but, contre):
        self.partie, self.carte, self.temps, self.ennemi = partie, carte, temps, ennemi
        self.ou, self.but, self.contre = ou, but, contre
        self.duree, self.fin = 1.0, "pas dégagé avant la fin"

    @property
    def sorte(self):
        return self.ennemi.split("#")[0]


def suite(fichier):
    """Une longue partie continue dans partie_<date>_2.log, _3... : (nom commun, rang)."""
    vu = PARTIE.match(fichier.stem)
    return (vu[1], int(vu[2] or 1)) if vu else (fichier.stem, 1)


def lignes(fichier):
    """(secondes, catégorie, message) de chaque ligne de la partie, tous ses fichiers à la suite."""
    morceaux = [f for f in fichier.parent.glob("*.log") if suite(f)[0] == suite(fichier)[0]]
    for morceau in sorted(morceaux, key=suite):
        with open(morceau, encoding="utf-8", errors="replace") as f:
            for ligne in f:
                vu = LIGNE.match(ligne.rstrip("\r\n"))
                if vu:
                    yield int(vu[1]) * 60 + float(vu[2]), vu[3], vu[4]


def lire_blocages(fichiers):
    blocages, cartes = [], {}
    for fichier in fichiers:
        carte, en_cours, changements = "?", {}, []
        for temps, categorie, message in lignes(fichier):
            ouverte = CARTE.match(message) if categorie == "carte" else None
            if ouverte:
                carte = ouverte[1]
                changements.append((temps, carte))
            if categorie != "ennemi":
                continue
            vu = COINCE.match(message)
            if vu:
                nombres = [float(n) for n in vu.groups()[1:7]]
                en_cours[vu[1]] = Blocage(fichier.name, carte, temps, vu[1], nombres[:3], nombres[3:], vu[9])
                blocages.append(en_cours[vu[1]])
                continue
            vu = DEGAGE.match(message)
            if vu and vu[1] in en_cours:
                blocage = en_cours.pop(vu[1])
                blocage.duree, blocage.fin = float(vu[5]), vu[6]
        cartes[fichier] = changements
    return blocages, cartes


def en_minutes(secondes):
    return "%d:%04.1f" % (secondes // 60, secondes % 60)


def compte(noms, combien=4):
    return ", ".join(nom if n == 1 else "%s ×%d" % (nom, n)
                     for nom, n in collections.Counter(noms).most_common(combien))


def classement(blocages):
    """Les cases, de celle qui fait perdre le plus de temps à celle qui en fait perdre le moins."""
    cases = collections.defaultdict(list)
    for b in blocages:
        cases[b.carte, math.floor(b.ou[0] / CASE), math.floor(b.ou[2] / CASE)].append(b)
    return sorted(cases.values(), key=lambda c: (-sum(b.duree for b in c), -len(c)))


def commande_blocages(options):
    blocages, _ = lire_blocages(options.fichiers)
    if not blocages:
        print("Aucun blocage noté.")
        return
    print("%d blocages, %.0f s perdues, dans %d partie(s). Cases de %d m.\n" % (
        len(blocages), sum(b.duree for b in blocages), len(options.fichiers), CASE))
    for rang, case in enumerate(classement(blocages)[:options.nombre], 1):
        n = len(case)
        milieu = [sum(b.ou[i] for b in case) / n for i in range(3)]
        print("%2d. (%.1f, %.1f, %.1f) carte « %s » : %d blocage(s), %.1f s perdues" % (
            rang, *milieu, case[0].carte, n, sum(b.duree for b in case)))
        print("    contre : %s" % compte(q for b in case for q in b.contre.split(" + ")))
        print("    qui    : %s" % compte(b.sorte for b in case))
        print("    fin    : %s" % compte(b.fin for b in case))


def releve_de(fichier):
    return fichier.with_name(fichier.name.replace("partie_", "deplacements_")).with_suffix(".csv")


def lire_trajets(fichier):
    """{id: [(temps, x, y, z, état, veut avancer)]}, vide si le relevé était éteint."""
    trajets, chemin = collections.defaultdict(list), releve_de(fichier)
    if chemin.exists():
        with open(chemin, encoding="utf-8", newline="") as f:
            for r in csv.DictReader(f):
                try:
                    trajets[r["id"]].append((float(r["temps"]), float(r["x"]), float(r["y"]),
                                             float(r["z"]), r["etat"], r["veut_avancer"] == "1"))
                except (TypeError, ValueError):
                    pass  # ligne coupée par un arrêt brutal
    return trajets


def meme(numero, identifiant):
    return identifiant == numero or identifiant.split("#")[-1] == numero.lstrip("#")


def commande_trajet(options):
    fichier = options.fichiers[0]
    cherche = re.compile(r"#%s\b" % re.escape(options.numero.split("#")[-1]))
    histoire = [(t, c, m) for t, c, m in lignes(fichier) if cherche.search(m)]
    points = [(i, p) for i, liste in lire_trajets(fichier).items() if meme(options.numero, i) for p in liste]
    if not histoire and not points:
        print("Aucun ennemi n° %s dans %s." % (options.numero, fichier.name))
        return
    for temps, categorie, message in histoire:
        print("%s [%s] %s" % (en_minutes(temps), categorie, message))
    print("\n%d positions relevées :" % len(points))
    for _, (temps, x, y, z, etat, veut) in points:
        print("%s (%.1f, %.1f, %.1f) %s%s" % (en_minutes(temps), x, y, z, etat, ", avance" if veut else ""))


def carte_a(changements, temps):
    carte = "?"
    for debut, nom in changements:
        if debut <= temps:
            carte = nom
    return carte


def morceaux(points):
    """Coupe un trajet là où il saute : réapparition, ennemi ramené, autre carte."""
    morceau = []
    for p in points:
        if morceau and (math.dist(p[1:4], morceau[-1][1:4]) > 40.0 or p[0] - morceau[-1][0] > 30.0):
            yield morceau
            morceau = []
        morceau.append(p)
    if morceau:
        yield morceau


def commande_image(options):
    fichier = options.fichiers[0]
    blocages, cartes = lire_blocages([fichier])
    trajets = lire_trajets(fichier)
    noms = [nom for _, nom in cartes[fichier]] or ["?"]
    for carte in dict.fromkeys(noms):
        traits, tous = [], []
        for ident, points in trajets.items():
            if options.ennemi and ident != "joueur" and not meme(options.ennemi, ident):
                continue
            ici = [p for p in points if carte_a(cartes[fichier], p[0]) == carte]
            teinte = "#222" if ident == "joueur" else "hsl(%d 70%% 45%%)" % (hash_stable(ident) % 360)
            for m in morceaux(ici):
                tous += [(p[1], p[3]) for p in m]
                traits.append('<polyline points="%s" stroke="%s"%s><title>%s, %s à %s</title></polyline>' % (
                    " ".join("%.1f,%.1f" % (p[1], p[3]) for p in m), teinte,
                    ' class="joueur"' if ident == "joueur" else "",
                    html.escape(ident), en_minutes(m[0][0]), en_minutes(m[-1][0])))
        points = [b for b in blocages if b.carte == carte
                  and (not options.ennemi or meme(options.ennemi, b.ennemi))]
        tous += [(b.ou[0], b.ou[2]) for b in points]
        if not tous:
            continue
        for b in points:
            traits.append('<circle cx="%.1f" cy="%.1f" r="%.2f"><title>%s</title></circle>' % (
                b.ou[0], b.ou[2], 0.5 + min(math.sqrt(b.duree) * 0.3, 3.0),
                html.escape("%s à %s : %.1f s contre %s, %s" % (
                    b.ennemi, en_minutes(b.temps), b.duree, b.contre, b.fin))))
        sortie = pathlib.Path(options.sortie or fichier.with_suffix(".svg").name)
        if len(set(noms)) > 1:
            sortie = sortie.with_name("%s_%s%s" % (sortie.stem, re.sub(r"\W", "_", carte), sortie.suffix))
        ecrire_svg(sortie, carte, traits, tous, len(points))
        print("%s : %d trajets, %d blocages" % (sortie, len(traits) - len(points), len(points)))


def hash_stable(texte):
    return sum(ord(c) * (i + 1) * 37 for i, c in enumerate(texte))


def ecrire_svg(sortie, carte, traits, tous, nombre):
    """x vers l'est, z vers le sud : le nord est en haut, comme sur la carte du jeu."""
    marge = 8.0
    gauche, droite = min(p[0] for p in tous) - marge, max(p[0] for p in tous) + marge
    haut, bas = min(p[1] for p in tous) - marge, max(p[1] for p in tous) + marge
    largeur, hauteur = droite - gauche, bas - haut
    cote = max(largeur, hauteur)
    trait, pixels = cote / 500.0, 1400.0 / cote  # se voit pareil sur une cour et sur toute la carte
    pas = 10 if cote < 150 else 50
    grille = ["<path d='M%d %.1fV%.1f'/><text x='%d' y='%.1f'>x %d</text>" % (x, haut, bas, x, haut + 7 * trait, x)
              for x in range(math.ceil(gauche / pas) * pas, int(droite) + 1, pas)]
    grille += ["<path d='M%.1f %dH%.1f'/><text x='%.1f' y='%d'>z %d</text>" % (gauche, z, droite, gauche + 1, z, z)
               for z in range(math.ceil(haut / pas) * pas, int(bas) + 1, pas)]
    sortie.write_text("""<svg xmlns="http://www.w3.org/2000/svg" viewBox="%.1f %.1f %.1f %.1f" width="%d" height="%d">
<style>svg{background:#f4f1e8}path{stroke:#bbb;stroke-width:%.2f}text{font:%.1fpx sans-serif;fill:#666}
polyline{fill:none;stroke-width:%.2f}circle{fill:#d00;fill-opacity:.45;stroke:#900;stroke-width:%.2f}
.joueur{stroke-dasharray:%.1f}</style>
<title>%s : %d blocages (ronds rouges, plus gros = plus longs), joueur en pointillé</title>
%s
%s
</svg>
""" % (gauche, haut, largeur, hauteur, largeur * pixels, hauteur * pixels,
       trait * 0.4, trait * 6, trait * 1.5, trait, trait * 4, html.escape(carte), nombre, "\n".join(grille), "\n".join(traits)),
                      encoding="utf-8")


def lire_fiches(fichier):
    with open(fichier, encoding="utf-8") as f:
        for ligne in f:
            try:
                yield json.loads(ligne)
            except ValueError:
                pass  # ligne coupée par un arrêt brutal


def ou(point):
    return "(%.1f, %.1f, %.1f)" % tuple(point)


def commande_mob(options):
    fiche = next((f for f in lire_fiches(options.fichiers[0]) if meme(options.numero, f["id"])), None)
    if fiche is None:
        print("Aucun ennemi n° %s dans %s." % (options.numero, options.fichiers[0].name))
        return
    ne = fiche["apparu"]
    print("%s, %s, carte « %s », vie %d, arme %s" % (
        fiche["id"], fiche["origine"], fiche["carte"], fiche["vie"], fiche["arme"]))
    print("%s %s %s apparu" % (ne["heure"], en_minutes(ne["temps"]), ou(ne["ou"])))
    for rang, e in enumerate(fiche["histoire"]):
        if rang == 20 and fiche["etapes_coupees"]:
            print("  ... %d étapes coupées ..." % fiche["etapes_coupees"])
        details = ", ".join("%s %s" % (cle, "oui" if v is True else v) for cle, v in e.items()
                            if cle not in ("temps", "heure", "ou", "quoi"))
        print("%s %s %s %s%s" % (e["heure"], en_minutes(e["temps"]), ou(e["ou"]), e["quoi"],
                                 " : " + details if details else ""))
    if fiche["mort"]:
        fin = fiche["mort"]
        print("%s %s %s mort, par %s" % (fin["heure"], en_minutes(fin["temps"]), ou(fin["ou"]), fin["par"]))
    if fiche["butin"]:
        print("butin : %s ×%d" % (fiche["butin"]["objet"], fiche["butin"]["quantite"]))
    print("fin : %s" % fiche["fin"])


def commande_mobs(options):
    pres = [float(n) for n in options.pres.split(",")] if options.pres else None
    nombre = 0
    for f in lire_fiches(options.fichiers[0]):
        lieux = [f["apparu"]["ou"]] + ([f["mort"]["ou"]] if f["mort"] else [])
        if options.sorte and f["sorte"] != options.sorte \
                or options.vague and f["origine"] != "vague %d" % options.vague \
                or options.vivants and f["mort"] \
                or pres and min(math.dist(pres, (p[0], p[2])) for p in lieux) > options.rayon:
            continue
        nombre += 1
        attaques = [e for e in f["histoire"] if e["quoi"] == "attaque"]
        print("%s  %s, %s, apparu à %s en %s ; %d attaque(s), %d touchée(s) ; %s ; %s" % (
            f["id"], f["carte"], f["origine"], en_minutes(f["apparu"]["temps"]), ou(f["apparu"]["ou"]),
            len(attaques), sum(e["joueur"] == "touché" for e in attaques),
            "mort à %s par %s" % (en_minutes(f["mort"]["temps"]), f["mort"]["par"]) if f["mort"] else "jamais mort",
            f["fin"]))
    print("%d ennemi(s)." % nombre)


def lire_objets(registre):
    """(les objets du joueur, ceux qu'il n'a plus). Un numéro archivé deux fois (arrêt
    brutal entre deux écritures) ne compte qu'une fois ; encore au joueur, il l'est."""
    try:
        encore = json.loads(registre.read_text(encoding="utf-8"))["objets"]
    except (OSError, ValueError, KeyError, TypeError):
        encore = []
    archive = registre.with_name(registre.stem + "_finis.jsonl")
    finis = {}
    for fichier in (archive.with_name(archive.name + ".ancien"), archive):
        if fichier.exists():
            finis.update((f["numero"], f) for f in lire_fiches(fichier) if f.get("cle"))
    for fiche in encore:
        finis.pop(fiche["numero"], None)
    return sorted(encore, key=lambda f: f["numero"]), sorted(finis.values(), key=lambda f: f["numero"])


def commande_objet(options):
    encore, finis = lire_objets(options.fichiers[0])
    fiche = next((f for f in encore + finis if str(f["numero"]) == options.numero.split("#")[-1]), None)
    if fiche is None:
        print("Aucun objet n° %s dans %s." % (options.numero, options.fichiers[0].name))
        return
    print("%s#%d, %s" % (fiche["cle"], fiche["numero"], fiche["lieu"] or "le joueur ne l'a plus"))
    for rang, e in enumerate(fiche["histoire"]):
        if rang == 5 and fiche["coupees"]:
            print("  ... %d étapes coupées ..." % fiche["coupees"])
        print("%s %s%s%s%s" % (e["date"], e["quoi"], " -> " + e["lieu"] if e["lieu"] else "",
                               ", " + e["detail"] if e.get("detail") else "",
                               ", joueur en " + ou(e["ou"]) if e.get("ou") else ""))


def commande_objets(options):
    encore, finis = lire_objets(options.fichiers[0])
    choisis = [f for f in (finis if options.finis else encore)
               if (not options.sorte or f["cle"].split(":")[0] == options.sorte)
               and (not options.lieu or f["lieu"].split("/")[0] == options.lieu)]
    for f in choisis:
        debut, fin = f["histoire"][0], f["histoire"][-1]
        print("%s#%d  %s ; %s le %s%s" % (
            f["cle"], f["numero"], f["lieu"] or "%s le %s" % (fin["quoi"], fin["date"]),
            debut["quoi"], debut["date"], ", " + debut["detail"] if debut.get("detail") else ""))
    print("%d objet(s)." % len(choisis))


def trouver_objets(chemin):
    """Le registre, ou celui du dossier de la sauvegarde (« logs » est juste dedans)."""
    chemin = pathlib.Path(chemin)
    if chemin.is_dir():
        dossier = chemin.resolve()
        registres = [f for d in (dossier, dossier.parent) for f in d.glob("*_objets.json")]
        if not registres:
            sys.exit("Aucun fichier *_objets.json dans %s ni au-dessus" % chemin)
        return max(registres, key=lambda f: f.stat().st_mtime)
    if not chemin.exists():
        sys.exit("Fichier introuvable : %s" % chemin)
    return chemin


def journal_de(fichier):
    return fichier.with_name(fichier.name.replace("partie_", "combat_")).with_suffix(".jsonl")


def lire_combat(fichier):
    """Les évènements du journal de combat, dans l'ordre du fichier."""
    chemin, evenements = journal_de(fichier), []
    if chemin.exists():
        with open(chemin, encoding="utf-8") as f:
            for ligne in f:
                try:
                    evenements.append(json.loads(ligne))
                except ValueError:
                    pass  # ligne coupée par un arrêt brutal
    return evenements


def temps_de_combat(evenements):
    """[(début, fin)] : du premier coup du joueur, donné ou reçu, au dernier, plus le délai des données."""
    delai, moments = 5.0, []
    for e in evenements:
        delai = float(e.get("combat_fini_apres_s", delai))
        if e["quoi"] != "coup" or "joueur" not in (e["de"], e["a"]):
            continue
        if moments and e["t"] <= moments[-1][1]:
            moments[-1][1] = max(moments[-1][1], e["t"] + delai)
        else:
            moments.append([e["t"], e["t"] + delai])
    return moments


def trous(evenements):
    """Les lignes où la vie ne suit pas la précédente du même personnage : il en manque une."""
    vies, faux = {}, []
    for e in evenements:
        if e["quoi"] not in ("coup", "vie") or e.get("evite") == "mannequin":
            continue
        avant = vies.get(e["a"])
        if avant is not None and avant - e.get("pris", 0) + e.get("change", 0) != e["vie"]:
            faux.append(e)
        vies[e["a"]] = e["vie"]
    return faux


def en_clair(e):
    if e["quoi"] == "coup":
        return "[DEGATS] %s -> %s : %s %d%s, pris %d%s, vie %d/%d%s%s" % (
            e["de"], e["a"], e["avec"], e["brut"], " critique" if "critique" in e else "", e["pris"],
            " (%s)" % e["evite"] if "evite" in e else "", e["vie"], e["max"],
            ", en %d coups" % e["coups"] if "coups" in e else "", ", MORT" if "mortel" in e else "")
    if e["quoi"] == "vie":
        return "[VIE] %s : %+d par %s, vie %d/%d" % (e["a"], e["change"], e["par"], e["vie"], e["max"])
    return "[%s] %s" % (e["quoi"].upper(), ", ".join("%s %s" % (c, v) for c, v in e.items() if c not in ("t", "quoi")))


def commun(intervalle, moments):
    """La part d'un intervalle qui tombe en combat, en secondes."""
    return sum(max(0.0, min(intervalle[1], fin) - max(intervalle[0], debut)) for debut, fin in moments)


def prets(evenements):
    """{case: [(prêt à, fin, servi)]} : chaque attente d'un sort prêt, la dernière jusqu'au bout de la partie."""
    depuis, attentes = {}, collections.defaultdict(list)
    for e in evenements:
        if e["quoi"] == "barre":
            for case in e["cases"]:
                if case not in depuis and case not in attentes:
                    depuis[case] = e["t"]
        elif e["quoi"] == "sort" and e["etat"] == "prêt":
            depuis[e["case"]] = e["t"]
        elif e["quoi"] == "sort" and e["etat"] == "utilisé":
            debut = depuis.pop(e["case"], None)
            attentes[e["case"]] += [(debut, e["t"], True)] if debut is not None else []
    for case, debut in depuis.items():
        attentes[case].append((debut, evenements[-1]["t"], False))
    return attentes


def tableau_des_sorts(evenements, moments):
    duree = sum(fin - debut for debut, fin in moments)
    lances = collections.defaultdict(list)
    for e in evenements:
        if e["quoi"] == "sort" and e["etat"] == "utilisé":
            lances[e["case"]].append(e)
    touche = collections.Counter()
    for e in evenements:
        if e["quoi"] == "coup" and e["de"] == "joueur":
            touche[e["avec"]] += degats(e)
    print("\nSorts du joueur, sur %s de combat :" % en_minutes(duree))
    print("  %-26s %6s %8s %7s %14s %10s" % ("", "lancés", "dégâts", "par s", "prêt, inutile", "attente"))
    attentes = prets(evenements)
    for case in sorted(set(lances) | set(attentes), key=lambda c: (-len(lances[c]), c)):
        noms = dict.fromkeys([e["sort"] for e in lances[case]] or [case])
        total = sum(touche[nom] for nom in noms)
        inutile = sum(commun(a[:2], moments) for a in attentes[case]) / max(duree, 0.001)
        # Attendre avant le combat n'est pas une hésitation : on compte depuis son début.
        delais = [fin - max(debut, moment[0]) for debut, fin, servi in attentes[case] if servi
                  for moment in moments if moment[0] <= fin <= moment[1]]
        print("  %-26s %6d %8d %7.1f %13.0f%% %10s" % (" / ".join(noms), len(lances[case]), total,
              total / max(duree, 1.0), 100 * inutile,
              "%.1f s" % (sum(delais) / len(delais)) if delais else "-"))
    refus = [e for e in evenements if e["quoi"] == "refus"]
    if refus:
        appuis = collections.Counter()
        for e in refus:
            appuis["%s, %s" % (e["sort"], e["pourquoi"])] += e["appuis"]
        print("Appuis refusés : %s" % ", ".join("%s ×%d" % a for a in appuis.most_common(8)))
    coupees = [e for e in evenements if e["quoi"] == "incantation" and e["etat"] == "interrompue"]
    commencees = sum(e["quoi"] == "incantation" and e["etat"] == "début" for e in evenements)
    if commencees:
        print("Incantations : %d commencées, %d coupées%s" % (commencees, len(coupees),
              " (%s)" % compte("%s, %s" % (e["sort"], e["pourquoi"]) for e in coupees) if coupees else ""))


def tableau_des_effets(evenements, moments):
    duree = sum(fin - debut for debut, fin in moments)
    debuts, effets = {}, collections.defaultdict(list)
    for e in evenements:
        if e["quoi"] != "effet":
            continue
        cle = (e["a"], e["nom"])
        if e["etat"] == "début":
            debuts[cle] = e["t"]
        elif cle in debuts:
            effets[cle[0].split("#")[0], cle[1]].append((debuts.pop(cle), e["t"]))
    for (qui, nom), debut in debuts.items():
        effets[qui.split("#")[0], nom].append((debut, evenements[-1]["t"]))
    if effets:
        print("\nEffets :")
    for (qui, nom), fois in sorted(effets.items()):
        print("  %-26s %4d fois, %.1f s en tout, actif %.0f%% du combat" % ("%s, %s" % (qui, nom), len(fois),
              sum(fin - debut for debut, fin in fois), 100 * sum(commun(f, moments) for f in fois) / max(duree, 0.001)))


def tableau_des_attaques(evenements):
    attaques = collections.defaultdict(collections.Counter)
    for e in evenements:
        if e["quoi"] == "attaque":
            attaques[e["de"].split("#")[0], e["avec"]][e["etat"]] += 1
    if attaques:
        print("\nAttaques des boss :")
    for (de, avec), etats in sorted(attaques.items()):
        print("  %-26s %4d lancées, %d touchées, %d évitées" % ("%s, %s" % (de, avec),
              etats["lancée"], etats["touchée"], etats["évitée"]))


def tableau(titre, coups, cle, duree):
    """Une ligne par sort, du plus fort total au plus faible."""
    sorts = collections.defaultdict(list)
    for e in coups:
        sorts[cle(e)].append(e)
    total = lambda liste: sum(degats(e) for e in liste)
    print("\n%s : %d dégâts, %.0f par seconde de combat" % (titre, total(coups), total(coups) / max(duree, 1.0)))
    if not sorts:
        return
    print("  %-38s %6s %8s %7s %8s %7s" % ("", "coups", "dégâts", "par s", "moyenne", "évités"))
    for nom, liste in sorted(sorts.items(), key=lambda s: -total(s[1])):
        # Une ligne peut réunir les coups d'une seconde passée dans le feu.
        nombre, rates = sum(e.get("coups", 1) for e in liste), collections.Counter()
        for e in liste:
            if e.get("evite", "mannequin") != "mannequin":
                rates[e["evite"]] += e.get("coups", 1)
        print("  %-38s %6d %8d %7.1f %8.0f %7s" % (nom, nombre, total(liste), total(liste) / max(duree, 1.0),
              total(liste) / max(nombre - sum(rates.values()), 1), compte(rates.elements()) or "0"))


def degats(e):
    """Le mannequin ne perd pas de vie : ce qui compte, c'est ce qu'il aurait pris."""
    return e["brut"] if e.get("evite") == "mannequin" else e["pris"]


def commande_combat(options):
    fichier = options.fichiers[0]
    evenements = lire_combat(fichier)
    if options.lignes:
        for e in evenements:
            print("%s %s" % (en_minutes(e["t"]), en_clair(e)))
        return
    coups = [e for e in evenements if e["quoi"] == "coup"]
    if not coups:
        print("Aucun coup noté dans %s." % journal_de(fichier).name)
        return
    moments = temps_de_combat(evenements)
    duree = sum(fin - debut for debut, fin in moments)
    print("%d combats, %s en tout. Carte : %s" % (
        len(moments), en_minutes(duree), compte(e["nom"] for e in evenements if e["quoi"] == "carte") or "?"))
    tableau("Donnés par le joueur", [e for e in coups if e["de"] == "joueur"], lambda e: e["avec"], duree)
    tableau("Reçus par le joueur", [e for e in coups if e["a"] == "joueur"],
            lambda e: "%s, %s" % (e["de"].split("#")[0], e["avec"]), duree)
    autres = [e for e in coups if "joueur" not in (e["de"], e["a"])]
    if autres:
        tableau("Entre ennemis, ou de source inconnue", autres,
                lambda e: "%s -> %s, %s" % (e["de"].split("#")[0], e["a"].split("#")[0], e["avec"]), duree)

    if any(e["quoi"] == "barre" for e in evenements):
        tableau_des_sorts(evenements, moments)
    tableau_des_effets(evenements, moments)
    tableau_des_attaques(evenements)

    vies = [e for e in evenements if e["quoi"] == "vie" and e["a"] == "joueur"]
    print("\nVie rendue au joueur :")
    for par in dict.fromkeys(e["par"] for e in vies):
        gains = [e["change"] for e in vies if e["par"] == par]
        print("  %-38s %+8d  (%d fois)" % (par, sum(gains), len(gains)))
    debout = [e for e in coups + vies if e["a"] == "joueur" and e["vie"] > 0]
    if debout:
        bas = min(debout, key=lambda e: e["vie"] / e["max"])
        print("\nVie la plus basse, sans mourir : %d/%d à %s" % (bas["vie"], bas["max"], en_minutes(bas["t"])))
    morts = [e for e in coups if e["a"] == "joueur" and "mortel" in e]
    print("Morts du joueur : %d" % len(morts))
    for e in morts:
        print("  à %s, par %s, %s : %d dégâts" % (en_minutes(e["t"]), e["de"], e["avec"], e["pris"]))
    print("Ennemis tués : %s" % (compte((e["a"].split("#")[0] for e in coups if e["a"] != "joueur" and "mortel" in e), None)
                                 or "aucun"))
    inconnus = [e for e in coups if e["avec"] == "origine inconnue"] + [e for e in vies if e["par"] == "origine inconnue"]
    if inconnus:
        print("Origine inconnue : %d ligne(s), la première à %s" % (len(inconnus), en_minutes(inconnus[0]["t"])))
    faux = trous(evenements)
    print("Compte de la vie : %s" % ("juste, ligne après ligne" if not faux else
          "%d trou(s), le premier à %s pour %s" % (len(faux), en_minutes(faux[0]["t"]), faux[0]["a"])))


def commande_boss(options):
    garder = [(temps, "[%s] %s" % (categorie, message)) for temps, categorie, message in lignes(options.fichiers[0])
              if categorie in ("boss", "boss final", "boss eau", "boss feu") or message.startswith("tué par ")]
    for temps, texte in garder:
        print("%s %s" % (en_minutes(temps), texte))
    if not garder:
        print("Aucun combat de boss.")


def sur_la_carte_d_essai(fichier):
    """(secondes, texte) : le fichier de partie et le journal de combat, à la suite."""
    ici = False
    for temps, categorie, message in lignes(fichier):
        ouverte = CARTE.match(message) if categorie == "carte" else None
        ici = ouverte[1] == "essai" if ouverte else ici
        if ici and categorie != "essai":  # la liste cite les essais sans les faire
            yield temps, "[%s] %s" % (categorie, message)
    ici = False
    for e in lire_combat(fichier):
        ici = e["nom"] == "essai" if e["quoi"] == "carte" else ici
        if ici:
            yield e["t"], en_clair(e)


def coches(fichier):
    """{fiche: "au clic à 18:02:11"} : ce qui est encore coché à la fin de la partie."""
    cochees = {}
    for _, categorie, message in lignes(fichier):
        lu = COCHE.match(message) if categorie == "essai" else None
        if lu and lu[4]:
            cochees.pop(lu[4], None)
            if lu[1] == "coché":
                cochees[lu[4]] = "%s à %s" % (lu[3], lu[5])
    return cochees


def heure(fichier, temps):
    """L'heure qu'il était : celle du nom du fichier, plus le temps de jeu."""
    try:
        debut = datetime.datetime.strptime(suite(fichier)[0], "partie_%Y%m%d_%H%M%S")
    except ValueError:
        return en_minutes(temps)
    return (debut + datetime.timedelta(seconds=temps)).strftime("%H:%M:%S")


def commande_essais(options):
    fichier = options.fichiers[0]
    fiches = [json.loads(f.read_text(encoding="utf-8")) for f in sorted(FICHES.glob("*.json"))]
    cherches = {f["id"]: re.compile(f["trace"]) for f in fiches if f.get("trace")}
    vus = {}
    for temps, texte in sur_la_carte_d_essai(fichier):
        for ident, trace in cherches.items():
            if trace.search(texte):
                nombre, *dernier = vus.get(ident, (0, -1.0, ""))
                vus[ident] = (nombre + 1, *max(dernier, (temps, texte), key=lambda vu: vu[0]))
    print("Utilisés (%d sur %d) :" % (len(vus), len(fiches)))
    for fiche in fiches:
        if fiche["id"] in vus:
            nombre, temps, texte = vus[fiche["id"]]
            print("  %-26s %4d fois, la dernière à %s : %s" % (fiche["id"], nombre, heure(fichier, temps), texte[:140]))
    cochees = {ident: comment for ident, comment in coches(fichier).items() if ident not in vus}
    if cochees:
        print("\nCochés dans la liste, sans trace :")
        for ident, comment in cochees.items():
            print("  %-26s %s" % (ident, comment))
    print("\nPas de trace :")
    for fiche in fiches:
        if fiche["id"] in cherches and fiche["id"] not in vus and fiche["id"] not in cochees:
            # « {fichier.json:cle} » : une valeur que seul le jeu va lire.
            print("  %-26s %s" % (fiche["id"], re.sub(r"\{[^}]*\}", "…", fiche["comment"])[:100]))
    print("\nFiches sans évènement à chercher (« trace ») : %s" % (
        ", ".join(f["id"] for f in fiches if f["id"] not in cherches) or "aucune"))


def trouver(chemin, modele="partie_*.log"):
    chemin = pathlib.Path(chemin)
    if chemin.is_dir():
        parties = sorted(chemin.glob(modele), key=suite)
        if not parties:
            sys.exit("Aucun fichier %s dans %s" % (modele, chemin))
        chemin = parties[-1]
    if not chemin.exists():
        sys.exit("Fichier introuvable : %s" % chemin)
    return chemin.with_name(suite(chemin)[0] + chemin.suffix)  # le premier de cette partie


def main(arguments=None):
    analyse = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commandes = analyse.add_subparsers(dest="commande", required=True)
    b = commandes.add_parser("blocages", help="le classement des endroits où ils se coincent")
    b.add_argument("fichiers", nargs="+")
    b.add_argument("--nombre", type=int, default=20, help="combien d'endroits (20)")
    t = commandes.add_parser("trajet", help="l'histoire et les positions d'un ennemi")
    t.add_argument("numero", help="37, ou squelette_guerrier#37")
    t.add_argument("fichiers", nargs=1)
    i = commandes.add_parser("image", help="la vue de dessus")
    i.add_argument("fichiers", nargs=1)
    i.add_argument("--ennemi", help="un seul ennemi, par son numéro")
    i.add_argument("--sortie", help="nom de l'image (par défaut, celui de la partie, ici)")
    m = commandes.add_parser("mob", help="la fiche d'un ennemi")
    m.add_argument("numero", help="37, ou squelette_guerrier#37")
    m.add_argument("fichiers", nargs=1)
    l = commandes.add_parser("mobs", help="la liste des ennemis")
    l.add_argument("fichiers", nargs=1)
    l.add_argument("--sorte", help="squelette_hache...")
    l.add_argument("--vague", type=int)
    l.add_argument("--pres", help="x,z (écrire --pres=-12,30 si x est négatif)")
    l.add_argument("--rayon", type=float, default=10.0, help="mètres autour de --pres (10)")
    l.add_argument("--vivants", action="store_true", help="seulement ceux qui ne sont jamais morts")
    o = commandes.add_parser("objet", help="la fiche d'un objet")
    o.add_argument("numero", help="104, ou epee:rare:25#104")
    o.add_argument("fichiers", nargs=1)
    q = commandes.add_parser("objets", help="la liste des objets")
    q.add_argument("fichiers", nargs=1)
    q.add_argument("--sorte", help="epee, casque...")
    q.add_argument("--lieu", choices=["porté", "sac", "coffre", "sol", "marchand", "voleur"])
    q.add_argument("--finis", action="store_true", help="ceux que le joueur n'a plus")
    c = commandes.add_parser("combat", help="le résumé des combats")
    c.add_argument("fichiers", nargs=1)
    c.add_argument("--lignes", action="store_true", help="chaque coup, un par ligne")
    d = commandes.add_parser("boss", help="les combats de boss, du début à la fin")
    d.add_argument("fichiers", nargs=1)
    e = commandes.add_parser("essais", help="les fiches d'essai utilisées dans la partie, et les autres")
    e.add_argument("fichiers", nargs=1)
    options = analyse.parse_args(arguments)
    if options.commande in ("objet", "objets"):
        options.fichiers = [trouver_objets(options.fichiers[0])]
    else:
        modele = "mobs_*.jsonl" if options.commande in ("mob", "mobs") else "partie_*.log"
        options.fichiers = list(dict.fromkeys(trouver(f, modele) for f in options.fichiers))
    {"blocages": commande_blocages, "trajet": commande_trajet, "image": commande_image,
     "mob": commande_mob, "mobs": commande_mobs,
     "objet": commande_objet, "objets": commande_objets,
     "combat": commande_combat, "boss": commande_boss, "essais": commande_essais}[options.commande](options)


if __name__ == "__main__":
    main()
