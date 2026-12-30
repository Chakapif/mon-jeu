extends Node3D
## =============================================================================
## mort_du_sorcier.gd — Cinq forces le déchirent, puis le vide l'avale
## =============================================================================
## Joué par combat_final.gd quand le dernier assaut est tenu, en deux temps :
##   1. il tombe à genoux ; les cinq esprits envoient leur force, sans corps : foudre, vent,
##      sable, eau noire, feu. L'une après l'autre, elles plongent en lui, ressortent par ses
##      fissures et emportent chacune son côté de l'armure : il ne reste de lui que du vide ;
##   2. une sphère noire s'ouvre dans sa poitrine, avale tout, morceau par morceau, et se
##      referme ; les deux dalles se brisent, l'écran devient blanc.
## Au blanc, jouer() rend la main : combat_final.gd change de monde. Puis eclaircir()
## montre le coffre. Aucun texte, aucun dégât.
##
## Les durées : « fin » dans ossature.json. Les dessins : force_element.gd (elles
## viennent), dechirure.gd (elles le déchirent), sphere_du_vide.gd, sorcier/armure_brisee.gd.

const Sphere := preload("res://scripts/boss_final/ossature/sphere_du_vide.gd")
const Force := preload("res://scripts/boss_final/ossature/force_element.gd")
const ArmureBrisee := preload("res://scripts/boss_final/sorcier/armure_brisee.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")

## Celles qui sont venues, par esprit. Une fois entrées en lui, elles s'effacent.
var forces := {}

var _combat: Node
var _fiche: Dictionary = ReglagesBossFinal.lire("ossature")["fin"]
var _tour: int           # celui du combat : s'il change, la scène est coupée
var _sorcier: SorcierCombat
var _armure: ArmureBrisee
var _sphere: Sphere
var _dechirures: Array[Dechirure] = []
var _eteint := false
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
	Punitions.noter("fin : il tombe à genoux en %s" % _sorcier.global_position.snappedf(0.1))
	_tourner_les_vues()
	if not await _tenir("genoux_s"):
		return false
	var poses: Array = _combat.regles.poses
	for i in poses.size():
		_faire_venir(poses[i], i, poses.size())
		if not await _tenir("arrivee_s"):
			return false
	_armure = _sorcier.apparence.briser_l_armure()  # il est à genoux, il ne bouge plus
	if not await _tenir("vol_s") or not await _tenir("souffle_s"):
		return false
	# Seulement les esprits posés : le combat peut se gagner sans eux (commandes, essais).
	var esprits := _armure.esprits().filter(func(element: String) -> bool: return forces.has(element))
	if esprits.size() < _armure.esprits().size():
		Punitions.noter("fin : %d force(s) sur %d sont venues, les autres esprits ne sont pas posés" % [esprits.size(), _armure.esprits().size()])
	for i in esprits.size():
		_plonger(esprits[i], float(i + 1) / esprits.size())
		if not await _tenir("dechire_s"):
			return false
	if not await _tenir("suspens_s"):
		return false
	_ouvrir_la_sphere()
	if not await _tenir("sphere_s"):
		return false
	_disparaitre()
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


# Tous regardent le Sorcier : personne ne doit manquer sa mort. Un peu de côté, pour que
# leur héros ne le cache pas.
func _tourner_les_vues() -> void:
	for joueur: CharacterBody3D in _combat._vivants():
		var vers: Vector3 = (_sorcier.global_position - joueur.global_position) * Vector3(1, 0, 1)
		if vers.length() < 0.5:
			continue
		var vue: Node3D = joueur.camera_rig
		var cap := atan2(vers.x, vers.z) + PI + deg_to_rad(float(_fiche["a_cote_deg"]))
		var tourne := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		tourne.tween_property(vue, "rotation:y", vue.rotation.y + angle_difference(vue.rotation.y, cap), float(_fiche["genoux_s"]))
		tourne.tween_property(vue.pitch_pivot, "rotation:x", deg_to_rad(float(_fiche["plongee_deg"])), float(_fiche["genoux_s"]))


# Un esprit envoie sa force, et le Sorcier rapetisse.
func _faire_venir(element: String, rang: int, combien: int) -> void:
	Punitions.noter("fin : la force %s vient (%d sur %d)" % [element, rang + 1, combien])
	_combat.punitions.voix.dire(element, "appel", 1)
	var vers := _regard()
	var sa_droite := -_sorcier.apparence.global_basis.x
	forces[element] = Force.venir(self, element, _sorcier.global_position,
		place(element, vers, 1.0 if sa_droite.dot(vers.cross(Vector3.UP)) > 0.0 else -1.0, _fiche), float(_fiche["vol_s"]))
	_sorcier.grandir(lerpf(_sorcier.taille, float(_fiche["taille_m"]), 1.0 / (combien - rang)), float(_fiche["arrivee_s"]))


# Elle plonge en lui, du côté qu'elle va arracher. [param part] : la part des forces déjà
# entrées, elle comprise.
func _plonger(element: String, part: float) -> void:
	Punitions.noter("fin : %s entre en lui et arrache sa part de l'armure (%d %%)" % [element, roundi(part * 100.0)])
	var duree := float(_fiche["plonge_s"])
	(forces[element] as Force).plonger(_armure.lieu(element), duree)
	var plonge := create_tween()
	plonge.tween_interval(duree)
	plonge.tween_callback(_dechirer.bind(element, part))


# Elle ressort par les fissures, avec sa matière et sa part de l'armure.
func _dechirer(element: String, part: float) -> void:
	var lieu := _armure.lieu(element)
	var dehors := (lieu - _sorcier.global_position).slide(Vector3.UP).normalized() + Vector3.UP * 0.35
	if element == _armure.esprits().back():
		dehors = Vector3.UP * 0.35  # la dernière part de sa poitrine, de tous les côtés
	_armure.arracher(element, Color(ReglagesBossFinal.lire("ossature")["dechirure"][element]["lumiere"]))
	_dechirures.append(Dechirure.sortir(self, element, lieu, dehors.normalized(), _sorcier.taille))
	if element == "air":
		create_tween().tween_method(_armure.effilocher_la_cape, 0.0, 1.0, float(_fiche["dechire_s"]))
	_sonner("foudre" if element == "foudre" else "foudre_echo")
	# Il est secoué du côté opposé, et chaque force le soulève un peu plus.
	var corps: Node3D = _sorcier.apparence
	var penche := (_sorcier.global_basis.inverse() * dehors).cross(Vector3.UP) * deg_to_rad(float(_fiche["secoue_deg"]))
	var secoue := create_tween()
	secoue.tween_property(corps, "rotation", Vector3(penche.x, corps.rotation.y, penche.z), 0.06)
	secoue.tween_property(corps, "rotation", Vector3(0.0, corps.rotation.y, 0.0), float(_fiche["dechire_s"]) * 0.8) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	create_tween().tween_property(corps, "position:y", float(_fiche["souleve_m"]) * part, float(_fiche["dechire_s"])) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# Elle s'ouvre dans sa poitrine, grossit, avale les morceaux un par un, puis lui.
func _ouvrir_la_sphere() -> void:
	Punitions.noter("fin : la sphère du vide s'ouvre dans sa poitrine")
	var foyer := _armure.coeur()
	var pied := _sorcier.global_position
	_sphere = Sphere.new()
	add_child(_sphere)
	_sphere.ouvrir(pied, (_fiche["sphere"] as Dictionary).merged({"hauteur": foyer.y - pied.y}), float(_fiche["sphere_portee_m"]))
	_sonner("portail_grave_ouverture")
	create_tween().tween_method(_avaler.bind(foyer), 0.0, 1.0, float(_fiche["sphere_s"]))


func _avaler(part: float, foyer: Vector3) -> void:
	_sphere.grossir(part)
	# Elle s'ouvre d'abord ; tout est avalé quand elle se referme.
	var pris := clampf(inverse_lerp(float(_fiche["avale_de"]), float(_fiche["sphere"]["se_ferme_a"]), part), 0.0, 1.0)
	_armure.avaler(pris)
	for dechirure in _dechirures:
		dechirure.avaler(foyer, pris)
	if pris > 0.45 and not _eteint:
		_eteint = true
		_sorcier.apparence.s_eteindre()


# Il n'y a plus rien de lui : elle s'est refermée, et le sol cède.
func _disparaitre() -> void:
	for dechirure in _dechirures:
		dechirure.queue_free()
	_dechirures.clear()
	_sorcier.visible = false
	_sphere.se_refermer()
	_sonner("portail_grave_fermeture")
	_sorcier.plancher = 0
	_sorcier.touchable = true
	_sorcier.subir_degats(_sorcier.personnage.obtenir_pv())  # sa mort compte comme une autre
	_sorcier.briser_le_sol(_sorcier.global_position, float(_fiche["eclat_s"]))
	Punitions.noter("fin : %s, puis le vide l'a avalé" % (
		"aucune force ne l'a déchiré" if forces.is_empty() else "déchiré par %s" % ", ".join(forces.keys())))


func _blanchir() -> void:
	Punitions.noter("fin : l'écran devient blanc")
	var toile := CanvasLayer.new()
	toile.layer = 100
	add_child(toile)
	_voile = ColorRect.new()
	_voile.color = Color(1.0, 1.0, 1.0, 0.0)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	toile.add_child(_voile)
	_voile.create_tween().tween_property(_voile, "color:a", 1.0, float(_fiche["blanchit_s"]))


func _sonner(evenement: String) -> void:
	get_node("/root/Sons").jouer(evenement, _sorcier.global_position)


# Du joueur le plus proche vers le Sorcier, à plat.
func _regard() -> Vector3:
	var joueur := OutilsJoueur.plus_proche(_combat.joueurs, _sorcier.global_position)
	var vers := Vector3.ZERO if joueur == null else (_sorcier.global_position - joueur.global_position).slide(Vector3.UP)
	return vers.normalized() if vers.length() > 0.5 else Vector3.FORWARD


## La place d'une force autour du Sorcier : le côté qu'elle va lui arracher. [param vers] :
## la direction de celui qui regarde ; [param droite] : 1 si la droite du Sorcier est à
## droite de l'image, -1 s'il nous fait face. Aucune ne le cache, ni une autre.
static func place(element: String, vers: Vector3, droite: float, fiche: Dictionary) -> Vector3:
	var p: Array = fiche["places"][element]
	return vers.cross(Vector3.UP) * droite * float(p[0]) + Vector3.UP * float(p[1]) + vers * float(p[2])
