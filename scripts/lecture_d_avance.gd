extends Node
## =============================================================================
## lecture_d_avance.gd — Lire avant le combat ce que le combat lira
## =============================================================================
## Un son, une image, un effet est lu sur le disque la première fois qu'on en a besoin, et
## tout le jeu l'attend : au premier coup porté, puis à la première mort. Ici, tout est lu en
## tâche de fond (lecture_de_fond.gd), une fois la carte affichée.
##
## Trois listes : scripts/chargements/lieux/combat.json, écrite par outils/lister_combat.gd,
## les bruitages de sons.json et les icônes des sorts. Un fichier absent des listes est lu
## comme avant ; un fichier disparu est sauté.
## Système « lecture_d_avance », posé par player.gd.

const LectureDeFond := preload("res://scripts/lecture_de_fond.gd")
const SYSTEME := "lecture_d_avance"
const NOM := "LectureDAvance"
const LISTE := "combat"
const HORS_BRUITAGES := ["Musique", "Ambiance"]  # longs, et déjà lus par leurs boucles

var lecture: Node  # null tant que l'écran de chargement est là


static func poser(heros: Node) -> void:
	if not Catalogue.systeme_actif(SYSTEME):
		return
	var avance: Node = new()
	avance.name = NOM
	heros.add_child(avance)


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	# L'écran de chargement d'abord : ici, rien ne presse.
	if get_tree().get_first_node_in_group("prechauffage") != null:
		return
	set_process(false)
	lecture = LectureDeFond.pour(self, LISTE, en_plus(get_node("/root/Sons").evenements))


## Ce que la liste n'a pas : les bruitages de [param evenements] et les icônes des sorts, sans
## doublon.
static func en_plus(evenements: Dictionary) -> Array[String]:
	var chemins := {}
	for fiche: Dictionary in evenements.values():
		if not fiche.get("bus", "") in HORS_BRUITAGES:
			for chemin: String in fiche.get("fichiers", []):
				chemins[chemin] = true
	for capacite: Dictionary in Catalogue.lister_capacites():
		chemins[capacite.get("icone", "")] = true
	chemins.erase("")
	for chemin in LectureDeFond.liste(LISTE):
		chemins.erase(chemin)
	var fichiers: Array[String] = []
	fichiers.assign(chemins.keys())
	return fichiers
