extends Node3D
## =============================================================================
## partie_suivante.gd — Il pleut. L'enfant du village a grandi.
## =============================================================================
## Histoire, après la fin (quête 18) : posé à chaque ouverture de carte par
## a_l_ouverture.json, pour un héros neuf d'un compte qui a vu la fin
## (« compte:fin_vue », et pas « fait:18_le_nord_s_endort »). L'enfant est assis au bord
## de la route, là où Maëlle attendait ; il ne parle pas et ne bouge pas. Maëlle, elle,
## se tient un peu plus loin : sans elle, la première quête n'aurait personne
## (choix provisoire). Places et allure : « partie_suivante » des « reglages » de la
## fiche 18.

const Outils := preload("res://scripts/histoire/acte4/outils_acte4.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const MODELE := "res://assets/kaykit/adventurers/Characters/gltf/Ranger.glb"
const GESTES := "res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_Simulation.glb"
const ASSIS := "Sit_Floor_Idle"


## Appelé par l'histoire à l'ouverture de la carte.
func ouvrir(deroulement) -> void:
	name = "EnfantAuBordDeLaRoute"
	var fiche := Recit.par_numero(18, deroulement.dossier)
	var r: Dictionary = fiche.get("reglages", {}).get("partie_suivante", {})
	var maelle := Outils.pnj(self, Recit.pnj_de("maelle"))
	if maelle == null:
		Outils.noter(self, "partie suivante : pas de Maëlle sur cette carte, l'enfant n'y est pas")
		queue_free()
		return
	var place := maelle.global_position
	var ecart := Outils.vers_vecteur(r.get("maelle_recule", [3.0, 0.0, -2.0]))
	maelle.set_meta(&"place_d_origine", maelle.global_transform)  # relever_sur_place.gd : sinon elle reculerait à chaque mort
	maelle.global_position = place + ecart
	global_position = place
	rotation_degrees.y = float(r.get("cap_deg", 200.0))
	_habiller(float(r.get("taille", 0.92)))
	Outils.noter(self, "partie suivante : l'enfant est assis au bord de la route, en (%.0f, %.0f, %.0f) ; Maëlle un peu plus loin" % [place.x, place.y, place.z])


func _habiller(taille: float) -> void:
	if not ResourceLoader.exists(MODELE):
		Outils.silhouette(self, Vector3.ZERO, "a_genoux", Color(0.2, 0.18, 0.16), 1.6)
		return
	var corps: Node3D = (load(MODELE) as PackedScene).instantiate()
	corps.scale = Vector3.ONE * taille
	add_child(corps)
	var lecteur := corps.find_children("*", "AnimationPlayer", true, false).front() as AnimationPlayer \
		if not corps.find_children("*", "AnimationPlayer", true, false).is_empty() else null
	if lecteur == null:
		lecteur = AnimationPlayer.new()
		corps.add_child(lecteur)
		lecteur.root_node = NodePath("..")
	if ResourceLoader.exists(GESTES) and AnimationsKayKit.charger(lecteur, corps, "enfant", [ASSIS], [ASSIS], [GESTES], false) \
			and lecteur.has_animation("enfant/" + ASSIS):
		lecteur.play("enfant/" + ASSIS)
