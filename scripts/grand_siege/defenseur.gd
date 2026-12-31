extends Node3D
## =============================================================================
## defenseur.gd — Un des nôtres : il tient son poste, tombe, se relève, court à la salle
## =============================================================================
## Il gagne du temps, il ne gagne pas le combat : les ennemis montés au poste le frappent avant
## de s'en prendre au feu ; ses coups comptent un peu. Ceux « de réserve » tiennent le parvis.
## À terre, un clic droit le relève. Le mur tombé, ceux qui sont debout courent à la grande salle,
## et sa porte tient plus longtemps avec chacun d'eux. À l'aube, ils reviennent au bord du second
## mur voir l'armée s'en aller.
## Il n'a pas de collision : dans l'escalier ou sur le mur, il ne bloque jamais le héros.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Calques := preload("res://scripts/calques.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const MAINS := ["Hand.R_47", "Hand_R_47"]  # l'os de la main qui porte la torche : l'import peut changer le point
const TETE := "Head_0"
const PIED := "Foot"
const HAUTEUR_TETE := 1.5    # m, du sol à la base du crâne : 1,82 m avec le casque
const CHEVILLE := 0.09       # m : l'os du pied est au-dessus de la semelle
const MANCHE := 0.62         # m : le bois de la torche, de la flamme à sous la main
const FACE_A := 3.2          # m : un ennemi plus près, il se bat
const REVOIT_S := 0.2        # s : il cherche qui il a en face cinq fois par seconde, pas soixante
const RATTRAPE_M_S := 11.0   # en courant, ses pieds rejoignent le sol à cette vitesse au plus

enum Etat { DEBOUT, A_TERRE, COURT, A_LA_SALLE }

signal tombe
signal releve

var nuit: Node3D
var poste: Node3D             # null : il est de réserve
var de_reserve := false
var a_la_porte := false       # derrière la grande porte, dans la cour basse
var place := Vector3.ZERO     # à son poste
var a_la_salle := Vector3.ZERO
var etat := Etat.DEBOUT
var cible: Node3D

var _regles: Dictionary
var _corps: Node3D
var _lecteur: AnimationPlayer
var lecteur: AnimationPlayer:   # pour gestes_lointains.gd
	get: return _lecteur
var _feu: Node3D
var _main: Node3D
var _route := PackedVector3Array()
var _point := 0
var _sur_la_route := Vector3.ZERO  # où il en est du chemin, qui passe parfois au-dessus du sol
var _but := Vector3.ZERO      # où il court
var _puis := Etat.DEBOUT      # ce qu'il y sera
var _regarde := Vector3.INF
var _alerte := 0.0
var _geste := 0.0             # où en est son geste « coupe », de 0 à 1
var _proche: Node3D = null    # le vrai ennemi qu'il a en face
var _simple: Variant = null   # à défaut, celui de la foule (flot.gd)
var _revoit_dans := (get_instance_id() % 10) / 10.0 * REVOIT_S  # chacun son tour
var _face := ""               # contre qui il se bat, pour le journal de sa chute
var _frappe_par := {}         # qui l'a frappé depuis qu'il est debout : combien de coups
var _dernier := ""            # le dernier qui l'a frappé


func _ready() -> void:
	_regles = nuit.reglages["defenseurs"]
	position = place
	_corps = Forteresse.vue("garde/garde")
	add_child(_corps)
	_habiller()
	_lecteur = _corps.find_child("AnimationPlayer", true, false)
	add_to_group(&"gestes_lointains")  # loin de la caméra, ses gestes avancent moins souvent
	for geste: String in ["attente", "marche", "course", "coupe"]:
		_lecteur.get_animation(geste).loop_mode = Animation.LOOP_LINEAR
	_prendre_en_main()
	cible = CibleDeMission.poser(self, "un défenseur", int(_regles["vie"]), 0.35)
	cible.touchee.connect(_frappe)
	cible.detruite.connect(func(_de: Node3D) -> void: _tomber())
	ZoneACliquer.poser(self, Vector3(1.8, 1.2, 1.8), 2.8, _texte, _relever)
	_jouer("attente")
	_lecteur.seek(nuit.hasard.randf() * 2.0)


# Le modèle vient d'ailleurs : il prend notre taille, et une armure ternie par la pluie.
func _habiller() -> void:
	var os: Skeleton3D = _corps.find_children("*", "Skeleton3D", true, false)[0]
	var tete := os.find_bone(TETE)
	# Ses pieds ne sont pas à l'origine du modèle : on mesure du pied à la tête, puis on le pose.
	var ici := global_transform.affine_inverse() * os.global_transform
	var haut := (ici * os.get_bone_global_rest(tete)).origin.y
	var bas := haut
	for i in os.get_bone_count():
		if os.get_bone_name(i).begins_with(PIED):
			bas = minf(bas, (ici * os.get_bone_global_rest(i)).origin.y)
	var facteur := (HAUTEUR_TETE - CHEVILLE) / maxf(haut - bas, 0.01)
	_corps.scale *= facteur
	_corps.position.y = CHEVILLE - bas * facteur
	_main = BoneAttachment3D.new()
	_main.bone_name = MAINS[0] if os.find_bone(MAINS[0]) >= 0 else MAINS[1]
	os.add_child(_main)
	for vue: MeshInstance3D in _corps.find_children("*", "MeshInstance3D", true, false):
		vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in vue.mesh.get_surface_count():
			var terne := vue.mesh.surface_get_material(i).duplicate() as BaseMaterial3D
			terne.albedo_color = Color(0.42, 0.43, 0.46)
			terne.roughness = 0.55
			terne.metallic = minf(terne.metallic, 0.4)
			vue.set_surface_override_material(i, terne)


# Ce qu'il porte ; l'archer prend autre chose (archer.gd).
func _prendre_en_main() -> void:
	_feu = Flamme.poser(self, Vector3(0.45, 1.5, -0.3), 0.42)
	_emmancher()


# Le bois de la torche, sous la flamme : une tige et sa tête noircie.
func _emmancher() -> void:
	for part: Array in [[MANCHE, 0.022, Color(0.16, 0.10, 0.06), 0.0], [0.13, 0.042, Color(0.03, 0.025, 0.02), 0.09]]:
		var bois := CylinderMesh.new()
		bois.height = part[0]
		bois.top_radius = part[1] * 1.25
		bois.bottom_radius = part[1]
		bois.radial_segments = 8
		bois.rings = 1
		var matiere := StandardMaterial3D.new()
		matiere.albedo_color = part[2]
		matiere.roughness = 0.9
		bois.material = matiere
		var vue := MeshInstance3D.new()
		vue.mesh = bois
		vue.position.y = part[3] - part[0] / 2.0
		vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_feu.add_child(vue)


func debout() -> bool:
	return etat != Etat.A_TERRE


## Il lève son feu et regarde là-bas : c'est ainsi qu'on apprend où va la prochaine échelle.
func alerter(ou: Vector3) -> void:
	_regarde = ou
	_alerte = float(_regles["alerte_s"])


func _physics_process(delta: float) -> void:
	_alerte = maxf(_alerte - delta, 0.0)
	match etat:
		Etat.DEBOUT, Etat.A_LA_SALLE:
			_tenir(delta)
		Etat.COURT:
			_courir(delta)
	_porter_le_feu()


func _tenir(delta: float) -> void:
	_revoit_dans -= delta
	if _revoit_dans <= 0.0 or not _en_face_encore():
		_revoit_dans = REVOIT_S
		_chercher_en_face()
	var proche: Node3D = _proche
	var simple: Variant = _simple
	if proche != null or simple != null:
		_tourner((proche.global_position if proche != null else simple.ou) - global_position, delta)
		_se_battre(proche, simple, delta)
	else:
		_lecteur.speed_scale = 1.0
		_tourner(_regarde - global_position if _alerte > 0.0 else Vector3.FORWARD, delta)
		_jouer("attente")


# Celui qu'il a en face est-il encore debout, et à portée ?
func _en_face_encore() -> bool:
	if _proche != null:
		return is_instance_valid(_proche) and _proche.est_vivant() and _proche.global_position.distance_to(global_position) < FACE_A
	return _simple == null or _simple.mort < 0.0 and nuit.flot.soldats.has(_simple) and _simple.ou.distance_to(global_position) < FACE_A


# Le vrai le plus proche ; à défaut, le plus proche de la foule. Pas à chaque image : ils sont plus de trente.
func _chercher_en_face() -> void:
	_proche = null
	_simple = null
	var loin := FACE_A
	for ennemi: Node3D in nuit.vivants():
		var a := ennemi.global_position.distance_to(global_position)
		if a < loin:
			loin = a
			_proche = ennemi
	if _proche == null:
		_simple = nuit.flot.le_plus_pres(global_position, FACE_A)
	_face = get_node("/root/Debug").id_de(_proche) if _proche != null else "le soldat %d de la foule" % _simple.numero if _simple != null else ""


# Son geste « coupe » dure « frappe_s » ; le coup porte quand la lame passe (« coup_part » du geste). Le temps du
# coup se compte ici : loin de l'image, son corps bouge moins souvent (gestes_lointains.gd), pas ses coups.
func _se_battre(ennemi: Node3D, simple: Variant, delta: float) -> void:
	if _lecteur.current_animation != "coupe":
		_jouer("coupe")
		_geste = 0.0
	var dure := float(_regles["frappe_s"])
	_lecteur.speed_scale = _lecteur.current_animation_length / dure
	var avant := _geste
	_geste += delta / dure
	var lame := float(_regles["coup_part"])
	var passe := avant < lame and _geste >= lame
	_geste = fmod(_geste, 1.0)
	if passe:
		_donner_un_coup(ennemi, simple)


func _donner_un_coup(ennemi: Node3D, simple: Variant) -> void:
	var part := float(_regles["frappe_part"])
	if simple != null:
		nuit.flot.blesser(simple, part, "un défenseur", "sa lance")
		nuit.compter_un_coup("nos lances", simple.mort >= 0.0)
	elif nuit.est_un_soldat(ennemi):
		nuit.blesser(ennemi, maxi(roundi(ennemi.pv_max * part), 1), "un défenseur", "sa lance")
		nuit.compter_un_coup("nos lances", not ennemi.est_vivant())
	else:  # un chef ou une brute : sa lance n'y fait rien
		nuit.noter("un défenseur frappe %s : sa lance n'y fait rien" % get_node("/root/Debug").id_de(ennemi))
	marquer_le_coup(ennemi, simple, global_position)


## Ce qu'on voit d'un coup des nôtres : une gerbe d'éclats sur l'os ou le fer, et il recule.
func marquer_le_coup(ennemi: Node3D, simple: Variant, de: Vector3) -> void:
	var la: Vector3 = (ennemi.global_position if ennemi != null else simple.ou) + Vector3.UP * 1.15
	Effets.etincelle(nuit, la, "metal")
	var sens := (la - de) * Vector3(1, 0, 1)
	if sens.length() < 0.05:
		return
	sens = sens.normalized()
	var recul := float(_regles["recul_m"])
	if simple != null:
		simple.ou += sens * recul
	elif ennemi != null and ennemi.est_vivant():
		ennemi.repousser(sens, recul)
		var corps: Node3D = ennemi.modele_racine
		if not (corps.has_meta("bascule") and is_instance_valid(corps.get_meta("bascule"))):
			var penche := corps.create_tween()  # il plie sous le coup, puis se redresse
			corps.set_meta("bascule", penche)
			var vers := sens.rotated(Vector3.UP, -corps.global_rotation.y)
			penche.tween_property(corps, "rotation:x", 0.22 * vers.z, 0.05)
			penche.parallel().tween_property(corps, "rotation:z", -0.22 * vers.x, 0.05)
			penche.tween_property(corps, "rotation:x", 0.0, 0.3).set_ease(Tween.EASE_OUT)
			penche.parallel().tween_property(corps, "rotation:z", 0.0, 0.3).set_ease(Tween.EASE_OUT)


func _tourner(vers: Vector3, delta: float) -> void:
	vers.y = 0.0
	if vers.length() > 0.05:
		var cap := atan2(vers.x, vers.z)
		if absf(angle_difference(rotation.y, cap)) > 0.005:  # déjà tourné : rien à refaire, ni pour lui ni pour ses os
			rotation.y = rotate_toward(rotation.y, cap, delta * 6.0)


func _porter_le_feu() -> void:
	if _feu != null and _main != null and debout():
		_feu.global_position = _main.global_position + Vector3(0, 0.34 + (0.2 if _alerte > 0.0 else 0.0), 0)


func _jouer(geste: String) -> void:
	if geste != "coupe":
		_lecteur.speed_scale = 1.0
	if _lecteur.current_animation != geste:
		_lecteur.play(geste, 0.2)


# --- À terre ---------------------------------------------------------------------------

func _tomber() -> void:
	var faisait := _ce_qu_il_faisait()
	etat = Etat.A_TERRE
	if _feu != null:
		_feu.force = 0.0
	_jouer("mort")
	nuit.noter("un défenseur tombe à %s, en (%.1f, %.1f) : achevé par %s ; %s ; %s" % [_ou_il_est(), global_position.x, global_position.z,
		_dernier if _dernier != "" else "?", _coups_recus(), faisait])
	_frappe_par.clear()
	nuit.compter_un_coup("tombés des nôtres", false)
	nuit.son("defenseur_tombe", global_position)
	tombe.emit()


# Un coup reçu : un vrai ennemi par son nom ; un soldat du flot frappe sans nom (flot.gd).
func _frappe(_pv: int, de: Node3D) -> void:
	_dernier = get_node("/root/Debug").id_de(de) if de != null else "la foule"
	_frappe_par[_dernier] = int(_frappe_par.get(_dernier, 0)) + 1


func _coups_recus() -> String:
	var parts: Array[String] = []
	for qui: String in _frappe_par:
		parts.append("%s ×%d" % [qui, _frappe_par[qui]])
	return "frappé par " + ", ".join(parts) if not parts.is_empty() else "aucun coup reçu"


## Ce qu'il faisait quand il est tombé ; l'archer dit autre chose (archer.gd).
func _ce_qu_il_faisait() -> String:
	var heros: Node3D = nuit.heros()
	var loin := "le héros à %.0f m" % heros.global_position.distance_to(global_position) if heros != null else "sans héros"
	if etat == Etat.COURT:
		return "il courait, " + loin
	return ("il se battait contre %s, " % _face if _face != "" else "personne devant lui, ") + loin


func _ou_il_est() -> String:
	if global_position.z >= 20.0:
		return "la cour haute"
	return poste.fiche["nom"] if poste != null else "la grande porte"


func _peut_se_relever() -> bool:
	return etat == Etat.A_TERRE and nuit.en_cours()


func _texte() -> String:
	return "le relever" if _peut_se_relever() and not nuit.effort.occupe() else ""


func _relever() -> bool:
	return nuit.effort.commencer("relever un défenseur", float(_regles["relever_s"]), _peut_se_relever, relever)


func relever() -> void:
	if etat != Etat.A_TERRE:
		return
	cible.pv = maxi(roundi(cible.pv_max * float(_regles["part_relevee"])), 1)
	if _feu != null:
		_feu.force = 1.0
	etat = Etat.DEBOUT
	nuit.noter("un défenseur est relevé à %s" % _ou_il_est())
	releve.emit()
	if nuit.suite.mur_tombe:
		se_replier()


# --- Le repli --------------------------------------------------------------------------

func se_replier() -> void:
	if etat != Etat.DEBOUT or de_reserve:
		return
	_courir_a(a_la_salle, Etat.A_LA_SALLE)


## Un renfort : il court de la salle à [param ou], la place d'un tombé, et la tient.
func monter_a(ou: Vector3) -> void:
	place = ou
	_courir_a(ou, Etat.DEBOUT)


## Le jour se lève : il va là-bas, au bord du second mur.
func voir_l_aube(ou: Vector3) -> void:
	if etat != Etat.A_TERRE:
		_courir_a(ou, Etat.DEBOUT)


func _courir_a(ou: Vector3, puis: Etat) -> void:
	_but = ou
	_puis = puis
	_route = Navigation.pour(nuit).chemin(global_position, ou)
	_point = 0
	_sur_la_route = global_position
	etat = Etat.COURT


# La carte des chemins est une grille : entre deux points, elle peut passer un mètre au-dessus des marches.
func _sol_sous(ici: Vector3) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 0.8, ici + Vector3.DOWN * 2.5, Calques.DECOR)
	if nuit.heros() != null:
		rayon.exclude = [nuit.heros().get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(rayon).get("position", ici).y


func _courir(delta: float) -> void:
	_jouer("course")
	var reste := float(_regles["course_m_s"]) * delta
	while reste > 0.0 and _point < _route.size():
		var vers := _route[_point] - _sur_la_route
		if vers.length() <= reste:
			reste -= vers.length()
			_sur_la_route = _route[_point]
			_point += 1
		else:
			_tourner(vers, delta * 2.0)
			_sur_la_route += vers.normalized() * reste
			reste = 0.0
	var pied := move_toward(global_position.y, _sol_sous(_sur_la_route), RATTRAPE_M_S * delta)
	global_position = Vector3(_sur_la_route.x, pied, _sur_la_route.z)
	if _point >= _route.size():
		global_position = _but
		etat = _puis
		if etat == Etat.A_LA_SALLE:
			nuit.suite.accueillir()
