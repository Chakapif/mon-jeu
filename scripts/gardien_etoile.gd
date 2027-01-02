extends "res://scripts/ennemi.gd"
## =============================================================================
## gardien_etoile.gd — Celui qui sort du cratère d'une étoile, et la garde
## =============================================================================
## Un ennemi de la table (pnjs.json, « gardien_etoile »), appelé par
## pluie_d_etoiles.gd. Trois coups, tous annoncés par le sol (effets_zone), exactement
## sur ce qui touche :
##  - la taille, devant lui, or pâle : le bouclier l'arrête, et il reste ouvert ; pas parée,
##    sa zone dorée étourdit en frappant (effet_zone.gd, par CoupDore) ;
##  - le fracas, tout autour : il faut en sortir ; manqué, son épée est prise dans le sol
##    et il reste ouvert ;
##  - les éclats : il lève son épée, des étoiles tombent où est le héros, l'une après
##    l'autre (meteorite.gd).
## Il les enchaîne dans un ordre tiré au sort, jamais deux fois de suite le même. Sous la
## moitié de sa vie, il change d'enchaînements et souffle moins. Rien ne l'interrompt.
## Réglages : « gardien » de data/pluie_d_etoiles.json.

signal sorti
signal coup_annonce(nom: String)
signal coup_fini(suite: String)  ## « touché », « paré », « esquivé » ou « annulé »
signal ouvert(duree: float)

const Pluie := preload("res://scripts/pluie_d_etoiles.gd")
const SigneVulnerable := preload("res://scripts/signe_vulnerable.gd")
const BORD_ALLUME := preload("res://scripts/signe_vulnerable_bord.gdshader")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Meteorite := preload("res://scripts/meteorite.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const MATIERE := "pierre"      # sa ligne dans effets_zone.json
const FORMES := {"cone": "sillons", "rond": "cratere"}  # ce que le coup fait au sol (choc.gd)
const SORTIE := "Spawn_Ground_Skeletons"
const HAUTEUR_TOUCHEE := 3.0
const DENIVELE := 1.5          # m, du milieu au bord d'une zone
const FACE := 0.35             # radians : il ne frappe que ce qu'il a devant lui
const FONDU := 0.18            # s, d'un geste au suivant
const COURSE_DES_ETOILES := {"loin_m": 26.0, "haut_m": 60.0, "cratere_s": 2.5}

var reglage: Dictionary = Pluie.reglages()["gardien"]
var coup := {}                 ## le coup annoncé, {} s'il n'y en a pas
var furie := false
var combat_s := 0.0            ## secondes depuis sa sortie

var _sort := 0.0               # secondes avant la fin de sa sortie
var _annonce := 0.0            # secondes avant que le coup tombe
var _centre := Vector3.ZERO
var _cap_du_coup := Vector3.BACK
var _zone: EffetZone
var _ouvert := 0.0
var signe_vulnerable: Node3D   # « frappe maintenant », le même que chez les autres boss
var _souffle := 0.0            # secondes avant son prochain coup
var _suite: Array = []         # les coups qui restent dans cet enchaînement
var _dernier: Array = []       # l'enchaînement d'avant
var _etoiles := 0              # celles qui restent à appeler
var _avant_etoile := 0.0
var _pieds := 0.0              # hauteur de son modèle, une fois debout


func _ready() -> void:
	super()
	rayon_corps = float(reglage["corps_m"])
	ecart_heros = 0.0  # il ne recule devant personne
	signe_vulnerable = SigneVulnerable.new()
	add_child(signe_vulnerable)
	var bord := ShaderMaterial.new()
	bord.shader = BORD_ALLUME
	signe_vulnerable.brancher(bord)
	for maillage: MeshInstance3D in modele_racine.find_children("*", "MeshInstance3D", true, false):
		maillage.material_overlay = bord


func _clips_en_plus() -> Array:
	var clips: Array = [SORTIE]
	for un: Dictionary in reglage["coups"].values():
		clips.append(un["geste"])
	return clips


# --- Sa sortie ----------------------------------------------------------------------

## Le fait sortir du cratère, là où il est.
func sortir() -> void:
	_sort = float(reglage["sortie_s"])
	collision.disabled = true
	_jouer(SORTIE, true)
	lecteur.speed_scale = lecteur.current_animation_length / _sort
	_trouver_le_joueur()
	if _joueur != null:
		var vers := _joueur.global_position - global_position
		modele_racine.global_rotation.y = atan2(vers.x, vers.z) + decalage_orientation
	_noter("sort de terre en %s" % get_node("/root/Debug").lieu(global_position))
	_monter()


func est_sorti() -> bool:
	return _sort <= 0.0


# Son corps traverse le fond du cratère : le sol n'a pas de trou.
func _monter() -> void:
	var part := clampf(_sort / float(reglage["sortie_s"]), 0.0, 1.0)
	collision.position.y = float(donnees["taille_m"]) / 2.0
	modele_racine.position.y = _pieds - float(donnees["taille_m"]) * 0.9 * part * part


func _mettre_a_la_taille(taille: float) -> void:
	super(taille)
	_pieds = modele_racine.position.y


func _physics_process(delta: float) -> void:
	combat_s += delta
	if _sort > 0.0:
		_sort -= delta
		_monter()
		if _sort <= 0.0:
			modele_racine.position.y = _pieds
			collision.disabled = false
			lecteur.speed_scale = 1.0
			_souffle = 0.6
			_changer_etat(Etat.POURSUITE)
			sorti.emit()
		return
	_appeler_les_etoiles(delta)
	if _ouvert > 0.0 and etat != Etat.MORT:
		_ouvert -= delta
		signe_vulnerable.suivre(_ouvert, delta)
		if _ouvert <= 0.0:
			fragilite = 1.0
			signe_vulnerable.fermer()
		velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - gravite * delta, 0.0)
		move_and_slide()
		return
	super(delta)


# --- Ses coups ------------------------------------------------------------------------

func _attaquer(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	if not coup.is_empty():
		_annonce -= delta
		_zone_suit()
		if _annonce <= 0.0:
			_frapper()
		return
	if not a_portee:
		_changer_etat(Etat.POURSUITE)
		return
	_regarder(vers_joueur)
	_souffle -= delta
	if _suite.is_empty():
		_suite = _choisir()
	var prochain: Dictionary = reglage["coups"][_suite[0]]
	if Vector2(vers_joueur.x, vers_joueur.z).length() > float(prochain["approche_m"]):
		_avancer(delta, _joueur.global_position)
		_jouer(anim_poursuite)
	elif _souffle <= 0.0 and _en_face(vers_joueur) and _son_tour(true, prochain["parable"]):
		_annoncer(_suite.pop_front(), vers_joueur)
	elif not _geste_en_cours():
		_jouer(anim_repos)


# Un enchaînement au hasard, autre que le dernier.
func _choisir() -> Array:
	var tous: Array = reglage["enchainements_furie" if furie else "enchainements"]
	var autres := tous.filter(func(un: Array) -> bool: return un != _dernier)
	_dernier = autres[tirage.randi() % autres.size()]
	return _dernier.duplicate()


func _annoncer(nom: String, vers_joueur: Vector3) -> void:
	coup = reglage["coups"][nom]
	_annonce = float(coup["annonce_s"])
	_cap_du_coup = Vector3(vers_joueur.x, 0.0, vers_joueur.z).normalized()
	if _cap_du_coup == Vector3.ZERO:
		_cap_du_coup = Vector3.BACK
	modele_racine.global_rotation.y = atan2(_cap_du_coup.x, _cap_du_coup.z) + decalage_orientation
	_jouer(coup["geste"], true)
	lecteur.speed_scale = lecteur.current_animation_length * float(coup["geste_part"]) / _annonce
	if coup["forme"] == "etoiles":
		_etoiles = int(coup["nombre_furie" if furie else "nombre"])
		_avant_etoile = 0.0
	else:
		_centre = global_position + _cap_du_coup * float(coup["devant_m"])
		_dessiner()
	_noter("%s : annoncé" % coup["nom"])
	coup_annonce.emit(coup["nom"])


func _dessiner() -> void:
	var choc := CHOC.instantiate()
	choc.forme = FORMES[coup["forme"]]
	_zone = choc
	_zone.name = "ZoneDuGardien"
	_zone.boss = MATIERE
	_zone.geste = "parer" if coup["parable"] else "esquiver"
	var ici := _centre.y
	_zone.relief = func(ou: Vector3) -> float:
		var y: Variant = PlaceDeCombat.terrain(self, Vector3(ou.x, ici + DENIVELE, ou.z))
		return y if y != null and absf(y - ici) < DENIVELE else ici
	_zone.add_to_group("annonce_sol")
	add_child(_zone)
	var sol: Array = EffetZone.rond(coup["rayon_m"]) if coup["forme"] == "rond" \
			else EffetZone.cone(Vector3.ZERO, _cap_du_coup, coup["angle"], coup["rayon_m"])
	_zone.annoncer(Transform3D(Basis.IDENTITY, _centre), sol[0], sol[1], global_position)


func _zone_suit() -> void:
	if _zone != null:
		_zone.suivre(clampf(1.0 - _annonce / float(coup["annonce_s"]), 0.0, 1.0))


## Vrai si le coup annoncé touche ce point : la même forme que le dessin.
func touche(ici: Vector3) -> bool:
	if coup.is_empty() or coup["forme"] == "etoiles":
		return false
	var ecart := ici - _centre
	var a_plat := Vector2(ecart.x, ecart.z)
	if a_plat.length() > float(coup["rayon_m"]) or absf(ecart.y) > HAUTEUR_TOUCHEE:
		return false
	return coup["forme"] == "rond" or a_plat.length() < 0.01 \
			or absf(Vector2(_cap_du_coup.x, _cap_du_coup.z).angle_to(a_plat)) <= deg_to_rad(float(coup["angle"]) / 2.0)


func _frapper() -> void:
	var fini := coup
	if fini["forme"] == "etoiles":  # elles tombent toutes seules (_appeler_les_etoiles)
		_finir_le_coup("appelées")
		return
	var suite := "esquivé"
	for cible: Node3D in Cibles.touchables(self):
		var combat := cible.get_node_or_null("CombatJoueur")
		if combat == null or not combat.est_vivant() or not touche(cible.global_position):
			continue
		var pare: bool = fini["parable"] and combat.bouclier_leve()
		suite = "paré" if pare else "touché"
		var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
		get_node("/root/Debug").annoncer_attaque(self, fini["nom"])
		combat.recevoir_degats(roundi(maximum * force * RegleDegats.avant_armure(fini["part"], rarete_de_reference())),
			not fini["parable"], personnage.obtenir_nom())
		if not pare:
			Bousculade.bousculer(cible, cible.global_position - global_position, float(fini["recul_m"]))
	CoupEvite.juger(get_tree(), touche, self, fini["nom"])
	coup_donne.emit()
	_finir_le_coup(suite)
	if suite == "paré":
		_jouer(anim_touche, true)  # son épée rebondit
		_ouvrir(float(reglage["contre_s"]))
	elif suite == "esquivé" and float(fini["rate_s"]) > 0.0:
		_ouvrir(float(fini["rate_s"]))


# Ouvert : il ne bouge plus et encaisse davantage. C'est le moment de frapper.
func _ouvrir(duree: float) -> void:
	_ouvert = duree
	fragilite = float(reglage["ouvert_x"])
	signe_vulnerable.ouvrir()
	_noter("ouvert %.1f s" % duree)
	ouvert.emit(duree)


func _finir_le_coup(suite: String) -> void:
	if coup.is_empty():
		return  # déjà fini : le héros est tombé sous ce coup
	_noter("%s : %s" % [coup["nom"], suite])
	var pause := float(coup["pause_s"])
	if _suite.is_empty():
		pause += float(reglage["repos_s"])
	_souffle = pause * (float(reglage["furie_pause"]) if furie else 1.0)
	coup = {}
	if _zone != null:
		_zone.remove_from_group("annonce_sol")
		if suite == "annulé":
			_zone.annuler()
		else:
			_zone.frapper()  # elle s'efface toute seule
		_zone = null
	coup_fini.emit(suite)


# Une étoile sur la place du héros, puis une autre : rester sur place, c'est les prendre.
func _appeler_les_etoiles(delta: float) -> void:
	if _etoiles <= 0:
		return
	_avant_etoile -= delta
	if _avant_etoile > 0.0:
		return
	var eclats: Dictionary = reglage["coups"]["eclats"]
	_avant_etoile = float(eclats["toutes_les_s"])
	_etoiles -= 1
	if _joueur == null or not _joueur_vivant():
		_etoiles = 0
		return
	var ici := _joueur.global_position
	var sol: Variant = PlaceDeCombat.terrain(self, ici + Vector3.UP)
	if sol == null or absf(float(sol) - ici.y) > 6.0:
		return
	Meteorite.lancer(get_parent(), Vector3(ici.x, sol, ici.z), COURSE_DES_ETOILES.merged({"rayon_m": eclats["rayon_m"],
		"annonce_s": eclats["annonce_s"], "part_de_vie": eclats["part"], "recul_m": eclats["recul_m"]}))


# --- Comment il bouge -----------------------------------------------------------------

func coup_en_cours() -> bool:
	return not coup.is_empty() or _etoiles > 0


func _en_face(vers_joueur: Vector3) -> bool:
	var angle := modele_racine.global_rotation.y - decalage_orientation
	return absf(Vector2(sin(angle), cos(angle)).angle_to(Vector2(vers_joueur.x, vers_joueur.z))) < FACE


func _geste_en_cours() -> bool:
	return lecteur.is_playing() and reglage["coups"].values().any(
		func(un: Dictionary) -> bool: return lecteur.current_animation.ends_with(un["geste"]))


# Lourd : il se tourne lentement, on peut le contourner.
func _regarder(direction: Vector3) -> void:
	if not coup.is_empty():
		return
	var voulu := atan2(direction.x, direction.z) + decalage_orientation
	modele_racine.global_rotation.y = rotate_toward(modele_racine.global_rotation.y, voulu,
			deg_to_rad(float(reglage["rotation_degres_s"])) * get_physics_process_delta_time())


# Pendant son coup, il ne glisse pas : la zone doit rester juste.
func _s_ecarter(vers_joueur: Vector3) -> void:
	if coup.is_empty():
		super(vers_joueur)


## Un geste se fond dans le suivant. Celui qui joue déjà continue.
func _jouer(nom: String, depuis_le_debut := false) -> void:
	var complet := bibliotheque_animations + "/" + nom
	if not lecteur.has_animation(complet):
		return
	if lecteur.current_animation == complet and lecteur.is_playing() and not depuis_le_debut:
		return
	if depuis_le_debut:
		lecteur.stop(true)
	lecteur.speed_scale = 1.0
	lecteur.play(complet, FONDU)
	if nom == anim_poursuite:
		lecteur.speed_scale = vitesse / float(reglage["foulee_m_s"])


# --- Ce qui le distingue ----------------------------------------------------------------

## Trop lourd : ni repoussé, ni étourdi, ni arrêté (controles_ennemi.gd).
func repoussable() -> bool:
	return false


## Pour /kill : ce qui le protège en ce moment, "" si rien.
func pourquoi_intouchable() -> String:
	return "" if est_sorti() else "il sort encore de terre, à refaire dans %d s" % ceili(_sort)


## Rien ne l'interrompt.
func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0 or not est_sorti():
		return
	personnage.modifier_pv(-montant)
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "impact", "sur_coup", self)
	if not personnage.est_vivant():
		_mourir()
		return
	if etat == Etat.REPOS:
		_changer_etat(Etat.POURSUITE)
	if not furie and personnage.obtenir_pv() < pv_max * float(reglage["furie_sous"]):
		furie = true
		_suite.clear()
		_noter("en furie après %.0f s" % combat_s)


func _changer_etat(nouvel_etat: Etat) -> void:
	if nouvel_etat != etat:
		if not coup.is_empty():
			_finir_le_coup("annulé")
		if nouvel_etat in [Etat.RETOUR, Etat.REPOS, Etat.MORT]:
			_etoiles = 0
			_ouvert = 0.0
			fragilite = 1.0
			if signe_vulnerable != null:  # l'état change déjà pendant sa mise en place
				signe_vulnerable.fermer()
	super(nouvel_etat)


func _soigner() -> void:
	super()
	furie = false


# Le fer d'étoile d'abord, toujours ; ce qu'un ennemi laisse d'ordinaire ensuite.
func _laisser_butin() -> void:
	super()
	var fer: Dictionary = Pluie.reglages()["fer"]
	if not butin.is_empty():
		SigneButin.retirer(self)
		autres_butins.push_front(butin)
	butin = {"id": fer["objet"], "rarete": Butin.RARETE_COMMUNE,
		"quantite": tirage.randi_range(fer["nombre"][0], fer["nombre"][1])}
	duree_cadavre = float(Catalogue.reglages_butin()["duree_cadavre_butin"])
	SigneButin.poser(self, Catalogue.obtenir_objet(fer["objet"])["rarete"], ToucheFouiller.invite("fouiller"), 0.9)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("gardien de l'étoile", message)
