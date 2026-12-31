extends Node
## =========================================================================
## ciblage.gd — L'ennemi désigné par un clic bref ou avec Tab
## =========================================================================
## Nœud "Ciblage" de scenes/player.tscn. Le clic droit lui-même est reconnu par
## dialogue.gd (le même sert à parler aux PNJ et, maintenu, à tourner la
## caméra) : on s'abonne à ses signaux. Un clic à côté d'un ennemi mais tout
## près le prend quand même (ennemi_sous), car les ennemis bougent.
## combat_joueur.gd lit cible_actuelle() au lancer d'une capacité.
##
## Comme dans WoW : le clic gauche et Tab choisissent la cible, sans plus ; le
## clic droit la choisit et demande l'attaque (signal "attaque_demandee", écouté
## par coup_automatique.gd quand la carte a ce système).
##
## La cible est perdue si elle meurt, au clic droit bref dans le vide, avec
## "pause" (Échap) quand aucun panneau n'est ouvert, ou trop loin. Avec le
## système "cible_libre", la distance ne la fait jamais perdre, et Tab va à
## "ciblage_tab_libre_m" (réglage de la carte).
## Tab (action "cible_suivante") passe d'un ennemi à l'autre, Maj+Tab revient en
## arrière : ceux qui sont à l'écran, à portée et sans décor devant, les
## attaquants d'abord, puis du plus proche au plus lointain. Un ennemi du groupe
## "neutres", ou qui est_neutre(), ne se prend qu'au clic droit, et un ennemi
## hors d'atteinte (dragon en vol) non plus.
## Réglages : scripts/bdd/data/ciblage.json. Tab ne marche que si le système
## "ciblage_tab" est actif (data/systemes.json) ; le clic droit, partout.

## Une cible vient d'être désignée.
signal cible_changee(ennemi: Node3D)
## Il n'y a plus de cible.
signal cible_perdue
## Clic droit sur un ennemi, déjà désigné ou non : l'arme doit le frapper.
signal attaque_demandee(ennemi: Node3D)

const Coulisses := preload("res://scripts/coulisses.gd")
const CHEMIN_REGLAGES := "res://scripts/bdd/data/ciblage.json"
const Cadre := preload("res://scenes/cadre_cible.tscn")
const Explosion := preload("res://scripts/explosion.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const MARQUEUR := "res://scripts/effets_heros/marqueur_cible.gd"  # avec « effets_heros » seulement

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))

var _tour: Array = []      # les ennemis dans l'ordre de Tab
var _depuis_tab := INF     # secondes depuis le dernier Tab
var _cible: Node3D
var _cadre: CanvasLayer
var _anneau: Node3D

@onready var _joueur: Node3D = get_parent()


func _ready() -> void:
	add_to_group("ciblage")
	_cadre = Cadre.instantiate()
	add_child(_cadre)
	_anneau = _creer_anneau()
	add_child(_anneau)
	# Différé : le nœud Dialogue vient après le joueur dans la scène.
	_ecouter_les_clics.call_deferred()
	_ecouter_le_vol.call_deferred()


func _ecouter_le_vol() -> void:
	var vol := _joueur.get_node_or_null("VolPlane")
	if vol != null:
		vol.vol_combat_commence.connect(func(_duree: float) -> void: _viser_le_dragon())


func _ecouter_les_clics() -> void:
	var dialogue := _joueur.get_parent().get_node_or_null("Dialogue")
	if dialogue == null:
		return
	dialogue.personnage_clique.connect(_sur_personnage_clique)
	dialogue.clic_dans_le_vide.connect(_sur_clic_dans_le_vide)
	dialogue.clic_gauche_bref.connect(_sur_clic_gauche)


# Clic droit. Un PNJ amical ne devient pas une cible, et n'enlève pas celle
# qu'on a.
func _sur_personnage_clique(personnage: Node3D) -> void:
	if personnage.is_in_group("ennemis") and not _epargne(personnage, "clic droit"):
		attaquer(personnage)


# Pas à combattre maintenant (ennemi.gd, epargner()) : le refus est écrit par lui.
static func _epargne(ennemi: Node, quoi := "") -> bool:
	if not ennemi.has_method("refuser"):
		return false
	return ennemi.refuser(quoi) if quoi != "" else ennemi.epargne != ""


func _sur_clic_dans_le_vide(point: Vector2) -> void:
	var epargne := ennemi_sous(point, true)
	if epargne != null:
		_epargne(epargne, "clic droit")  # écrit au journal ; le clic va à ce qu'il porte
	# Un étai, un levier, une porte sous le clic, assez près : le clic est pour eux, pas pour
	# l'ennemi derrière (touche_fouiller.gd).
	var pris := ToucheFouiller.prend_le_clic(self, point)
	if pris != null:
		_noter("clic droit pris par %s : aucun ennemi visé" % get_node("/root/Debug").id_et_lieu(pris))
		return
	# Un ennemi seulement à côté du curseur : le coffre, la porte ou l'arbre dessous
	# passent d'abord, hors combat (butin_joueur.gd).
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null and Catalogue.systeme_actif(butin.SYSTEME_VISE) \
			and butin.premier_sous(point) != butin.Vise.ENNEMI:
		perdre()
		return
	attaquer(ennemi_sous(point))


# Sélection au clic gauche (#95), système par carte : elle ne lance pas
# l'attaque. Un PNJ amical n'est pas une cible : le cliquer ne change rien.
func _sur_clic_gauche(personnage: Node3D, point: Vector2) -> void:
	if not Catalogue.systeme_actif("clic_gauche_cible"):
		return
	if personnage == null:
		var epargne := ennemi_sous(point, true)
		if epargne != null:
			_epargne(epargne, "clic gauche")
		choisir(ennemi_sous(point))
	elif personnage.is_in_group("ennemis"):
		choisir(personnage)
	else:
		return
	_noter("clic gauche")


func _noter(comment: String) -> void:
	var cible := cible_actuelle()
	get_node("/root/Debug").noter("cible", "%s : aucune" % comment if cible == null else "%s : %s à %.1f m" % [
		comment, get_node("/root/Debug").id_de(cible), _joueur.global_position.distance_to(cible.global_position)])


## Désigne l'ennemi suivant ([param sens] = 1) ou précédent (-1). L'ordre est
## gardé tant que les appuis se suivent ; après une pause, il est recalculé.
func changer_de_cible(sens := 1) -> void:
	var candidats := _candidats()
	if candidats.is_empty():
		message("Aucun ennemi en vue")
		return
	var actuelle := cible_actuelle()
	if _depuis_tab > reglages["delai_ordre_tab"] or actuelle == null or not actuelle in _tour:
		_tour = candidats
	else:
		# Les disparus sortent du tour, les nouveaux venus passent à la fin.
		_tour = _tour.filter(func(e): return is_instance_valid(e) \
				and (e == actuelle or e in candidats))
		_tour.append_array(candidats.filter(func(e): return not e in _tour))
	_depuis_tab = 0.0
	var rang := _tour.find(actuelle) if actuelle != null else -1
	if rang < 0:
		rang = -1 if sens > 0 else 0
	choisir(_tour[posmod(rang + sens, _tour.size())])
	_noter("Tab")


# Les ennemis que Tab peut prendre, dans l'ordre.
func _candidats() -> Array:
	var portee := _portee_tab()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return []
	var buste := Vector3(0.0, 1.0, 0.0)
	var liste := get_tree().get_nodes_in_group("ennemis").filter(func(e):
		return e.est_vivant() and not e.is_in_group("neutres") and not Coulisses.y_est(e) and not _epargne(e) \
			and not (e.has_method("est_neutre") and e.est_neutre()) \
			and not (e.has_method("hors_d_atteinte") and e.hors_d_atteinte()) \
			and _joueur.global_position.distance_to(e.global_position) <= portee \
			and camera.is_position_in_frustum(e.global_position + buste) \
			and Explosion.voit(_joueur.get_parent(), _joueur.global_position + buste,
				e.global_position + buste, e))
	liste.sort_custom(func(a, b):
		# Le dragon volant passe après les ennemis au sol.
		if Catalogue.systeme_actif("cible_libre") \
				and a.is_in_group("dragons_volants") != b.is_in_group("dragons_volants"):
			return b.is_in_group("dragons_volants")
		if _attaque(a) != _attaque(b):
			return _attaque(a)
		return _joueur.global_position.distance_squared_to(a.global_position) \
			< _joueur.global_position.distance_squared_to(b.global_position))
	return liste


# En vol de combat on vise plus loin (vol.json).
func _vol_de_combat() -> Node:
	var vol := _joueur.get_node_or_null("VolPlane")
	return vol if vol != null and vol.attaques_permises() else null


func _portee_tab() -> float:
	var vol := _vol_de_combat()
	if Catalogue.systeme_actif("cible_libre"):
		var libre := Catalogue.reglage("ciblage_tab_libre_m")
		return libre if vol == null else maxf(libre, vol.reglages["portee_ciblage_combat"])
	if vol != null:
		return vol.reglages["portee_ciblage_combat"]
	# Avec les armes à distance, Tab va aussi loin qu'elles.
	return maxf(reglages["distance_tab_tir" if Catalogue.systeme_actif("armes_a_distance") else "distance_tab"],
		_portee_des_sorts() + reglages["marge_tab"])


func _portee_de_perte() -> float:
	var vol := _vol_de_combat()
	if vol != null:
		return vol.reglages["portee_ciblage_combat"]
	# Toujours au-delà des sorts : trop loin, un tir est refusé, pas envoyé droit.
	var perte: float = reglages["distance_perte_tir" if Catalogue.systeme_actif("armes_a_distance") else "distance_perte"]
	return maxf(perte, _portee_des_sorts() + reglages["marge_perte"])


# La plus longue portée des sorts à distance de la barre.
func _portee_des_sorts() -> float:
	var portee := 0.0
	var joueur := get_node("/root/Joueur")
	for id in joueur.personnage.sorts.obtenir_barre():
		var capacite: Dictionary = joueur.capacite(id)
		if capacite.get("effet", "") in ["projectile", "eclair"]:
			portee = maxf(portee, capacite.get("portee", 0.0))
	return portee


# Au décollage d'un vol de combat, le dragon le plus proche à portée devient la cible.
func _viser_le_dragon() -> void:
	var meilleur: Node3D = null
	for dragon in get_tree().get_nodes_in_group("dragons_volants"):
		var ecart := _joueur.global_position.distance_to(dragon.global_position)
		if dragon.est_vivant() and ecart <= _portee_tab() and (meilleur == null
				or ecart < _joueur.global_position.distance_to(meilleur.global_position)):
			meilleur = dragon
	if meilleur != null:
		choisir(meilleur)


func _attaque(ennemi: Node3D) -> bool:
	return ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.ATTAQUE, ennemi.Etat.TOUCHE]


## La cible désignée, vivante, ou null.
func cible_actuelle() -> Node3D:
	if is_instance_valid(_cible) and _cible.est_vivant():
		return _cible
	return null


## Désigne [param ennemi] ; null retire la cible. Sans type : l'ennemi retenu à
## l'appui a pu disparaître avant le relâchement.
func choisir(ennemi) -> void:
	if not is_instance_valid(ennemi) or not ennemi.est_vivant() or _epargne(ennemi, "ciblage"):
		perdre()
		return
	if is_instance_valid(_cible) and ennemi == _cible:
		return
	_cible = ennemi
	_suivre()
	cible_changee.emit(_cible)


## Désigne [param ennemi] et demande de l'attaquer (clic droit) ; null retire la
## cible.
func attaquer(ennemi) -> void:
	choisir(ennemi)
	if cible_actuelle() != null:
		attaque_demandee.emit(_cible)


func perdre() -> void:
	_cadre.cacher()
	_anneau.visible = false
	if typeof(_cible) == TYPE_NIL:
		return
	_cible = null
	cible_perdue.emit()


## [param duree] : secondes à l'écran ; 0 : celle des réglages.
func message(texte: String, duree := 0.0) -> void:
	_cadre.message(texte, duree if duree > 0.0 else float(reglages["duree_message"]))


## L'ennemi vivant sous ce point de l'écran, avec de la marge autour de son
## corps (les ennemis bougent), ou null. Un mur le masque.
## [param epargnes] : seulement ceux qu'on ne doit pas combattre maintenant (ennemi.gd).
func ennemi_sous(point: Vector2, epargnes := false) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var meilleur: Node3D = null
	var ecart_meilleur: float = reglages["rayon_clic_pixels"]
	var recul_meilleur := INF  # distance à la caméra du meilleur
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		var pieds: Vector3 = ennemi.global_position + Vector3(0.0, 0.2, 0.0)
		var hauteur = ennemi.get("hauteur_visee")
		var tete: Vector3 = ennemi.global_position + Vector3(0.0, hauteur if hauteur != null else 1.7, 0.0)
		if not ennemi.est_vivant() or Coulisses.y_est(ennemi) or _epargne(ennemi) != epargnes or camera.is_position_behind(pieds) \
				or camera.is_position_behind(tete):
			continue
		var proche := Geometry2D.get_closest_point_to_segment(point,
			camera.unproject_position(pieds), camera.unproject_position(tete))
		var ecart := point.distance_to(proche)
		# Un corps long se clique aussi vers la queue ou la tête.
		if ennemi.has_method("axe_visee"):
			var axe: PackedVector3Array = ennemi.axe_visee()
			ecart = minf(ecart, point.distance_to(Geometry2D.get_closest_point_to_segment(point,
				camera.unproject_position(axe[0]), camera.unproject_position(axe[1]))))
		# Un gros corps se clique aussi loin de son axe que sa largeur à l'écran.
		var epaisseur = ennemi.get("rayon_corps")
		if epaisseur != null and epaisseur > 0.0:
			ecart = maxf(ecart - camera.unproject_position(pieds).distance_to(
				camera.unproject_position(pieds + camera.global_basis.x * epaisseur)), 0.0)
		# À un pixel près, le plus proche l'emporte : le grand corps d'un dragon
		# lointain ne vole pas le clic à un ennemi devant lui.
		var recul := camera.global_position.distance_to(tete)
		var mieux := ecart < ecart_meilleur - 1.0 \
				or ecart <= ecart_meilleur + 1.0 and recul < recul_meilleur
		if ecart <= reglages["rayon_clic_pixels"] and mieux and Explosion.voit(
				_joueur.get_parent(), camera.global_position, tete, ennemi):
			meilleur = ennemi
			ecart_meilleur = ecart
			recul_meilleur = recul
	return meilleur


func _process(delta: float) -> void:
	_depuis_tab += delta
	if typeof(_cible) == TYPE_NIL:
		return
	if cible_actuelle() == null or not _cible.is_inside_tree() or _epargne(_cible) \
			or not Catalogue.systeme_actif("cible_libre") and _joueur.global_position.distance_to(
				_cible.global_position) > _portee_de_perte():
		perdre()
		return
	_suivre()


# _input : avant que les panneaux ne se ferment, pour savoir si l'un d'eux est
# ouvert. Échap n'est pas marqué comme traité.
func _input(evenement: InputEvent) -> void:
	# Alt+Tab et Ctrl+Tab restent au système. Sinon Tab est pris ici : les
	# boutons des panneaux ne le voient pas.
	if evenement.is_action("cible_suivante") and not evenement.alt_pressed \
			and not evenement.ctrl_pressed and Catalogue.systeme_actif("ciblage_tab"):
		get_viewport().set_input_as_handled()
		if evenement.is_pressed() and not evenement.is_echo():
			changer_de_cible(-1 if evenement.shift_pressed else 1)
		return
	if evenement.is_action_pressed("pause") and not _panneau_ouvert():
		perdre()


func _panneau_ouvert() -> bool:
	var monde := _joueur.get_parent()
	var hud := monde.get_node_or_null("Hud")
	var dialogue := monde.get_node_or_null("Dialogue")
	var carte := monde.get_node_or_null("Carte")
	return (hud != null and hud.panneau_ouvert != null) \
		or (dialogue != null and dialogue.est_ouvert()) \
		or (carte != null and carte.est_ouverte())


func _suivre() -> void:
	_anneau.visible = true
	var epaisseur = _cible.get("rayon_corps")
	var ampleur := maxf((epaisseur if epaisseur != null else 0.0) / 0.6, 1.0)
	if _anneau.has_method("suivre"):
		_anneau.suivre(_cible, ampleur)
	else:
		_anneau.scale = Vector3.ONE * ampleur
		_anneau.global_position = _cible.global_position + Vector3(0.0, 0.08, 0.0)
	var modele: Personnage = _cible.personnage
	# Un boss peut montrer moins que toute sa vie, pour qu'on la voie bouger.
	var pleine = _cible.get("barre_pleine")
	_cadre.montrer(modele.obtenir_nom(), modele.obtenir_pv(), pleine if pleine else modele.obtenir_pv_max())


func _creer_anneau() -> Node3D:
	if EffetsHeros.actifs():
		return load(MARQUEUR).new()
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(0.95, 0.1, 0.1)
	var tore := TorusMesh.new()
	tore.inner_radius = 0.6
	tore.outer_radius = 0.75
	tore.material = matiere
	var anneau := MeshInstance3D.new()
	anneau.mesh = tore
	anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anneau.top_level = true
	anneau.visible = false
	return anneau
