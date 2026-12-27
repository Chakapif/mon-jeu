extends CharacterBody3D
## =========================================================================
## pnj.gd — Base commune à tous les PNJ
## =========================================================================
## La scène ne donne qu'un identifiant ("id_pnj") : nom, niveau, points de vie,
## modèle et animations sont lus dans le catalogue (scripts/bdd/data/pnjs.json).
##
## scenes/pnj.tscn   : PNJ sans combat (marchand...), qui reste sur place.
## scenes/ennemi.tscn : PNJ hostile, ennemi.gd ajoute le combat par-dessus.

## Identifiant de l'entrée dans pnjs.json.
@export var id_pnj: String = ""

var donnees: Dictionary      # l'entrée du catalogue, lecture seule
var personnage: Personnage

var chemin_modele: String
var decalage_orientation: float  # radians, si le modèle regarde du mauvais côté
var anim_repos: String
var anim_poursuite: String
var anim_attaque: String
var anim_touche: String
var anim_mort: String
var bibliotheque_animations := "pnj"

# Les copies d'animations sont les mêmes pour tous les PNJ d'un modèle : les
# refaire à chaque apparition ferait un à-coup.
static var _bibliotheques := {}

@onready var modele_racine: Node3D = $Modele
@onready var lecteur: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	add_to_group("pnj")
	donnees = Catalogue.obtenir_pnj(id_pnj)
	if donnees.is_empty():
		push_error("pnj.gd : PNJ inconnu '%s' (voir pnjs.json)" % id_pnj)
		donnees = Catalogue.completer_pnj({"id": id_pnj})
	chemin_modele = donnees["modele"]
	decalage_orientation = donnees["orientation"]
	var animations: Dictionary = donnees["animations"]
	anim_repos = animations["repos"]
	anim_poursuite = animations["poursuite"]
	anim_attaque = animations["attaque"]
	anim_touche = animations["touche"]
	anim_mort = animations["mort"]
	_varier_les_animations()
	personnage = Personnage.new(donnees["nom"], donnees["niveau"], donnees["points_de_vie"], 0)
	_installer_modele()
	_jouer(anim_repos)


## Pour les sous-classes : changer de clips avant qu'ils soient chargés.
func _varier_les_animations() -> void:
	pass


func _clips_en_plus() -> Array:
	return []


func _boucles_en_plus() -> Array:
	return []


func _installer_modele() -> void:
	var scene := load(chemin_modele) as PackedScene if chemin_modele != "" else null
	if scene == null:
		push_warning("pnj.gd : modèle introuvable pour '%s' : %s" % [id_pnj, chemin_modele])
		return
	var modele := scene.instantiate()
	modele_racine.add_child(modele)
	_equiper(modele)
	var noms := [anim_repos]
	# Un PNJ sans combat n'a besoin que de son animation de repos.
	if donnees["attitude"] == "hostile":
		noms += [anim_poursuite, anim_attaque, anim_touche, anim_mort]
		if not donnees["attaque"].is_empty():
			noms.append(donnees["animations"]["recul"])
		for nom in _clips_en_plus():
			if not nom in noms:
				noms.append(nom)

	# Un modèle qui apporte ses propres animations garde les siennes.
	for autre: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		if autre.has_animation(anim_repos):
			lecteur.root_node = lecteur.get_path_to(autre.get_node(autre.root_node))
			var cle := chemin_modele + " " + " ".join(noms)
			if _bibliotheques.has(cle):
				lecteur.add_animation_library(bibliotheque_animations, _bibliotheques[cle])
				return
			var bibliotheque := AnimationLibrary.new()
			for nom in noms:
				if autre.has_animation(nom) and not bibliotheque.has_animation(nom):
					# Copie : l'import ne met aucune boucle, on la règle ici.
					var anim := autre.get_animation(nom).duplicate() as Animation
					var boucle: bool = nom == anim_repos or nom == anim_poursuite \
						or nom == donnees["animations"]["recul"] or nom in _boucles_en_plus()
					anim.loop_mode = Animation.LOOP_LINEAR if boucle else Animation.LOOP_NONE
					bibliotheque.add_animation(nom, anim)
			_bibliotheques[cle] = bibliotheque
			lecteur.add_animation_library(bibliotheque_animations, bibliotheque)
			return

	lecteur.root_node = lecteur.get_path_to(modele)
	AnimationsKayKit.charger(lecteur, modele, bibliotheque_animations, noms,
		[anim_repos, anim_poursuite, donnees["animations"].get("recul", "")] + _boucles_en_plus())


## Accroche armes et boucliers aux os : ils suivent ainsi les animations.
## Les modèles KayKit sont faits pour l'os "handslot", sans réglage.
func _equiper(modele: Node) -> void:
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	for objet: Dictionary in donnees["equipement"]:
		var scene := load(objet["modele"]) as PackedScene
		if squelettes.is_empty() or scene == null \
				or squelettes[0].find_bone(objet["os"]) < 0:
			push_warning("pnj.gd : objet impossible à accrocher pour '%s' : %s" % [id_pnj, objet])
			continue
		var attache := BoneAttachment3D.new()
		attache.bone_name = objet["os"]
		squelettes[0].add_child(attache)
		var piece: Node3D = scene.instantiate()
		# Décalage facultatif, pour un objet porté ailleurs que dans la main.
		var place: Array = objet.get("position", [0, 0, 0])
		var angles: Array = objet.get("rotation_degres", [0, 0, 0])
		piece.position = Vector3(place[0], place[1], place[2])
		piece.rotation_degrees = Vector3(angles[0], angles[1], angles[2])
		attache.add_child(piece)


func _jouer(nom: String, depuis_le_debut := false) -> void:
	var complet := bibliotheque_animations + "/" + nom
	if not lecteur.has_animation(complet):
		return
	if depuis_le_debut:
		lecteur.stop()
	lecteur.play(complet)
