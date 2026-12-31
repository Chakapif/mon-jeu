extends CharacterBody3D
## =========================================================================
## pnj.gd — Base commune à tous les PNJ
## =========================================================================
## La scène ne donne qu'un identifiant ("id_pnj") : nom, niveau, points de vie,
## modèle et animations sont lus dans le catalogue (scripts/bdd/data/pnjs.json).
##
## scenes/pnj.tscn   : PNJ sans combat (marchand...), qui reste sur place.
## scenes/ennemi.tscn : PNJ hostile, ennemi.gd ajoute le combat par-dessus.

const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const FumeeDuCasque := preload("res://scripts/fumee_du_casque.gd")
const PassageLibre := preload("res://scripts/passage_libre.gd")
const GestesRealistes := preload("res://scripts/gestes_realistes.gd")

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
	donnees = _lire_la_fiche()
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
	_laisser_passer.call_deferred()  # au chargement, le joueur n'est pas encore là


func _laisser_passer() -> void:
	PassageLibre.ouvrir(self)


## Pour les sous-classes : la même créature, avec un autre corps.
func _lire_la_fiche() -> Dictionary:
	return Catalogue.obtenir_pnj(id_pnj)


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
	if donnees.get("fumee", 0.0) > 0.0:
		FumeeDuCasque.poser(modele, donnees["fumee"], lecteur)
	var noms := [anim_repos]
	# Un PNJ sans combat n'a besoin que de son animation de repos.
	if donnees["attitude"] == "hostile":
		noms += [anim_poursuite, anim_attaque, anim_touche, anim_mort]
		if not donnees["attaque"].is_empty():
			noms.append(donnees["animations"]["recul"])
	if donnees["attitude"] in ["hostile", "amical"]:
		for nom in _clips_en_plus():
			if not nom in noms:
				noms.append(nom)
	var visee := _visee()
	if visee != "" and not visee in noms:
		noms.append(visee)

	# Un modèle qui apporte ses propres animations garde les siennes.
	for autre: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		if autre.has_animation(anim_repos):
			lecteur.root_node = lecteur.get_path_to(autre.get_node(autre.root_node))
			var realistes := Catalogue.systeme_actif("gestes_realistes")
			var cle := "%s %s %s %s" % [chemin_modele, " ".join(noms), visee, realistes]
			if _bibliotheques.has(cle):
				lecteur.add_animation_library(bibliotheque_animations, _bibliotheques[cle])
				return
			var bibliotheque := AnimationLibrary.new()
			for nom in noms:
				var geste := _geste_du_corps(nom, autre)
				if geste != null and not bibliotheque.has_animation(nom):
					# Copie : l'import ne met aucune boucle, on la règle ici.
					var anim := geste.duplicate() as Animation
					var boucle: bool = nom == anim_repos or nom == anim_poursuite \
						or nom == donnees["animations"]["recul"] or nom in _boucles_en_plus()
					anim.loop_mode = Animation.LOOP_LINEAR if boucle else Animation.LOOP_NONE
					bibliotheque.add_animation(nom, anim)
			_tenir_l_arme(bibliotheque, visee)
			_bibliotheques[cle] = bibliotheque
			lecteur.add_animation_library(bibliotheque_animations, bibliotheque)
			return

	lecteur.root_node = lecteur.get_path_to(modele)
	var en_boucle := [anim_repos, anim_poursuite] + _boucles_en_plus()
	# Un ennemi KayKit : copier et rediriger ses gestes prenait un quart de seconde, à chaque
	# apparition. Ceux de la même fiche, du même modèle et des mêmes clips partagent leurs copies.
	var partage := "" if donnees["attitude"] != "hostile" else "kaykit %s %s %s | %s | %s %s %s %s" % [
		chemin_modele, id_pnj, " ".join(noms), " ".join(en_boucle), visee, Catalogue.systeme_actif("gestes_realistes"),
		Catalogue.systeme_actif("animations_vivantes"), str(donnees["equipement"])]
	if partage != "" and _bibliotheques.has(partage):
		lecteur.add_animation_library(bibliotheque_animations, _bibliotheques[partage])
		return
	AnimationsKayKit.charger(lecteur, modele, bibliotheque_animations, noms,
		en_boucle, AnimationsKayKit.FICHIERS_ANIMATIONS, false)
	_tenir_l_arme(lecteur.get_animation_library(bibliotheque_animations), visee)
	if partage != "" and lecteur.has_animation_library(bibliotheque_animations):
		_bibliotheques[partage] = lecteur.get_animation_library(bibliotheque_animations)


## Agrandit ou réduit le modèle pour qu'il mesure [param taille] mètres, pieds au sol.
func _mettre_a_la_taille(taille: float) -> void:
	var boite := AABB()
	for maille: MeshInstance3D in modele_racine.find_children("*", "MeshInstance3D", true, false):
		var locale: AABB = modele_racine.global_transform.affine_inverse() * maille.global_transform * maille.get_aabb()
		boite = locale if boite.size == Vector3.ZERO else boite.merge(locale)
	if boite.size.y > 0.01:
		var facteur := taille / boite.size.y
		modele_racine.scale = Vector3.ONE * facteur
		modele_racine.position.y = -boite.position.y * facteur


# Le geste d'une vraie personne si le système l'a, sinon celui de son modèle. null : aucun.
func _geste_du_corps(nom: String, autre: AnimationPlayer) -> Animation:
	if autre.has_animation(nom) and _garde_son_geste(nom):
		return autre.get_animation(nom)
	var racine := autre.get_node(autre.root_node)
	var squelettes := racine.find_children("*", "Skeleton3D", true, false)
	var geste: Animation = null
	if not squelettes.is_empty():
		geste = GestesRealistes.pour(nom, squelettes[0], str(racine.get_path_to(squelettes[0])), _maniere_de_bouger())
	return geste if geste != null or not autre.has_animation(nom) else autre.get_animation(nom)


# Vrai : ce geste reste celui du modèle.
func _garde_son_geste(_nom: String) -> bool:
	return false


# Sa manière de bouger : les morts-vivants se tiennent voûtés (animations.json).
func _maniere_de_bouger() -> String:
	return ""


# Le clip qui tient son arme en joue, "" pour une arme tenue au bout du bras.
func _visee() -> String:
	if donnees.get("armes_dans_le_modele", false):
		return ""
	for objet: Dictionary in donnees["equipement"]:
		var tenue := ArmeEnMain.tenue(_fiche(objet))
		var clip := str(tenue.get("visee", tenue.get("haut", "")))
		if clip != "":
			return clip
	return ""


# La fiche (objets.json) de l'arme que cet équipement représente, {} sans "objet".
# Système éteint, {} aussi : redressée mais pas en joue, elle viserait le sol.
func _fiche(objet: Dictionary) -> Dictionary:
	var fiche := Catalogue.obtenir_objet(str(objet.get("objet", "")))
	return {} if ArmeEnMain.eteinte(fiche) else fiche


# Il reste en joue au repos, en courant, en reculant et quand il est touché ; le
# tir et la mort gardent leurs gestes.
func _tenir_l_arme(bibliotheque: AnimationLibrary, visee: String) -> void:
	if visee == "":
		return
	for clip in bibliotheque.get_animation_list():
		if bibliotheque.get_animation(clip).loop_mode != Animation.LOOP_NONE or clip.begins_with("Hit_"):
			ArmeEnMain.tenir_pendant(bibliotheque, clip, visee)


## Accroche armes et boucliers aux os : ils suivent ainsi les animations. Une
## arme qui a un "objet" se tient comme lui dans les mains du héros.
func _equiper(modele: Node) -> void:
	_changer_d_arme(modele)
	if donnees.get("armes_dans_le_modele", false):
		return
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
		piece.position = Vector3(place[0], place[1], place[2])
		ArmeEnMain.redresser(piece, objet if objet.has("rotation_degres") else _fiche(objet))
		attache.add_child(piece)


## « arme_en_main » : une autre arme dans la main d'un modèle sculpté avec les siennes. Les
## maillages de « cache » (son arme d'origine) disparaissent ; la nouvelle va sur l'os « os »,
## debout comme celles de KayKit (outils/squelettes/hache_en_main.py), « rotation_degres » en plus.
func _changer_d_arme(modele: Node) -> void:
	var arme: Dictionary = donnees.get("arme_en_main", {})
	if arme.is_empty():
		return
	for nom in arme.get("cache", []):
		for maille: Node in modele.find_children(str(nom), "MeshInstance3D", true, false):
			(maille as MeshInstance3D).visible = false
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	var scene := load(str(arme["modele"])) as PackedScene
	if squelettes.is_empty() or scene == null or squelettes[0].find_bone(str(arme["os"])) < 0:
		push_warning("pnj.gd : arme impossible à mettre en main pour '%s' : %s" % [id_pnj, arme])
		return
	var attache := BoneAttachment3D.new()
	attache.name = "ArmeEnMain"
	attache.bone_name = str(arme["os"])
	squelettes[0].add_child(attache)
	var piece := scene.instantiate() as Node3D
	var angles: Array = arme.get("rotation_degres", [0, 0, 0])
	piece.rotation_degrees = Vector3(angles[0], angles[1], angles[2])
	attache.add_child(piece)


func _jouer(nom: String, depuis_le_debut := false) -> void:
	var complet := bibliotheque_animations + "/" + nom
	if not lecteur.has_animation(complet):
		return
	if depuis_le_debut:
		lecteur.stop()
	lecteur.play(complet)
