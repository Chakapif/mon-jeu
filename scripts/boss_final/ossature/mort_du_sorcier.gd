extends Node3D
## =============================================================================
## mort_du_sorcier.gd — Les cinq esprits le font exploser, et le Néant avec lui
## =============================================================================
## Joué par combat_final.gd quand le dernier assaut est tenu :
##   il tombe à genoux ; les cinq arrivent en cercle ; leurs cinq rayons le frappent ; il
##   se fend et gonfle ; il éclate, les deux dalles se brisent ; l'écran devient blanc.
## Au blanc, jouer() rend la main : combat_final.gd change de monde. Puis eclaircir()
## montre le coffre. Aucun texte, aucun dégât.
##
## Les durées : « fin » dans ossature.json. Les dessins : effets_fin.gd.

const Effets := preload("res://scripts/boss_final/ossature/effets_fin.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const MILIEU := 2.0  # mètres entre un fantôme et le milieu de son corps

var _combat: Node
var _fiche: Dictionary = ReglagesBossFinal.lire("ossature")["fin"]
var _tour: int           # celui du combat : s'il change, la scène est coupée
var _sorcier: SorcierCombat
var _coeur: Node3D
var _lutte: Tween
var _voile: ColorRect


func _init(combat: Node) -> void:
	_combat = combat
	name = "MortDuSorcier"


## Vrai quand l'écran est blanc ; faux si le combat s'est arrêté en route.
func jouer() -> bool:
	_tour = _combat._tour
	_sorcier = _combat.sorcier
	_sorcier.tenir_la_vue(true)
	_sorcier.s_agenouiller()
	_tourner_les_vues()
	if not await _tenir("genoux_s"):
		return false
	var poses: Array = _combat.regles.poses
	for i in poses.size():
		_faire_venir(poses[i], i, poses.size())
		if not await _tenir("arrivee_s"):
			return false
	if not await _tenir("vol_s"):
		return false
	_frapper(poses)
	if not await _tenir("rayons_s"):
		return false
	_eclater()
	if not await _tenir("eclat_s"):
		return false
	_blanchir()
	return await _tenir("blanchit_s")


## Le joueur est devant le portail : l'image revient.
func eclaircir() -> void:
	var fondu := _voile.create_tween()
	fondu.tween_interval(float(_fiche["blanc_s"]))
	fondu.tween_property(_voile, "color:a", 0.0, float(_fiche["eclaircit_s"]))
	fondu.tween_callback(queue_free)


# Attend cette durée de la fiche. Faux si le combat s'est arrêté : tout s'efface.
func _tenir(duree: String) -> bool:
	await _combat._attendre(float(_fiche[duree]))
	if _tour != _combat._tour:
		queue_free()
		return false
	return true


# Tous regardent le Sorcier : personne ne doit manquer sa mort.
func _tourner_les_vues() -> void:
	for joueur: CharacterBody3D in _combat._vivants():
		var vers: Vector3 = (_sorcier.global_position - joueur.global_position) * Vector3(1, 0, 1)
		if vers.length() < 0.5:
			continue
		var vue: Node3D = joueur.camera_rig
		var cap := vue.rotation.y + angle_difference(vue.rotation.y, atan2(vers.x, vers.z) + PI)
		var tourne := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		tourne.tween_property(vue, "rotation:y", cap, float(_fiche["genoux_s"]))
		tourne.tween_property(vue.pitch_pivot, "rotation:x", deg_to_rad(float(_fiche["plongee_deg"])), float(_fiche["genoux_s"]))


# Chaque esprit envoie la silhouette de son ancien gardien, et le Sorcier rapetisse.
func _faire_venir(element: String, rang: int, combien: int) -> void:
	_combat.punitions.voix.dire(element, "appel", 1)
	var fantome: Fantome = _combat.fantomes.de(element)
	fantome.se_montrer()
	fantome.create_tween().tween_property(fantome, "global_position", _sorcier.global_position + place_en_cercle(
		rang, combien, _regard(), float(_fiche["cercle_m"]), deg_to_rad(float(_fiche["cercle_penche_deg"]))), float(_fiche["vol_s"])) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_sorcier.grandir(lerpf(_sorcier.taille, float(_fiche["taille_m"]), 1.0 / (combien - rang)), float(_fiche["arrivee_s"]))


func _frapper(poses: Array) -> void:
	_coeur = Effets.lumiere(self, _sorcier.global_position + Vector3.UP * _sorcier.taille * 0.45)
	for element: String in poses:
		Effets.rayon(self, _combat.fantomes.de(element).global_position + Vector3.UP * MILIEU, _coeur.global_position,
			couleur(element), 0.35)
	_sonner("foudre")
	_lutte = create_tween()
	_lutte.tween_method(_lutter, 0.0, 1.0, float(_fiche["rayons_s"]))


# Il se fend de lumière, gonfle et tremble, de plus en plus fort.
func _lutter(avance: float) -> void:
	_sorcier.menacer(avance, _fiche["fissures"])
	_sorcier.apparence.position = Vector3(sin(avance * 160.0), 0.0, cos(avance * 130.0)) * 0.03 * avance * _sorcier.taille
	Effets.grandir(_coeur, avance, _sorcier.taille)


func _eclater() -> void:
	_lutte.kill()
	for enfant in get_children():
		enfant.queue_free()  # les rayons et la lumière
	var centre := _coeur.global_position
	var duree := float(_fiche["eclat_s"])
	Effets.eclat(self, centre, _sorcier.taille, float(ReglagesBossFinal.lire("ossature")["dalle"]["diametre"]),
		_combat.regles.poses.map(couleur), duree)
	_sonner("foudre_echo")
	_sonner("portail_grave_fermeture")
	_sorcier.plancher = 0
	_sorcier.touchable = true
	_sorcier.subir_degats(_sorcier.personnage.obtenir_pv())  # sa mort compte comme une autre
	_sorcier.visible = false
	_sorcier.briser_le_sol(centre, duree)


func _blanchir() -> void:
	var toile := CanvasLayer.new()
	toile.layer = 100
	add_child(toile)
	_voile = ColorRect.new()
	_voile.color = Color(1.0, 1.0, 1.0, 0.0)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	toile.add_child(_voile)
	_voile.create_tween().tween_property(_voile, "color:a", 1.0, float(_fiche["blanchit_s"]))


func couleur(element: String) -> Color:
	return Color(ReglagesBossFinal.lire("ossature")["couleurs"][element])


func _sonner(evenement: String) -> void:
	get_node("/root/Sons").jouer(evenement, _sorcier.global_position)


# Du joueur le plus proche vers le Sorcier, à plat.
func _regard() -> Vector3:
	var joueur := OutilsJoueur.plus_proche(_combat.joueurs, _sorcier.global_position)
	var vers := Vector3.ZERO if joueur == null else (_sorcier.global_position - joueur.global_position).slide(Vector3.UP)
	return vers.normalized() if vers.length() > 0.5 else Vector3.FORWARD


## La place du fantôme [param rang] sur [param combien], autour du Sorcier. Le cercle est
## penché vers celui qui regarde dans la direction [param vers] : le fond est plus haut.
## Un demi-pas de décalage : personne n'est juste derrière le Sorcier.
static func place_en_cercle(rang: int, combien: int, vers: Vector3, rayon: float, penche: float) -> Vector3:
	var angle := TAU * (rang + 0.5) / combien
	var fond := vers * cos(penche) + Vector3.UP * sin(penche)
	return Vector3.UP * (1.0 + rayon * sin(penche)) \
		+ (fond * cos(angle) + vers.cross(Vector3.UP) * sin(angle)) * rayon
