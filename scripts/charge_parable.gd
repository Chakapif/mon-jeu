extends Node
## =============================================================================
## charge_parable.gd — La charge d'un ennemi ordinaire : annoncée, à parer ou à éviter
## =============================================================================
## Pour tout ennemi qui a une « charge » dans pnjs.json (le seigneur draugr d'abord). Il
## s'arrête, se ramasse et gronde (« annonce_s », signe doré au sol, sur toute sa course), puis
## fonce tout droit, très vite, jusqu'un peu au-delà de là où était le héros.
##   - pas parée : le héros est projeté en arrière (« recul_m ») et étourdi (« etourdi_s ») ;
##     projeté contre un mur, il perd « mur_part » de plus ; dans le vide ou l'eau, rien ne le
##     retient ;
##   - parée (bouclier levé quand elle arrive) : c'est lui qui est arrêté net et chancelle
##     (« chancelle_s »), ouvert (« ouvert_x ») : frappe maintenant ;
##   - un pas de côté : il passe tout droit ; s'il finit dans un mur ou un rocher, il s'y
##     cogne et chancelle (« cogne_s »).
## Toutes les « toutes_les_s » secondes, de près comme de loin, jamais deux fois de suite de la
## même façon (« variantes »). Entre deux, s'il n'a rien levé depuis « ruee_apres_s », il se
## rue sur le héros (« ruee ») : un coup court qui ferme la distance, à parer lui aussi.
## Tout s'écrit au journal, catégorie « charge ». Appelé par ennemi.gd ; système « controles ».

signal commence(variante: String)
## [param issue] : « parée », « touché », « évitée », « dans un mur », « arrêtée ».
signal fini(issue: String)

const NOM := "ChargeParable"
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CoupDore := preload("res://scripts/coup_dore.gd")
const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const MurEntre := preload("res://scripts/mur_entre.gd")
const Cibles := preload("res://scripts/cibles_des_ennemis.gd")
const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
const Calques := preload("res://scripts/calques.gd")
const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")

enum Temps { ATTEND, RECULE, ANNONCE, FONCE, FREINE, CHANCELLE }
const RAYON_HEROS := 0.7  # m, du milieu du héros à la pierre quand il y est plaqué
const REBOND_M := 0.5     # paré, il est renvoyé d'autant au moins…
const ECART_PARE_M := 2.4 # …et jusqu'à cette distance du héros

var reglages: Dictionary
var temps := Temps.ATTEND
var variante := ""          ## celle de la charge en cours (ou « ruée »)
var sens := Vector3.BACK    ## où il fonce, à plat
var centre := Vector3.ZERO  ## où était le héros quand il a grondé
var annonce_s := 0.0        ## l'annonce de la charge en cours

var _ennemi: CharacterBody3D
var _coup: Node             # son gros coup annoncé (coup_annonce.gd), s'il en a un
var _attente := 0.0         # avant la prochaine charge
var _sans_menace := 0.0     # depuis son dernier coup levé
var _reste := 0.0           # dans le temps en cours
var _course := 0.0          # mètres à parcourir
var _parcouru := 0.0
var _depart := Vector3.ZERO
var _fiche: Dictionary      # la charge en cours : « reglages », sa variante, ou la ruée
var _derniere := ""
var _retour_fait := false
var _touches: Array = []
var _signes: Array = []
var _signe_sens := Vector3.ZERO
var _poussiere := 0.0
var _bloque := 0.0
var _hasard := RandomNumberGenerator.new()


## Appelé par ennemi.gd. Sans charge dans sa fiche : rien.
static func poser(ennemi: Node) -> void:
	if ennemi.donnees.get("charge", {}).is_empty() or not Catalogue.systeme_actif("controles"):
		return
	var charge: Node = (load("res://scripts/charge_parable.gd") as GDScript).new()
	charge.name = NOM
	ennemi.add_child(charge)


## Les animations que demande une « charge », pour que l'ennemi les charge.
static func clips(charge: Dictionary) -> Array:
	var clips := []
	for fiche: Dictionary in [charge, charge.get("ruee", {})]:
		for cle in ["geste_annonce", "geste_course", "geste_recul", "geste_chancelle"]:
			if fiche.has(cle) and not fiche[cle] in clips:
				clips.append(fiche[cle])
	return clips


func _ready() -> void:
	_ennemi = get_parent()
	reglages = _ennemi.donnees["charge"]
	_coup = _ennemi.get_node_or_null("CoupAnnonce")
	_ennemi.gestes.push_front(self)
	_ennemi.mort.connect(annuler)
	_hasard.randomize()
	_attente = float(reglages["premiere_apres_s"])


## Vrai tant qu'il charge : il se ramasse, gronde, fonce (ou recule pour prendre de l'élan).
func menace() -> bool:
	return temps in [Temps.RECULE, Temps.ANNONCE, Temps.FONCE]


## Pour les autres gestes et les contrôles (controles_ennemi.gd, arret_sur_coup.gd) : lancé, un
## coup ne l'arrête pas ; seul un contrôle le fait (il annule alors la charge).
func tient() -> bool:
	return menace() or temps == Temps.FREINE


func gronde() -> bool:
	return temps == Temps.ANNONCE


func fonce() -> bool:
	return temps == Temps.FONCE


func chancelle() -> bool:
	return temps == Temps.CHANCELLE


## Pour les tests et les essais : la prochaine charge dans [param secondes].
func attendre(secondes: float) -> void:
	_attente = secondes


func annuler() -> void:
	if temps in [Temps.ATTEND, Temps.CHANCELLE]:
		return
	_finir("arrêtée", 0.0)


## L'allié qu'il visait est tombé (ennemi.gd) : il ne se retourne pas sur le héros en pleine annonce.
func perdre_sa_cible() -> void:
	if temps in [Temps.RECULE, Temps.ANNONCE]:
		annuler()


func _physics_process(delta: float) -> void:
	_attente = maxf(_attente - delta, 0.0)  # d'un départ à l'autre : régulière
	if temps == Temps.ATTEND:
		# La charge approche : il ne lève pas son gros coup juste avant, elle part à l'heure.
		if _coup != null and _attente > 0.0 and _attente < float(reglages.get("garde_s", 1.2)):
			_coup._attente = maxf(_coup._attente, _attente + 0.2)
		var leve: bool = _ennemi._impact_dans >= 0.0 or _coup != null and _coup.tient()
		_sans_menace = 0.0 if leve or _ennemi.etat != _ennemi.Etat.POURSUITE and _ennemi.etat != _ennemi.Etat.ATTAQUE \
			else _sans_menace + delta
	elif menace():
		var controle: Node = ControlesEnnemi.de(_ennemi)
		if controle != null and controle.tient():
			annuler()


## Appelé par ennemi.gd au début de chaque image. Vrai : l'ennemi ne décide de rien cette fois.
func tenir(delta: float) -> bool:
	match temps:
		Temps.ATTEND:
			return _commencer()
		Temps.RECULE:
			_reculer(delta)
		Temps.ANNONCE:
			_annoncer(delta)
		Temps.FONCE:
			_foncer(delta)
		Temps.FREINE:
			_freiner(delta)
		Temps.CHANCELLE:
			_reste -= delta
			_sur_place(delta)
			if _reste <= 0.0:
				_ennemi.fragilite = 1.0
				_attendre_la_suivante()
	return true


# --- Partir ---------------------------------------------------------------------------

func _commencer() -> bool:
	var heros := _cible()
	if heros == null or _coup != null and _coup.tient() or _ennemi._impact_dans >= 0.0:
		return false
	var ecart := (heros.global_position - _ennemi.global_position) * Vector3(1, 0, 1)
	var distance := ecart.length()
	if absf(heros.global_position.y - _ennemi.global_position.y) > 2.5 or MurEntre.arrete(_ennemi, heros):
		return false
	var de: Array = reglages["de_m"]
	if _attente <= 0.0 and distance >= float(de[0]) and distance <= float(de[1]) and _ennemi._voit_joueur():
		var choisie := _choisir(distance)
		if choisie.is_empty() or not _a_son_tour():
			return false
		var bornes: Array = reglages["toutes_les_s"]
		_attente = _hasard.randf_range(float(bornes[0]), float(bornes[1]))
		_fiche = reglages.merged(choisie, true)
		variante = str(choisie["nom"])
		_derniere = variante
		_retour_fait = false
		if _fiche.has("recule_m") and distance < float(_fiche.get("recule_sous_m", INF)):
			_partir(Temps.RECULE, float(_fiche["recule_s"]))
			_ennemi._regarder(ecart)
			_ennemi._jouer(str(reglages["geste_recul"]), true)
			sens = -ecart.normalized()
			_noter("%s de %s : il recule pour prendre de l'élan" % [_nom(), _id()])
		else:
			_lancer_l_annonce(heros)
		commence.emit(variante)
		return true
	# Entre deux charges, il ne court pas à vide : il se rue sur le héros.
	var ruee: Dictionary = reglages.get("ruee", {})
	if not ruee.is_empty() and _sans_menace >= float(reglages["ruee_apres_s"]) \
			and distance > _ennemi.portee_attaque and distance <= float(ruee["jusqu_a_m"]) and _ennemi._voit_joueur() \
			and _a_son_tour():
		_fiche = reglages.merged(ruee, true)
		variante = "ruée"
		_lancer_l_annonce(heros)
		return true
	return false


# Pas plus d'annonces à la fois que la foule n'en permet, et son tour de frapper. Un tour
# ordinaire, pas celui d'un gros coup : la charge part à son heure, même après son gros coup.
func _a_son_tour() -> bool:
	return get_tree().get_node_count_in_group(CoupAnnonce.GROUPE) \
		< int(Catalogue.reglages_controles()["annonces"]["a_la_fois"]) and _ennemi._son_tour()


## Pour ceux qui lisent les coups levés (coup_annonce.gd) : le point est-il sur sa route ?
func touche(point: Vector3) -> bool:
	var ecart := (point - _ennemi.global_position) * Vector3(1, 0, 1)
	var devant := ecart.dot(sens)
	return devant > -0.5 and devant < _course_prevue() and (ecart - sens * devant).length() < float(_fiche["largeur_m"]) * 0.5


func _course_prevue() -> float:
	return _course if temps == Temps.FONCE else float(_fiche.get("long_max_m", 0.0))


# Jamais deux fois de suite la même ; celle qui convient à la distance.
func _choisir(distance: float) -> Dictionary:
	var possibles: Array = (reglages["variantes"] as Array).filter(func(v: Dictionary) -> bool:
		return v["nom"] != _derniere and distance >= float(v.get("plus_de_m", 0.0)) and distance <= float(v.get("moins_de_m", INF)))
	return possibles[_hasard.randi() % possibles.size()] if not possibles.is_empty() else {}


func _lancer_l_annonce(heros: Node3D) -> void:
	annonce_s = float(_fiche["annonce_s"])
	_partir(Temps.ANNONCE, annonce_s)
	var ecart := (heros.global_position - _ennemi.global_position) * Vector3(1, 0, 1)
	sens = ecart.normalized()
	_ennemi._regarder(sens)
	_ennemi._changer_etat(_ennemi.Etat.ATTAQUE)
	_ennemi._jouer(str(_fiche["geste_annonce"]), true)
	_sans_menace = 0.0
	add_to_group(CoupAnnonce.GROUPE)
	centre = _ennemi.global_position + sens * minf(ecart.length(), float(_fiche["long_max_m"]))
	_montrer_l_annonce(heros)
	_son("rugissement" if variante != "ruée" else "coup_annonce")
	get_node("/root/Debug").noter_attaque(_ennemi, _nom(), annonce_s)
	_noter("%s de %s : il se ramasse et gronde, %.1f s, à %.1f m" % [_nom(), _id(), annonce_s, ecart.length()])


func _partir(nouveau: Temps, duree: float) -> void:
	temps = nouveau
	_reste = duree


# --- Les temps de la charge -----------------------------------------------------------

func _reculer(delta: float) -> void:
	_reste -= delta
	var vitesse := float(_fiche["recule_m"]) / float(_fiche["recule_s"])
	_ennemi.velocity = Vector3(sens.x * vitesse, _chute(delta), sens.z * vitesse)
	if not _sol_devant(sens):
		_reste = 0.0
	_ennemi.move_and_slide()
	if _reste <= 0.0:
		var heros := _cible()
		if heros == null:
			_finir("arrêtée", 0.0)
			return
		_lancer_l_annonce(heros)


func _annoncer(delta: float) -> void:
	_reste -= delta
	var heros := _cible()
	if heros == null:
		_finir("arrêtée", 0.0)
		return
	# Il suit le héros des yeux pendant qu'il se ramasse, et part sur la dernière idée.
	if _reste > float(_fiche.get("vise_jusqu_a_s", 0.2)):
		var ecart := (heros.global_position - _ennemi.global_position) * Vector3(1, 0, 1)
		if ecart.length() > 0.1:
			sens = ecart.normalized()
			_ennemi._regarder(sens)
			_suivre_le_signe(heros)
	_sur_place(delta)
	if _reste > 0.0:
		return
	var loin := ((heros.global_position - _ennemi.global_position) * Vector3(1, 0, 1)).length()
	_course = minf(loin + float(_fiche["depasse_m"]), float(_fiche["long_max_m"]))
	_parcouru = 0.0
	_depart = _ennemi.global_position
	_touches = []
	_bloque = 0.0
	temps = Temps.FONCE
	_ennemi._jouer(str(_fiche["geste_course"]), true)
	_ennemi.lecteur.speed_scale = float(_fiche.get("allure_course", 1.6))
	_son("charge")


func _foncer(delta: float) -> void:
	var vitesse := float(_fiche["vitesse_m_s"])
	# Le héros sur sa route : paré, pas paré, ou protégé.
	for heros: Node3D in Cibles.touchables(_ennemi):
		if heros in _touches or not _sur_la_route(heros) or MurEntre.arrete(_ennemi, heros):
			continue
		_touches.append(heros)
		var combat: Node = heros.get_node("CombatJoueur")
		if not combat.est_vivant():
			continue
		if combat.pare():  # le bouclier, ou Dispersion qui en tient lieu
			_paree(heros)
			return
		if combat.protege():
			continue
		_toucher(heros, combat)
	if not _sol_devant(sens):
		_finir("au bord", 0.0)
		return
	var avant := _ennemi.global_position
	_ennemi.velocity = Vector3(sens.x * vitesse, _chute(delta), sens.z * vitesse)
	_ennemi.move_and_slide()
	var fait := ((_ennemi.global_position - avant) * Vector3(1, 0, 1)).length()
	_parcouru += fait
	_poussiere -= delta
	if _poussiere <= 0.0:
		_poussiere = 0.12
		EffetsDanger.poussiere_ronde(_ennemi, 0.2, 1.1, 0.5)
	# Un mur, un rocher : il s'y cogne. D'autres ennemis devant lui : il s'arrête.
	if fait < vitesse * delta * 0.35:
		if _cogne_un_mur():
			_dans_un_mur()
			return
		_bloque += delta
		if _bloque > 0.25:
			_finir("évitée" if _touches.is_empty() else "touché", 0.0)
			return
	if _parcouru >= _course:
		_finir("touché" if not _touches.is_empty() else "évitée", float(_fiche["freine_s"]))


func _freiner(delta: float) -> void:
	_reste -= delta
	var part := clampf(_reste / maxf(float(_fiche["freine_s"]), 0.01), 0.0, 1.0)
	var vitesse := float(_fiche["vitesse_m_s"]) * part * 0.5
	_ennemi.velocity = Vector3(sens.x * vitesse, _chute(delta), sens.z * vitesse)
	if not _sol_devant(sens):
		_ennemi.velocity = Vector3(0.0, _ennemi.velocity.y, 0.0)
	_ennemi.move_and_slide()
	if _reste > 0.0:
		return
	# « retour » : manquée, il fait demi-tour et repart aussitôt, une fois.
	var heros := _cible()
	if _fiche.get("retour", false) and not _retour_fait and _touches.is_empty() and heros != null:
		_retour_fait = true
		_fiche = _fiche.merged({"annonce_s": float(_fiche["retour_annonce_s"])}, true)
		_lancer_l_annonce(heros)
		return
	_attendre_la_suivante(true)


# Devant lui, à sa hauteur, assez près de la ligne qu'il suit.
func _sur_la_route(heros: Node3D) -> bool:
	var ecart := (heros.global_position - _ennemi.global_position) * Vector3(1, 0, 1)
	var devant := ecart.dot(sens)
	var de_cote := (ecart - sens * devant).length()
	return devant > -0.3 and devant < float(_fiche["contact_m"]) and de_cote < float(_fiche["largeur_m"]) * 0.5 \
		and absf(heros.global_position.y - _ennemi.global_position.y) < 2.0


# --- Les issues -----------------------------------------------------------------------

func _paree(heros: Node3D) -> void:
	_effacer_le_signe()
	_ennemi.velocity = Vector3.ZERO
	# Renvoyé d'un demi-mètre au moins, et assez pour que sa hache reste devant le bouclier.
	var pres := ((heros.global_position - _ennemi.global_position) * Vector3(1, 0, 1)).length()
	_ennemi.move_and_collide(-sens * maxf(REBOND_M, ECART_PARE_M - pres))
	_ennemi._recharge = maxf(_ennemi._recharge, float(_fiche["chancelle_s"]))
	temps = Temps.CHANCELLE
	_reste = float(_fiche["chancelle_s"])
	_ennemi._jouer(str(reglages["geste_chancelle"]), true)
	_ennemi.lecteur.speed_scale = 0.7
	_ennemi.fragilite = float(_fiche["ouvert_x"])
	_montrer_frappe_maintenant(_reste)
	_son("blocage", heros.global_position)
	_son("impact", heros.global_position)
	_terre(_ennemi.global_position + sens, 1.6)
	_noter("%s de %s : parée par %s après %.1f m, il est arrêté net et chancelle %.1f s" % [_nom(), _id(),
		_debug().id_de(heros), _parcouru, _reste])
	fini.emit("parée")


func _toucher(heros: Node3D, combat: Node) -> void:
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	var rarete: String = _ennemi.rarete_de_reference()
	var part: float = float(_fiche["degats_part"]) if rarete == "" \
		else _ennemi.force * RegleDegats.avant_armure(float(_fiche["degats_part"]), rarete)
	var recul := float(_fiche["recul_m"])
	# Derrière lui, un mur ? Il s'y écrase, et il a plus mal.
	var mur := _mur_derriere(heros, recul)
	var contre_un_mur := mur >= 0.0
	if contre_un_mur:
		part += float(_fiche["mur_part"]) if rarete == "" \
			else _ennemi.force * RegleDegats.avant_armure(float(_fiche["mur_part"]), rarete)
		recul = maxf(mur - RAYON_HEROS, 0.0)  # arrêté contre la pierre, pas dedans
	var degats := roundi(maximum * _ennemi.part_du_gros_coup * part)
	_debug().annoncer_attaque(_ennemi, _nom())
	combat.recevoir_degats(degats, true, _ennemi.personnage.obtenir_nom())
	if not is_instance_valid(heros):
		return
	if recul > 0.05:
		Bousculade.bousculer(heros, sens, recul)
	var etourdi := float(_fiche["etourdi_s"])
	if not Cibles.est_un_allie(heros) and (etourdi > 0.0 or CoupDore.actif()):  # la ruée aussi : tout coup doré étourdit
		_etourdir(heros, etourdi)
	_son("impact", heros.global_position)
	if contre_un_mur:
		_son("choc", heros.global_position)
	_terre(heros.global_position, 2.0)
	_noter("%s de %s : touché %s après %.1f m, %d points de vie, recul %.1f m, étourdi %.1f s%s" % [_nom(), _id(),
		_debug().id_de(heros), _parcouru, degats, recul, etourdi, ", projeté contre un mur" if contre_un_mur else ""])


func _dans_un_mur() -> void:
	_effacer_le_signe()
	_ennemi.velocity = Vector3.ZERO
	temps = Temps.CHANCELLE
	_reste = float(_fiche["cogne_s"])
	_ennemi._jouer(str(reglages["geste_chancelle"]), true)
	_ennemi.fragilite = float(_fiche["ouvert_x"])
	_montrer_frappe_maintenant(_reste)
	_son("choc")
	_son("blocage")
	_terre(_ennemi.global_position + sens, 2.2)
	_noter("%s de %s : il finit dans un mur après %.1f m, en %s, il chancelle %.1f s" % [_nom(), _id(), _parcouru,
		_debug().lieu(_ennemi.global_position), _reste])
	fini.emit("dans un mur")


func _finir(issue: String, freine_s: float) -> void:
	_effacer_le_signe()
	if issue != "touché":  # touché : écrit au moment du choc
		_noter("%s de %s : %s après %.1f m" % [_nom(), _id(),
			"évitée, il passe tout droit" if issue == "évitée" else issue, _parcouru])
	if freine_s > 0.0 and issue != "arrêtée":
		temps = Temps.FREINE
		_reste = freine_s
	else:
		_attendre_la_suivante(issue != "arrêtée")
	fini.emit(issue)


## [param enchainer] : pas parée, il frappe dès qu'il s'arrête. Un coup ordinaire s'il est au
## contact, sinon la ruée tout de suite (paré ou cogné au mur, il chancelle d'abord : non).
func _attendre_la_suivante(enchainer := false) -> void:
	temps = Temps.ATTEND
	_ennemi.lecteur.speed_scale = 1.0
	_ennemi.fragilite = 1.0
	_sans_menace = float(reglages.get("ruee_apres_s", 0.0)) if enchainer and variante != "ruée" else 0.0
	if enchainer:
		_ennemi._recharge = 0.0
	if _ennemi.est_vivant() and _ennemi.etat == _ennemi.Etat.ATTAQUE:
		_ennemi._changer_etat(_ennemi.Etat.POURSUITE)


# --- Ce qui l'entoure -----------------------------------------------------------------

func _cible() -> Node3D:
	var heros: Variant = _ennemi._joueur
	if not is_instance_valid(heros) or not _ennemi._joueur_vivant() \
			or not _ennemi.etat in [_ennemi.Etat.POURSUITE, _ennemi.Etat.ATTAQUE]:
		return null
	return heros


# Du sol à un pas devant lui : sinon il s'arrête au bord (remparts, falaise).
func _sol_devant(vers: Vector3) -> bool:
	var devant := _ennemi.global_position + vers * 1.4 + Vector3.UP * 1.0
	var requete := PhysicsRayQueryParameters3D.create(devant, devant + Vector3.DOWN * 3.2, Calques.DECOR | Calques.ARBRES)
	requete.exclude = [_ennemi.get_rid()]
	return not _ennemi.get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


func _cogne_un_mur() -> bool:
	for i in _ennemi.get_slide_collision_count():
		var choc := _ennemi.get_slide_collision(i)
		var autre := choc.get_collider()
		if autre is Node and ((autre as Node).is_in_group("joueur") or (autre as Node).is_in_group("ennemis")):
			continue
		if absf(choc.get_normal().y) < 0.6 and choc.get_normal().dot(sens) < -0.3:
			return true
	return false


# Mètres jusqu'au mur derrière le héros, dans le sens du recul ; -1 : rien.
func _mur_derriere(heros: Node3D, recul: float) -> float:
	var depuis := heros.global_position + Vector3.UP * 0.9
	var requete := PhysicsRayQueryParameters3D.create(depuis, depuis + sens * (recul + 0.4), Calques.DECOR | Calques.ARBRES)
	var exclus: Array[RID] = [_ennemi.get_rid()]
	if heros is CollisionObject3D:
		exclus.append((heros as CollisionObject3D).get_rid())
	requete.exclude = exclus
	var touche := heros.get_world_3d().direct_space_state.intersect_ray(requete)
	if touche.is_empty() or absf((touche["normal"] as Vector3).y) > 0.6:
		return -1.0
	return ((touche["position"] as Vector3) - depuis).length()


func _chute(delta: float) -> float:
	return 0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta


func _sur_place(delta: float) -> void:
	_ennemi.velocity = Vector3(0.0, _chute(delta), 0.0)
	_ennemi.move_and_slide()


# --- Ce qui se voit et s'entend -------------------------------------------------------

# Le signe doré : sous lui, et sur toute sa course (en coordonnées du monde, posé au sol).
func _montrer_l_annonce(heros: Node3D) -> void:
	_effacer_le_signe()
	var couleur := Color(str(Catalogue.reglages_controles()["annonces"]["parable"]))
	var loin := ((heros.global_position - _ennemi.global_position) * Vector3(1, 0, 1)).length()
	var longueur := minf(loin + float(_fiche["depasse_m"]), float(_fiche["long_max_m"]))
	var demi := float(_fiche["largeur_m"]) * 0.5
	var lueur := EffetsDanger.couloir(_ennemi, sens, longueur, demi, Color(couleur, 0.1)) as MeshInstance3D
	# Le bord : un liseré doré tout autour de sa course.
	var cote := sens.cross(Vector3.UP).normalized() * demi
	var tour := PackedVector3Array()
	var pas := maxi(int(ceil(longueur / 2.0)), 1)
	for i in pas + 1:
		tour.append(_ennemi.global_position + sens * longueur * i / pas - cote)
	for i in range(pas, -1, -1):
		tour.append(_ennemi.global_position + sens * longueur * i / pas + cote)
	var bord := EffetsDanger.lisere(_ennemi, tour, 0.12, Color(couleur, 0.55))
	_signes = [lueur, bord]
	_signe_sens = sens
	lueur.create_tween().tween_property(lueur.material_override, "albedo_color:a", 0.3, maxf(_reste, 0.1))


# Il tourne en se ramassant : le couloir le suit.
func _suivre_le_signe(heros: Node3D) -> void:
	if _signes.is_empty() or _signe_sens.angle_to(sens) < deg_to_rad(5.0):
		return
	_montrer_l_annonce(heros)


func _effacer_le_signe() -> void:
	remove_from_group(CoupAnnonce.GROUPE)
	for zone: Node in _signes:
		if is_instance_valid(zone):
			zone.queue_free()
	_signes = []


# Le signe blanc « frappe maintenant ». En attendant celui de camp-et-etoiles : il titube.
# Comme coup_annonce : sans « etourdi_sans_etoiles », des étoiles tournent au-dessus de lui.
func _montrer_frappe_maintenant(duree: float) -> void:
	if SigneEtourdi.actif():
		SigneEtourdi.montrer(_ennemi, duree)
		return
	var etoiles := Etourdissement.creer_etoiles(false)
	etoiles.name = "Ouvert"
	_ennemi.add_child(etoiles)
	etoiles.position = Vector3.UP * (_ennemi.collision.position.y * 2.0 + 0.3)
	get_tree().create_timer(duree, false, true).timeout.connect(etoiles.queue_free)


# La terre qui vole, là où il frappe.
func _terre(ou: Vector3, jusqu: float) -> void:
	if EffetsHeros.actifs():
		EffetsHeros.jouer(_ennemi.get_parent(), "choc_sol", ou + Vector3.UP * 0.1, Vector3.UP, ou.y)
	else:
		EffetsDanger.poussiere_ronde(_ennemi, 0.4, jusqu, 1.0)


# L'étourdissement du héros : la règle de tous les coups dorés (coup_dore.gd), là où elle est
# allumée ; ailleurs, « etourdi_s » de sa fiche.
func _etourdir(heros: Node3D, duree: float) -> void:
	if CoupDore.actif():
		CoupDore.toucher(heros, "charge, %s" % variante, _ennemi, false)
	else:
		Etourdissement.appliquer(heros, duree)


func _son(evenement: String, ou := Vector3.INF) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, _ennemi.global_position + Vector3.UP if ou == Vector3.INF else ou)


func _noter(texte: String) -> void:
	_debug().noter("charge", texte)


func _debug() -> Node:
	return get_node("/root/Debug")


func _nom() -> String:
	return "ruée" if variante == "ruée" else "charge (%s)" % variante


func _id() -> String:
	return _debug().id_de(_ennemi)
