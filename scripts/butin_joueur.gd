extends Node
## =============================================================================
## butin_joueur.gd — Fouiller les corps, utiliser le sac, montrer les armes
## =============================================================================
## Créé par main.gd. La touche F vide tous les corps à portée ; un clic droit
## bref, même à côté, vide le plus proche du curseur. Dans le sac, le clic droit
## équipe ou boit.
##
## Avec le système "clic_ce_qui_est_vise", un clic droit bref ne sert qu'à une chose,
## et c'est premier_sous() qui dit laquelle : ce qui est sous le curseur d'abord, le
## corps à fouiller en dernier. Le ciblage, les métiers et le curseur suivent sa réponse.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Appui := preload("res://scripts/appui.gd")
const SourisSurLeJeu := preload("res://scripts/souris_sur_le_jeu.gd")
const Butin := preload("res://scripts/butin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const Bucheron := preload("res://scripts/bucheron.gd")
const PierreDuBaton := preload("res://scripts/pierre_du_baton.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const Outils := preload("res://scripts/outils.gd")
const EffetsPotions := preload("res://scripts/effets_potions.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Larcin := preload("res://scripts/larcin.gd")
const Repas := preload("res://scripts/nourriture/repas.gd")
const Refus := preload("res://scripts/refus.gd")
## Place du bouclier rangé dans le dos du chevalier (os "chest").
const BOUCLIER_AU_DOS := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -0.36))
## Os du chevalier où s'accroche chaque emplacement visible.
const OS_PAR_EMPLACEMENT := {"arme": "handslot.r", "bouclier": "handslot.l"}
const DUREE_MESSAGE := 3.0
## Système (data/systemes.json) : ce qui est sous le curseur passe en premier.
const SYSTEME_VISE := "clic_ce_qui_est_vise"
## Ce qu'un clic droit bref peut viser (premier_sous).
enum Vise { RIEN, PERSONNAGE, OBJET, ARBRE, ENNEMI, CORPS, DEPOUILLE }
## Qui est à portée, et qui le dit : regardé toutes les tant de secondes, ou dès que le héros
## a fait un demi-mètre.
const ENTRE_DEUX_REGARDS := 0.1
const PAS_D_UN_REGARD := 0.5

var _joueur: Node3D
var _donnees: Node  # l'autoload Joueur
var _hud: CanvasLayer
var _ciblage: Node
var _messages: VBoxContainer
var _sous_le_titre: Control  # tout l'écran ; il descend quand un titre est au milieu, les messages avec lui
var _appui := Appui.new()  # durée de l'appui droit
var _image_du_clic_pris := -1  # image où un clic a servi à fouiller
var _image_du_clic := -1       # image où le dernier clic bref a été relâché
var _vise_a_l_appui := Vise.RIEN  # ce qui était sous le curseur à l'appui
var _dialogue: Node
var _point_appui := Vector2.ZERO
var _attaches := {}  # emplacement -> BoneAttachment3D
var _mains_prises := false  # l'arme et le bouclier sont dans le dos
var _en_garde := false  # il pare : une arme à deux mains et le bouclier échangent leur place
var _tirage := RandomNumberGenerator.new()
var _depuis := ENTRE_DEUX_REGARDS  # secondes depuis le dernier regard
var _regarde_d_ici := Vector3.INF  # où était le héros à ce regard
var _plusieurs := false            # plusieurs corps à portée : le curseur choisit


func configurer(joueur: Node3D, hud: CanvasLayer) -> void:
	name = "ButinJoueur"
	_joueur = joueur
	_hud = hud
	_donnees = get_node("/root/Joueur")
	_ciblage = joueur.get_node_or_null("Ciblage")

	var calque := CanvasLayer.new()
	add_child(calque)
	_messages = VBoxContainer.new()
	_messages.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 150)
	_messages.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_messages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_messages.add_to_group("sous_les_barres_boss")  # barre_boss.gd les tient dessous
	_sous_le_titre = Control.new()
	_sous_le_titre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sous_le_titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	calque.add_child(_sous_le_titre)
	_sous_le_titre.add_child(_messages)

	_dialogue = joueur.get_parent().get_node_or_null("Dialogue")
	if _dialogue != null:
		_dialogue.clic_dans_le_vide.connect(_ouvrir_sous)
	joueur.get_node("CombatJoueur").capacite_lancee.connect(_sur_capacite_lancee)
	joueur.get_node("VolPlane").mains_prises.connect(ranger_dans_le_dos)
	hud.objet_utilise.connect(utiliser)
	hud.objet_retire.connect(enlever)
	hud.protection_demandee.connect(_changer_la_protection)
	_tirage.randomize()
	_donnees.inventaire.change.connect(hud.rafraichir_sac)
	_donnees.personnage.equipement.change.connect(_sur_equipement_change)
	_donnees.longue_vue_change.connect(_sur_equipement_change)
	# Une potion peut rendre une part du maximum : son info-bulle suit le niveau.
	_donnees.personnage.niveau_change.connect(hud.rafraichir_sac.unbind(1))
	_donnees.personnage.effets.commence.connect(_sur_effet_commence)
	_donnees.personnage.effets.fini.connect(_sur_effet_fini)
	_ranger_le_surplus()
	_fournir()
	_montrer_equipement()
	_tenir_l_arme.call_deferred()  # l'arbre d'animation est construit en différé


func _process(delta: float) -> void:
	_appui.avancer(delta)
	_laisser_la_place_au_titre()
	_degager_la_vue()
	if _joueur == null:
		return
	_depuis += delta
	if _depuis >= ENTRE_DEUX_REGARDS or _joueur.global_position.distance_to(_regarde_d_ici) > PAS_D_UN_REGARD:
		_regarder_les_corps()
	if _en_garde and not _joueur.get_node("CombatJoueur").bouclier_leve():
		_se_mettre_en_garde(false)


# Dos à un mur, la caméra peut se retrouver contre le bouclier du héros, ou dedans : il prenait tout
# l'écran. Collé à elle, il ne se dessine plus ; à un pas, il se voit toujours. Il pare de la même façon.
func _degager_la_vue() -> void:
	var attache := _attaches.get("bouclier") as Node3D
	var oeil := get_viewport().get_camera_3d()
	if attache == null or oeil == null:
		return
	var gene := false
	var pres := Catalogue.reglage("camera_bouclier_m")
	if pres > 0.0:
		for maille: MeshInstance3D in attache.find_children("*", "MeshInstance3D", true, false):
			var boite := maille.global_transform * maille.get_aabb()
			if (oeil.global_position.clamp(boite.position, boite.end) - oeil.global_position).length() < pres:
				gene = true
	# Le modèle seul, jamais l'attache : c'est elle qu'on range pour porter un objet ou couper du bois.
	var change := false
	for modele: Node in attache.get_children():
		if modele is Node3D and modele.visible == gene:
			modele.visible = not gene
			change = true
	if change:
		get_node("/root/Debug").noter("camera", "bouclier %s" % ("caché, la caméra est dessus" if gene else "remontré"))


# « Nouvel objectif » s'écrit au même endroit que « Trouvé : … » : tant qu'un titre est là, les
# messages se rangent dessous. Un titre qui file à sa place, en rapetissant, ne les pousse plus.
func _laisser_la_place_au_titre() -> void:
	if _messages == null:  # la carte s'ouvre encore
		return
	var bas := 0.0
	if _messages.get_child_count() > 0:
		for titre: Control in get_tree().get_nodes_in_group("titre_du_milieu"):
			if titre.is_visible_in_tree() and titre.modulate.a > 0.05 and titre.scale.x > 0.95:
				bas = maxf(bas, titre.get_global_rect().end.y)
	var haut := _messages.global_position.y - _sous_le_titre.position.y
	_sous_le_titre.position.y = maxf(bas + 4.0 - haut, 0.0) if bas > 0.0 else 0.0


func _regarder_les_corps() -> void:
	_depuis = 0.0
	_regarde_d_ici = _joueur.global_position
	var proches := []
	for c in _corps_marques():
		var proche := a_portee(c)
		c.signaler_butin(proche)
		if proche:
			proches.append(c)
	_plusieurs = proches.size() > 1
	_garder_un_texte(proches)


# Un clic droit n'ouvre qu'un corps : lui seul le dit. Curseur loin de tous : le plus
# proche du héros. Quand les textes parlent de F, qui les vide tous, chacun garde le sien.
func _garder_un_texte(proches: Array) -> void:
	if proches.size() < 2 or not Catalogue.systeme_actif(ToucheFouiller.SYSTEME_TEXTES):
		return
	var choisi := corps_sous(get_viewport().get_mouse_position()) if SourisSurLeJeu.oui(self) else null
	if choisi == null or not choisi in proches:
		choisi = proches.reduce(func(a: Node3D, b: Node3D) -> Node3D: return b if _distance(b) < _distance(a) else a)
	for c in proches:
		if c != choisi:
			SigneButin.taire(c)


## Une ligne par nouvelle : plusieurs objets ramassés d'un coup restent lisibles. Taille
## et nombre de lignes : "messages_butin_*" dans reglages.json. Un texte déjà à l'écran
## ne s'empile pas : sa ligne reste, avec le nombre de fois.
func message(texte: String, couleur := Color.WHITE) -> void:
	if Catalogue.systeme_actif(SYSTEME_VISE):
		for deja: Label in _messages.get_children():
			if deja.get_meta("texte") == texte and not deja.is_queued_for_deletion():
				deja.set_meta("fois", deja.get_meta("fois") + 1)
				deja.text = "%s (× %d)" % [texte, deja.get_meta("fois")]
				_effacer_plus_tard(deja)
				return
	var taille := int(Catalogue.reglage("messages_butin_taille"))
	var ligne := Label.new()
	ligne.text = texte
	ligne.set_meta("texte", texte)
	ligne.set_meta("fois", 1)
	ligne.modulate = couleur
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.add_theme_font_size_override("font_size", taille)
	@warning_ignore("integer_division")
	ligne.add_theme_constant_override("outline_size", taille / 4)
	ligne.add_theme_color_override("font_outline_color", Color.BLACK)
	_messages.add_child(ligne)
	while _messages.get_child_count() > int(Catalogue.reglage("messages_butin_lignes")):
		_messages.get_child(0).free()
	_effacer_plus_tard(ligne)


func _effacer_plus_tard(ligne: Label) -> void:
	if ligne.has_meta("fin"):
		(ligne.get_meta("fin") as Tween).kill()
	var fin := ligne.create_tween()
	fin.tween_callback(ligne.queue_free).set_delay(DUREE_MESSAGE)
	ligne.set_meta("fin", fin)


func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseMotion:
		_appui.bouger(evenement.relative.length())
		if _plusieurs:
			_depuis = ENTRE_DEUX_REGARDS  # le texte suit le curseur sans attendre


# Ni le clic droit ni F ne sont marqués comme traités : la caméra, le ciblage
# et le dialogue les reçoivent aussi. Le clic se juge à sa durée : la souris peut
# bouger un peu (caméra) sans que la fouille soit perdue. Son chemin ne compte que
# si l'image s'est figée : on ne sait plus si le bouton a été tenu.
func _unhandled_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		fouiller_autour()
		return
	var clic := evenement as InputEventMouseButton
	if clic == null or clic.button_index != MOUSE_BUTTON_RIGHT:
		return
	if clic.pressed and not SourisSurLeJeu.oui(self):
		return  # sur une fenêtre : rien derrière ne prend le clic
	if clic.pressed:
		_appui.commencer()
		_point_appui = clic.position
		if Catalogue.systeme_actif(SYSTEME_VISE):
			_vise_a_l_appui = _chercher_sous(clic.position)
		return
	# Ce nœud reçoit le clic avant dialogue.gd, qui prévient ensuite les autres.
	_image_du_clic = Engine.get_process_frames()
	if _appui.bref(Catalogue.reglages_butin()["appui_fouille_max_ms"], Catalogue.reglage("souris_seuil_rotation_px")):
		_sur_clic(_point_appui)


func a_portee(corps: Node3D) -> bool:
	return _distance(corps) <= float(Catalogue.reglages_butin()["portee_fouille"])


# Depuis le bord du corps : un boss se fouille sans marcher jusqu'à son centre.
func _distance(corps: Node3D) -> float:
	return corps.distance_bord(_joueur.global_position)


# Les corps qui portent encore quelque chose.
func _corps_marques() -> Array:
	return (get_tree().get_nodes_in_group("ennemis") + get_tree().get_nodes_in_group("coffres")).filter(
		func(e: Node) -> bool: return e.has_method("est_vivant") and not e.est_vivant() and not e.butin.is_empty())


## Touche F : tout ce qui est à portée, du plus proche au plus loin.
func fouiller_autour() -> void:
	var corps := _corps_marques()
	var proches := corps.filter(a_portee)
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
	for c in proches:
		fouiller(c)
	# F n'a servi à personne : l'objet à portée qui refuse dit pourquoi (refus.gd).
	var refuse := _qui_refuse_a_portee() if proches.is_empty() else null
	if refuse != null:
		Refus.du_clic(refuse)
	elif proches.is_empty() and not corps.is_empty():
		message("Trop loin pour fouiller")


# Le plus proche des objets du clic droit à portée dont le clic ne ferait rien maintenant.
func _qui_refuse_a_portee() -> Node3D:
	var proche: Node3D = null
	for objet: Node in get_tree().get_nodes_in_group(ToucheFouiller.GROUPE):
		if not objet is Node3D or not objet.has_method("raison_du_refus") or not _donnees.personnage.est_vivant():
			continue
		var a_cote: bool = objet.a_portee() if not objet.has_method("_refus_a_portee") else objet._refus_a_portee() != ""
		if a_cote and str(objet.raison_du_refus()) != "" and (proche == null \
				or _joueur.global_position.distance_to(objet.global_position) < _joueur.global_position.distance_to(proche.global_position)):
			proche = objet
	return proche


## À qui revient un clic droit bref à ce point de l'écran. Au relâchement, la réponse
## est celle de l'appui : un personnage qui marche a pu s'en aller entre les deux, et le
## corps qu'on vient de vider ne laisse pas le même clic à l'arbre derrière lui.
func premier_sous(point: Vector2) -> Vise:
	if _image_du_clic == Engine.get_process_frames() and point == _point_appui:
		return _vise_a_l_appui
	return _chercher_sous(point)


## Ce qu'il y a sous ce point en ce moment, pour le curseur. premier_sous() ne va pas :
## dans l'image du clic il répond encore « un corps », que ce clic vient de vider.
func sous_le_curseur(point: Vector2) -> Vise:
	return _chercher_sous(point)


# Dans l'ordre : le personnage, ce qui s'ouvre et l'arbre à portée, l'ennemi (même un
# peu à côté : il bouge), le corps à portée, puis le corps déjà vide, pour l'équarrisseur.
# Trop loin ne passe qu'après tout cela.
# En combat, l'ennemi est servi avant les choses : un coup un peu à côté ne se met pas
# à couper du bois.
func _chercher_sous(point: Vector2) -> Vise:
	if ToucheFouiller.texte_sous(self, point) != null:
		return Vise.OBJET
	# Un étai, un levier, une porte touchés eux-mêmes, et assez près : l'ennemi d'à côté attend.
	if ToucheFouiller.prend_le_clic(self, point) != null:
		return Vise.OBJET
	var personnage: Node3D = _dialogue.personnage_sous(point) if _dialogue != null else null
	if personnage != null and not personnage.is_in_group("ennemis"):
		return Vise.PERSONNAGE
	var ennemi: Node3D = _ciblage.ennemi_sous(point) if _ciblage != null else null
	if ennemi != null and (ennemi == personnage or _joueur.get_node("Regeneration").en_combat()):
		return Vise.ENNEMI
	var objet := ToucheFouiller.sous(self, point)
	if objet != null and objet.a_portee():
		return Vise.OBJET
	var corps := corps_sous(point)
	var bien_vise := corps != null and a_portee(corps) \
		and _ecart_a_l_ecran(corps, point) <= _rayon_de_fouille(false)
	if bien_vise and corps.is_in_group("coffres"):
		return Vise.CORPS
	# Un corps tombé devant le tronc cache l'arbre : c'est lui qui est sous le curseur.
	var arbre := _arbre_a_portee(point)
	if arbre != null and not (bien_vise and _recul(corps) < _recul(arbre)):
		return Vise.ARBRE
	if ennemi != null:
		return Vise.ENNEMI
	if corps != null and a_portee(corps):
		return Vise.CORPS
	if _depouille_sous(point):
		return Vise.DEPOUILLE
	if objet != null:
		return Vise.OBJET
	return Vise.CORPS if corps != null else Vise.RIEN


func _recul(objet: Node3D) -> float:
	return get_viewport().get_camera_3d().global_position.distance_to(objet.global_position)


func _sur_clic(point: Vector2) -> void:
	if Catalogue.systeme_actif(SYSTEME_VISE):
		if premier_sous(point) == Vise.CORPS:
			var vise := corps_sous(point)
			if vise != null:
				fouiller(vise)
		return
	# Un vivant sous le clic passe d'abord : il devient la cible.
	if _ciblage != null and _ciblage.ennemi_sous(point) != null:
		return
	var corps := corps_sous(point)
	if corps != null:
		if a_portee(corps):
			_image_du_clic_pris = Engine.get_process_frames()
		elif ToucheFouiller.sous(self, point) != null or _clic_pour_un_metier(point):
			return  # le clic est pour ce coffre, cette porte, cet arbre ou ce rocher
		fouiller(corps)


func _clic_pour_un_metier(point: Vector2) -> bool:
	return _arbre_a_portee(point) != null or _depouille_sous(point)


# Vrai si un clic à cet endroit dépècerait un corps vide (equarrisseur.gd).
func _depouille_sous(point: Vector2) -> bool:
	return get_tree().get_nodes_in_group(Bucheron.GROUPE).any(func(metier: Node) -> bool:
		return metier._joueur == _joueur and metier.has_method("corps_sous") and metier.corps_sous(point) != null)


# L'arbre ou le rocher qu'un clic à cet endroit ferait travailler, ou null.
func _arbre_a_portee(point: Vector2) -> Node3D:
	for metier in get_tree().get_nodes_in_group(Bucheron.GROUPE):
		if metier._joueur == _joueur and metier.clic_pour_un_arbre(point):
			return metier._sous(point)
	return null


# Coffre personnel, portes. Le clic vient de dialogue.gd, bref et souris immobile :
# tourner la vue n'ouvre rien.
func _ouvrir_sous(point: Vector2) -> void:
	var objet := ToucheFouiller.sous(self, point)
	if objet == null and _donnees.personnage.est_vivant():
		_noter_visee_a_cote()
	if objet == null or not _donnees.personnage.est_vivant():
		return
	if Catalogue.systeme_actif(SYSTEME_VISE):
		if premier_sous(point) != Vise.OBJET:
			return
	elif _ciblage != null and _ciblage.ennemi_sous(point) != null and ToucheFouiller.prend_le_clic(self, point) == null:
		return
	cliquer_sur(objet)


## Le clic droit sur [param objet] (touche_fouiller.gd), et ce qu'il a donné : « utilisé »,
## « refusé, <raison> » ou « trop loin, à … ». Un clic qui ne fait rien dit pourquoi, près du
## héros (refus.gd), avant la ligne « clic_droit » du journal.
func cliquer_sur(objet: Node3D) -> String:
	var suite := "trop loin"
	if objet.a_portee():
		suite = "utilisé" if objet.clic_droit() else "refusé"
		if suite == "refusé":
			var raison := Refus.raison_de(objet)
			suite += ", " + raison
			if not Refus.deja_dit(self):
				Refus.dire(self, objet, raison)
	else:
		# La vraie raison (zone_a_cliquer.gd) : « trop loin » seulement s'il l'est.
		# Hors de portée pour autre chose que la distance (le loup n'a plus faim) : sa raison.
		var autre := "" if objet.has_method("pourquoi_pas") else Refus.raison_de(objet, "")
		suite = objet.pourquoi_pas() if objet.has_method("pourquoi_pas") else autre if autre != "" \
			else "trop loin, à %.1f m" % _joueur.global_position.distance_to(objet.global_position)
		Refus.dire(self, objet, "Trop loin" if suite.begins_with("trop loin") else suite, suite)
	var debug := get_node("/root/Debug")
	debug.noter("clic_droit", "%s : %s" % [debug.id_et_lieu(objet), suite])
	return suite


# Un clic droit qui ne touche rien, alors qu'un texte « Clic droit : » s'affiche : il a visé
# à côté. Le plus proche de ceux qu'on pouvait prendre ou ouvrir.
func _noter_visee_a_cote() -> void:
	var proche: Node3D = null
	for zone: Node in get_tree().get_nodes_in_group(ToucheFouiller.GROUPE):
		if zone is Node3D and zone.has_method("invite") and zone.a_portee() and (proche == null \
				or _joueur.global_position.distance_to(zone.global_position) < _joueur.global_position.distance_to(proche.global_position)):
			proche = zone
	if proche != null:
		var debug := get_node("/root/Debug")
		debug.noter("clic_droit", "%s : visée à côté, à %.1f m (%s)" % [debug.id_et_lieu(proche),
			_joueur.global_position.distance_to(proche.global_position), proche.invite()])


## Vrai si ce point vise un ennemi, un corps ou un arbre à portée : une porte ouverte leur
## laisse le clic (touche_fouiller.gd).
func vise_autre_chose(point: Vector2) -> bool:
	if _ciblage != null and _ciblage.ennemi_sous(point) != null:
		return true
	var corps := corps_sous(point)
	return corps != null and a_portee(corps) or _arbre_a_portee(point) != null


## Vrai si le clic de cette image revient à un corps : le corps passe avant
## l'arbre, mais un corps trop loin ne gêne pas la coupe.
func clic_pour_un_corps(point: Vector2) -> bool:
	if Catalogue.systeme_actif(SYSTEME_VISE):
		return premier_sous(point) == Vise.CORPS
	if _image_du_clic_pris == Engine.get_process_frames():
		return true
	var corps := corps_sous(point)
	return corps != null and a_portee(corps)


## Le corps marqué le plus proche du curseur, dans un large rayon ; ceux à
## portée passent avant les autres. Ou null. Avec SYSTEME_VISE, le rayon est plus
## petit, et un corps trop loin doit être vraiment visé.
func corps_sous(point: Vector2) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var rayon := _rayon_de_fouille(true)
	var meilleur: Node3D = null
	var note_meilleure := INF
	for corps in _corps_marques():
		var ecart := _ecart_a_l_ecran(corps, point)
		var pres := a_portee(corps)
		var note := ecart if pres else ecart + rayon
		if ecart <= _rayon_de_fouille(pres) and note < note_meilleure:
			meilleur = corps
			note_meilleure = note
	return meilleur


# Autour du curseur, en pixels.
func _rayon_de_fouille(a_portee_du_heros: bool) -> float:
	if not Catalogue.systeme_actif(SYSTEME_VISE):
		return float(Catalogue.reglages_butin()["rayon_clic_fouille_pixels"])
	return float(Catalogue.reglages_butin()["rayon_clic_vise_pixels" if a_portee_du_heros
		else "rayon_clic_vise_trop_loin_pixels"])


# Pixels entre ce point et le corps ; INF s'il est derrière la caméra.
func _ecart_a_l_ecran(corps: Node3D, point: Vector2) -> float:
	var camera := get_viewport().get_camera_3d()
	var bas: Vector3 = corps.global_position + Vector3(0.0, 0.2, 0.0)
	var haut: Vector3 = corps.global_position + Vector3(0.0, 0.9, 0.0)
	if camera.is_position_behind(bas) or camera.is_position_behind(haut):
		return INF
	var ecart := point.distance_to(Geometry2D.get_closest_point_to_segment(point,
		camera.unproject_position(bas), camera.unproject_position(haut)))
	# Un gros corps se clique sur toute sa longueur et sa largeur.
	if corps.has_method("axe_visee"):
		var axe: PackedVector3Array = corps.axe_visee()
		ecart = minf(ecart, point.distance_to(Geometry2D.get_closest_point_to_segment(point,
			camera.unproject_position(axe[0]), camera.unproject_position(axe[1]))))
	if corps.rayon_corps > 0.0:
		ecart = maxf(ecart - camera.unproject_position(bas).distance_to(camera.unproject_position(
			bas + camera.global_basis.x * corps.rayon_corps)), 0.0)
	return ecart


## Prend l'objet du corps. Renvoie false s'il y reste (trop loin, sac plein).
func fouiller(corps: Node3D) -> bool:
	if corps.est_vivant() or corps.butin.is_empty() or not _donnees.personnage.est_vivant():
		return false
	if not a_portee(corps):
		message("Trop loin pour fouiller")
		if Catalogue.systeme_actif(SYSTEME_VISE):
			get_node("/root/Debug").noter("butin", "%s : trop loin pour fouiller, à %.1f m" % [
				get_node("/root/Debug").id_et_lieu(corps), _distance(corps)])
		return false
	if corps.has_method("s_ouvrir"):
		corps.s_ouvrir(_joueur)
	if corps.butin.has(Larcin.VOLE):
		return _reprendre_l_objet_vole(corps)
	var trouve: Dictionary = corps.butin
	# Gardé sur le corps : sac plein, le même objet attend au prochain essai.
	var tire: String = trouve["id"]
	# Sans hasard (gains_fixes.gd), l'objet est déjà fait : « cle », ramassé tel quel.
	if not trouve.has("cle"):
		trouve.merge(Butin.trouvaille(_donnees, trouve, _tirage), true)
	if trouve["id"] != tire:
		var pourquoi := "aucun équipement ne servirait" if Catalogue.obtenir_objet(trouve["id"])["emplacement"] == "" else "plus utile"
		get_node("/root/Debug").noter("butin", "%s : %s à la place de %s" % [pourquoi, trouve["id"], tire])
	var cle: String = trouve["cle"] if trouve.has("cle") else Butin.creer_objet(_donnees, trouve["id"], trouve["rarete"], _tirage)
	var objet := Catalogue.obtenir_objet(cle)
	var quantite: int = trouve["quantite"]
	if trouve["id"] in [Butin.MONNAIE, Butin.LINGOT] and Styles.actif():
		quantite = roundi(quantite * Styles.valeur(_donnees, "or_trouve", 1.0))
	var tendance: String = objet.get("tendance", "")
	var source: String = ("dans " if corps.is_in_group("coffres") else "sur ") \
		+ get_node("/root/Debug").id_et_lieu(corps)
	var provenance: String = "coffre " + corps.name if corps.is_in_group("coffres") \
		else "corps de " + (corps.personnage.obtenir_nom() if "personnage" in corps else str(corps.name))
	if tendance != "":
		source += ", tendance : %s (%s)" % [tendance,
			"arme en main" if tendance == Butin.tendance_utile(_donnees, cle) else "au hasard"]
	if trouve["id"] in [Butin.MONNAIE, Butin.LINGOT]:
		_donnees.inventaire.gagner_pieces(quantite)
		JournalObjets.noter({trouve["id"]: quantite}, provenance)
		var quoi := "Lingot d'or : + " if trouve["id"] == Butin.LINGOT else "+ "
		message(quoi + Butin.texte_monnaie(quantite), Color(1.0, 0.85, 0.3))
		get_node("/root/Debug").noter("butin", "ramassé : %s%s, %s" % [Butin.texte_monnaie(quantite),
			" (lingot d'or)" if trouve["id"] == Butin.LINGOT else "", source])
	else:
		var en_or := _changer_en_or(cle, quantite, provenance, source)
		if not en_or:
			if not _donnees.inventaire.ramasser(cle, quantite):
				message("Sac plein : %s reste sur le corps" % Butin.nom(cle), Color(1.0, 0.5, 0.4))
				get_node("/root/Debug").noter("butin", "sac plein (%d cases) : %s reste, %s" % [_donnees.inventaire.nombre_de_cases(), cle, source])
				return false
			get_node("/root/Debug").noter_objet("ramassé", cle, quantite, source)
			JournalObjets.noter({cle: quantite}, provenance)
			var rarete := Catalogue.obtenir_rarete(objet["rarete"])
			message("Trouvé : %s (%s)" % [Butin.nom(cle), rarete["nom"].to_lower()], Color(rarete["couleur"]))
		# Une tenue vient avec une arme ou une coiffe : elles entrent même dans un sac
		# plein. La tenue changée en or, l'autre objet se juge à son tour.
		for simple in trouve.get("avec", []):
			if en_or and _changer_en_or(simple, 1, provenance, source):
				continue
			_donnees.inventaire.ajouter(simple)
			get_node("/root/Debug").noter_objet("ramassé", simple, 1, source)
			JournalObjets.noter({simple: 1}, provenance)
			message("Avec : %s" % Butin.nom(simple))
		if trouve.has("avec"):
			_donnees.tenue_trouvee = true
			if not en_or:
				message("Ouvre ton sac (B), clic droit pour enfiler ta tenue", Color(1.0, 0.85, 0.3))
	GainsFixes.pris(_donnees, trouve)  # sans hasard : gagné une fois, ramassé
	get_node("/root/Debug").raconter(corps, "fouillé", {"objet": cle, "quantite": quantite})
	corps.prendre_butin()
	_outil_en_plus(corps)
	get_node("/root/Sons").jouer("butin")
	get_node("/root/Sauvegarde").demander_sauvegarde()
	if not corps.butin.is_empty():
		fouiller(corps)  # un second objet : grande vague
	return true


# Le corps d'un voleur : l'objet du joueur (larcin.gd), le même, et sa bourse. Sac plein,
# la bourse vient, l'objet attend et le corps reste.
func _reprendre_l_objet_vole(corps: Node3D) -> bool:
	var attendait: bool = corps.garde_l_objet_vole()
	var pris: Dictionary = _donnees.larcin.reprendre(_donnees) if attendait else {"cle": "", "pieces": 0}
	var debug := get_node("/root/Debug")
	var source: String = "sur " + debug.id_et_lieu(corps)
	if pris["pieces"] > 0:
		debug.noter("butin", "bourse du voleur : %s, %s" % [Butin.texte_monnaie(pris["pieces"]), source])
		JournalObjets.noter({Butin.MONNAIE: pris["pieces"]}, "corps de " + corps.personnage.obtenir_nom())
		message("Sa bourse : + " + Butin.texte_monnaie(pris["pieces"]), Color(1.0, 0.85, 0.3))
		get_node("/root/Sauvegarde").demander_sauvegarde()
	if attendait and corps.garde_l_objet_vole():
		var reste: String = _donnees.larcin.cle
		debug.noter("butin", "sac plein : %s reste, %s" % [reste, source])
		message("Sac plein : %s reste sur le corps" % Butin.nom(reste), Color(1.0, 0.5, 0.4))
		return false
	var cle: String = pris["cle"]
	if cle != "":
		var rarete := Catalogue.obtenir_rarete(Catalogue.obtenir_objet(cle)["rarete"])
		debug.noter_objet("rendu", cle, 1, source)
		JournalObjets.noter({cle: 1}, "repris au voleur")
		message("Tu récupères : %s (%s)" % [Butin.nom(cle), rarete["nom"].to_lower()], Color(rarete["couleur"]))
	debug.raconter(corps, "fouillé", {"objet": cle if cle != "" else Butin.MONNAIE, "quantite": 1 if cle != "" else pris["pieces"]})
	corps.prendre_butin()
	get_node("/root/Sons").jouer("butin")
	get_node("/root/Sauvegarde").demander_sauvegarde()
	if not corps.butin.is_empty():
		fouiller(corps)
	return true


# Un objet blanc moins bien que le sien : ce que Gaspard en donnerait, à la place.
# Renvoie false, sans rien donner, s'il mérite d'aller dans le sac.
func _changer_en_or(cle: String, quantite: int, provenance: String, source: String) -> bool:
	if not Butin.ne_vaut_que_l_or(_donnees, cle):
		return false
	var montant := Marchand.prix_rachat(cle) * quantite
	_donnees.inventaire.gagner_pieces(montant)
	get_node("/root/Debug").noter_objet("changé en or", cle, quantite, "%s, %s" % [Butin.texte_monnaie(montant), source])
	JournalObjets.noter({cle: quantite}, "%s, %s" % [provenance, Butin.texte_monnaie(montant)], JournalObjets.EN_OR)
	message("Changé en or : %s, + %s" % [Butin.nom(cle), Butin.texte_monnaie(montant)], Color(1.0, 0.85, 0.3))
	return true


# De temps en temps, une pioche ou une hache tombe à côté : en plus du butin,
# jamais à sa place.
func _outil_en_plus(corps: Node3D) -> void:
	var cle := "" if GainsFixes.actif() else Outils.trouver(_donnees.inventaire, _tirage, corps.is_in_group("coffres"))
	if cle == "":
		return
	for sol in get_tree().get_nodes_in_group("objets_au_sol"):
		if sol.laisser(cle, corps.global_position):
			var qualite := Catalogue.obtenir_rarete(Catalogue.obtenir_objet(cle)["rarete"])
			message("En plus : %s (%s), par terre" % [Butin.nom(cle), qualite["nom"].to_lower()],
				Color(qualite["couleur"]))
			get_node("/root/Debug").noter_objet("tombé", cle, 1,
				"près de " + get_node("/root/Debug").id_et_lieu(corps))
			return


## Clic droit sur un objet du sac : l'équiper, ou le boire.
func utiliser(cle: String) -> void:
	var objet := Catalogue.obtenir_objet(cle)
	var personnage: Personnage = _donnees.personnage
	if _donnees.est_une_longue_vue(cle):  # en main, ou rangée ; l'arme reste équipée
		if _donnees.basculer_la_longue_vue(cle):
			get_node("/root/Sauvegarde").demander_sauvegarde()
		return
	if Repas.est_de_la_nourriture(cle):  # s'asseoir et manger : nourriture/repas.gd
		var repas := get_tree().get_first_node_in_group(Repas.GROUPE)
		if repas != null:
			repas.manger(cle)
		return
	var rendu := personnage.effet_de_potion(objet)
	if objet.is_empty() or not _donnees.inventaire.possede(cle) or not personnage.est_vivant():
		return
	if objet["emplacement"] != "":
		var refus: String = _donnees.refus_d_equiper(cle)
		if refus != "":
			message(refus, Color(1.0, 0.5, 0.4))
			get_node("/root/Debug").noter("objet", "refusé : %s, %s" % [cle, refus.to_lower()])
			return
		var bouclier: String = personnage.equipement.obtenir("bouclier")
		_donnees.equiper(objet["emplacement"], cle)
		if bouclier != "" and personnage.equipement.obtenir("bouclier") == "":
			message("Arme à deux mains : ton bouclier est dans le sac")
	elif rendu != Vector2i.ZERO:
		var utile: bool = (rendu.x > 0 and personnage.obtenir_pv() < personnage.obtenir_pv_max()) \
			or (rendu.y > 0 and personnage.obtenir_mana() < personnage.obtenir_mana_max())
		var combat := _joueur.get_node_or_null("CombatJoueur")
		var rend_les_sorts: bool = objet.get("rend_les_sorts", false) and combat != null
		# Un sort de sa barre. Le coup de base se recharge sans cesse : il ne vaut pas une
		# potion à lui seul.
		utile = utile or rend_les_sorts and combat.sorts_a_rendre().any(func(id: String) -> bool:
			return id in personnage.sorts.obtenir_barre() and not Styles.est_un_coup_de_base(id))
		if not utile:
			message("Tes sorts sont prêts et ton mana est plein" if rend_les_sorts else "Déjà au maximum")
			return
		var attente: float = _donnees.attente_de(objet).x
		if attente > 0.0:
			var laquelle: String = objet["nom"].to_lower() if objet["attente_s"] > 0.0 else "potion"
			message("Prochaine %s dans %d s" % [laquelle, ceili(attente)])
			return
		_donnees.commencer_l_attente(objet)
		_donnees.inventaire.retirer(cle)
		get_node("/root/Debug").noter_objet("bu", cle)
		get_node("/root/Debug").annoncer_soin(personnage, cle)
		personnage.modifier_pv(rendu.x)
		personnage.modifier_mana(rendu.y)
		if rend_les_sorts:
			combat.rendre_les_sorts()
	elif EffetsPotions.duree(cle) > 0.0:
		if personnage.effets.restant(cle) > 0.0:
			message("%s agit encore %d s" % [objet["nom"], ceili(personnage.effets.restant(cle))])
			return
		_donnees.inventaire.retirer(cle)
		get_node("/root/Debug").noter_objet("bu", cle)
		for autre: String in personnage.effets.commencer(cle):
			message("%s : remplacée" % Catalogue.obtenir_objet(autre)["nom"])
			get_node("/root/Debug").noter("potion", "une seule à la fois : %s remplace %s" % [cle, autre])
	else:
		return
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _sur_effet_commence(cle: String) -> void:
	var texte := ", ".join(EffetsPotions.lignes(cle))
	message("%s pendant %d s" % [texte, roundi(EffetsPotions.duree(cle))])
	get_node("/root/Debug").noter("potion", "effet commencé : %s, %s pendant %d s" % [
		cle, texte, roundi(EffetsPotions.duree(cle))])


func _sur_effet_fini(cle: String, reste: float) -> void:
	get_node("/root/Debug").noter("potion", "effet fini : %s%s" % [
		cle, ", arrêté %d s trop tôt" % ceili(reste) if reste > 0.0 else ""])


# Maj + clic droit dans le sac : comme « Protéger de la vente » chez un marchand.
func _changer_la_protection(cle: String) -> void:
	var sac: Inventaire = _donnees.inventaire
	if not sac.possede(cle):
		return
	var oui := not sac.est_protege(cle)
	sac.proteger(cle, oui)
	message("%s : %s" % ["Protégé de la vente" if oui else "Peut de nouveau se vendre", Butin.nom(cle)])
	get_node("/root/Debug").noter_objet("protégé de la vente" if oui else "plus protégé de la vente",
		cle, sac.compter(cle), "depuis le sac")
	get_node("/root/Sauvegarde").demander_sauvegarde()


## Clic droit sur un objet porté, dans le profil : il va dans le sac. La longue-vue, elle, s'allume ou
## s'éteint, comme partout.
func enlever(emplacement: String) -> void:
	var cle: String = _donnees.personnage.equipement.obtenir(emplacement)
	if cle == "" or not _donnees.personnage.est_vivant():
		return
	if emplacement == _donnees.PLACE_LONGUE_VUE:
		utiliser(cle)
		return
	if _donnees.personnage.equipement.est_pretee(emplacement):
		message(_donnees.TENUE_PRETEE, Color(1.0, 0.5, 0.4))
		return
	if not _donnees.inventaire.peut_recevoir(cle):
		message("Sac plein : %s reste sur toi" % Butin.nom(cle), Color(1.0, 0.5, 0.4))
		return
	_donnees.desequiper(emplacement)
	get_node("/root/Sauvegarde").demander_sauvegarde()


# La partie a pu être jouée avec un sac plus grand : ce qui dépasse va au coffre personnel.
# Pas de coffre sur cette carte, ou plus de place : il reste dans le sac, où il se voit et
# sert toujours. Seulement là où le joueur range son sac : ailleurs, rien ne change.
func _ranger_le_surplus() -> void:
	if not Catalogue.systeme_actif("ranger_sac") or get_tree().get_first_node_in_group("coffres_personnels") == null:
		return
	var partis: Dictionary = _donnees.inventaire.envoyer_le_surplus(get_node("/root/Sauvegarde").coffre)
	if partis.is_empty():
		return
	var noms := partis.keys().map(func(cle: String) -> String:
		return Butin.nom(cle) + ("" if partis[cle] == 1 else " ×%d" % partis[cle]))
	var phrase := "Ton sac a %d cases : ce qui dépassait est dans ton coffre, au donjon du château. %s." % [
		_donnees.inventaire.nombre_de_cases(), ", ".join(noms)]
	for cle: String in partis:
		get_node("/root/Debug").noter_objet("rangé", cle, partis[cle], "surplus du sac, au coffre personnel")
	JournalObjets.noter(partis, "surplus du sac, au coffre personnel", JournalObjets.RANGE)
	get_node("/root/Sauvegarde").demander_sauvegarde()
	# Le chat arrive après la carte.
	await get_tree().process_frame
	await get_tree().process_frame
	var chat := get_tree().get_first_node_in_group("terminal")
	if chat != null:
		chat.noter(phrase, Color(1.0, 0.85, 0.4))
	else:
		message(phrase)


# Les objets d'un système à essayer sont donnés d'emblée (data/butin.json), une
# fois par partie : vendus, jetés ou rangés, ils ne reviennent pas. Un objet divin et la
# longue-vue, si : plus nulle part (perdus au sol à la mort), ils reviennent à l'ouverture de la
# carte. La longue-vue est la divine pour le maître du jeu, la simple pour tous les autres
# (Joueur.sa_longue_vue()) ; un héros neuf reprend celle que le précédent a laissée au coffre.
# Sac plein : elle va droit à sa place, elle doit toujours servir. Les autres restent dus, et
# une seule phrase le dit.
func _fournir() -> void:
	var dus: Array[String] = []
	var fournis: Dictionary = Catalogue.reglages_butin().get("fournis", {})
	var ancienne: bool = _donnees.cadeaux == null
	var neuf: bool = _donnees.cadeaux is Array and _donnees.cadeaux.is_empty()
	for systeme in fournis:
		if not Catalogue.systeme_actif(systeme):
			continue
		if _donnees.cadeaux == null:
			_donnees.cadeaux = []
		for voulu: String in fournis[systeme]:
			var vue: bool = voulu == _donnees.LONGUE_VUE
			var id: String = _donnees.sa_longue_vue() if vue else voulu
			var toujours := vue or Catalogue.rarete_a_part(Catalogue.obtenir_objet(id).get("rarete", ""))
			var deja: bool = _donnees.cadeaux.has(id)
			if deja and not toujours:
				continue
			var ou := _ou_est(id, ancienne or toujours)
			if neuf and id == _donnees.LONGUE_VUE_COMMUNE and ou == "au coffre":
				get_node("/root/Sauvegarde").coffre.retirer(id)
				ou = ""
			if vue:
				_noter_la_longue_vue("déjà là, " + ou if ou != "" else "donnée, " + id
					+ ("" if _donnees.inventaire.peut_recevoir(id) else ", sac plein"))
			# Sac plein : rien n'est noté, il viendra au prochain chargement.
			if ou == "":
				if not _donnees.inventaire.ramasser(id):
					if not _a_sa_place(id):
						dus.append(id)
						continue
					if id == _donnees.LONGUE_VUE_COMMUNE:
						message("Sac plein : ta longue-vue est à sa place, dans ton profil")
				get_node("/root/Debug").noter_objet("reçu", id, 1, "rendu, il n'était plus nulle part" if deja else "donné au départ")
				if deja:
					message("%s te revient" % Butin.nom(id), Color(Catalogue.obtenir_rarete(Catalogue.obtenir_objet(id)["rarete"])["couleur"]))
			if not deja:
				_donnees.cadeaux.append(id)
	if not dus.is_empty():
		var noms := dus.map(func(id: String) -> String: return Butin.nom(id))
		message(("Sac plein : %s t'attend. Fais une place, puis rouvre la carte." if dus.size() == 1
			else "Sac plein : %s t'attendent. Fais de la place, puis rouvre la carte.") % ", ".join(noms), Color(1.0, 0.5, 0.4))
		get_node("/root/Debug").noter("butin", "sac plein, encore dus : " + ", ".join(dus))


func _noter_la_longue_vue(quoi: String) -> void:
	get_node("/root/Debug").noter("longue_vue", "au départ : " + quoi)


# Un outil qui a son emplacement, libre : il y va sans passer par une case du sac.
func _a_sa_place(id: String) -> bool:
	var place := str(Catalogue.obtenir_objet(id).get("emplacement", ""))
	if not Equipement.a_part(place) or _donnees.personnage.equipement.obtenir(place) != "":
		return false
	_donnees.inventaire.ajouter(id)
	return _donnees.equiper(place, id)


# Où est cet objet, "" s'il n'est nulle part : dans le sac, porté ou au sol (même celui de la carte
# d'où il est parti en visite), quels que soient sa rareté et son niveau. Au coffre
# seulement pour une sauvegarde d'avant la note (sinon il vient d'une autre partie) et pour un
# objet divin, qui n'existe qu'une fois.
func _ou_est(id: String, coffre_aussi: bool) -> String:
	var sauvegarde := get_node("/root/Sauvegarde")
	var au_sol: Array = sauvegarde.au_sol + sauvegarde.visite.get("garde", {}).get("au_sol", [])
	var places := {
		"au sac": _donnees.inventaire.vers_dictionnaire().keys(),
		"porté": _donnees.personnage.equipement.vers_dictionnaire().values(),
		"au sol": au_sol.map(func(fiche: Dictionary) -> String: return fiche["cle"]),
	}
	if coffre_aussi:
		places["au coffre"] = sauvegarde.coffre.vers_dictionnaire().keys()
	for place: String in places:
		if places[place].any(func(c: String) -> bool: return c.get_slice(":", 0) == id):
			return place
	return ""


func _sur_equipement_change() -> void:
	_montrer_equipement()
	_tenir_l_arme()
	_hud.rafraichir_barre()
	_hud.rafraichir_sac()


func _tenir_l_arme() -> void:
	var arbre := _joueur.get_node_or_null("ArbreAnimation")
	if arbre != null:
		arbre.changer_de_tenue(_tenue())


func _tenue() -> Dictionary:
	return ArmeEnMain.tenue(Catalogue.obtenir_objet(_donnees.longue_vue_portee() if _donnees.longue_vue_en_main
		else _donnees.personnage.equipement.obtenir("arme")))


# Le casque et la cape font partie du modèle : montrés s'ils sont portés, là où
# le joueur peut les enlever (data/emplacements.json, "pieces_du_modele").
func _montrer_les_pieces() -> void:
	if not Catalogue.systeme_actif(Butin.SYSTEME_16):
		return
	for emplacement in Catalogue.lister_emplacements():
		for nom in emplacement.get("pieces_du_modele", []):
			var piece := _joueur.get_node("Knight").find_child(nom, true, false) as Node3D
			if piece != null:
				piece.visible = _donnees.personnage.equipement.obtenir(emplacement["id"]) != ""


# Avec une arme à deux mains, il pare : l'arme passe dans son dos et le bouclier au
# bras, puis tout revient. Le coup, lui, est paré dès l'appui (combat_joueur.gd) :
# rien n'attend ce geste. Le chevalier ne change rien.
func _sur_capacite_lancee(capacite: Dictionary) -> void:
	if capacite.get("effet", "") == "blocage" and HerosVisible.habille(_joueur):
		_se_mettre_en_garde(true)


func _se_mettre_en_garde(oui: bool) -> void:
	_en_garde = oui
	if _tenue().get("deux_mains", false):
		_montrer_equipement()
		get_node("/root/Debug").noter("heros", "il pare : l'arme au dos, le bouclier au bras" if oui
			else "parade finie : l'arme en main")


## Vrai : l'arme et le bouclier passent dans le dos, les mains sont prises (le
## planeur). Faux : tout revient en main.
func ranger_dans_le_dos(oui: bool) -> void:
	_mains_prises = oui
	_montrer_equipement()


func _montrer_equipement() -> void:
	_montrer_les_pieces()
	var squelettes := _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)
	if _attaches.has("longue_vue"):
		_attaches["longue_vue"].free()
		_attaches.erase("longue_vue")
	for emplacement in OS_PAR_EMPLACEMENT:
		if _attaches.has(emplacement):
			_attaches[emplacement].free()
			_attaches.erase(emplacement)
		var cle: String = _donnees.personnage.equipement.obtenir(emplacement)
		var objet := Catalogue.obtenir_objet(cle)
		var chemin := str(objet.get("modele", ""))
		var os: String = OS_PAR_EMPLACEMENT[emplacement]
		var au_dos: bool = _mains_prises or _donnees.longue_vue_en_main or (_tenue().get("deux_mains", false)
			and emplacement == ("arme" if _en_garde else "bouclier"))
		if emplacement == "arme" and not au_dos:
			os = objet.get("main", os)
		elif au_dos:
			os = "chest"  # les deux mains tirent, il pare ou il plane ; ses effets restent
		if cle == "" or chemin == "" or squelettes.is_empty():
			continue
		var attache := BoneAttachment3D.new()
		attache.name = "Equipement_" + emplacement
		attache.bone_name = os
		squelettes[0].add_child(attache)
		var modele := ArmeEnMain.modele(objet)
		if au_dos and emplacement == "arme":
			ArmeEnMain.coucher_au_dos(modele, HerosVisible.arme_au_dos(_joueur, ArmeEnMain.PLACE_AU_DOS))
		elif au_dos:
			modele.transform = HerosVisible.bouclier_au_dos(_joueur, BOUCLIER_AU_DOS, chemin)
		attache.add_child(modele)
		_attaches[emplacement] = attache
		if emplacement == "arme":
			PierreDuBaton.poser(modele, _joueur)
	if _donnees.longue_vue_en_main and not squelettes.is_empty():
		var sienne := Catalogue.obtenir_objet(_donnees.longue_vue_portee())
		if str(sienne.get("modele", "")) != "":
			var main := BoneAttachment3D.new()
			main.name = "Equipement_longue_vue"
			main.bone_name = sienne.get("main", OS_PAR_EMPLACEMENT["arme"])
			squelettes[0].add_child(main)
			main.add_child(ArmeEnMain.modele(sienne))
			_attaches["longue_vue"] = main
