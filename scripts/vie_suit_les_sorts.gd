extends RefCounted
## =============================================================================
## vie_suit_les_sorts.gd — La vie des boss suit la force des sorts (éteinte par défaut)
## =============================================================================
## Une seule règle au lieu de retoucher chaque boss : sa vie est multipliée par ce qu'une
## ouverture (les sorts de data/vie_suit_les_sorts.json) retire de plus qu'avant les talents,
## au même niveau et avec la même arme. ExamenDegats.vie_pour (pas ses seuils), VieSelonNiveau (gardiens, Cethiel,
## dragons) et ennemi.gd (les boss à « tient_s ») passent par ici.
##   var vie := base * VieSuitLesSorts.facteur(niveau, colonne)   # 1.0 si éteinte
##   var vie_s := VieSuitLesSorts.avant("griffon.vie_s", vie_s)    # repris à la main : la valeur d'avant
## Éteinte, chaque fonction rend exactement ce qu'on lui donne.

const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const CHEMIN := "res://scripts/bdd/data/vie_suit_les_sorts.json"

static var _donnees := {}
## Pour un test ou un outil : null suit les données, true ou false force.
static var force: Variant = null
## Pour un outil : la colonne à prendre au lieu de l'arme en main ("" : l'arme en main).
static var colonne_forcee := ""


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _donnees


static func actif() -> bool:
	if force != null:
		return bool(force)
	return bool(donnees()["actif"]) and ForceDesSorts.actif()


## Par combien multiplier la vie d'un boss affronté au niveau [param niveau], arme de la
## colonne [param colonne] (« contact », « distance », « baton »). 1.0 si la règle est éteinte.
static func facteur(niveau: int, colonne: String) -> float:
	if not actif():
		return 1.0
	var avant: Dictionary = donnees()["avant_talents"]
	var colonne_avant := "contact" if colonne == "baton" else colonne
	var hier := 0.0
	var aujourd_hui := 0.0
	var attaque := ForceDesSorts.attaque(colonne) * _acquis(_auto(colonne), colonne, niveau)
	for id: String in donnees()["ouverture"][colonne]:
		hier += float(avant["pour_cent"].get(id, {}).get(colonne_avant, 0.0)) * float(avant["attaque"][colonne])
		aujourd_hui += ForceDesSorts.pour_cent(id, colonne) * float(ForceDesSorts.table()[id].get("fiche", {}).get("nombre", 1.0)) \
			* attaque * _acquis(id + ".degats", colonne, niveau)
	return aujourd_hui / hier if hier > 0.0 else 1.0


## La même, pour le héros de [param joueur] (le nœud /root/Joueur) au niveau [param niveau]
## (-1 : le sien).
static func facteur_du_heros(joueur: Node, niveau := -1) -> float:
	if not actif() or joueur == null:
		return 1.0
	return facteur(joueur.personnage.obtenir_niveau() if niveau < 0 else niveau,
		colonne_forcee if colonne_forcee != "" else joueur.colonne_de_l_arme())


## Un boss à « tient_s » (pnjs.json) que la règle suit.
static func est_un_boss(id_pnj: String) -> bool:
	return actif() and id_pnj in donnees()["boss"]


## [param valeur], ou sa valeur d'avant les talents si ce boss a été renforcé à la main
## (« repris_a_la_main ») et que la règle est allumée. [param sous] : la clé d'un
## tableau (un gardien dans « gardiens.vie_part »).
static func avant(cle: String, valeur: float, sous := "") -> float:
	if not actif():
		return valeur
	var ligne: Variant = donnees()["repris_a_la_main"].get(cle, null)
	if ligne is Dictionary:
		return float(ligne.get(sous, valeur))
	return valeur if ligne == null else float(ligne)


# Ce que les talents acquis en montant (talents.json, « acquis ») font à [param nom], arme
# de [param colonne] en main, au niveau [param niveau] : comme talents.gd, rien au niveau 1,
# tout au niveau de l'effet.
static func _acquis(nom: String, colonne: String, niveau: int) -> float:
	var arbre := Catalogue.arbre_talents()
	var fois := 1.0
	for effet: Dictionary in arbre.get("acquis", []):
		if not nom in effet["agit_sur"] or not effet.has("multiplie"):
			continue
		if effet.has("arme") and effet["arme"] != colonne:
			continue
		var entier := float(effet.get("au_niveau", arbre.get("acquis_au_niveau", 1)))
		var part := 1.0 if entier <= 1.0 else clampf((niveau - 1.0) / (entier - 1.0), 0.0, 1.0)
		fois *= 1.0 + (float(effet["multiplie"]) - 1.0) * part
	return fois


static func _auto(colonne: String) -> String:
	return "tir_auto.degats" if colonne == "distance" else "frappe_auto.degats"
