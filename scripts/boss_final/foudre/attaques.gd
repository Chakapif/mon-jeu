extends Node3D
## =============================================================================
## attaques.gd — Ce que lance l'Élémentaire, toujours annoncé 2,5 s avant
## =============================================================================
##   boule   jaune : la parer change la charge portée, l'esquiver la garde
##   cases   une case sur deux s'allume (arene.gd fait la décharge)
## Les éclairs rouges sont dans eclairs_du_ciel.gd. Ce script dit qui est touché ; la
## plateforme décide de la punition.

signal touche(joueur: Node3D, esprit: String, erreur: String)
signal paree(joueur: Node3D)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Boule := preload("res://scripts/boss_final/foudre/boule.gd")

const MARGE_S := 0.5  # pour que le journal ne juge pas l'attaque avant qu'elle tombe

var joueurs: Array = []
var arene: Node3D
## Celui que nomme le journal de partie, quel que soit le morceau qui tire.
var auteur: Node3D
## Rend vrai pour un joueur que rien ne touche.
var epargne := Callable()

var _r: Dictionary = Formes.reglages()["attaques"]
var _parite := 0


## Lance [param nom] depuis [param source] vers [param cible].
func lancer(nom: String, source: Node3D, cible: Node3D) -> void:
	match nom:
		"cases":
			_parite = 1 - _parite
			arene.allumer(arene.damier(_parite))
			_au_journal("terre/case", float(_r["annonce_s"]))
		"boule":
			var lancee := boule(source.global_position + Vector3.UP * 2.0, cible)
			if source.has_method("geste"):
				source.geste("coupe", lancee.part_dans())
		_:
			push_warning("attaques.gd : attaque inconnue « %s »" % nom)


## Tout ce qui est en vol disparaît.
func effacer() -> void:
	for boule_en_vol in boules():
		boule_en_vol.queue_free()


func boules() -> Array:
	return get_children().filter(func(n: Node) -> bool: return n is Boule and not n.is_queued_for_deletion())


func boule(depuis: Vector3, cible: Node3D) -> Node3D:
	var nouvelle := Boule.new()
	nouvelle.joueurs = joueurs
	nouvelle.epargne = epargne
	nouvelle.paree.connect(paree.emit)
	nouvelle.touche.connect(func(joueur: Node3D) -> void: touche.emit(joueur, "eau", "boule"))
	add_child(nouvelle)
	nouvelle.lancer(depuis, cible, float(_r["annonce_s"]))
	_au_journal("eau/boule", nouvelle.part_dans() + float(_r["boule"]["vie_s"]))
	return nouvelle


# « lancée », puis « touchée » ou « évitée ». Le nom est celui de la punition.
func _au_journal(nom: String, dans_s: float) -> void:
	if auteur != null:
		get_node("/root/Debug").noter_attaque(auteur, nom, dans_s + MARGE_S)
