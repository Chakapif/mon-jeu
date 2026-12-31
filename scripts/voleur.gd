extends "res://scripts/ennemi.gd"
## =============================================================================
## voleur.gd — Un ennemi qui ne se bat pas : il prend un objet du sac et s'enfuit
## =============================================================================
## Système « gobelin_voleur ». Réglages : bdd/data/gobelin_voleur.json. Ici, ce qu'il
## décide ; ce qu'on voit et ce qu'on lit : gobelin_voleur.gd et signes_voleur.gd.
##
##   GUETTE    immobile, tourné vers le héros : on a le temps de le voir
##   APPROCHE  court vers lui. À portée de main : le vol, sauf bouclier levé ou dash
##   FUITE     court de terrier en terrier en zigzaguant, puis disparaît dans le dernier.
##             Lent au départ, de plus en plus vite : allure(), ses pas s'accélèrent aussi
##   PARTI     il n'est plus là
##
## Il ne porte pas l'objet : Joueur.larcin le note (larcin.gd). Tué, son corps se fouille
## pour le reprendre ; échappé, il le vend. Étourdi, repoussé ou ralenti comme les autres
## ennemis (controles_ennemi.gd) ; un coup reçu l'arrête « duree_reaction » (pnjs.json).

signal phase_change(phase: Phase)
## Le vol est fait. [param prise] : "cle" ou "pieces" (larcin.gd).
signal a_vole(prise: Dictionary)
## Le bouclier ou le dash l'a fait échouer : il repart les mains vides.
signal a_manque
## Il laisse tomber de l'or en courant, ici.
signal or_tombe(lieu: Vector3)
## Fini : "tue", "echappe" ou "bredouille", et ce qu'est devenu le larcin (larcin.gd).
signal fini(comment: String, prise: Dictionary)

enum Phase { GUETTE, APPROCHE, FUITE, PARTI }

const Larcin := preload("res://scripts/larcin.gd")
const HAUTEUR_VOL := 2.0         # m d'écart en hauteur : au-delà, il n'atteint pas le sac
const ARRIVE_AU_TERRIER := 1.2   # m
const TOUT_DROIT := 5.0          # m avant le terrier : plus de zigzag
const DEVANT := 2.5              # m : il regarde si son écart le mène dans un mur
const PRATICABLE := 0.6          # m
const ESSAIS_DE_CHEMIN := 3      # recherches de route à la fois : c'est ce qui coûte
const RELEVE_S := 0.5            # il vérifie qu'il avance
const PART_AVANCE := 0.25        # de ce qu'il devrait parcourir en RELEVE_S
const SANS_ZIGZAG_S := 1.5       # après avoir buté
const CHANGE_DE_TERRIER_S := 1.5 # sans avancer
const CREUSE_S := 3.0            # sans avancer : il creuse où il est
const RETARD_MAX_S := 15.0       # au-delà de « duree_s », de même
const DOS_AU_HEROS := 0.35       # cosinus : un départ plus en face du héros est écarté

var phase := Phase.GUETTE
## Les terriers de la carte (gobelin_voleur.gd).
var terriers: Array[Vector3] = []
## L'histoire l'envoie pour une seule chose, qui n'est pas dans le sac (« l'anneau ») : il ne prend
## rien d'autre. "" : comme d'habitude (voleur_de_l_anneau.gd).
var prend_seulement := ""
var fuite_s := 0.0
## Tout le temps passé à courir sans avancer, et le plus long d'affilée : lu par le test.
var coince_s := 0.0
var coince_max_s := 0.0

var _reglages: Dictionary
var _phase_s := 0.0
var _but := Vector3.INF
var _dernier := false       # ce terrier-là est le bon
var _cote := 1.0
var _change_de_cote := 0.0
var _sans_zigzag := 0.0
var _releve_dans := RELEVE_S
var _releve := Vector3.INF
var _depuis_coince := 0.0
var _perdu_dans_l_eau_s := 0.0  # depuis le début de la phase : l'eau ne le presse pas
var _or_dans := 0.0
var _hors_de_portee := 0.0
var _emporte := false
var _depart_note := false
var _rarete_prise := Butin.RARETE_COMMUNE


func _ready() -> void:
	super()
	add_to_group("voleurs")
	_reglages = Catalogue.reglages_voleur()
	distance_abandon = 0.0
	_guetter()
	get_tree().call_group("gobelin_voleur", "suivre", self)


func _guetter() -> void:
	phase = Phase.GUETTE
	_changer_etat(Etat.REPOS)


## Vrai s'il a pris quelque chose et court avec.
func emporte() -> bool:
	return _emporte and phase == Phase.FUITE


func _physics_process(delta: float) -> void:
	_recharge = maxf(_recharge - delta, 0.0)
	vitesse_voulue = Vector3.ZERO
	for geste in gestes:
		if geste.tenir(delta):
			_releve = Vector3.INF  # tenu : il n'est pas coincé
			return
	velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - gravite * delta, 0.0)
	_trouver_le_joueur()
	_phase_s += delta
	if etat == Etat.TOUCHE:
		_reaction -= delta
		if _reaction <= 0.0:
			_changer_etat(Etat.REPOS if phase == Phase.GUETTE else Etat.POURSUITE)
	else:
		match phase:
			Phase.GUETTE: _attendre()
			Phase.APPROCHE: _approcher(delta)
			Phase.FUITE: _fuir(delta)
	if phase == Phase.PARTI:
		return
	_ralentir_dans_l_eau()
	_perdu_dans_l_eau_s += delta * (1.0 - _part_dans_l_eau)
	vitesse_voulue = velocity
	move_and_slide()
	if phase != Phase.GUETTE and etat != Etat.TOUCHE:
		_contourner(delta, _but if phase == Phase.FUITE else _ici_du_heros())
		_verifier_qu_il_avance(delta)


# --- Avant le vol -----------------------------------------------------------------

func _attendre() -> void:
	if _joueur == null:
		return
	_regarder(_joueur.global_position - global_position)
	if _phase_s >= float(_reglages["guette_s"]):
		_passer_a(Phase.APPROCHE)


func _approcher(delta: float) -> void:
	if _joueur == null or not _joueur_vivant():
		_fuir_les_mains_vides()
		return
	_courir_a(float(_reglages["approche_m_s"]))
	var vers := _joueur.global_position - global_position
	if Vector2(vers.x, vers.z).length() <= portee_attaque and absf(vers.y) < HAUTEUR_VOL:
		_tenter_le_vol()
		return
	# Sur une île, un toit, ou trop longtemps insaisissable : il renonce.
	_hors_de_portee = _hors_de_portee + delta if _hors_d_atteinte(delta) else 0.0
	if _hors_de_portee > 1.0 or _phase_s - _perdu_dans_l_eau_s > float(_reglages["approche_max_s"]):
		_fuir_les_mains_vides()
		return
	_avancer(delta, _joueur.global_position)


func _tenter_le_vol() -> void:
	var debug := get_node("/root/Debug")
	debug.annoncer_attaque(self, "vol à la tire")
	var combat := _joueur.get_node_or_null("CombatJoueur")
	if combat != null and (combat.en_dash() or combat.bloque_le_coup()):
		_noter("vol manqué : bouclier ou dash")
		a_manque.emit()
		_fuir_les_mains_vides()
		return
	var prise := _prendre()
	_emporte = not prise.is_empty()
	if not _emporte:
		_noter("rien à voler dans le sac")
		_fuir_les_mains_vides()
		return
	if prise["cle"] != "":
		_rarete_prise = Catalogue.obtenir_objet(prise["cle"])["rarete"]
	debug.noter_touche(self, "vol à la tire")
	_noter("vole %s" % (prend_seulement if prend_seulement != "" else prise["cle"] if prise["cle"] != "" else Butin.texte_monnaie(prise["pieces"])))
	a_vole.emit(prise)
	_passer_a(Phase.FUITE)


func _prendre() -> Dictionary:
	if prend_seulement != "":
		return {"cle": "", "pieces": 0, "histoire": prend_seulement}
	var joueur := get_node("/root/Joueur")
	if _reglages["prend"] == "or":
		var pris: int = joueur.larcin.prendre_l_or(joueur, float(_reglages["part_d_or"]))
		return {"cle": "", "pieces": pris} if pris > 0 else {}
	var cle: String = joueur.larcin.le_plus_cher(joueur, _reglages["rarete_min"])
	return {"cle": cle, "pieces": 0} if cle != "" and joueur.larcin.prendre(joueur, cle) else {}


func _fuir_les_mains_vides() -> void:
	_passer_a(Phase.FUITE)


# --- La fuite ---------------------------------------------------------------------

func _passer_a(nouvelle: Phase) -> void:
	phase = nouvelle
	_phase_s = 0.0
	_perdu_dans_l_eau_s = 0.0
	_but = Vector3.INF
	_dernier = false
	_releve = Vector3.INF
	_or_dans = float(_reglages["fuite"]["or_toutes_les_s"])
	if phase != Phase.PARTI:
		_changer_etat(Etat.POURSUITE)
	phase_change.emit(phase)


func _fuir(delta: float) -> void:
	var fuite: Dictionary = _reglages["fuite"]
	fuite_s += delta
	var duree := float(fuite["duree_s"]) if _emporte else float(fuite["duree_bredouille_s"])
	if fuite_s - _perdu_dans_l_eau_s > duree + RETARD_MAX_S:
		_disparaitre()
		return
	var facteur := allure(fuite_s / duree)
	if _phase_s < float(fuite["elan_s"]):
		facteur = float(fuite["elan_facteur"])
	_courir_a(_allure_du_heros() * facteur)
	if not _depart_note:
		_depart_note = true
		_noter("fuit à %.1f m/s (%.2f fois le héros), %.1f m/s à la fin" % [vitesse, facteur,
			_allure_du_heros() * float(fuite["vitesse_fin"])])
	if _but == Vector3.INF or _a_plat(_but).length() <= ARRIVE_AU_TERRIER:
		if _dernier:
			_disparaitre()
			return
		_choisir_un_terrier(duree - fuite_s)
	_zigzaguer(delta, fuite)
	if _emporte:
		_or_dans -= delta
		if _or_dans <= 0.0 and is_on_floor():
			_or_dans = float(fuite["or_toutes_les_s"])
			or_tombe.emit(global_position)


# Il passe d'un terrier à l'autre tant qu'il lui reste du temps, puis entre dans celui
# qui est juste à la bonne distance. Jamais en repassant sur le héros, si possible.
func _choisir_un_terrier(reste_s: float) -> void:
	var reste := _distance_restante(reste_s)
	var tries := terriers.filter(func(t: Vector3) -> bool: return _a_plat(t).length() > ARRIVE_AU_TERRIER * 3.0)
	var ecart := func(t: Vector3) -> float:
		return absf(_a_plat(t).length() - reste) + (1000.0 if _passe_par_le_heros(t - global_position) else 0.0)
	tries.sort_custom(func(a: Vector3, b: Vector3) -> bool: return ecart.call(a) < ecart.call(b))
	for terrier: Vector3 in tries.slice(0, ESSAIS_DE_CHEMIN):
		if _navigation.mene_a(global_position, terrier):
			_but = terrier
			_dernier = reste <= _a_plat(terrier).length() + vitesse * 2.0
			return
	# Aucun terrier d'ici : il s'éloigne du héros, et creusera au bout de son temps.
	_dernier = reste_s <= 0.0
	_but = _loin_du_heros()


## Sa vitesse, en fois celle du héros, à la part [param part] de sa fuite (0 au vol, 1 au
## dernier terrier) : de « vitesse_depart » à « vitesse_fin », en S, sans à-coup.
func allure(part: float) -> float:
	var fuite: Dictionary = _reglages["fuite"]
	return lerpf(float(fuite["vitesse_depart"]), float(fuite["vitesse_fin"]), smoothstep(0.0, 1.0, part))


## Le temps entre deux de ses pas (sons_jeu.gd) : ils s'accélèrent avec lui.
func intervalle_des_pas() -> float:
	var fuite: Dictionary = _reglages["fuite"]
	if phase != Phase.FUITE:
		return float(fuite["pas_depart_s"])
	var duree := float(fuite["duree_s"]) if _emporte else float(fuite["duree_bredouille_s"])
	var part := inverse_lerp(float(fuite["vitesse_depart"]), float(fuite["vitesse_fin"]), allure(fuite_s / maxf(duree, 0.01)))
	return lerpf(float(fuite["pas_depart_s"]), float(fuite["pas_fin_s"]), clampf(part, 0.0, 1.0))


# Ce qu'il parcourt encore en [param reste_s] secondes, sa vitesse montant comme prévu.
func _distance_restante(reste_s: float) -> float:
	var fuite: Dictionary = _reglages["fuite"]
	var duree := float(fuite["duree_s"]) if _emporte else float(fuite["duree_bredouille_s"])
	if duree <= 0.0 or reste_s <= 0.0:
		return 0.0
	var de := clampf(1.0 - reste_s / duree, 0.0, 1.0)
	var a := float(fuite["vitesse_depart"])
	var b := float(fuite["vitesse_fin"])
	# L'intégrale de la courbe en S, u³ - u⁴/2, de « de » à 1.
	var primitive := func(u: float) -> float: return u * u * u - u * u * u * u / 2.0
	var moyenne: float = a * (1.0 - de) + (b - a) * (primitive.call(1.0) - primitive.call(de))
	return moyenne * duree * _allure_du_heros()


func _loin_du_heros() -> Vector3:
	var fuit := -_vers_le_heros().normalized() if _joueur != null else Vector3.FORWARD
	for angle: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.5, -2.5, PI]:
		var voulu := global_position + fuit.rotated(Vector3.UP, angle) * 20.0
		var point: Vector3 = _navigation.point_praticable(voulu)
		if _a_plat(point).length() > 8.0 and _navigation.mene_a(global_position, point):
			return point
	return global_position + fuit * 20.0


func _passe_par_le_heros(vers: Vector3) -> bool:
	if _joueur == null or _vers_le_heros().length() > 15.0:
		return false
	return Vector3(vers.x, 0.0, vers.z).normalized().dot(_vers_le_heros().normalized()) > DOS_AU_HEROS


func _zigzaguer(delta: float, fuite: Dictionary) -> void:
	_change_de_cote -= delta
	_sans_zigzag = maxf(_sans_zigzag - delta, 0.0)
	if _change_de_cote <= 0.0:
		_change_de_cote = float(fuite["zigzag_s"])
		_cote = -_cote
	_avancer(delta, _but)
	if _sans_zigzag > 0.0 or _detour_restant > 0.0 or _a_plat(_but).length() < TOUT_DROIT:
		return
	var tournee := Vector3(velocity.x, 0.0, velocity.z).rotated(Vector3.UP, _cote * deg_to_rad(fuite["zigzag_degres"]))
	var devant := global_position + tournee.normalized() * DEVANT
	var praticable: Vector3 = _navigation.point_praticable(devant)
	if Vector2(praticable.x - devant.x, praticable.z - devant.z).length() > PRATICABLE:
		return  # il longe un mur ou un ravin : tout droit
	velocity.x = tournee.x
	velocity.z = tournee.z
	_regarder(tournee)


# Rien ne le bloque pour de bon : il lâche son zigzag, puis change de terrier, puis creuse.
func _verifier_qu_il_avance(delta: float) -> void:
	_releve_dans -= delta
	if _releve_dans > 0.0:
		return
	_releve_dans = RELEVE_S
	var parcouru := INF if _releve == Vector3.INF else _a_plat(_releve).length()
	_releve = global_position
	if parcouru > vitesse * _part_dans_l_eau * RELEVE_S * PART_AVANCE:
		_depuis_coince = 0.0
		return
	_depuis_coince += RELEVE_S
	coince_s += RELEVE_S
	coince_max_s = maxf(coince_max_s, _depuis_coince)
	_sans_zigzag = SANS_ZIGZAG_S
	if route != null:
		route = RouteEnnemi.new(self)  # refaite d'ici
	if phase != Phase.FUITE:
		return
	if _depuis_coince >= CREUSE_S:
		_noter("coincé, creuse sur place")
		_disparaitre()
	elif _depuis_coince >= CHANGE_DE_TERRIER_S:
		_but = Vector3.INF
		_dernier = false  # il en cherche un autre : sans but et « dernier », il disparaissait sur place


func _courir_a(allure: float) -> void:
	var controles := Controles.de(self)
	if controles != null and controles.ralenti():
		return  # il court moins vite : controles_ennemi.gd le lui rend ensuite
	vitesse = allure
	_regler_la_cadence(anim_poursuite, false, {})


func _allure_du_heros() -> float:
	var allure = _joueur.get("vitesse") if _joueur != null else null
	return allure if allure is float and allure > 0.0 else Catalogue.reglage("vitesse_joueur")


# --- La fin -----------------------------------------------------------------------

# Dans son terrier : l'objet est déjà chez le marchand.
func _disparaitre() -> void:
	var joueur := get_node("/root/Joueur")
	var prise: Dictionary = joueur.larcin.vendre(joueur, float(_reglages["part_du_rachat"])) if _emporte else {}
	_partir("echappe" if _emporte else "bredouille", prise)
	set_physics_process(false)
	collision.set_deferred("disabled", true)
	remove_from_group("ennemis")


func _partir(comment: String, prise: Dictionary) -> void:
	_noter("%s après %.1f s de fuite, coincé %.1f s, à %.1f m/s" % [
		{"tue": "tué", "echappe": "échappé", "bredouille": "reparti les mains vides"}[comment], fuite_s, coince_s, vitesse])
	_emporte = false
	phase = Phase.PARTI
	phase_change.emit(phase)
	fini.emit(comment, prise)


## Retiré sans combat (série arrêtée, carte rechargée) : le joueur ne perd rien.
func congedier() -> void:
	if phase == Phase.PARTI:
		return
	var joueur := get_node("/root/Joueur")
	_partir("bredouille", joueur.larcin.rendre(joueur) if _emporte else {})


func _mourir() -> void:
	super()
	_partir("tue", {})


# Toujours sa bourse. S'il avait volé, l'objet volé d'abord, et une fois sur deux un objet
# en plus, de la même couleur.
func _laisser_butin() -> void:
	var bourse := GainsFixes.milieu(_reglages["prime"]["bourse"]) if GainsFixes.actif() \
		else tirage.randi_range(_reglages["prime"]["bourse"][0], _reglages["prime"]["bourse"][1])
	var objets: Array = []
	var larcin: RefCounted = get_node("/root/Joueur").larcin
	if _emporte and not larcin.est_vide():  # vide : le héros est mort pendant la fuite
		var cle: String = larcin.cle
		larcin.laisser_sur(self, bourse)
		objets.append({Larcin.VOLE: true, "id": cle.get_slice(":", 0) if cle != "" else Butin.MONNAIE,
			"rarete": _rarete_prise, "quantite": 1 if cle != "" else larcin.pieces})
		if not GainsFixes.actif() and tirage.randf() < float(_reglages["prime"]["objet_en_plus"]):
			# Aucun corps ne laisse un légendaire : au mieux, la couleur juste en dessous.
			var rarete := _rarete_prise if _rarete_prise != Butin.LEGENDAIRE else "epique"
			objets.append(Butin.tirer(Butin.lignes(Butin.EQUIPEMENTS), tirage, {rarete: 1.0}))
	else:
		objets.append({"id": Butin.MONNAIE, "rarete": Butin.RARETE_COMMUNE, "quantite": bourse})
	if GainsFixes.actif():  # sans hasard : sa pièce, la première fois
		objets.append_array(GainsFixes.gagner(get_node("/root/Joueur"), "ennemi:" + str(donnees["id"])))
	objets = objets.filter(func(objet: Dictionary) -> bool: return not objet.is_empty())
	butin = objets.pop_front()
	autres_butins = objets
	duree_cadavre = float(Catalogue.reglages_butin()["duree_cadavre_butin"])
	_noter("son corps porte : %s" % ", ".join(([butin] + autres_butins).map(func(objet: Dictionary) -> String:
		return ("volé " if objet.has(Larcin.VOLE) else "") + "%s ×%d" % [objet["id"], objet["quantite"]])))
	_marquer_butin(0.9)


## Vrai tant que l'objet volé attend sur son corps.
func garde_l_objet_vole() -> bool:
	return butin.has(Larcin.VOLE) and get_node("/root/Joueur").larcin.est_sur(self)


# L'objet volé se reconnaît en approchant : son nom au-dessus du corps, dans sa couleur.
func _marquer_butin(hauteur: float) -> void:
	if not butin.has(Larcin.VOLE):
		super(hauteur)
		return
	# Sa clé entière : « id » seul ne dit pas son niveau.
	var cle: String = get_node("/root/Joueur").larcin.cle
	var nom := Butin.nom(cle) if cle != "" else "ton or"
	SigneButin.poser(self, butin["rarete"], ToucheFouiller.invite("reprendre " + nom), hauteur)
	SigneButin.nommer(self, nom, butin["rarete"])


## Il continue sa route : c'est lui qui part, pas le héros qui sort de sa vue.
func oublier_joueur() -> void:
	if phase == Phase.APPROCHE or phase == Phase.GUETTE:
		_fuir_les_mains_vides()


## Bombe fumigène : il cherche encore le sac dans la fumée, ou s'enfuit déjà.
func perdre_de_vue(_secondes: float) -> void:
	if phase == Phase.APPROCHE:
		_fuir_les_mains_vides()


func _a_plat(vers: Vector3) -> Vector3:
	return Vector3(vers.x - global_position.x, 0.0, vers.z - global_position.z)


func _vers_le_heros() -> Vector3:
	return _a_plat(_joueur.global_position)


func _ici_du_heros() -> Vector3:
	return _joueur.global_position if _joueur != null else global_position


func _noter(message: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("voleur", "%s : %s" % [debug.id_et_lieu(self), message])


## Touché en fuite : à quelle vitesse il courait.
func subir_degats(montant: int) -> void:
	if phase == Phase.FUITE and montant > 0 and est_vivant():
		_noter("touché après %.1f s de fuite, à %.1f m/s" % [fuite_s, vitesse])
	super(montant)


## Il court à l'allure de sa fuite, et ne frappe pas.
func valeurs_d_essai() -> Array:
	return ["vie"]
