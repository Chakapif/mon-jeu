extends RefCounted
## =========================================================================
## auto_attaque.gd — Le petit coup régulier d'un gros monstre
## =========================================================================
## Une part de la vie maximale du joueur (sans celle de l'équipement, qui fait
## donc tenir plus longtemps), armure déduite : jamais mortelle d'un coup à
## pleine vie. La valeur commune est dans bdd/data/auto_attaque.json ;
## une attaque peut donner la sienne ("degats_part").
##
##   const AutoAttaque := preload("res://scripts/auto_attaque.gd")
##   var degats := AutoAttaque.frapper(joueur, rarete)         # valeur commune
##   var degats := AutoAttaque.frapper(joueur, rarete, 0.05)   # sa propre part
##   var degats := AutoAttaque.frapper(joueur, rarete, -1.0, 1.5)  # commune, moitié plus fort
##
## « rarete » : l'équipement pour lequel ce monstre est réglé. Un héros qui le porte
## perd exactement la part écrite (RegleDegats.rarete_de_reference).

const CHEMIN := "res://scripts/bdd/data/auto_attaque.json"
const RegleDegats := preload("res://scripts/regle_degats.gd")


## Secondes entre deux coups : la valeur commune, sauf « intervalle_s » dans la
## fiche de l'attaque.
static func intervalle(fiche := {}) -> float:
	if fiche.has("intervalle_s"):
		return float(fiche["intervalle_s"])
	return float(JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["intervalle_s"])


## La part commune de la vie maximale.
static func part() -> float:
	return float(JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["degats_part"])


## [param joueur] : le corps du joueur (il porte CombatJoueur). Renvoie les
## dégâts envoyés, avant armure. [param force] les multiplie (boss de vague).
## [param attaque] : son nom, pour le journal.
static func frapper(joueur: Node, rarete: String, sa_part := -1.0, force := 1.0, attaque := "") -> int:
	var personnage = joueur.get_node("/root/Joueur").personnage
	var voulue := (sa_part if sa_part >= 0.0 else part()) * force
	var degats := maxi(roundi(personnage.pv_max_sans_equipement() * RegleDegats.avant_armure(voulue, rarete)), 1)
	joueur.get_node("CombatJoueur").recevoir_degats(degats, false, attaque)
	return degats
