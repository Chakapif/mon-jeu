extends "res://scripts/ennemi.gd"
## =============================================================================
## fantome_combat.gd — Ton ancien héros se bat comme un joueur
## =============================================================================
## Il a le niveau, l'arme et les sorts du héros mort (« fantome », une entrée de
## registre_fantomes.gd). Il approche d'un dash, frappe à l'arme, lance ses sorts, et
## lève son bouclier quand il voit venir un coup, une flèche ou un sort, s'il avait ce
## sort dans sa barre. Rien ne passe alors, mais il n'attaque plus et reste à découvert
## ensuite : c'est le moment de frapper. Ses sorts se coupent comme ceux d'un ennemi
## (controles_ennemi.gd), et son gros coup se pare.
##
## D'ennemi.gd il garde la vie, la mort, les chemins et les contrôles ; toutes ses
## décisions sont ici. Il n'a ni poste ni butin : fantomes_de_la_carte.gd le fait
## entrer, le retire s'il lâche, et donne la récompense. Réglages : data/fantomes.json.

## Le combat s'arrête sans vainqueur : héros tombé, parti, ou hors d'atteinte.
signal lache(pourquoi: String)
## Son bouclier vient d'arrêter un coup.
signal pare

const Registre := preload("res://scripts/registre_fantomes.gd")
const CorpsFantome := preload("res://scripts/corps_fantome.gd")
const AnnonceGivre := preload("res://scripts/annonce_givre.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const Explosion := preload("res://scripts/explosion.gd")
const GARDE := "Blocking"
const ROULADES := {"avant": "Dodge_Forward", "arriere": "Dodge_Backward", "gauche": "Dodge_Left", "droite": "Dodge_Right"}
const PAS_DE_COTE := {"gauche": "Running_Strafe_Left", "droite": "Running_Strafe_Right"}
const A_RECULONS := "Walking_Backwards"
const IMPACT_DU_CLIP := {"1H_Melee_Attack_Chop": 0.5, "2H_Melee_Attack_Chop": 0.72, "Throw": 0.6}  # s
const TIRS := ["tir", "eclair"]
const MARGE_COUP := 0.4      # m : un pas en arrière au dernier moment esquive, pas un tremblement
const PRESQUE := 0.85        # part de la portée où il s'arrête d'avancer
const COUP_VU_DE := 6.5      # m : portée du coup puissant du héros, marge comprise
const TIR_VU_S := 0.4        # il voit une flèche à ce temps d'arriver
const FIN_D_INCANTATION := 0.25  # il lève son bouclier à ce temps de la fin

enum Geste { AUCUN, PREPARE, PARE, DASH }

## À poser avant add_child().
var fantome: Dictionary
var reglages: Dictionary = Registre.reglages()
var arme := {}
var sorts: Array[Dictionary] = []   ## ce qu'il sait lancer : réglages et fiche réunis
var geste := Geste.AUCUN
var action := {}                    ## le coup ou le sort qu'il prépare
var corps: Node3D

var _sait_parer := false
var _sait_dasher := false
var _garde := {}             # la capacité « blocage », pour le bouclier qu'il montre
var _recharges := {}         # id -> secondes
var _restant := 0.0          # du bouclier ou du dash
var _recharge_parade := 0.0
var _recharge_dash := 1.0
var _souffle := 0.0          # il ne décide de rien : à découvert, ou entre deux coups
var _suite := 0.0            # la fin du geste d'un coup déjà porté
var _parade_dans := -1.0     # réaction en cours
var _elan := Vector3.ZERO
var _sens := Vector3.BACK    # celui du coup annoncé
var _annonce: Node3D
var _vus := {}               # projectiles et incantations déjà jugés
var _incantation_vue := false
var _cote := 1.0             # vers où il tourne autour du héros
var _change_de_cote := 1.5
var _loin := 0.0
var _hors_de_portee := 0.0
var _fini := false
var _vie_du_niveau := 1000


func _ready() -> void:
	arme = Catalogue.obtenir_objet(str(fantome["equipement"].get("arme", "")))
	_apprendre_ses_sorts()
	super()
	corps.apparaitre()
	lecteur.playback_default_blend_time = 0.14
	var niveau: int = fantome["niveau"]
	vitesse = reglages["combat"]["vitesse"]
	_vie_du_niveau = Personnage.depuis_classe("", Personnage.CLASSE_PAR_DEFAUT, niveau).pv_max_sans_equipement()
	pv_max = roundi(_sa_vie(niveau))
	personnage.definir_niveau(niveau)
	personnage.definir_pv_max(pv_max)
	personnage.definir_pv(pv_max)
	_souffle = 0.8  # le temps que le héros se mette en garde
	_changer_etat(Etat.POURSUITE)
	_trouver_le_joueur()
	if _joueur != null:
		_joueur.get_node("CombatJoueur").capacite_lancee.connect(_sur_capacite_du_heros)


# Le héros de référence de ce niveau (regle_degats.gd) la viderait en « tient_s ».
func _sa_vie(niveau: int) -> float:
	var tient: float = reglages["combat"]["tient_s"]
	return RegleDegats.vie(tient, niveau, Registre.rarete(fantome)) if RegleDegats.reference_active() \
		else RegleDegats.vie_sans_reference(tient, float(niveau))


## Sa vie est celle de son niveau : elle ne suit pas celui du héros.
func _tient() -> float:
	return 0.0


# Les réglages du fantôme par-dessus la fiche de la capacité, celle de son arme.
func _apprendre_ses_sorts() -> void:
	var tire: bool = arme.get("combat", "") == "distance" and not ArmeEnMain.eteinte(arme)
	var simple: Dictionary = reglages["tir_simple" if tire else "coup_simple"]
	sorts.append(Registre.en_vrai(Catalogue.obtenir_capacite(str(simple.get("capacite", "")))).merged(simple, true).merged({"id": "coup simple"}, true))
	for id in fantome["sorts"]:
		var fiche: Dictionary = Registre.en_vrai(Catalogue.capacite_selon_arme(id, fantome["equipement"].get("arme", "")))
		var regle: Dictionary = reglages["sorts"].get(fiche.get("id", id), {})
		match regle.get("genre", ""):
			"": continue
			"blocage":
				_sait_parer = true
				_garde = fiche
			"dash": _sait_dasher = true
			_: sorts.append(fiche.merged(regle, true))


# --- Son corps ----------------------------------------------------------------

func _equiper(modele: Node) -> void:
	corps = CorpsFantome.new()
	corps.habiller(modele, fantome)


func _visee() -> String:
	var tenue := ArmeEnMain.tenue(arme)
	return str(tenue.get("visee", tenue.get("haut", "")))


func _clips_en_plus() -> Array:
	var clips: Array = [GARDE, A_RECULONS] + ROULADES.values() + PAS_DE_COTE.values()
	for sort in sorts:
		clips.append_array([_clip_de(sort), str(sort.get("pose", ""))])
	return clips.filter(func(c: String) -> bool: return c != "")


func _boucles_en_plus() -> Array:
	return [GARDE, A_RECULONS, "Spellcasting"] + PAS_DE_COTE.values()


# Un tir garde le geste de son arc ou de son arbalète.
func _clip_de(sort: Dictionary) -> String:
	return str(sort.get("clip", ArmeEnMain.tenue(arme).get("tir", sort.get("animation", ""))))


# --- Chaque image -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if etat == Etat.MORT or _fini:
		return
	_compter(delta)
	vitesse_voulue = Vector3.ZERO
	for tenu in gestes:
		if tenu.tenir(delta):
			_tout_lacher("contrôlé")
			return
	if geste == Geste.PREPARE and _impact_dans < 0.0:
		_tout_lacher("interrompu")  # controles_ennemi.gd a coupé son coup
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravite * delta
	velocity.x = 0.0
	velocity.z = 0.0
	_trouver_le_joueur()
	if _joueur == null or not _joueur_vivant():
		_lacher("héros tombé")
		return
	var vers := _joueur.global_position - global_position
	var distance := Vector2(vers.x, vers.z).length()
	if _abandonne(delta, distance):
		return
	_guetter(delta, distance)
	if etat == Etat.TOUCHE:
		_reaction -= delta
		if _reaction <= 0.0:
			_changer_etat(Etat.POURSUITE)
	else:
		match geste:
			Geste.PREPARE: _preparer(delta, vers)
			Geste.PARE: _tenir_la_garde(delta, vers)
			Geste.DASH: _glisser(delta)
			_: _decider(delta, vers, distance)
	vitesse_voulue = velocity
	move_and_slide()


func _compter(delta: float) -> void:
	for id in _recharges:
		_recharges[id] = maxf(_recharges[id] - delta, 0.0)
	_recharge_parade = maxf(_recharge_parade - delta, 0.0)
	_recharge_dash = maxf(_recharge_dash - delta, 0.0)
	_souffle = maxf(_souffle - delta, 0.0)
	_suite = maxf(_suite - delta, 0.0)
	_change_de_cote -= delta
	if _change_de_cote <= 0.0:
		_change_de_cote = randf_range(1.2, 2.8)
		_cote = -_cote


func _abandonne(delta: float, distance: float) -> bool:
	var regle: Dictionary = reglages["combat"]
	_loin = _loin + delta if distance > regle["abandon_m"] else 0.0
	# Perché ou enfermé, il se bat encore s'il a de quoi tirer et qu'il le voit.
	var perdu := _hors_d_atteinte(delta) and not (_a_de_quoi_tirer() and _voit_joueur())
	_hors_de_portee = _hors_de_portee + delta if perdu else 0.0
	if _loin > regle["abandon_s"]:
		_lacher("héros parti")
	elif _hors_de_portee > regle["inaccessible_s"]:
		_lacher("héros hors d'atteinte")
	return _fini


func _a_de_quoi_tirer() -> bool:
	return sorts.any(func(s: Dictionary) -> bool: return s["genre"] in TIRS)


func _lacher(pourquoi: String) -> void:
	if _fini or etat == Etat.MORT:
		return
	_tout_lacher(pourquoi)
	_fini = true
	lache.emit(pourquoi)


# --- Décider ------------------------------------------------------------------

func _decider(delta: float, vers: Vector3, distance: float) -> void:
	if _suite > 0.0:
		return
	if _souffle <= 0.0:
		var choisi := _choisir(distance)
		if not choisi.is_empty():
			_commencer(choisi, vers)
			return
		if _doit_dasher(vers, distance):
			return
	_se_placer(delta, vers, distance)


# Un sort au hasard, selon son poids, parmi ceux qui peuvent partir maintenant.
func _choisir(distance: float) -> Dictionary:
	# Comme un joueur : on ne frappe pas un bouclier levé, on attend qu'il baisse.
	if _joueur.get_node("CombatJoueur").bouclier_leve():
		return {}
	var permis := sorts.filter(func(s: Dictionary) -> bool: return _peut_partir(s, distance))
	var total := 0.0
	for sort in permis:
		total += float(sort["poids"])
	var tire := randf() * total
	for sort in permis:
		tire -= float(sort["poids"])
		if tire <= 0.0:
			return sort
	return {}


func _peut_partir(sort: Dictionary, distance: float) -> bool:
	if _recharges.get(sort["id"], 0.0) > 0.0 or distance > sort["portee_m"] \
			or distance < sort.get("loin_de_m", 0.0):
		return false
	if sort["genre"] in TIRS:
		return _voit_joueur()
	return absf(_joueur.global_position.y - global_position.y) < 2.0


func _se_placer(delta: float, vers: Vector3, distance: float) -> void:
	var de_loin: bool = sorts[0]["genre"] == "tir"
	var regle: Dictionary = reglages["combat"]
	var voulue: float = regle["distance_tireur_m"] if de_loin else float(sorts[0]["portee_m"]) * PRESQUE
	if de_loin and distance < regle["trop_pres_tireur_m"]:
		_marcher(-vers, 0.6, A_RECULONS, vers)
	elif distance > voulue or not _voit_joueur():
		_avancer(delta, route.but(_joueur) if route != null else _joueur.global_position)
		if not _patiente:
			_jouer(anim_poursuite)
	elif _souffle > 0.0 and not de_loin and geste == Geste.AUCUN and distance < voulue:
		# À découvert, il reste planté : c'est le moment de le frapper.
		_regarder(vers)
		_jouer(anim_repos)
	else:
		var cote := vers.cross(Vector3.UP).normalized() * _cote
		_marcher(cote, 0.45, PAS_DE_COTE["droite" if _cote > 0.0 else "gauche"], vers)
	_s_ecarter(vers)


func _marcher(direction: Vector3, part: float, clip: String, regard: Vector3) -> void:
	direction = Vector3(direction.x, 0.0, direction.z).normalized() * vitesse * part
	velocity.x = direction.x
	velocity.z = direction.z
	_regarder(regard)
	_jouer(clip)


# --- Attaquer -----------------------------------------------------------------

func _commencer(sort: Dictionary, vers: Vector3) -> void:
	action = sort
	geste = Geste.PREPARE
	_changer_etat(Etat.ATTAQUE)
	_impact_dans = sort["annonce_s"]
	_sens = Vector3(vers.x, 0.0, vers.z).normalized()
	_regarder(_sens)
	var pose := str(sort.get("pose", ""))
	if pose != "":
		_jouer(pose)
	else:
		# Le geste est ralenti : la lame tombe quand le coup touche.
		var clip := _clip_de(sort)
		_jouer(clip, true)
		lecteur.speed_scale = float(IMPACT_DU_CLIP.get(clip, 0.35)) / _impact_dans
	if sort["genre"] == "coup_annonce":
		_annonce = AnnonceGivre.poser(self, _sens, sort["angle_degres"], sort["rayon_m"])
		_noter("%s annoncé" % sort["id"])


func _preparer(delta: float, vers: Vector3) -> void:
	_impact_dans -= delta
	var annonce: float = action["annonce_s"]
	if _annonce != null:
		_annonce.suivre(1.0 - _impact_dans / annonce)
		_regarder(_sens)  # la zone est dessinée : il ne la déplace plus
	elif action["genre"] != "coup" or _impact_dans > annonce * 0.4:
		_regarder(vers)
	if _impact_dans > 0.0:
		return
	var sort := action
	_recharges[sort["id"]] = sort["recharge_s"]
	_souffle = float(sort["a_decouvert_s"]) + _hasard_souffle()
	coup_donne.emit()
	match sort["genre"]:
		"coup": _frapper(sort, vers)
		"coup_annonce": _abattre(sort)
		"tir": _lancer(sort)
		"eclair": _foudroyer(sort)
	action = {}
	geste = Geste.AUCUN
	_impact_dans = -1.0
	if str(sort.get("pose", "")) != "":
		_jouer(_clip_de(sort), true)
	lecteur.speed_scale = 1.0
	_suite = clampf(lecteur.current_animation_length - lecteur.current_animation_position, 0.0, 0.55) \
		if lecteur.is_playing() else 0.0
	etat = Etat.POURSUITE  # sans _changer_etat() : le geste finit de se jouer


func _frapper(sort: Dictionary, vers: Vector3) -> void:
	var devant := modele_racine.global_basis.z
	var a_plat := Vector3(vers.x, 0.0, vers.z)
	if a_plat.length() <= float(sort["portee_m"]) + MARGE_COUP and absf(vers.y) < 2.0 \
			and (a_plat.length() < 0.6 or a_plat.normalized().dot(devant) > 0.3):
		_blesser(sort)


func _abattre(sort: Dictionary) -> void:
	_annonce.frapper()
	_annonce = null
	var ecart := _joueur.global_position - global_position
	var a_plat := Vector3(ecart.x, 0.0, ecart.z)
	var dedans: bool = a_plat.length() <= sort["rayon_m"] and absf(ecart.y) < 2.0 \
		and (a_plat.length() < 0.6 or a_plat.angle_to(_sens) <= deg_to_rad(sort["angle_degres"]) / 2.0)
	var combat := _joueur.get_node("CombatJoueur")
	_noter("%s : %s" % [sort["id"], "esquivé" if not dedans else "paré" if combat.bouclier_leve() else "touché"])
	if dedans:
		_blesser(sort)


# Vise là où se trouve le héros : en bougeant, il esquive.
func _lancer(sort: Dictionary) -> void:
	var depart := global_position + HAUTEUR_TIR
	var tir := Projectile.new()
	tir.direction = (_joueur.global_position + HAUTEUR_TIR - depart).normalized()
	tir.vitesse = sort["vitesse_projectile"]
	tir.portee = float(sort["portee_m"]) + 10.0
	tir.degats = _degats_de(sort)
	tir.rayon_explosion = sort.get("rayon_explosion", 0.0)
	tir.degats_explosion = tir.degats
	tir.groupe_explosion = "joueur"
	tir.son = str(sort.get("son", sort["id"]))
	tir.cause = personnage.obtenir_nom()
	tir.chemin_modele = str(sort.get("modele", ""))
	tir.chemin_effet = str(sort.get("effet_visuel", ""))
	tir.masque = Projectile.MASQUE_ENNEMI
	tir.tireur = get_rid()
	tir.id_tireur = get_node("/root/Debug").id_de(self)
	tir.add_to_group("projectiles_ennemis")
	tir.position = depart
	_monde().add_child(tir)


# Un mur l'arrête : se mettre à couvert avant la fin de l'incantation suffit.
func _foudroyer(sort: Dictionary) -> void:
	var depart := global_position + HAUTEUR_TIR
	var but := _joueur.global_position + HAUTEUR_TIR
	var mur := Explosion.obstacle(_monde(), depart, but)
	Effets.eclair(_monde(), depart, but if mur.is_empty() else mur["position"], str(sort.get("effet_visuel", "")))
	if mur.is_empty() and depart.distance_to(but) <= float(sort["portee_m"]) + 4.0:
		_blesser(sort)


func _blesser(sort: Dictionary) -> void:
	get_node("/root/Debug").annoncer_attaque(self, str(sort["id"]))
	_joueur.get_node("CombatJoueur").recevoir_degats(_degats_de(sort), false, personnage.obtenir_nom())


# La part écrite, d'une vie du niveau du fantôme : un jeune héros la sent passer. Une
# belle arme l'augmente, jamais au-delà de « part_max ».
func _degats_de(sort: Dictionary) -> int:
	var force := float(reglages["combat"]["force_par_rarete"].get(str(arme.get("rarete", "commun")), 1.0))
	var part := minf(float(sort["part"]) * force, float(reglages["combat"]["part_max"]))
	return roundi(_vie_du_niveau * RegleDegats.avant_armure(part, rarete_de_reference()))


# --- Se garder ----------------------------------------------------------------

func bouclier_leve() -> bool:
	return geste == Geste.PARE


# Ce qu'il voit venir : un sort qui se prépare, un tir qui arrive. Le coup d'arme du
# héros est dans _sur_capacite_du_heros(). Chacun n'est jugé qu'une fois.
func _guetter(delta: float, distance: float) -> void:
	if _parade_dans >= 0.0:
		_parade_dans -= delta
		if _parade_dans < 0.0:
			_lever_la_garde()
	if not _peut_se_garder():
		return
	var combat := _joueur.get_node("CombatJoueur")
	if not combat.incante():
		_incantation_vue = false
	elif not _incantation_vue and distance < 40.0:
		_incantation_vue = true
		if _chance("sort"):
			_parade_dans = maxf(combat.reste_a_incanter() - FIN_D_INCANTATION, 0.05)
			return
	for tir: Node3D in get_tree().get_nodes_in_group("projectiles_joueur"):
		var ecart := global_position + HAUTEUR_TIR - tir.global_position
		if _vus.has(tir.get_instance_id()) or ecart.length() > tir.vitesse * TIR_VU_S \
				or ecart.normalized().dot(tir.direction) < 0.8:
			continue
		_vus[tir.get_instance_id()] = true
		if _chance("tir"):
			_parade_dans = reglages["parade"]["reaction_s"]
			return


func _sur_capacite_du_heros(capacite: Dictionary) -> void:
	if _fini or capacite.get("effet", "") != "frappe" or not _peut_se_garder() \
			or Bulle.distance_a_plat(global_position, _joueur.global_position) > COUP_VU_DE:
		return
	if _chance("coup"):
		_parade_dans = reglages["parade"]["reaction_s"]


# Un joueur qui a lancé son coup ne peut plus lever son bouclier : lui non plus.
func _peut_se_garder() -> bool:
	return _sait_parer and geste == Geste.AUCUN and _recharge_parade <= 0.0 and _parade_dans < 0.0 \
		and etat != Etat.MORT and etat != Etat.TOUCHE


func _chance(quoi: String) -> bool:
	return randf() < float(reglages["parade"]["chances"][quoi])


func _lever_la_garde() -> void:
	if not (_sait_parer and geste == Geste.AUCUN and _recharge_parade <= 0.0 and etat != Etat.TOUCHE):
		return
	geste = Geste.PARE
	_restant = reglages["parade"]["duree_s"]
	_recharge_parade = reglages["parade"]["recharge_s"]
	corps.montrer_bouclier(true, str(_garde.get("modele", "")))
	_jouer(GARDE, true)
	_noter("lève son bouclier")


func _tenir_la_garde(delta: float, vers: Vector3) -> void:
	_regarder(vers)
	_restant -= delta
	if _restant <= 0.0:
		_baisser_la_garde()
		_souffle = float(reglages["parade"]["a_decouvert_s"])


func _baisser_la_garde() -> void:
	geste = Geste.AUCUN
	corps.montrer_bouclier(false)
	_jouer(anim_repos)


## Ni un coup ni un contrôle ne passe son bouclier.
func repoussable() -> bool:
	return not bouclier_leve()


## Comme un joueur : un coup le blesse sans l'arrêter. Seul un contrôle coupe son geste.
func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0:
		return
	if bouclier_leve():
		Effets.etincelle(_monde(), global_position + HAUTEUR_TIR + modele_racine.global_basis.z * 0.5, "metal")
		pare.emit()
		_noter("pare %d" % montant)
		return
	personnage.modifier_pv(-montant)
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "impact", "sur_coup", self)
	if not personnage.est_vivant():
		_mourir()


# --- Le dash ------------------------------------------------------------------

# Pour rejoindre un héros qui garde ses distances ; pour rompre, s'il tire et qu'on le
# colle, ou parfois après un coup.
func _doit_dasher(vers: Vector3, distance: float) -> bool:
	if not _sait_dasher or _recharge_dash > 0.0:
		return false
	var regle: Dictionary = reglages["dash"]
	var de_loin: bool = sorts[0]["genre"] == "tir"
	var devant := Vector3(vers.x, 0.0, vers.z).normalized()
	if de_loin and distance < reglages["combat"]["trop_pres_tireur_m"]:
		return _dasher(-devant, "arriere") or _dasher(devant.cross(Vector3.UP), "droite") \
			or _dasher(-devant.cross(Vector3.UP), "gauche")
	if not de_loin and distance > regle["pour_approcher_de_m"] and distance < 18.0:
		return _dasher(devant, "avant")
	if _joueur.get_node("CombatJoueur").bouclier_leve() and distance < 3.0 and randf() < regle["chance_de_rompre"]:
		return _dasher(-devant, "arriere")
	return false


# Jamais vers un trou ni un mur : il lui faut un sol où l'on marche, à l'arrivée.
func _dasher(direction: Vector3, vers_ou: String) -> bool:
	var regle: Dictionary = reglages["dash"]
	_recharge_dash = 0.5  # refusé, il ne redemande pas à chaque image
	var arrivee := global_position + direction * float(regle["distance_m"])
	if _navigation.est_prete():
		var sol: Vector3 = _navigation.point_praticable(arrivee)
		if Bulle.distance_a_plat(sol, arrivee) > 0.8 or absf(sol.y - global_position.y) > 2.5:
			return false
	geste = Geste.DASH
	_restant = regle["duree_s"]
	_recharge_dash = regle["recharge_s"]
	_elan = direction * float(regle["distance_m"]) / float(regle["duree_s"])
	_jouer(ROULADES[vers_ou], true)
	_noter("dash %s" % vers_ou)
	return true


func _glisser(delta: float) -> void:
	_restant -= delta
	velocity.x = _elan.x
	velocity.z = _elan.z
	if _restant <= 0.0:
		geste = Geste.AUCUN
		_souffle = maxf(_souffle, 0.1)


# --- Lâcher prise -------------------------------------------------------------

# Tout ce qu'il faisait s'arrête, et ce qu'il annonçait s'efface.
func _tout_lacher(pourquoi: String) -> void:
	_parade_dans = -1.0
	if _annonce != null:
		_annonce.annuler()
		_annonce = null
	if geste == Geste.PARE:
		_baisser_la_garde()
	if geste == Geste.PREPARE:
		_noter("%s arrêté : %s" % [action["id"], pourquoi])
		_recharges[action["id"]] = action["recharge_s"]
		_souffle = maxf(_souffle, float(action["a_decouvert_s"]))
	action = {}
	geste = Geste.AUCUN
	_impact_dans = -1.0
	lecteur.speed_scale = 1.0


func _mourir() -> void:
	_tout_lacher("vaincu")
	super()
	corps.dissoudre()


## Sa récompense est un objet au choix : rien ne tombe par terre.
func _laisser_butin() -> void:
	pass


## Il n'a pas de poste où rentrer.
func oublier_joueur() -> void:
	_lacher("héros tombé")


func perdre_de_vue(secondes: float) -> void:
	_tout_lacher("fumée")
	_souffle = maxf(_souffle, secondes)


func rejoindre(_duree: float) -> bool:
	return false


func _hasard_souffle() -> float:
	var bornes: Array = reglages["combat"]["souffle_s"]
	return randf_range(bornes[0], bornes[1])


func _monde() -> Node3D:
	return get_parent()


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("fantome", "n° %d : %s" % [fantome["id"], message])


## Ses sorts viennent de son équipement : leur force ne se change pas d'ici.
func valeurs_d_essai() -> Array:
	return ["vie", "vitesse"]
