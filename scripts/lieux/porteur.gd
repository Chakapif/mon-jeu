extends Node
## =============================================================================
## porteur.gd — Le héros porte un objet du décor : sa main de bouclier est prise
## =============================================================================
## Commun à tous les lieux. Il n'y en a pas tant que rien ne se porte :
##     var porteur := Porteur.de(heros)      le crée au premier besoin
##     porteur.prendre(objet)                clic droit sur l'objet, ou F
##     porteur.poser(point, cap)             F : à ses pieds, ou sur le support à portée
##     porteur.lancer(but)                   la touche de la parade (case_qui_lance())
##     porteur.lacher(vers)                  arraché par un ennemi, ou mort du héros
##
## Tant qu'il porte, le bouclier ne se lève plus : sa touche lance. Appui bref, droit
## devant ; touche gardée, l'arc et le rond d'arrivée suivent la souris. L'arme reste
## libre. Le vol et l'aperçu sont ceux des objets à lancer.
##
## Une source (d'où l'on tire un objet : un feu, une torche) est une zone à cliquer du groupe
## SOURCES : F y fait la même chose que le clic droit.
##
## Un support (l'endroit où un lieu attend l'objet) est un nœud du groupe SUPPORTS avec
## accepte(objet) -> bool, place() -> Vector3 et recevoir(objet).
##
## Il propose aussi ses gestes au bouton de l'action du moment (bouton_special.gd) :
## prendre_<sorte> et poser_<sorte>. Ceux qui sont dans ses données s'allument ; tant que le
## bouton est allumé, F est à lui. Quand lancer presse, c'est le lieu qui le propose.

signal pris(objet: Node3D)
signal pose(objet: Node3D, point: Vector3)
## Il part de la main ; [param arrivee] : là où il tombera.
signal lance(objet: Node3D, arrivee: Vector3)
signal lache(objet: Node3D)

const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const ObjetLance := preload("res://scripts/objet_lance.gd")
const ApercuLancer := preload("res://scripts/apercu_lancer.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Calques := preload("res://scripts/calques.gd")
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const BoutonSpecial := preload("res://scripts/bouton_special.gd")
const NOM := "Porteur"
const SUPPORTS := &"supports_a_porter"
const SOURCES := &"sources_a_porter"
const MAIN := "handslot.l"
const VUE := 200.0  # mètres que voit la souris

static var _explique := false

var _heros: CharacterBody3D
var _combat: Node
var _objet: Node3D
var _attache: BoneAttachment3D
var _apercu: ApercuLancer
var _touche := ""  # l'action de la case, gardée enfoncée : il vise
var _depuis := 0.0
var _f_a_servi := false
## Pourquoi le dernier prendre() n'a rien fait : "" s'il a pris.
var refus := ""
## Ce qu'on fait de l'objet tenu (« en_main » dans objets_portes.json), au-dessus du héros
## tant qu'il le porte.
var consigne := Label3D.new()


## Celui de [param heros], créé s'il n'en a pas.
static func de(heros: Node3D) -> Node:
	var porteur := heros.get_node_or_null(NOM)
	if porteur == null:
		porteur = (load("res://scripts/lieux/porteur.gd") as GDScript).new()
		porteur.name = NOM
		heros.add_child(porteur)
	return porteur


func _ready() -> void:
	_heros = get_parent()
	_combat = _heros.get_node("CombatJoueur")
	_apercu = ApercuLancer.new()
	add_child(_apercu)
	add_to_group(BoutonSpecial.FOURNISSEURS)
	BoutonSpecial.de(_heros)
	# La mort peut le ramener au départ dans la même image : le signal, pas son état.
	_heros.get_node("StatsVitales").pv_change.connect(func(pv: int, _pv_max: int) -> void:
		if pv <= 0:
			lacher())


## Ce qu'il a en main, ou null.
func porte() -> Node3D:
	return _objet


func prendre(objet: Node3D) -> bool:
	refus = "déjà %s en main" % _objet.fiche["nom"] if _objet != null \
		else "occupé : déjà pris ou en vol" if not objet.libre() \
		else "occupé : %s" % (objet.pourquoi_pas if objet.pourquoi_pas != "" else "pas pour l'instant") if not objet.prenable \
		else "occupé : les mains prises" if not _combat.mains_libres() else ""
	var squelettes := _heros.get_node("Knight").find_children("*", "Skeleton3D", true, false)
	if refus == "" and squelettes.is_empty():
		refus = "pas de main pour le tenir"
	if refus != "":
		_noter("pas pris, %s" % refus, objet)
		if not objet.prenable and objet.pourquoi_pas != "" and _heros.has_node("Ciblage"):
			_heros.get_node("Ciblage").message(objet.pourquoi_pas)  # à l'écran aussi : sinon F ne fait rien, sans un mot
		return false
	_objet = objet
	_attache = BoneAttachment3D.new()
	_attache.name = "MainPrise"
	_attache.bone_name = MAIN
	squelettes[0].add_child(_attache)
	objet.porteur = self
	objet.reparent(_attache, false)
	objet.transform = objet.en_main()
	objet.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # il suit la main
	_redresser()
	_cacher_le_bouclier(true)
	_noter("pris")
	_expliquer()
	pris.emit(objet)
	objet.pris.emit(self)
	return true


## Au point donné du monde ; sans point, au sol devant lui.
func poser(point = null, cap := NAN) -> void:
	if _objet == null:
		return
	if point == null:
		point = _au_sol(_heros.global_position + _heros.devant() * 0.7)
	var objet := _sortir_de_la_main()
	_noter("posé", objet)
	objet.se_poser(point, _heros.cap if is_nan(cap) else cap)
	pose.emit(objet, point)


## Vers [param but], en cloche ; un mur l'arrête et il tombe à son pied.
func lancer(but: Vector3) -> bool:
	if _objet == null or not _combat.mains_libres():
		return false
	var chemin := _chemin(but)
	_combat.geste_de_lancer(chemin[-1] - chemin[0], _commun("geste_s"))
	get_node("/root/Sons").jouer("lancer_objet")
	var arrivee := _au_sol(chemin[-1])
	_envoyer(chemin, arrivee, "lancé à %.0f m" % _heros.global_position.distance_to(arrivee))
	return true


## Il lui échappe et tombe un peu plus loin, du côté [param vers].
func lacher(vers := Vector3.ZERO) -> void:
	if _objet == null:
		return
	var sens := Vector3(vers.x, 0.0, vers.z)
	var but: Vector3 = _heros.global_position + (sens if sens.length() > 0.1 else -_heros.devant())
	var objet := _objet
	var chemin := _chemin(but)
	_envoyer(chemin, _au_sol(chemin[-1]), "lâché")
	lache.emit(objet)


## Appelé par combat_joueur.gd à la place de lever le bouclier.
func sur_la_touche_du_bouclier(id: String) -> bool:
	var rang: int = get_node("/root/Joueur").personnage.sorts.obtenir_barre().find(id)
	if rang >= 0 and rang < 9 and Input.is_action_pressed("sort_%d" % (rang + 1)):
		_touche = "sort_%d" % (rang + 1)
		_depuis = 0.0
		return true
	return lancer(_droit_devant())


# La case d'un sort qui lève la garde ; -1 : aucune.
func _case_de_la_parade() -> int:
	var barre: Array = get_node("/root/Joueur").personnage.sorts.obtenir_barre()
	for i in barre.size():
		if barre[i] != "" and Catalogue.obtenir_capacite(barre[i]).get("effet", "") == "blocage":
			return i
	return -1


## Vrai quand la parade n'est pas dans la barre : avec l'arbre de talents, elle s'apprend, et
## ce qu'il porte doit pouvoir partir sans elle.
func une_autre_case_lance() -> bool:
	return Catalogue.systeme_actif("arbre_talents") and _case_de_la_parade() < 0


## La case de la barre qui lance ce qu'il porte : celle de la parade ; sans elle, la première
## case vide ; la barre pleine, la dernière.
func case_qui_lance() -> int:
	if not une_autre_case_lance():
		return _case_de_la_parade()
	var barre: Array = get_node("/root/Joueur").personnage.sorts.obtenir_barre()
	return barre.find("") if "" in barre else barre.size() - 1


## La touche de cette autre case.
func sur_la_case(index: int) -> bool:
	if Input.is_action_pressed("sort_%d" % (index + 1)):
		_touche = "sort_%d" % (index + 1)
		_depuis = 0.0
		return true
	return lancer(_droit_devant())


func vise() -> bool:
	return _touche != ""


func _process(delta: float) -> void:
	_montrer_la_consigne()
	if _objet == null:
		return
	_cacher_le_bouclier(true)  # un changement d'équipement en remet un neuf
	_redresser()
	if not vise():
		return
	_depuis += delta
	var long := _depuis >= _commun("appui_long_s")
	if not _combat.mains_libres():
		_ne_plus_viser()
	elif not Input.is_action_pressed(_touche):
		var but := _sous_la_souris() if long else _droit_devant()
		_ne_plus_viser()
		lancer(but)
	elif long:
		_apercu.montrer(_chemin(_sous_la_souris()), _commun("apercu_rayon_m"))


# En pause ou hors de la fenêtre, le relâchement ne nous parvient pas.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PREDELETE:
		if is_instance_valid(consigne) and consigne.get_parent() == null:
			consigne.free()  # jamais montrée : elle n'est à personne, le moteur ne la rend pas
		return
	if quoi in [NOTIFICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and _apercu != null:
		_ne_plus_viser()


# F sert aussi à fouiller et à ramasser : l'ordre est celui de touche_fouiller.gd.
func _shortcut_input(evenement: InputEvent) -> void:
	_f_a_servi = false
	if evenement.is_echo() or not evenement.is_action_pressed("fouiller"):
		return
	if BoutonSpecial.prend_f(_heros):
		return  # il fait la même chose, sans viser
	if _objet != null:
		_f_a_servi = true
		_poser_ou_rendre()
		return
	var tente := false
	for objet: Node3D in get_tree().get_nodes_in_group(ObjetPorte.GROUPE):
		if objet.zone.a_portee():
			tente = true
			if prendre(objet):
				_f_a_servi = true
				return
	if not tente:
		_noter_trop_loin()
	for source: Node3D in get_tree().get_nodes_in_group(SOURCES):
		if source.a_portee() and source.clic_droit():
			_f_a_servi = true
			return


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


func _poser_ou_rendre() -> void:
	var support := support_a_portee()
	if support != null:
		support.recevoir(_objet)
	else:
		poser()


## Ses gestes pour le bouton de l'action du moment (bouton_special.gd).
func actions_speciales() -> Array:
	var gestes := []
	if _objet == null:
		for objet: Node3D in get_tree().get_nodes_in_group(ObjetPorte.GROUPE):
			if objet.is_inside_tree() and objet.libre() and objet.prenable:
				gestes.append({"id": "prendre_" + objet.sorte, "point": objet.global_position, "objet": objet,
					"faire": func() -> String: return "" if prendre(objet) else _pourquoi_pas(objet)})
		return gestes
	var tenu := _objet
	var planter := func() -> String:
		if _objet != tenu:
			return "plus en main"
		_poser_ou_rendre()
		return ""
	gestes.append({"id": "poser_" + tenu.sorte, "objet": tenu, "faire": planter})
	return gestes


func _pourquoi_pas(objet: Node3D) -> String:
	if objet.libre() and not objet.prenable and objet.pourquoi_pas != "":
		return objet.pourquoi_pas
	if not objet.libre() or not objet.prenable:
		return "%s ne se prend pas" % objet.fiche["nom"]
	if _objet != null and _objet != objet:
		return "la main est déjà prise"
	if _combat.bouclier_leve():
		return "bouclier levé"
	return "les mains ne sont pas libres"


## Le support à portée de main qui attend ce qu'il porte, ou null.
func support_a_portee() -> Node:
	if _objet == null:
		return null
	for support: Node in get_tree().get_nodes_in_group(SUPPORTS):
		if support.accepte(_objet) and _heros.global_position.distance_to(support.place()) <= _commun("portee_m") + 0.6:
			return support
	return null


# --- Dedans -------------------------------------------------------------------------

func _commun(nom: String) -> float:
	return float(ObjetPorte.reglages()["commun"][nom])


# Une torche reste debout quoi que fasse le bras : « droit » dans ses réglages. Sa tenue
# (« main ») se lit alors dans le sens du héros, et non dans celui de son poing.
func _redresser() -> void:
	if not _objet.fiche.get("droit", false):
		return
	var voulu: Transform3D = Transform3D(Basis(Vector3.UP, _heros.cap), Vector3.ZERO) * _objet.en_main()
	_objet.transform = Transform3D(_attache.global_basis.inverse(), Vector3.ZERO) * voulu


func _sortir_de_la_main() -> Node3D:
	var objet := _objet
	_objet = null
	_ne_plus_viser()
	objet.reparent(_heros.get_parent())
	objet.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	objet.porteur = null
	_attache.queue_free()
	_attache = null
	_cacher_le_bouclier(false)
	return objet


## Ce qu'il tient disparaît avec le lieu d'où ça vient : rien ne tombe, sa main se libère.
func perdre() -> void:
	if _objet == null or not is_inside_tree():  # toute la carte s'en va, le héros avec
		return
	_noter("perdu", _objet)
	_objet = null
	_ne_plus_viser()
	_attache.queue_free()  # et l'objet avec
	_attache = null
	_cacher_le_bouclier(false)


func _envoyer(chemin: PackedVector3Array, arrivee: Vector3, mot: String) -> void:
	var objet := _sortir_de_la_main()
	_noter(mot, objet)
	objet.en_vol = true
	var vol := ObjetLance.new()
	vol.chemin = chemin
	vol.son = "objet_porte"
	_heros.get_parent().add_child(vol)
	objet.reparent(vol)
	vol.arrive.connect(_arriver.bind(objet, vol, arrivee), CONNECT_ONE_SHOT)
	lance.emit(objet, arrivee)


# Arrêté en l'air par un mur, il finit de tomber.
func _arriver(point: Vector3, objet: Node3D, vol: Node3D, arrivee: Vector3) -> void:
	if objet.get_parent() != vol:
		return  # le lieu l'a repris entre-temps
	objet.reparent(vol.get_parent())
	var fin := func() -> void:
		get_node("/root/Sons").jouer("objet_jete", arrivee)
		objet.se_poser(arrivee, objet.global_rotation.y)
		pose.emit(objet, arrivee)
	if point.y - arrivee.y < 0.6:
		fin.call()
		return
	var chute := objet.create_tween()
	chute.tween_property(objet, "global_position", arrivee, _commun("chute_s")).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	chute.tween_callback(fin)


func _chemin(but: Vector3) -> PackedVector3Array:
	return ObjetLance.calculer(_heros.get_parent(), _heros.global_position + Vector3.UP * _commun("hauteur_depart"),
		but, ObjetPorte.reglages()["commun"])


# L'ennemi désigné si l'objet le vise, sinon tout droit.
func _droit_devant() -> Vector3:
	if _objet.fiche.get("vers_la_cible", false):
		var cible: Node3D = _heros.get_node("Ciblage").cible_actuelle()
		if cible != null:
			return _a_portee(cible.global_position)
	return _heros.global_position + _heros.devant() * float(_objet.fiche["lancer_m"])


func _sous_la_souris() -> Vector3:
	var point := get_viewport().get_mouse_position()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		point = get_viewport().get_visible_rect().size / 2.0
	var camera := get_viewport().get_camera_3d()
	var oeil := camera.project_ray_origin(point)
	var loin := oeil + camera.project_ray_normal(point) * VUE
	var vu := _heros.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(oeil, loin, Calques.DECOR, [_heros.get_rid()]))
	return _a_portee(vu.get("position", loin))


func _a_portee(but: Vector3) -> Vector3:
	var ecart := but - _heros.global_position
	ecart.y = 0.0
	return but if ecart.length() <= _commun("portee_du_lancer_m") \
		else _heros.global_position + ecart.normalized() * _commun("portee_du_lancer_m")


func _au_sol(point: Vector3) -> Vector3:
	var y: Variant = PlaceDeCombat.terrain(_heros, point)
	return Vector3(point.x, y if y != null else _heros.global_position.y, point.z)


func _ne_plus_viser() -> void:
	_touche = ""
	_apercu.cacher()


func _cacher_le_bouclier(oui: bool) -> void:
	for bouclier: BoneAttachment3D in _heros.get_node("Knight").find_children("Equipement_bouclier", "BoneAttachment3D", true, false):
		if bouclier.bone_name == MAIN:
			bouclier.visible = not oui


# Une fois par partie, et jamais dans le décor.
func _expliquer() -> void:
	if _explique:
		return
	_explique = true
	_heros.get_node("Ciblage").message("Main prise : %s lance, %s pose" % [NomsDeTouches.de_la_case(case_qui_lance()) if une_autre_case_lance() else "la touche du bouclier",
		NomsDeTouches.des_actions(["fouiller"])], 4.0)


# « F : la planter près du gardien », tant qu'il la porte. La touche est lue dans les réglages.
func _montrer_la_consigne() -> void:
	var texte: String = _objet.fiche.get("en_main", "") if _objet != null else ""
	if texte != "" and consigne.get_parent() == null:
		consigne.position.y = 2.35
		consigne.pixel_size = 0.001
		consigne.font_size = 30
		consigne.outline_size = 8
		consigne.fixed_size = true
		consigne.no_depth_test = true
		consigne.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_heros.add_child(consigne)
	var touches := InputMap.action_get_events("fouiller")
	var touche := OS.get_keycode_string((touches[0] as InputEventKey).physical_keycode) \
		if not touches.is_empty() and touches[0] is InputEventKey else "?"
	var voulu := "%s : %s" % [touche, texte] if texte != "" else ""
	if consigne.text != voulu:
		consigne.text = voulu
		if voulu != "":
			_noter("consigne en main : « %s »" % voulu)
	consigne.visible = voulu != ""


# F sans rien à prendre : pour ceux qui s'affichaient presque, la vraie raison (zone_a_cliquer.gd,
# pourquoi_pas()) ; « trop loin » seulement s'il l'est. Assez près, elle se dit aussi à l'écran.
func _noter_trop_loin() -> void:
	for objet: Node3D in get_tree().get_nodes_in_group(ObjetPorte.GROUPE):
		var loin := _heros.global_position.distance_to(objet.zone.global_position)
		if objet.libre() and loin <= objet.zone.portee * 2.0:
			var raison: String = objet.zone.pourquoi_pas()
			_noter("touche F sans effet : %s" % raison, objet)
			if loin <= objet.zone.portee and raison != "" and _heros.has_node("Ciblage"):
				_heros.get_node("Ciblage").message(raison.substr(0, 1).to_upper() + raison.substr(1))


func _noter(quoi: String, objet := _objet) -> void:
	get_node("/root/Debug").noter("porter", "%s : %s" % [objet.sorte, quoi])
