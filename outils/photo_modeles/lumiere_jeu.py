"""lumiere_jeu.py : pose dans un mini-projet la lumière de la carte d'essai, prise dans les fichiers du jeu.

Rien n'est recopié à la main : le soleil et le ciel viennent de scenes/main.tscn, les réglages de
scripts/bdd/data/ambiance.json, et c'est le vrai scripts/ambiance.gd qui les applique. Quand le jeu
change, les photos suivent. Ce qui touche au décor (matières, dôme) reste éteint."""
import json, os, re

AMBIANCE, REGLAGES, SCENE = "scripts/ambiance.gd", "scripts/bdd/data/ambiance.json", "scenes/main.tscn"
VIDE = """extends Node3D
## Remplace, pour les photos, ce qui touche au décor de la carte.
func appliquer(_a = null, _b = null) -> void: pass
func adoucir_les_iles(_a = null, _b = null) -> void: pass
func rendre() -> void: pass
"""
CATALOGUE = """extends RefCounted
## Les systèmes de la carte d'essai, écrits par lumiere_jeu.py.
const ACTIFS := %s
static func systeme_actif(nom: String) -> bool:
	return nom in ACTIFS
static func image(chemin: String) -> ImageTexture:
	var i := Image.load_from_file(ProjectSettings.globalize_path(chemin))
	i.generate_mipmaps()
	return ImageTexture.create_from_image(i)
"""


def remplacer(texte, avant, apres):
    if texte.count(avant) != 1:
        raise ValueError("scripts/ambiance.gd a change : « %s »" % avant)
    return texte.replace(avant, apres)


def eclairage(scene):
    """De main.tscn : le WorldEnvironment, le soleil, et les ressources qu'ils citent. Rien d'autre."""
    blocs = re.split(r"\n(?=\[)", scene)
    noeuds = [b for b in blocs if re.match(r'\[node name="(WorldEnvironment|Sun)" ', b)]
    if len(noeuds) != 2:
        raise ValueError("le soleil ou le ciel n'est plus dans scenes/main.tscn")
    cites, ressources = " ".join(noeuds), []
    for b in reversed([b for b in blocs if b.startswith("[sub_resource")]):
        if 'SubResource("%s")' % re.search(r' id="([^"]+)"', b)[1] in cites:
            ressources.insert(0, b)
            cites += b
    texte = "\n".join(['[gd_scene format=3]\n', '[ext_resource type="Script" path="res://scripts/ambiance.gd" id="ambiance"]\n', *ressources,
                       '[node name="Jeu" type="Node3D"]\n', *noeuds,
                       '[node name="Ambiance" type="Node3D" parent="."]\nscript = ExtResource("ambiance")\n'
                       'environnement = NodePath("../WorldEnvironment")\nsoleil = NodePath("../Sun")\n'])
    return re.sub(r" unique_id=\d+", "", texte)


def poser(depot, projet):
    """Écrit la lumière dans <projet>, d'après les fichiers de <depot>. Lève ValueError si le jeu a changé de forme."""
    def lire(f):
        with open(os.path.join(depot, f), "rb") as g:
            return g.read()
    reglages = json.loads(lire(REGLAGES))
    actifs = {}
    for f in ("scripts/bdd/data/systemes.json", "scripts/bdd/data/essai/systemes.json"):
        actifs.update({n: v for n, v in _plats(json.loads(lire(f))).items()})
    code = lire(AMBIANCE).decode()
    code = remplacer(code, 'preload("res://scripts/ambiance_matieres.gd")', 'preload("res://jeu/vide.gd")')
    code = remplacer(code, 'preload("res://scripts/dome_magique.gd")', 'preload("res://jeu/vide.gd")')
    code = remplacer(code, 'extends Node3D\n', 'extends Node3D\nconst Catalogue := preload("res://jeu/catalogue.gd")\n')
    if 'load(r["images"]' not in code:
        raise ValueError("scripts/ambiance.gd ne charge plus ses images de la meme facon")
    code = code.replace(' load(r["images"]', ' Catalogue.image(r["images"]')
    fichiers = {AMBIANCE: code.encode(), REGLAGES: lire(REGLAGES), "scripts/ambiance_ciel.gdshader": lire("scripts/ambiance_ciel.gdshader"),
                "jeu/vide.gd": VIDE.encode(), "jeu/lumiere.tscn": eclairage(lire(SCENE).decode()).encode(),
                "jeu/catalogue.gd": (CATALOGUE % json.dumps(sorted(n for n, v in actifs.items() if v is True and n not in ("matieres_sobres", "dome_magique")))).encode()}
    for chemin in reglages["ciel"]["images"].values():
        chemin = chemin[len("res://"):]
        fichiers[chemin] = lire(chemin)
    fichiers["jeu/version.txt"] = b"du depot"
    for nom, contenu in fichiers.items():
        os.makedirs(os.path.dirname(projet + "/" + nom), exist_ok=True)
        with open(projet + "/" + nom, "wb") as f:
            f.write(contenu)


def _plats(d):
    r = {}
    for n, v in d.items():
        r.update(_plats(v)) if isinstance(v, dict) else r.__setitem__(n, v)
    return r

