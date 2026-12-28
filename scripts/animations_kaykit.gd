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


## Ajoute à [param lecteur] une bibliothèque [param nom_bibliotheque] contenant
## les animations [param noms], pour le squelette trouvé sous [param modele].
## Les animations listées dans [param en_boucle] tournent sans fin, les autres
## sont jouées une seule fois. [param fichiers] : où les chercher.
## Renvoie false si le modèle n'a pas de squelette.
static func charger(lecteur: AnimationPlayer, modele: Node, nom_bibliotheque: String,
		noms: Array, en_boucle: Array, fichiers := FICHIERS_ANIMATIONS) -> bool:
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return false
	var racine_anim := lecteur.get_node(lecteur.root_node)
	var chemin_squelette := str(racine_anim.get_path_to(squelettes[0]))

	var bibliotheque := AnimationLibrary.new()
	for chemin in fichiers:
		var temporaire: Node = (load(chemin) as PackedScene).instantiate()
		var sources := temporaire.find_children("*", "AnimationPlayer", true, false)
		if not sources.is_empty():
			var source := sources[0] as AnimationPlayer
			for nom in noms:
				if bibliotheque.has_animation(nom) or not source.has_animation(nom):
					continue
				var anim := source.get_animation(nom).duplicate(true) as Animation
				# À l'envers, car on retire des pistes en cours de route.
				for i in range(anim.get_track_count() - 1, -1, -1):
					var os := anim.track_get_path(i).get_concatenated_subnames()
					if os != "":
						# Les squelettes ont des os de contrôle (IK) en plus.
						if (squelettes[0] as Skeleton3D).find_bone(os) < 0:
							anim.remove_track(i)
							continue
						# Les esquives déplacent l'os "root" : c'est le jeu qui
						# déplace le personnage, pas le clip.
						if os == "root" and String(nom).begins_with("Dodge_") \
								and Catalogue.systeme_actif("animations_vivantes") \
								and anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
							anim.remove_track(i)
							continue
						anim.track_set_path(i, NodePath(chemin_squelette + ":" + String(os)))
				# Aucun os en commun : un clip vide figerait le personnage en silence.
				if anim.get_track_count() == 0:
					continue
				anim.loop_mode = Animation.LOOP_LINEAR if nom in en_boucle else Animation.LOOP_NONE
				bibliotheque.add_animation(nom, anim)
		temporaire.free()

	for nom in noms:
		if not bibliotheque.has_animation(nom):
			push_warning("animations_kaykit.gd : animation '%s' introuvable" % nom)
	lecteur.add_animation_library(nom_bibliotheque, bibliotheque)
	return true
