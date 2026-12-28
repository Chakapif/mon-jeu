extends Node
## =============================================================================
## bucheron.gd — Couper les arbres : la hache, la chute, le bois, la repousse
## =============================================================================
## Système « bois » (data/systemes.json) : éteint, il retire la hache du sac et
## disparaît ; aucun arbre ne se coupe.
##
## Créé par main.gd. Un clic droit bref (reconnu par dialogue.gd) sur un tronc,
## sans ennemi ni corps sous la souris, lance la coupe. Les arbres ne sont
## touchés qu'à travers arbres.gd. Réglages : scripts/bdd/data/bois.json.

const JournalObjets := preload("res://scripts/journal_objets.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const HACHE := "hache_bucheron"
const BUCHE := "buche"
## Hauteur du fer sur le manche du modèle, en mètres.
const FER := 0.65
## Ce que le héros range pour prendre la hache à deux mains.
const RANGES := ["Equipement_arme", "Equipement_bouclier"]
const FUMEES := [
	preload("res://assets/effets/particules/smoke_01.png"),
	preload("res://assets/effets/particules/smoke_02.png"),
	preload("res://assets/effets/particules/smoke_07.png"),
]

var reglages: Dictionary = JSON.parse_string(
	FileAccess.get_file_as_string("res://scripts/bdd/data/bois.json"))

var _joueur: CharacterBody3D
var _donnees: Node  # l'autoload Joueur
var _messages: Node  # butin_joueur.gd
var _ciblage: Node
var _lecteur: AnimationPlayer

var _arbre: StaticBody3D  # l'arbre en cours de coupe
var _taille := 0.0  # sa hauteur et son bois, lus avant de cacher son dessin
var _buches := 0
var _pivot: Node3D  # sa copie, secouée puis couchée
var _caches: Array = []
var _hache: Node3D  # la hache montrée dans la main
var _depart := Vector3.ZERO
var _pv := 0
var _temps := 0.0
var _coups := 0
var _profil := 0.0  # de combien il se tourne pour frapper de côté
var _cap := 0.0  # son cap de profil
var _frappe_faite := false
var _coupes := {}  # arbre -> {reste, souche, pivot, caches}
var _en_attente := 0  # bûches qui n'entraient pas dans le sac


func configurer(joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	name = "Bucheron"
	_joueur = joueur
	_messages = messages
	_donnees = get_node("/root/Joueur")
	if not Catalogue.systeme_actif("bois"):
		# Une partie qui a déjà la hache : elle est donnée, rien n'est perdu. Le
		# système rallumé, butin_joueur.gd la redonnera.
		if _donnees.inventaire.possede(HACHE):
			_donnees.inventaire.retirer(HACHE, _donnees.inventaire.compter(HACHE))
			if _donnees.cadeaux != null:
				_donnees.cadeaux.erase(HACHE)
		queue_free()
		return
	_ciblage = joueur.get_node_or_null("Ciblage")
	if dialogue != null:
		dialogue.clic_dans_le_vide.connect(_sur_clic)


## Vrai pendant qu'on frappe un arbre.
func coupe_en_cours() -> bool:
	return _arbre != null


## Nombre de bûches que donne cet arbre debout, selon sa taille.
func buches_de(arbre: StaticBody3D) -> int:
	return clampi(roundi(Arbres.hauteur(arbre) * float(reglages["buches_par_metre"])),
		int(reglages["buches_min"]), int(reglages["buches_max"]))


# Un ennemi vivant, puis un corps à fouiller, passent avant l'arbre.
func _sur_clic(point: Vector2) -> void:
	if _ciblage != null and _ciblage.ennemi_sous(point) != null:
		return
	if _messages.clic_pour_un_corps(point):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var arbre := Arbres.sous(camera, point, [_joueur.get_rid()])
	if arbre != null:
		couper(arbre)


## Commence à couper. Renvoie false (avec un message) si ce n'est pas possible.
func couper(arbre: StaticBody3D) -> bool:
	if arbre == _arbre or not Arbres.est_debout(arbre) or _coupes.has(arbre) \
			or not _donnees.personnage.est_vivant():
		return false
	var ecart := arbre.global_position - _joueur.global_position
	var refus := ""
	if not _donnees.inventaire.possede(HACHE):
		refus = "Il faut une hache pour couper un arbre"
	elif Vector2(ecart.x, ecart.z).length() - Arbres.rayon_tronc(arbre) > float(reglages["portee"]):
		refus = "Trop loin de l'arbre"
	elif not _donnees.inventaire.peut_recevoir(BUCHE, buches_de(arbre)):
		refus = "Sac plein : pas de place pour le bois"
	if refus != "":
		_messages.message(refus, Color(1.0, 0.5, 0.4))
		return false
	interrompre()
	_arbre = arbre
	_taille = Arbres.hauteur(arbre)
	_buches = buches_de(arbre)
	_depart = _joueur.global_position
	_pv = _donnees.personnage.obtenir_pv()
	_coups = 0
	var chevalier := _joueur.get_node("Knight") as Node3D
	# De profil, le tronc sur sa droite : la lame arrive de côté et s'y arrête.
	_profil = deg_to_rad(float(reglages["profil_degres"]))
	chevalier.rotation.y = atan2(ecart.x, ecart.z) + _profil
	# Le cap aussi, sinon player.gd y ramène le chevalier pendant la coupe.
	_joueur.cap = chevalier.rotation.y - _joueur.decalage_orientation
	_cap = _joueur.cap
	_montrer_hache(chevalier)
	_commencer_coup()
	return true


## Abandonne la coupe en cours : l'arbre reste entier.
func interrompre() -> void:
	if _arbre == null:
		return
	Arbres.remettre(_caches)
	if _pivot != null:
		_pivot.queue_free()
	_finir()


func _finir() -> void:
	_arbre = null
	_pivot = null
	_caches = []
	if is_equal_approx(_joueur.cap, _cap):  # sinon le joueur s'est tourné : il garde son cap
		_joueur.cap -= _profil  # de nouveau face à l'arbre
	_ranger_hache()
	if _lecteur != null and String(_lecteur.current_animation).begins_with("bois/"):
		_lecteur.stop()
	_joueur.reprendre_animation()


func _physics_process(delta: float) -> void:
	_repousser(delta)
	if _arbre == null:
		return
	if _interrompu():
		interrompre()
		return
	_se_placer(delta)
	_temps += delta
	if not _frappe_faite and _temps >= float(reglages["delai_impact"]):
		_frappe_faite = true
		_frapper()
	elif _temps >= float(reglages["duree_coup"]):
		_commencer_coup()


# Bouger, sauter, être touché ou lancer une capacité arrête la coupe.
func _interrompu() -> bool:
	var ecart := _joueur.global_position - _depart
	if Vector2(ecart.x, ecart.z).length() > 0.15 or _joueur.velocity.y > 1.0:
		return true
	if _donnees.personnage.obtenir_pv() < _pv or not _donnees.personnage.est_vivant():
		return true
	_pv = _donnees.personnage.obtenir_pv()
	return _lecteur != null and String(_lecteur.current_animation).begins_with("combat/")


# Pendant qu'il arme son premier coup, il fait un pas vers l'arbre ou en arrière :
# la lame entre dans l'écorce, au lieu de passer devant ou derrière.
func _se_placer(delta: float) -> void:
	var reste := float(reglages["duree_placement"]) - _temps
	if _coups > 0 or reste <= 0.0:
		return
	var vers := (_arbre.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
	var ecart := vers.length() - Arbres.rayon_tronc(_arbre) - float(reglages["distance_au_tronc"])
	var avant := _joueur.global_position
	var choc := _joueur.move_and_collide(vers.normalized() * ecart * minf(delta / reste, 1.0))
	if choc != null:  # une pente : il la suit
		_joueur.move_and_collide(choc.get_remainder().slide(choc.get_normal()))
	_depart += _joueur.global_position - avant  # ce pas-là n'interrompt pas la coupe


func _commencer_coup() -> void:
	_temps = 0.0
	_frappe_faite = false
	var geste := "bois/" + str(reglages["animation"])
	if _lecteur == null or not _lecteur.has_animation(geste):
		return
	if _coups > 0:
		_lecteur.stop()
	_lecteur.play(geste, 0.15 if _coups == 0 else 0.0)


func _frapper() -> void:
	_coups += 1
	if _pivot == null:
		_pivot = Arbres.detacher(_arbre, _joueur.get_parent())
		_caches = _pivot.get_meta("caches")
	var vers := (_arbre.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
	vers = vers.normalized()
	_copeaux(_entaille(vers))
	_son("coupe_bois", _arbre.global_position)
	if _coups >= int(reglages["coups"]):
		_abattre(vers)
		return
	var axe := Vector3.UP.cross(vers).normalized()
	var secousse := _pivot.create_tween()
	for angle: float in [0.04, -0.025, 0.012, 0.0]:
		secousse.tween_property(_pivot, "quaternion", Quaternion(axe, angle), 0.07)


# Où la lame entre dans l'écorce : le fer, ramené à la surface du tronc.
func _entaille(vers: Vector3) -> Vector3:
	var pied := _arbre.global_position
	var fer := pied - vers + Vector3.UP
	if _hache != null:
		fer = _hache.global_transform * (_hache.get_child(0) as Node3D).transform * Vector3(0.0, FER, 0.0)
	var cote := ((fer - pied) * Vector3(1.0, 0.0, 1.0)).normalized()
	return Vector3(pied.x, fer.y, pied.z) + cote * Arbres.rayon_tronc(_arbre)


# Dernier coup : l'arbre ne bloque plus, la souche apparaît, il se couche à
# l'opposé du joueur, donne son bois au sol, puis s'en va dans la fumée.
func _abattre(vers: Vector3) -> void:
	var arbre := _arbre
	var pivot := _pivot
	var buches := _buches
	var rayon := Arbres.rayon_tronc(arbre)
	var taille := _taille
	Arbres.activer_collision(arbre, false)
	_coupes[arbre] = {"reste": float(reglages["repousse"]), "pivot": pivot,
		"caches": _caches, "souche": _souche(arbre)}
	_finir()
	_ouvrir_chemin.call_deferred(arbre, rayon)
	_son("arbre_tombe", arbre.global_position)

	# Couché sur le sol, même en pente : on vise le terrain sous sa cime.
	var cime := arbre.global_position + vers * taille * 0.7
	var rayon_sol := PhysicsRayQueryParameters3D.create(cime + Vector3.UP * 20.0,
		cime + Vector3.DOWN * 20.0, 1, [arbre.get_rid()])
	var sol := arbre.get_world_3d().direct_space_state.intersect_ray(rayon_sol)
	var angle := PI / 2.0
	if not sol.is_empty():
		angle -= clampf(atan2(sol.position.y - arbre.global_position.y, taille * 0.7), -0.5, 0.5)
	var axe := Vector3.UP.cross(vers).normalized()
	var chute := pivot.create_tween()
	var pencher := func(a: float) -> void: pivot.quaternion = Quaternion(axe, a)
	chute.tween_method(pencher, 0.0, angle, float(reglages["duree_chute"])) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.tween_callback(_au_sol.bind(arbre, buches))
	chute.tween_method(pencher, angle, angle - 0.08, 0.15).set_ease(Tween.EASE_OUT)
	chute.tween_method(pencher, angle - 0.08, angle, 0.18).set_ease(Tween.EASE_IN)
	chute.tween_interval(float(reglages["duree_au_sol"]))
	chute.tween_callback(func() -> void:
		var milieu := arbre.global_position + vers * taille * 0.5 + Vector3.UP * 0.8
		_fumee(milieu, vers, taille)
		pivot.queue_free())


func _au_sol(arbre: StaticBody3D, buches: int) -> void:
	_son("coupe_bois", arbre.global_position)
	_donner(buches)


# Ce qui n'entre pas (sac rempli pendant la coupe) attend qu'une place se libère.
func _donner(buches: int) -> void:
	var pris := 0
	while pris < buches and _donnees.inventaire.ramasser(BUCHE):
		pris += 1
	if pris > 0:
		JournalObjets.noter({BUCHE: pris}, "arbre coupé")
	_en_attente += buches - pris
	if pris < buches:
		_messages.message("Sac plein : %d bûche(s) t'attendent" % _en_attente, Color(1.0, 0.5, 0.4))
	else:
		_messages.message("+%d bûche(s)" % pris, Color(0.85, 0.65, 0.4))
	if pris > 0:
		get_node("/root/Debug").noter_objet("coupé", BUCHE, pris)
		get_node("/root/Sauvegarde").demander_sauvegarde()


func _ouvrir_chemin(arbre: StaticBody3D, rayon: float) -> void:
	# Différé : la collision n'est retirée qu'à la fin de l'image.
	await get_tree().physics_frame
	if _coupes.has(arbre):
		Navigation.pour(self).ouvrir(arbre, arbre.global_position, rayon)


func _repousser(delta: float) -> void:
	if _en_attente > 0 and _donnees.inventaire.peut_recevoir(BUCHE):
		var buches := _en_attente
		_en_attente = 0
		_donner(buches)
	for arbre: StaticBody3D in _coupes.keys():
		var coupe: Dictionary = _coupes[arbre]
		coupe["reste"] -= delta
		if coupe["reste"] > 0.0:
			continue
		if _occupe(arbre):
			coupe["reste"] = 5.0
			continue
		_replanter(arbre)


## Vrai si un personnage (joueur, ennemi, PNJ) se tient là où l'arbre repousse.
func _occupe(arbre: StaticBody3D) -> bool:
	var marge := Arbres.rayon_tronc(arbre) + 1.0
	var presents: Array = [_joueur]
	presents.append_array(get_tree().get_nodes_in_group("ennemis"))
	presents.append_array(get_tree().get_nodes_in_group("pnj_amicaux"))
	for personnage: Node3D in presents:
		var ecart := personnage.global_position - arbre.global_position
		if Vector2(ecart.x, ecart.z).length() < marge:
			return true
	return false


func _replanter(arbre: StaticBody3D) -> void:
	var coupe: Dictionary = _coupes[arbre]
	_coupes.erase(arbre)
	if is_instance_valid(coupe["pivot"]):
		coupe["pivot"].queue_free()
	coupe["souche"].queue_free()
	Arbres.remettre(coupe["caches"])
	Arbres.activer_collision(arbre, true)
	Navigation.pour(self).refermer(arbre)


# Les paquets d'arbres sont des ressources partagées : on les rend intacts.
func _exit_tree() -> void:
	Arbres.remettre(_caches)
	for coupe in _coupes.values():
		Arbres.remettre(coupe["caches"])


func _montrer_hache(chevalier: Node3D) -> void:
	if _lecteur == null:
		_lecteur = _joueur.get_node_or_null("AnimationPlayer")
		if _lecteur != null:
			AnimationsKayKit.charger(_lecteur, chevalier, "bois", [str(reglages["animation"])], [])
	var squelettes := chevalier.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return
	_montrer_equipement(squelettes[0], false)
	var attache := BoneAttachment3D.new()
	attache.name = "HacheBucheron"
	attache.bone_name = "handslot.r"
	squelettes[0].add_child(attache)
	var modele := ArmeEnMain.modele(Catalogue.obtenir_objet(HACHE))
	modele.position.y = float(reglages["prise"])  # la place de l'autre main
	attache.add_child(modele)
	_hache = attache


func _ranger_hache() -> void:
	if _hache == null:
		return
	_montrer_equipement(_hache.get_parent(), true)
	_hache.queue_free()
	_hache = null


func _montrer_equipement(squelette: Node, montre: bool) -> void:
	for nom: String in RANGES:
		var attache := squelette.get_node_or_null(nom) as Node3D
		if attache != null:
			attache.visible = montre


func _souche(arbre: StaticBody3D) -> Node3D:
	var rayon := float(reglages["rayon_souche_par_echelle"]) * arbre.global_basis.x.length()
	var haut := float(reglages["hauteur_souche"])
	var bois := StandardMaterial3D.new()
	bois.albedo_color = Color(0.36, 0.23, 0.13)
	var coeur := StandardMaterial3D.new()
	coeur.albedo_color = Color(0.72, 0.55, 0.33)
	var souche := Node3D.new()
	souche.name = "Souche"
	_joueur.get_parent().add_child(souche)
	souche.global_position = arbre.global_position
	for partie in [[rayon, rayon * 1.3, haut, haut / 2.0, bois],
			[rayon * 0.85, rayon * 0.85, 0.04, haut + 0.02, coeur]]:
		var forme := CylinderMesh.new()
		forme.top_radius = partie[0]
		forme.bottom_radius = partie[1]
		forme.height = partie[2]
		forme.radial_segments = 8
		forme.rings = 0
		forme.material = partie[4]
		var dessin := MeshInstance3D.new()
		dessin.mesh = forme
		dessin.position.y = partie[3]
		souche.add_child(dessin)
	return souche


func _copeaux(position: Vector3) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.75, 0.56, 0.32)
	var eclat := BoxMesh.new()
	eclat.size = Vector3(0.14, 0.05, 0.09)
	eclat.material = matiere
	var effet := _effet(eclat, 10, 0.6, position)
	effet.direction = Vector3.UP
	effet.spread = 75.0
	effet.initial_velocity_min = 2.0
	effet.initial_velocity_max = 4.0
	effet.gravity = Vector3(0.0, -12.0, 0.0)
	effet.angle_max = 360.0
	effet.emitting = true


# Un nuage brun le long du tronc couché, qui cache sa disparition.
func _fumee(position: Vector3, vers: Vector3, taille: float) -> void:
	for texture: Texture2D in FUMEES:
		var matiere := StandardMaterial3D.new()
		matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		matiere.billboard_keep_scale = true
		matiere.vertex_color_use_as_albedo = true
		matiere.albedo_texture = texture
		var carre := QuadMesh.new()
		carre.size = Vector2.ONE * taille * 0.45
		carre.material = matiere
		var effet := _effet(carre, 6, float(reglages["duree_fumee"]), position)
		effet.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		var demi := vers.abs() * taille * 0.4
		effet.emission_box_extents = Vector3(maxf(demi.x, 0.5), 0.4, maxf(demi.z, 0.5))
		effet.direction = Vector3.UP
		effet.spread = 90.0
		effet.initial_velocity_min = 0.3
		effet.initial_velocity_max = 1.0
		effet.gravity = Vector3(0.0, 0.4, 0.0)
		var teinte := Gradient.new()
		teinte.set_color(0, Color(0.42, 0.28, 0.16, 0.95))
		teinte.set_color(1, Color(0.55, 0.42, 0.28, 0.0))
		effet.color_ramp = teinte
		effet.emitting = true


# Particules à un seul tir, qui se retirent d'elles-mêmes.
func _effet(forme: Mesh, nombre: int, duree: float, position: Vector3) -> CPUParticles3D:
	var effet := CPUParticles3D.new()
	effet.emitting = false
	effet.one_shot = true
	effet.explosiveness = 0.95
	effet.amount = nombre
	effet.lifetime = duree
	effet.mesh = forme
	effet.add_to_group("effets_bois")
	_joueur.get_parent().add_child(effet)
	effet.global_position = position
	effet.finished.connect(effet.queue_free)
	return effet


# Les sons sont facultatifs : sans l'autoload Sons, la coupe reste muette.
func _son(evenement: String, position: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, position)
