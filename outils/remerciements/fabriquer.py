#!/usr/bin/python3 -I
"""fabriquer.py [--verifier] [--projet dossier] : écrit REMERCIEMENTS.md, à la racine, d'après les fichiers de crédits d'assets/ et outils/remerciements/auteurs.json.

Il lit assets/CREDITS.md, les CREDITS.md des icônes et des sons, et chaque SOURCES.md et License.txt d'assets/. Il en tire,
pour chaque auteur, ses œuvres, leur page et leur licence. Un modèle ajouté avec sa ligne de crédit est donc remercié tout seul.
auteurs.json porte ce que ces fichiers ne disent pas : le mot pour chacun de ceux à qui on doit le plus, la page d'un auteur,
deux écritures d'un même nom, les logiciels. Aucun lien n'est ouvert : ce sont ceux des crédits.
Il complète les crédits légaux (Échap > Crédits, assets/CREDITS.md), il ne les remplace pas.

À la fin, il écrit ce qui manque : un auteur sans lien ou sans licence n'entre pas dans le fichier, il est listé à l'écran.
--verifier : n'écrit rien ; code 1 si REMERCIEMENTS.md n'est plus à jour.
"""
import json, re, sys
from collections import defaultdict
from pathlib import Path

ICI = Path(__file__).resolve().parent
PROJET = Path(sys.argv[sys.argv.index("--projet") + 1]).resolve() if "--projet" in sys.argv else ICI.parent.parent
D = json.loads((ICI / "auteurs.json").read_text(encoding="utf-8"))
A = PROJET / "assets"
SANS_TITRE = "(à l’écran : sans titre)"  # la même marque que scripts/livraison/credits.gd
LIEN = re.compile(r"https?://(?:sketchfab\.com/3d-models|polyhaven\.com/a|ambientcg\.com/a|poly\.pizza/m|opengameart\.org/content|"
                  r"freesound\.org/s|zenodo\.org/records|www\.thebasemesh\.com/asset|unity\.com/blog)/[^\s)|`,;»\]<]+")
TITRE = re.compile(r"«\s*([^»]+?)\s*»")
LICENCES = [("CC BY-NC-SA 3.0", r"BY-NC-SA 3"), ("CC BY-SA 4.0", r"BY-SA 4"), ("CC BY 4.0", r"CC[- ]BY 4|CC-BY-4|CC Attribution 4"),
            ("CC BY 3.0", r"CC[- ]BY 3"), ("CC BY", r"CC[- ]BY\b(?![- ]?\d|-)"), ("CC0", r"CC0"), ("MIT", r"\bMIT\b"), ("SIL OFL 1.1", r"OFL"),
            ("OpenRAIL-M", r"OpenRAIL"), ("domaine public", r"domaine public \("), ("données ouvertes", r"données ouvertes"), ("libre d'usage", r"libre d'usage")]

auteurs = defaultdict(lambda: {"oeuvres": {}, "licences": [], "domaines": []})
titres, masques, orphelins = {}, set(), defaultdict(set)


def cle(url):
    """Une œuvre, quelle que soit l'écriture de son lien (avec ou sans son titre dedans)."""
    m = re.search(r"sketchfab\.com/3d-models/\S*?([0-9a-f]{32})", url)
    return "https://sketchfab.com/3d-models/" + m[1] if m else url.rstrip("./")


def noms(case):
    """« Une (robe), Deux ; têtes : Trois » -> [Une, Deux, Trois], avec les noms réunis de auteurs.json."""
    case = re.sub(r"`[^`]*`|\*\*", "", case).strip(" .;")
    if case in D["noms"]:
        return D["noms"][case]
    case = re.sub(r"\s*\((?:Poly Haven|ambientCG|photo|traitement|modèle[^)]*|Sketchfab|CC0|équipe[^)]*|le modèle|le corps|les gestes|corps[^)]*|squelette[^)]*|crâne|robe|cheveux|https?:[^)]*)\)", "", case)
    trouves = []
    for bout in case.split(";"):
        bout = bout.strip()
        if bout not in D["noms"] and " : " in bout:
            bout = bout.split(" : ", 1)[1]
        for n in ([bout] if bout in D["noms"] else re.split(r",\s*|\s+et\s+", bout)):
            n = n.strip(" .")
            trouves += D["noms"].get(n, [n] if n else [])
    return [n for n in dict.fromkeys(trouves) if n not in D["ignorer"] and not re.match(r"CC|sous |voir |ceux ", n)]


def licences(texte):
    return [nom for nom, motif in LICENCES if re.search(motif, texte)]


def domaine(chemin):
    return next((d for debut, d in D["domaines"] if chemin.startswith(debut)), "Modèles, corps et décors")


def licence_du_passage(lignes, n, partout):
    """La licence dite le plus près au-dessus de la ligne n, dans la même partie ; sinon celle du fichier, s'il n'en a qu'une."""
    for k in range(n - 1, -1, -1):
        if not lignes[k].startswith("|") and licences(lignes[k]):
            return licences(lignes[k])[:1]
        if lignes[k].startswith("#"):
            break
    return partout if len(partout) == 1 else []


def ajouter(qui, liens, licence, chemin, officiel=False):
    a = auteurs[qui]
    for u in liens:
        a["oeuvres"][cle(u)] = True
    if officiel or not a["licences"]:  # les CREDITS.md font foi
        a["licences"] += [x for x in licence if x not in a["licences"]]
    a["domaines"].append(domaine(chemin))


def lire(p):
    chemin, texte = str(p.relative_to(A)), p.read_text(encoding="utf-8", errors="replace")
    lignes, colonnes, partout = texte.split("\n"), [], licences(texte)
    maison = next((q for debut, q in D["dossiers"].items() if chemin.startswith(debut)), None)
    for n, l in enumerate(lignes):
        for m in re.finditer(r"«\s*([^»]+?)\s*»\s*\((https?://[^)\s,]+)", l):
            if len(m[1]) > 3:
                titres.setdefault(cle(m[2]), m[1])
        for m in re.finditer(r"\[([^\]]+)\]\((https?://[^)]+)\)", l):
            titres.setdefault(cle(m[2]), m[1])
        liens = LIEN.findall(l)
        for u in liens:
            orphelins[cle(u)].add(chemin)
        if l.startswith("|"):
            c = [x.strip() for x in l.strip().strip("|").split("|")]
            if n + 1 < len(lignes) and re.match(r"\|[-| :]+\|?$", lignes[n + 1]):
                colonnes = c
                continue
            i = next((k for k, x in enumerate(colonnes) if x.startswith("Auteur")), -1)
            if 0 <= i < len(c) and not re.match(r"[-: ]*$", c[i]):
                qui = noms(re.sub(r",\s*CC.*$", "", c[i]) if "licence" in colonnes[i] else c[i])
                ou = re.sub(r"^`([^`]*)`.*", r"\1", c[0]) if chemin == "CREDITS.md" else chemin
                j = next((k for k, x in enumerate(colonnes) if x.lower().startswith("licence")), -1)
                lic = licences(c[j] if 0 <= j < len(c) else l) or licence_du_passage(lignes, n, partout)
                if "Icône d'origine" in colonnes:
                    ou, lic = "icones/", ["CC BY 3.0"]
                    for q in qui:
                        auteurs[q]["icones"] = auteurs[q].get("icones", 0) + 1
                if "Titre d'origine" in colonnes and liens:
                    titres[cle(liens[0])] = c[1].replace(SANS_TITRE, "").strip()
                elif "Titre" in colonnes and liens:
                    titres.setdefault(cle(liens[0]), c[colonnes.index("Titre")])
                elif len(liens) == 1 and len(TITRE.findall(l)) == 1:
                    titres.setdefault(cle(liens[0]), TITRE.search(l)[1])
                if SANS_TITRE in l:
                    masques.update(cle(u) for u in liens)
                sien = len(qui) == 1 or len({cle(u) for u in liens}) == 1
                for q in qui:
                    ajouter(q, liens if sien and (q == qui[0] or ";" not in c[i]) else [],
                            lic if len(qui) == 1 or len(lic) == 1 else [], ou, p.name == "CREDITS.md")
                continue
        if maison:
            ajouter(maison, liens, [], chemin)
            continue
        # « Titre », par Auteur … lien (la même ligne, ou l'une des trois suivantes)
        for m in re.finditer(r"«\s*([^»]+?)\s*»,?\s+(?:par|de|d')\s*(?:le\s+)?([^:«]+?)(?=\s*(?: : |:|,\s*(?:CC|https?|réduit|sur)|\.?$|;))", l):
            suite = LIEN.findall(l[m.end():]) or (next((x for x in map(LIEN.findall, lignes[n + 1:n + 5]) if x), []) if chemin != "CREDITS.md" else [])
            if suite and (len(m[2]) < 60 or "," in m[2]) and "Poly Haven" not in m[2]:
                titres.setdefault(cle(suite[0]), m[1])
                for q in noms(m[2]):
                    ajouter(q, suite[:1], licences(l) or ([] if LIEN.search(l) else next((x for x in map(licences, lignes[n + 1:n + 5]) if x), [])) or licence_du_passage(lignes, n, partout), chemin)
        # lien (Une, Deux) ou lien, Une, Deux
        for m in re.finditer(r"(https?://polyhaven\.com/a/\w+)(?: \(([A-Z][^)]*|colormass[^)]*)\)|, ([A-Z][^,.|(]+(?:(?:, | et )[A-Z][^,.|(]+)*)\s*$)", l):
            for q in noms(m[2] or m[3]):
                ajouter(q, [m[1]], ["CC0"], chemin)
        # Auteur : X, puis Source : lien
        m = re.match(r"Auteur : (?!https?:)(.+)$", l)
        if m:
            suite = next((x for x in map(LIEN.findall, lignes[n + 1:n + 4]) if x), [])
            for q in noms(m[1].split(". ")[0]):
                ajouter(q, suite, partout[:1], chemin)


def nom_de_l_oeuvre(u, qui=""):
    if u in masques:
        return "un son" if "freesound" in u else "un modèle"
    bout = u.rsplit("/", 1)[1]
    t = auteurs[qui].get("titres", {}).get(u) if qui else None
    t = t or D["titres"].get(u) or titres.get(u) or re.sub(r"([a-z])([A-Z])", r"\1 \2", bout).replace("_", " ").replace("-", " ").title()
    t = re.sub(r"^CC0 ", "", t)
    t = re.sub(r"\.(wav|mp3|flac|aiff?|ogg)$", "", t, flags=re.I).strip().replace("[", "(").replace("]", ")")
    return re.sub(r"([*_`<>|])", r"\\\1", t)


def page(qui):
    p = D["pages"].get(qui, "")
    return f"**[{qui}]({p})**" if p else f"**{qui}**"


def oeuvres(qui, combien=4):
    liste = sorted(auteurs[qui]["oeuvres"], key=lambda u: (u in masques, nom_de_l_oeuvre(u, qui).lower()))
    morceaux = [f"[{nom_de_l_oeuvre(u, qui)}]({u})" for u in liste[:combien]]
    if auteurs[qui].get("icones"):
        k = auteurs[qui]["icones"]
        morceaux.append(f"{k} icônes" if k > 1 else "une icône")
    reste = len(liste) - combien
    if reste > 0:
        morceaux.append("un autre" if reste == 1 else f"{reste} autres")
    return morceaux


def ligne(qui):
    dit, m = D["dit"].get(qui, "").rstrip("."), oeuvres(qui)
    liste = ", ".join(m[:-1]) + " et " + m[-1] if len(m) > 1 else "".join(m)
    lien = " : " if auteurs[qui]["oeuvres"] else ", et "
    return f"- {page(qui)} : {lien.join(x for x in (dit, liste) if x)}. {', '.join(auteurs[qui]['licences'])}."


def main():
    fichiers = [A / "CREDITS.md"] + sorted(p for p in A.rglob("*") if p != A / "CREDITS.md" and p.suffix in (".md", ".txt")
                                           and re.search(r"SOURCES|CREDITS|Licen[cs]e", p.name, re.I) and p.name != "LICENCES_LUES.txt")
    for p in fichiers:
        lire(p)
    for u in orphelins:  # tout ambientCG est d'une même personne, qui le dit sur son site
        if "ambientcg.com" in u:
            ajouter(D["ambientcg"], [u], ["CC0"], "matieres/")
    # les auteurs de Poly Haven que seule la liste de la banque nomme : pour les pages citées plus haut, et elles seules
    citees = set(orphelins)
    for l in (PROJET / "outils/banque/LISTE.md").read_text(encoding="utf-8").split("\n"):
        c = [x.strip() for x in l.strip().strip("|").split("|")]
        if len(c) == 5 and "polyhaven.com/a/" in c[4] and cle(c[4]) in citees:
            for q in noms(c[2]):
                ajouter(q, [c[4]], ["CC0"], "matieres/")
    for q in D["ignorer"]:
        auteurs.pop(q, None)
    for q, siennes in D["oeuvres"].items():
        for titre, u in siennes:
            auteurs[q]["titres"] = {**auteurs[q].get("titres", {}), cle(u): titre}
            ajouter(q, [u], [], "")
    for q, plus in D["en_plus"].items():
        a = auteurs[q]
        a["licences"] = plus.get("licences") or a["licences"]
        if "domaine" in plus:
            a["domaines"] = [plus["domaine"]]
    manque = []
    for q in list(auteurs):
        a = auteurs[q]
        if not (a["oeuvres"] or a.get("icones") or q in D["pages"]):
            manque.append(f"{q} : aucun lien")
        elif not a["licences"]:
            manque.append(f"{q} : aucune licence claire")
        else:
            continue
        auteurs.pop(q)
    poly = sorted({u for u in orphelins if "polyhaven.com/a/" in u} - {u for a in auteurs.values() for u in a["oeuvres"]})
    if poly:
        manque.append(f"{len(poly)} pages de Poly Haven dont l'auteur n'est écrit nulle part chez nous (Poly Haven est remercié) : " + ", ".join(u.rsplit("/", 1)[1] for u in poly))

    tete = [q for q in D["tete"] if q in auteurs]
    t = D["debut"] + ["", "## Ceux à qui on doit le plus", ""]
    for q in tete:
        mot = D["tete"][q].replace("{icones}", str(auteurs[q].get("icones", 0))).replace("{oeuvres}", str(len(auteurs[q]["oeuvres"])))
        t.append(f"- {page(q)} : {mot} {', '.join(auteurs[q]['licences'])}.")
    ph = [q for q in auteurs if q not in tete and auteurs[q]["oeuvres"] and all("polyhaven.com" in u for u in auteurs[q]["oeuvres"])]
    fait = set(tete)
    sections = defaultdict(list)
    for q in auteurs:
        if q not in fait:
            dom = auteurs[q]["domaines"]
            sections["Chez Poly Haven" if q in ph else max(sorted(set(dom)), key=dom.count)].append(q)
    for s in D["ordre"] + sorted(set(sections) - set(D["ordre"])):
        if s in sections:
            t += ["", f"## {s}", ""] + ([D["avant"][s], ""] if s in D["avant"] else [])
            t += [ligne(q) for q in sorted(sections[s], key=lambda q: (-len(auteurs[q]["oeuvres"]) - auteurs[q].get("icones", 0), q.lower()))]
    t += ["", "## Les logiciels libres", ""] + [f"- **[{n}]({u})** : {quoi} {lic}." for n, u, quoi, lic in D["logiciels"]]
    t += ["", "## Les lieux où l'on partage", "", D["lieux"], ""] + D["fin"]
    texte = "\n".join(t) + "\n"
    sortie = PROJET / "REMERCIEMENTS.md"
    if "--verifier" in sys.argv:
        bon = sortie.is_file() and sortie.read_text(encoding="utf-8") == texte
        print("REMERCIEMENTS.md est à jour" if bon else "REMERCIEMENTS.md n'est plus à jour : lancer outils/remerciements/fabriquer.py")
        return 0 if bon else 1
    sortie.write_text(texte, encoding="utf-8")
    print(f"{len(auteurs)} auteurs remerciés, {len(D['logiciels'])} logiciels ; {', '.join(f'{k} : {len(v)}' for k, v in sections.items())}")
    print("les plus présents :", ", ".join(f"{q} ({len(auteurs[q]['oeuvres']) + auteurs[q].get('icones', 0)})" for q in sorted(auteurs, key=lambda q: -len(auteurs[q]["oeuvres"]) - auteurs[q].get("icones", 0))[:14]))
    print("\n".join(["À regarder, laissé dehors :"] + ["- " + m for m in manque]) if manque else "rien à regarder")
    return 0


if __name__ == "__main__":
    sys.exit(main())
