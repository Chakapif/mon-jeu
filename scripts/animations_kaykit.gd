class_name AnimationsKayKit
extends RefCounted
## =========================================================================
## animations_kaykit.gd — Copie des animations KayKit sur un personnage
## =========================================================================
## Les modèles KayKit (Knight, Barbarian...) ne contiennent AUCUNE animation :
## elles sont dans les deux fichiers .glb du pack "Rig_Medium", qui utilisent
## le même squelette. On les copie donc sur l'AnimationPlayer du personnage,
## en redirigeant chaque piste vers SON squelette.
##
## Même principe que dans player.gd, mais réutilisable (ennemis, attaque).

const FICHIERS_ANIMATIONS := [
	"res://assets/kaykit/adventurers/Animations/gltf/Rig_Medium/Rig_Medium_General.glb",
	"res://assets/kaykit/adventurers/Animations/gltf/Rig_Medium/Rig_Medium_MovementBasic.glb",
	# Les attaques (1H_Melee_Attack_Chop...) sont rangées dans les squelettes.
	"res://assets/kaykit/skeletons/Characters/gltf/Skeleton_Warrior.glb",
	# L'arc : Ranged_Bow_* (noms distincts de ceux des squelettes).
	"res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_CombatRanged.glb",
]
const GestesRealistes := preload("res://scripts/gestes_realistes.gd")
## Système « gestes_realistes », réservé à la carte d'essai : les gestes de cette
## bibliothèque remplacent ceux de KayKit qui portent le même nom (même durée, même
## instant du coup). Fabriquée par outils/gestes/fabriquer_gestes.gd.
const GESTES_REALISTES := "res://assets/gestes/gestes_humains.res"

## Gardés en mémoire : sans cela, chaque ennemi qui paraît relisait tout le fichier, le jeu arrêté.
static var _realistes: AnimationLibrary


static func realistes() -> AnimationLibrary:
	if _realistes == null:
		_realistes = load(GESTES_REALISTES)
	return _realistes


## Ajoute à [param lecteur] une bibliothèque [param nom_bibliotheque] contenant
## les animations [param noms], pour le squelette trouvé sous [param modele].
## Les animations listées dans [param en_boucle] tournent sans fin, les autres
## sont jouées une seule fois. [param fichiers] : où les chercher. [param pour_le_heros] :
## faux pour un PNJ, dont le corps n'a pas les longueurs de celui du héros.
## Renvoie false si le modèle n'a pas de squelette.
static func charger(lecteur: AnimationPlayer, modele: Node, nom_bibliotheque: String,
		noms: Array, en_boucle: Array, fichiers := FICHIERS_ANIMATIONS, pour_le_heros := true) -> bool:
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return false
	var racine_anim := lecteur.get_node(lecteur.root_node)
	var chemin_squelette := str(racine_anim.get_path_to(squelettes[0]))

	var bibliotheque := AnimationLibrary.new()
	if Catalogue.systeme_actif("gestes_realistes"):
		var tous := realistes()
		for nom in noms:
			var geste: Animation = null
			if not pour_le_heros:
				geste = GestesRealistes.pour(nom, squelettes[0], chemin_squelette)
			elif tous.has_animation(nom):
				geste = tous.get_animation(nom)
			if geste != null:
				_ajouter(bibliotheque, nom, geste, squelettes[0], chemin_squelette, nom in en_boucle)
	for chemin in fichiers:
		var temporaire: Node = (load(chemin) as PackedScene).instantiate()
		var sources := temporaire.find_children("*", "AnimationPlayer", true, false)
		if not sources.is_empty():
			var source := sources[0] as AnimationPlayer
			for nom in noms:
				if bibliotheque.has_animation(nom) or not source.has_animation(nom):
					continue
				_ajouter(bibliotheque, nom, source.get_animation(nom), squelettes[0], chemin_squelette, nom in en_boucle)
		temporaire.free()

	for nom in noms:
		if not bibliotheque.has_animation(nom):
			push_warning("animations_kaykit.gd : animation '%s' introuvable" % nom)
	lecteur.add_animation_library(nom_bibliotheque, bibliotheque)
	return true


# Range dans [param bibliotheque] une copie de [param modele_anim] dont les pistes visent
# les os de [param squelette].
static func _ajouter(bibliotheque: AnimationLibrary, nom: String, modele_anim: Animation,
		squelette: Skeleton3D, chemin_squelette: String, boucle: bool) -> void:
	var anim := modele_anim.duplicate(true) as Animation
	# À l'envers, car on retire des pistes en cours de route.
	for i in range(anim.get_track_count() - 1, -1, -1):
		var os := anim.track_get_path(i).get_concatenated_subnames()
		if os != "":
			# Les squelettes ont des os de contrôle (IK) en plus.
			if squelette.find_bone(os) < 0:
				anim.remove_track(i)
				continue
			# Les esquives déplacent l'os "root" : c'est le jeu qui
			# déplace le personnage, pas le clip.
			if os == "root" and nom.begins_with("Dodge_") \
					and Catalogue.systeme_actif("animations_vivantes") \
					and anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
				anim.remove_track(i)
				continue
			anim.track_set_path(i, NodePath(chemin_squelette + ":" + String(os)))
	# Aucun os en commun : un clip vide figerait le personnage en silence.
	if anim.get_track_count() == 0:
		return
	anim.loop_mode = Animation.LOOP_LINEAR if boucle else Animation.LOOP_NONE
	bibliotheque.add_animation(nom, anim)
