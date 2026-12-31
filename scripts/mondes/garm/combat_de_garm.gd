extends Node3D
## =============================================================================
## combat_de_garm.gd — Le combat de Garm, à poser dans n'importe quelle cour
## =============================================================================
##     var combat := CombatDeGarm.new()
##     monde.add_child(combat)
##     combat.installer(monde, anneau, boss, pierres)   deux repères, et les pierres levées
##     combat.sortir(heros)                             il quitte ce monde
##
## Ce qu'il demande : au monde, retenir() et liberer() (son portail de retour) ; à chaque
## pierre, un mètre de rayon et tomber(vers), qui la couche en 0,7 s dans cette direction.
## Il pose Garm au repère [param boss], tient sa barre de vie, la durée et le journal. Tout ce
## que Garm sème (sa chaîne, les annonces, la glace) est sous ce nœud et part avec lui.
## Y mourir coûte comme partout, sauf si « mort_gratuite » (garm.json) dit le contraire.

const GarmScene := preload("res://scenes/mondes/garm.tscn")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const MORT_GRATUITE := &"mort_gratuite"

var garm: CharacterBody3D
var barre: BarreBoss
var duree := 0.0
var comptes := {}

var _monde: Node3D
var _fini := false
var _recul := 0.0        # m ajoutés au bras de la caméra du héros
var _vue: Node3D         # le pied de caméra du héros, tant qu'on l'a changé
var _vue_avant := {}
var _recul_tete := 0.0   # m de plus que « recul_m », tant que sa tête sortirait de l'image
var _futs_ecartes := []  # les fûts que le bras de la caméra traverse pendant le combat
var _tete_notee := -INF  # quand elle a levé les yeux vers sa tête pour la dernière fois (journal)
var _cadre_note := -INF  # quand la vue a tourné vers lui pour la dernière fois (journal)


func installer(monde: Node3D, anneau: Node3D, boss: Node3D, pierres: Array) -> void:
	_monde = monde
	garm = GarmScene.instantiate()
	add_child(garm)
	garm.global_transform = boss.global_transform
	garm.reset_physics_interpolation()
	garm.enchainer(anneau.global_position, pierres)
	garm.fait.connect(_noter_le_fait)
	garm.vaincu.connect(_sur_victoire)
	garm.recouche.connect(_sur_abandon)
	garm.personnage.pv_change.connect(func(pv: int, _maximum: int) -> void: barre.actualiser(pv))
	barre = BarreBoss.new()
	add_child(barre)
	process_priority = 10  # après le pied de caméra, qui revient derrière le héros


func _physics_process(delta: float) -> void:
	if garm == null:
		return
	if not garm.en_combat():
		_regler_la_vue(delta, false)
		return
	if duree == 0.0:
		_monde.retenir()
		_lever_la_protection()
		barre.definir(garm.personnage.obtenir_nom(), garm.pv_max)
		barre.actualiser(garm.personnage.obtenir_pv())
		barre.visible = true
		_noter("engagé")
	duree += delta
	_regler_la_vue(delta, not _fini)


# On ne cherche pas un loup de 17 m : tant que le joueur ne tient pas la vue, elle tourne juste
# assez pour le garder à « garde_deg » du centre. Pour ne pas couper le haut de sa tête
# (« tete_marge_deg » sous le bord), elle recule encore (jusqu'à « tete_recul_m » de plus) et ne
# lève les yeux qu'un peu (« leve_max_deg » au-dessus de l'horizon : plus haut, les fûts
# penchent dans l'image), sans jamais faire sortir le héros par le bas. Tenue, elle est au joueur.
func _process(delta: float) -> void:
	if _vue == null or not is_instance_valid(_vue) or garm == null or not garm.en_combat() or _vue.en_rotation():
		return
	var fiche: Dictionary = garm.regles["camera"]
	var vitesse := deg_to_rad(float(fiche["tourne_deg_s"])) * delta
	var vers: Vector3 = garm.os_du_corps("pelvis") - _vue.global_position
	if Vector2(vers.x, vers.z).length() < 2.0:
		return
	var ecart := angle_difference(_vue.global_rotation.y, atan2(-vers.x, -vers.z))
	var garde := deg_to_rad(float(fiche["garde_deg"]))
	if absf(ecart) > garde:
		_vue.rotation.y += signf(ecart) * minf(absf(ecart) - garde, vitesse)
		if duree - _cadre_note > 5.0:
			_noter("caméra : Garm sortait du cadre (%.0f° du centre), elle tourne vers lui ; le joueur la reprend d'un clic" % rad_to_deg(absf(ecart)))
		_cadre_note = duree
	var camera: Camera3D = _vue.spring_arm.get_node("Camera3D")
	var tete: Vector3 = garm.os_du_corps("head") + Vector3.UP * float(fiche["tete_haut_m"]) - camera.global_position
	var monte := atan2(tete.dot(camera.global_basis.y), tete.dot(-camera.global_basis.z))
	var bord := deg_to_rad(camera.fov / 2.0 - float(fiche["tete_marge_deg"]))
	# Jamais au point de perdre le héros par le bas : le joueur se voit d'abord.
	var pieds: Vector3 = get_tree().get_first_node_in_group("joueur").global_position - camera.global_position
	var marge_bas := bord + atan2(pieds.dot(camera.global_basis.y), pieds.dot(-camera.global_basis.z))
	var horizon := asin(clampf(-camera.global_basis.z.y, -1.0, 1.0))
	var lever := minf(minf(monte - bord, marge_bas), deg_to_rad(float(fiche["leve_max_deg"])) - horizon)
	if monte > bord:
		_recul_tete = move_toward(_recul_tete, float(fiche["tete_recul_m"]), float(fiche["vitesse_m_s"]) * delta)
	elif monte < bord - deg_to_rad(8.0):
		_recul_tete = move_toward(_recul_tete, 0.0, float(fiche["vitesse_m_s"]) * 0.5 * delta)
	if lever > 0.001:
		_vue.tourner(0.0, minf(lever, deg_to_rad(float(fiche["leve_deg_s"])) * delta), false)
		if duree - _tete_notee > 5.0:
			_noter("caméra : le haut de sa tête sortait de l'image (%.0f° au-dessus du centre), elle recule de %.0f m de plus et lève un peu les yeux" % [rad_to_deg(monte), _recul_tete])
		_tete_notee = duree


# Il fait 17 m : la caméra du héros recule, monte et s'ouvre pour le voir en entier. Elle bute
# sur lui (son calque) et sur la ville, pas sur les fûts : elle les traverse, et ceux qui passent
# entre elle et le héros s'effacent (fondu_arbres.gd, « decor_efface_s »). Elle revient quand le
# combat finit.
func _regler_la_vue(delta: float, en_combat: bool) -> void:
	var heros := get_tree().get_first_node_in_group("joueur")
	if heros == null or heros.get("camera_rig") == null:
		return
	var fiche: Dictionary = garm.regles["camera"]
	var rig: Node3D = heros.camera_rig
	if en_combat and _vue == null:
		_vue = rig
		_vue_avant = {"masque": rig.spring_arm.collision_mask, "champ": rig.spring_arm.get_node("Camera3D").fov,
			"haut": rig.spring_arm.position.y}
		rig.spring_arm.collision_mask |= garm.collision_layer
		for fut: Node in garm._pierres.values():
			if fut is CollisionObject3D:
				rig.spring_arm.add_excluded_object(fut.get_rid())
				_futs_ecartes.append(fut.get_rid())
		_noter("caméra : elle recule de %.0f m, monte de %.0f m et s'ouvre de %.0f°, pour le voir en entier (garrot %.1f m) ; elle traverse les %d fûts, qui s'effacent devant le héros" % [
			float(fiche["recul_m"]), float(fiche["monte_m"]), float(fiche["champ_deg"]), float(garm.regles["garrot_m"]), _futs_ecartes.size()])
	if _vue == null:
		return
	var voulu := float(fiche["recul_m"]) + _recul_tete if en_combat else 0.0
	var recul := move_toward(_recul, voulu, float(fiche["vitesse_m_s"]) * delta)
	var part := minf(recul / maxf(float(fiche["recul_m"]), 0.01), 1.0)
	_vue.spring_arm.spring_length = maxf(_vue.spring_arm.spring_length + recul - _recul, 2.0)
	_vue.recul_ajoute += recul - _recul
	_recul = recul
	_vue.spring_arm.position.y = float(_vue_avant["haut"]) + float(fiche["monte_m"]) * part
	_vue.spring_arm.get_node("Camera3D").fov = float(_vue_avant["champ"]) + float(fiche["champ_deg"]) * part
	if not en_combat and _recul == 0.0:
		_vue.spring_arm.collision_mask = _vue_avant["masque"]
		for rid: RID in _futs_ecartes:
			_vue.spring_arm.remove_excluded_object(rid)
		_futs_ecartes.clear()
		_recul_tete = 0.0
		_noter("caméra : revenue derrière le héros")
		_vue = null


func _exit_tree() -> void:
	if _vue != null and is_instance_valid(_vue):
		_regler_la_vue(1000.0, false)


# Il s'est levé : la protection de l'arrivée tombe, sinon ses premiers coups ne compteraient pas.
func _lever_la_protection() -> void:
	if garm.regles["mort_gratuite"]:
		add_to_group(MORT_GRATUITE)
	var abri: Node = get_tree().get_first_node_in_group("retour_sur")
	if abri != null:
		abri.lever("Garm se lève")


## Il repart : vainqueur, mort, ou par une commande.
func sortir(_heros: Node3D) -> void:
	if duree > 0.0 and not _fini:
		_noter("perdu en %.0f s, il lui restait %d %% (%s)" % [duree, garm.vie_restante(), resume()])


func _noter_le_fait(quoi: String, coup: String) -> void:
	var nom := quoi if coup == "" or quoi in ["etrangle", "arrache", "phase", "fend"] else "%s %s" % [coup, quoi]
	comptes[nom] = comptes.get(nom, 0) + 1
	if quoi in ["evite", "pare", "saute", "glisse", "heurte"]:
		_noter("%s : %s" % [nom, "rien ne touche" if quoi != "heurte" else "il s'assomme"])


func _sur_victoire() -> void:
	_fini = true
	barre.visible = false
	_noter("gagné en %.0f s (%s)" % [duree, resume()])
	if is_in_group(MORT_GRATUITE):
		remove_from_group(MORT_GRATUITE)
	CorpsBoss.recompenser(garm, garm.personnage.obtenir_nom(), garm.regles["pieces"], garm.tirage)
	_monde.liberer()


# Le héros s'est enfui trop loin : tout est à refaire, sauf les pierres tombées.
func _sur_abandon() -> void:
	_noter("il se recouche au bout de %.0f s : plus personne à sa portée (%s)" % [duree, resume()])
	barre.visible = false
	duree = 0.0
	comptes.clear()
	if is_in_group(MORT_GRATUITE):
		remove_from_group(MORT_GRATUITE)
	_monde.liberer()


## Tout ce qui s'est passé, compté.
func resume() -> String:
	var mots := PackedStringArray()
	for nom: String in comptes:
		mots.append("%s %d" % [nom, comptes[nom]])
	return ", ".join(mots)


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("garm", quoi)
