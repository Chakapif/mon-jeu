extends RefCounted
## =============================================================================
## 11_la_nuit_du_grand_siege.gd — Quête 11 pour le pilote de l'alpha : la nuit, à l'arbalète
## =============================================================================
## Trois étapes de 11_la_nuit_du_grand_siege.json :
##   « route »  : à pied jusqu'à la porte de guerre (« lieu » de l'étape), par la carte des
##                chemins ; partir.gd ouvre alors la carte du grand siège ;
##   « nuit »   : tenir jusqu'à l'aube (scripts/grand_siege/nuit.gd). Comme un joueur qui lit
##                l'écran : pendant l'attente, les préparatifs (les pierres, les étais, le feu du
##                signal) ; puis, du plus pressé au moins pressé (l'ordre de grand_siege/pilote.gd,
##                le pilote du test, recopié en lecture) : ceux qui sont dans la place, la herse
##                après le mur, relever un défenseur, les pierres sur le bélier, renverser une
##                échelle posée, rallumer un feu de poste pris, étayer la porte, garder un poste
##                où une échelle vient ;
##   « roland » : marcher jusqu'à la pierre posée devant lui (graver.gd) et y rester.
## Ses mains (mains_10_13.gd) : W/S/Q/E et A/D, le clic droit sur une zone à cliquer (sous
## le curseur, à portée, comme un joueur : zone_a_cliquer.gd), le clic droit sur un ennemi et
## les cases de coup_puissant et coup_rapide (qui tirent). Rien n'est écrit dans le jeu.
## Pendant un travail (effort.gd : renverser, étayer…), il ne bouge pas : bouger le défait.
## Interface du pilote de l'alpha : debut(pilote, etape), image(pilote, etape), fin(pilote, etape).
## Au journal (« noter ») : chaque idée qui change, chaque clic, chaque travail, ses coups reçus.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")

const QUETE := "11_la_nuit_du_grand_siege"
const ETAPES := ["route", "nuit", "roland"]
const ROUTE_MAX_S := 420.0
const CARTE_MAX_S := 90.0
const NUIT_MAX_S := 1500.0
const ROLAND_MAX_S := 240.0
const PIERRE_M := 2.2          # graver.gd en demande 2,5
const PORTEE_TIR := 22.0       # dans la forteresse, on ne voit pas plus loin
const TROP_PRES := 3.4         # le coup d'un squelette peut porter (grand_siege/pilote.gd, DANGER)
const ATTENDRE := Vector3(4.0, 9.05, 0.8)   # grand_siege/pilote.gd, « attendre » : sur le mur
const COUR_HAUTE := Vector3(-6.0, 7.05, 60.0)
const COUR_HAUTE_Z := 47.0     # plus loin, il est devant la porte de la grande salle (grand_siege/pilote.gd)
# Le feu du signal d'abord : il est près du départ, et l'aube vient alors une minute plus tôt.
const PREPARATIFS := ["signal", "pierres", "etayer"]
const LOIN_DU_SEIGNEUR := 11.0 # sa ruée part de près : il tire de plus loin que ça
const CLIC_S := 0.7

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _mains
var _nuit: Node3D
var _temps := 0.0
var _idee := ""
var _clic_a := -100.0
var _clics := 0
var _travaux := 0
var _abattus := 0
var _vus := {}
var _coups := 0
var _vie_avant := -1
var _bas := 1.0
var _coince_ici := Vector3.ZERO
var _coince_t := 0.0
var _sauts := 0
var _ecart: Variant = null
var _ecart_a := -100.0
var _accule_ici := Vector3.INF
var _accule_a := 0.0
var _cherche_a := -100.0
var _cle := ""
var _echec := ""
var _depart := 0.0
var _pierre: Node3D = null
var _depart_pierre := Vector3.INF
var _pierre_pres_a := 0.0
var _remonte := false
var _derniere_ligne := -100.0
var _vivres
var _bloquees := {}          # idée -> jusqu'à quand il ne la tente plus (bloqué en chemin)
var _coince_pour := {}       # idée -> sauts sans avancer
var _dashs := 0
var _fouilles := 0
var _fouilles_de := {}       # corps -> F déjà tapés dessus
var _fouille_a := -100.0


func sait(cle: String) -> bool:
	return cle.begins_with(QUETE + "/") and cle.get_slice("/", 1) in ETAPES


## Interface du pilote de l'alpha (outils/LISEZMOI.md). « route » : le pilote de l'alpha la
## sait (il marche, puis attend la carte de la gorge, _jouer_le_lieu) ; le module ne la prend
## que pour un pilote qui ne sait pas changer de carte (_attendre_la_carte absent, l'essai).
## « nuit » : debut trouve la nuit (l'appel attend), image est une image de la nuit.
## « roland » : image marche jusqu'à la pierre et y reste.
func debut(pilote: SceneTree, etape: Dictionary) -> bool:
	_arbre = pilote
	_cle = _cle_de(pilote)
	if not sait(_cle):
		return false
	if pilote.has_method("_noter"):
		noter = Callable(pilote, "_noter")
	if not _trouver_le_heros():
		return false
	_echec = ""
	_depart = _temps
	match _cle.get_slice("/", 1):
		"route":
			if pilote.has_method("_attendre_la_carte"):
				return false
			_echec = await _route(_cle, etape)
			_noter(_echec)
			_echec = "fait" if _etape_passee(_cle) else _echec
		"nuit":
			_echec = await _trouver_la_nuit()
		"roland":
			_pierre = null
			_depart_pierre = Vector3.INF
			_remonte = false
	return true


func image(_pilote: SceneTree, _etape: Dictionary) -> bool:
	if _echec != "" or _etape_passee(_cle):
		return false
	if is_instance_valid(_heros) and not _heros.is_inside_tree():
		_trouver_le_heros()
	match _cle.get_slice("/", 1):
		"nuit":
			if not _une_image_de_nuit():
				return false
		"roland":
			if _temps - _depart > ROLAND_MAX_S:
				return false
			_une_image_de_pierre()
		_:
			return false
	_mains.appliquer(1.0 / 60.0)
	_temps += 1.0 / 60.0
	return true


func fin(_pilote: SceneTree, _etape: Dictionary) -> void:
	if _mains != null:
		_mains.lacher_tout()
	match _cle.get_slice("/", 1):
		"nuit":
			bilan = {"etape": _cle, "finie": _etape_passee(_cle), "mort": not _vivant(), "duree_s": roundi(_temps - _depart), "abattus": _abattus,
				"coups_recus": _coups, "vie_au_plus_bas": roundi(_bas * 100.0), "clics": _clics, "travaux": _travaux,
				"acte": _nuit.get("acte") if is_instance_valid(_nuit) else -1, "echec": _echec, "dashs": _dashs, "fouilles": _fouilles,
				"mangees": _vivres.mangees if _vivres != null else 0, "bues": _vivres.bues if _vivres != null else 0, "gestes": _mains.gestes.duplicate() if _mains != null else {}}
			_noter("nuit %s en %d s : %d abattus, %d coups reçus, vie au plus bas %d %%, %d clics, %d travaux%s" % [
				"tenue" if bilan["finie"] else ("PAS tenue, héros mort" if bilan["mort"] else "PAS finie"), bilan["duree_s"],
				_abattus, _coups, bilan["vie_au_plus_bas"], _clics, _travaux, (" ; " + _echec) if _echec != "" else ""])
		"roland":
			bilan = {"etape": _cle, "finie": _etape_passee(_cle), "mort": not _vivant(), "duree_s": roundi(_temps - _depart),
				"pierre_vue": _pierre != null}
			_noter("nom de Roland %s en %.0f s (%s)" % ["gravé" if bilan["finie"] else "PAS gravé", _temps - _depart,
				"pierre en vue" if _pierre != null else "aucune pierre trouvée"])
		_:
			bilan = {"etape": _cle, "finie": _etape_passee(_cle), "mort": not _vivant(), "echec": _echec}


func _cle_de(pilote: SceneTree) -> String:
	var histoire: Node = pilote.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


# --- La route de la gorge ----------------------------------------------------------------

func _route(cle: String, etape: Dictionary) -> String:
	var lieu: Array = etape.get("lieu", [-75, 0, -203])
	var but := Vector3(float(lieu[0]), float(lieu[1]), float(lieu[2]))
	var carte_avant := _arbre.current_scene
	var horloge := [_temps]
	var arreter := func() -> bool: return _etape_passee(cle) or _arbre.current_scene != carte_avant
	var dit: String = await _mains.marcher(but, 6.0, ROUTE_MAX_S, arreter, horloge)
	_avancer_l_horloge(float(horloge[0]) - _temps)
	if dit != "" and not _etape_passee(cle) and _arbre.current_scene == carte_avant:
		return "PILOTE : vers la porte de guerre, " + dit
	var depart := _temps
	while not _etape_passee(cle) and _temps - depart < CARTE_MAX_S:
		await _image()
	_noter("route : %s en %.0f s d'attente à la porte" % ["carte changée" if _arbre.current_scene != carte_avant else "même carte", _temps - depart])
	if not _etape_passee(cle):
		return "JEU : à la porte de guerre, rien ne part vers la gorge en %.0f s" % CARTE_MAX_S
	return "à pied jusqu'à la porte de guerre, puis la gorge"


# --- La nuit -----------------------------------------------------------------------------

func _trouver_la_nuit() -> String:
	var depart := _temps
	while _nuit == null and _temps - depart < 30.0:
		_nuit = _noeud_au_script("grand_siege/nuit.gd")
		for i in 30:
			await _image()
	if _nuit == null:
		return "JEU : pas de nuit (grand_siege/nuit.gd) sur la carte %s" % (_arbre.current_scene.name if _arbre.current_scene != null else "?")
	_trouver_le_heros()
	_depart = _temps
	var stats: Node = _heros.get_node("StatsVitales")
	_noter("nuit : héros %d / %d, arme « %s », barre : %s" % [stats.pv_courants, stats.pv_max, _arme(), _barre()])
	return ""


func _une_image_de_nuit() -> bool:
	if not _vivant() or not is_instance_valid(_nuit) or _temps - _depart > NUIT_MAX_S:
		return false
	var stats: Node = _heros.get_node("StatsVitales")
	if stats.pv_courants < _vie_avant:
		_coups += 1
	_vie_avant = stats.pv_courants
	_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
	_compter_les_morts()
	_cerveau()
	if _temps - _derniere_ligne >= 20.0:
		_derniere_ligne = _temps
		_noter("nuit %.0f s : acte %s, idée « %s », vie %d %%, %d ennemis vivants, %d abattus, %d clics, %d travaux" % [_temps - _depart,
			_nuit.get("acte"), _idee, roundi(100.0 * stats.pv_courants / maxf(stats.pv_max, 1.0)), _vivants().size(), _abattus, _clics, _travaux])
	return true


func _cerveau() -> void:
	# Au calme (personne à 18 m) : manger, à table jusqu'à la vie pleine ou une menace.
	var calme := _menaces(18.0).is_empty()
	# Pendant l'assaut, seulement si plus personne n'est debout et qu'aucune échelle n'est là.
	var rien_ne_vient: bool = _vivants().is_empty() and _nuit.postes.all(func(p: Node3D) -> bool: return p.echelle == p.Echelle.ABSENTE)
	if _vivres.image(not calme) or calme and (_nuit.attente() or rien_ne_vient or _bas_en_vie()) \
			and _vivres.manger_si_il_faut(false, 0.95 if _nuit.attente() else (0.85 if rien_ne_vient else 0.5)):
		return
	_vivres.boire_si_il_faut()
	# La herse qui tombe seule (« repli ») : le mur tremble, il court à la cour haute avant tout le reste.
	# Sur une version où elle se lâche à la main, il n'y a pas de « repli » et rien ne change.
	var suite: Variant = _nuit.get("suite")
	var repli: Variant = suite.get("repli") if suite != null else null
	if repli != null and repli.get("annonce") == true and _heros.global_position.z <= COUR_HAUTE_Z + 1.0:
		_penser("repli dans la cour haute")
		_marcher(COUR_HAUTE)
		return
	var effort: Variant = _nuit.get("effort")
	var travaille: bool = effort != null and effort.has_method("occupe") and effort.occupe()
	var menaces := _menaces(TROP_PRES)
	var seigneur: Variant = _nuit.suite.get("seigneur") if _nuit.get("suite") != null else null
	var devant_lui: bool = is_instance_valid(seigneur) and seigneur is Node3D and seigneur.has_method("est_vivant") and seigneur.est_vivant() \
		and seigneur.global_position.distance_to(_heros.global_position) < LOIN_DU_SEIGNEUR
	if devant_lui and not seigneur in menaces:
		menaces.append(seigneur)
	if travaille and menaces.is_empty():
		_penser("travail")
		return  # il ne bouge pas : bouger défait le travail
	# Un coup annoncé au sol sous lui, ou quelqu'un trop près : il s'écarte en tirant.
	var zones: Array = _mains.coups_annonces(_heros.global_position, 15.0)
	if zones.any(func(z: Array) -> bool: return z[1].call(_heros.global_position)) or not menaces.is_empty():
		# Dos au mur, le coup arrive : le bouclier. Il est mort dans un angle de la cour haute, huit
		# secondes sans avancer, sous quatre coups dorés jamais parés (047224).
		if zones.any(func(z: Array) -> bool: return float(z[2]) < 0.3 and z[1].call(_heros.global_position)):
			_mains.lancer("blocage")
		if _heros.global_position.distance_to(_accule_ici) > 0.6:
			_accule_ici = _heros.global_position
			_accule_a = _temps
		if _temps - _accule_a > 0.8 and _temps - _ecart_a > 0.3:
			# Aucun pas possible de ce côté : il sort de l'angle, vers le milieu de la cour, d'un dash.
			_accule_a = _temps
			_ecart_a = _temps + 0.7
			_ecart = COUR_HAUTE if _heros.global_position.z > COUR_HAUTE_Z else ATTENDRE
			_mains.tourner_vers(_ecart)
			_mains.sauter()
		if _temps < _ecart_a and _ecart != null and _mains.tourner_vers(_ecart):
			_mains.lancer("dash")
		if _ecart == null or _temps - _ecart_a > 0.5:
			_ecart = _mains.sortie(zones, menaces, _heros.global_position, 10.0 if devant_lui else 5.0)
			_ecart_a = _temps
		if _ecart != null:
			_penser("s'écarter")
			_mains.aller_vers(_ecart)
			# Une charge qui va partir sous lui : il se tourne vers la sortie et y va au dash.
			if zones.any(func(z: Array) -> bool: return str(z[0]).ends_with("charge") and float(z[2]) < 0.6 and z[1].call(_heros.global_position)):
				var vers: Vector3 = (_ecart - _heros.global_position) * Vector3(1, 0, 1)
				_mains.tourner_vers(_ecart)
				if vers.length() > 0.5 and vers.normalized().dot(_mains.devant()) > 0.6 and _mains.lancer("dash"):
					_dashs += 1
					_noter("charge sous lui : dash vers %s" % _ecart.snappedf(0.1))
				return
		_tirer(_plus_proche(menaces) if not menaces.is_empty() else _plus_proche(_menaces(PORTEE_TIR)))
		return
	_ecart = null
	# Personne à 10 m, un corps à 12 m : il le fouille (des potions, des pièces).
	if _fouiller_si_pres():
		return
	# Ceux qui sont dans la place, à portée de tir et en vue : il tire, sans bouger.
	var en_vue := _menaces(PORTEE_TIR).filter(func(e: Node3D) -> bool: return _en_vue(e))
	# Un poste pris ou le mur tombé, c'est la porte de la grande salle qu'ils enfoncent, et la nuit
	# est perdue : ceux de la cour haute d'abord, même s'il ne les voit pas ; il va jusqu'à eux.
	var a_la_porte := _vivants().filter(func(e: Node3D) -> bool: return e.global_position.z > COUR_HAUTE_Z)
	if not a_la_porte.is_empty():
		var lui: Node3D = _plus_proche(a_la_porte)
		if not lui in en_vue or _heros.global_position.distance_to(lui.global_position) > PORTEE_TIR or _mains.tire_pour_rien(lui) > 3.0:
			_penser("vers la porte de la grande salle")
			_marcher(lui.global_position)
			return
		en_vue = [lui]
	if not en_vue.is_empty() and not _nuit.attente():
		var lui: Node3D = _plus_proche(en_vue)
		if _mains.tire_pour_rien(lui) > 3.0 or _mains.sans_viser(lui) > 3.0:
			_penser("tir sans effet : au plus près")
			_marcher(lui.global_position)
			_mains.cibler(lui, 1.0)
			return
		_penser("tirer")
		if _menaces(10.0).is_empty() and _mains.vise(lui) and _mains.incanter("boule_de_feu"):
			_mains.tourner_vers(lui.global_position)
			return
		_tirer(lui)
		return
	_faire(_choisir())


# Ce qui presse le plus : [nom, objet à cliquer ou null, point où aller].
func _choisir() -> Array:
	var prep: Variant = _nuit.get("preparatifs")
	if _nuit.attente():
		if prep != null:
			for nom: String in PREPARATIFS:
				if not prep.fait(nom) and float(_bloquees.get(nom, -1.0)) < _temps:
					var zone := _zone_du_preparatif(nom)
					if zone != null:
						return [nom, zone, zone.global_position]
		return ["attendre", null, ATTENDRE]
	var suite: Variant = _nuit.get("suite")
	var mine: bool = int(_nuit.get("acte")) >= int(_nuit.Acte.MINE)
	if mine:
		if suite != null and suite.get("mur_tombe") and suite.get("herse") != null \
				and suite.herse.has_method("_treuil") and suite.herse.peut_tomber():
			var treuil := _zone_de(suite.herse)
			if treuil != null:
				return ["la herse", treuil, treuil.global_position]
		return ["cour haute", null, COUR_HAUTE]
	var loin := _menaces(60.0)
	if not loin.is_empty():
		var e: Node3D = _plus_proche(loin)
		return ["au-devant", null, e.global_position]
	for homme: Node3D in (_nuit.get("defenseurs") if _nuit.get("defenseurs") is Array else []):
		if is_instance_valid(homme) and homme.has_method("_peut_se_relever") and homme._peut_se_relever():
			var zone := _zone_de(homme)
			if zone != null:
				return ["relever", zone, zone.global_position]
	var belier: Variant = _nuit.get("belier")
	if belier != null and belier.frappe() and prep != null and prep.pierres() > 0:
		var zone := _zone_de(prep)
		if zone != null:
			return ["les pierres", zone, zone.global_position]
	for poste: Node3D in _nuit.postes:
		if poste.echelle == poste.Echelle.POSEE:
			var zone := _zone_de(poste) if poste.renversable() else null
			return ["échelle %d" % poste.rang, zone, poste.global_position + Vector3(0, 0.05, 0.2)]
	for poste: Node3D in _nuit.postes:
		if poste.est_pris:
			var feu := _zone_de(poste.get_node_or_null("Brasero"))
			if feu != null:
				return ["feu %d" % poste.rang, feu, feu.global_position]
	if belier != null and belier.frappe() and _nuit.porte.etais < 2:
		var zone := _zone_de(_nuit.porte)
		if zone != null:
			return ["étayer", zone, zone.global_position]
	for poste: Node3D in _nuit.postes:
		if poste.echelle != poste.Echelle.ABSENTE:
			return ["échelle %d" % poste.rang, null, poste.global_position + Vector3(0, 0.05, 0.2)]
	return ["attendre", null, ATTENDRE]


func _faire(idee: Array) -> void:
	_penser(str(idee[0]))
	var zone: Node3D = idee[1]
	var ou: Vector3 = idee[2]
	if zone != null:
		var portee: float = float(zone.get("portee")) if zone.get("portee") != null else 3.0
		if _heros.global_position.distance_to(zone.global_position) > portee - 0.6:
			_marcher(_au_plus_pres(zone.global_position))
			return
		# À portée : tourné vers elle, un clic droit dessus.
		if _mains.tourner_vers(zone.global_position) and _temps - _clic_a > CLIC_S:
			_clic_a = _temps
			if _mains.clic_droit_sur(zone.global_position + Vector3.UP * 1.0):
				_clics += 1
				_noter("clic droit : %s (%s), à %.1f m" % [idee[0], zone.get_parent().name if zone.get_parent() != null else "?",
					_heros.global_position.distance_to(zone.global_position)])
				_travaux += 1
		return
	if _heros.global_position.distance_to(ou) > 1.5:
		_marcher(ou)


# Un pas vers [param ou], par la carte des chemins ; un saut s'il n'avance plus.
func _marcher(ou: Vector3) -> void:
	var pas: Vector3 = _mains.prochain_pas(ou)
	_mains.tourner_vers(pas)
	_mains.aller_vers(pas)
	if _temps - _coince_t > 1.5:
		if _heros.global_position.distance_to(_coince_ici) < 0.6:
			_sauts += 1
			_mains.sauter()
			_mains.suivre_de_pres()
			# Six sauts sans avancer pour la même idée : il la laisse 90 s, et fait autre chose.
			_coince_pour[_idee] = int(_coince_pour.get(_idee, 0)) + 1
			if int(_coince_pour[_idee]) >= 6:
				_bloquees[_idee] = _temps + 90.0
				_coince_pour[_idee] = 0
				_noter("« %s » laissée 90 s : bloqué en %s vers %s" % [_idee, _heros.global_position.snappedf(0.1), ou.snappedf(0.1)])
			if _sauts <= 3 or _sauts % 20 == 0:
				_noter("bloqué en %s vers %s (%d fois) : un saut" % [_heros.global_position.snappedf(0.1), ou.snappedf(0.1), _sauts])
		_coince_ici = _heros.global_position
		_coince_t = _temps


func _tirer(cible: Node3D) -> void:
	if cible == null:
		return
	_mains.cibler(cible, 1.0)
	_mains.tourner_vers(cible.global_position)
	if not _mains.vise(cible):
		return
	_mains.lancer("pluie_fleches_elfe")
	_mains.lancer("coup_puissant")
	_mains.lancer("fleche_explosive")
	_mains.lancer("tir_en_eventail")
	_mains.lancer("coup_rapide")


# Personne à 10 m, un corps encore garni à 12 m : il y va et tape F (trois fois au plus).
func _fouiller_si_pres() -> bool:
	if not _menaces(10.0).is_empty():
		return false
	var corps: Array = _vivres.corps_a_fouiller(_heros.global_position, 12.0).filter(func(c: Node3D) -> bool:
		return int(_fouilles_de.get(c, 0)) < 3 and absf(c.global_position.y - _heros.global_position.y) < 1.5)
	if corps.is_empty():
		return false
	var c: Node3D = corps[0]
	_penser("fouiller")
	var bord: float = c.distance_bord(_heros.global_position) if c.has_method("distance_bord") \
		else Vector2(c.global_position.x - _heros.global_position.x, c.global_position.z - _heros.global_position.z).length()
	if bord > 4.5:
		_marcher(c.global_position)
	elif _temps - _fouille_a > 1.0:
		_fouille_a = _temps
		_fouilles += 1
		_fouilles_de[c] = int(_fouilles_de.get(c, 0)) + 1
		_mains.taper("fouiller")
	return true


func _bas_en_vie() -> bool:
	var stats: Node = _heros.get_node("StatsVitales")
	return stats.pv_courants < stats.pv_max * 0.5


func _penser(idee: String) -> void:
	if idee != _idee:
		_idee = idee
		_noter("idée : %s" % idee)


# --- Ce qu'il voit -----------------------------------------------------------------------

func _vivants() -> Array:
	if not is_instance_valid(_nuit) or not _nuit.has_method("vivants"):
		return []
	return _nuit.vivants().filter(func(e: Node3D) -> bool: return is_instance_valid(e) and e.is_physics_processing())


func _menaces(rayon: float) -> Array:
	return _vivants().filter(func(e: Node3D) -> bool: return e.global_position.distance_to(_heros.global_position) < rayon)


func _plus_proche(liste: Array) -> Node3D:
	var meilleur: Node3D = null
	for e: Node3D in liste:
		if meilleur == null or e.global_position.distance_to(_heros.global_position) < meilleur.global_position.distance_to(_heros.global_position):
			meilleur = e
	return meilleur


# Rien entre lui et l'ennemi (un mur, un sol) : un tir passerait.
func _en_vue(e: Node3D) -> bool:
	var espace := _heros.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(_heros.global_position + Vector3.UP * 1.4, e.global_position + Vector3.UP * 1.0)
	rayon.exclude = [_heros.get_rid()]
	var choc := espace.intersect_ray(rayon)
	return choc.is_empty() or choc["collider"] == e or choc["collider"] is CharacterBody3D


func _compter_les_morts() -> void:
	for e in _vus.keys():
		if not is_instance_valid(e) or not e.est_vivant():
			_abattus += 1
			_vus.erase(e)
	for e in _menaces(PORTEE_TIR):
		_vus[e] = true


# La zone à cliquer d'un préparatif (preparatifs.gd, méta « preparatif »), s'il y a à faire.
func _zone_du_preparatif(nom: String) -> Node3D:
	for zone in _nuit.find_children("ZoneACliquer", "", true, false):
		if zone.get_meta("preparatif", "") == nom and zone.has_method("invite") and str(zone.texte.call()) != "":
			return zone
	return null


# La première zone à cliquer sous [param objet] qui a quelque chose à faire maintenant.
func _zone_de(objet: Variant) -> Node3D:
	if objet == null or not is_instance_valid(objet):
		return null
	for zone in (objet as Node).find_children("ZoneACliquer", "", true, false):
		if zone.has_method("invite") and str(zone.texte.call()) != "":
			return zone
	return null


func _au_plus_pres(point: Vector3) -> Vector3:
	var carte: Node = Navigation.pour(_heros)
	return carte.au_plus_pres(point) if carte != null and carte.est_prete() else point


# --- L'aube : le nom de Roland -----------------------------------------------------------

func _une_image_de_pierre() -> void:
	if (_pierre == null or not is_instance_valid(_pierre)) and _temps - _cherche_a > 0.5:
		_cherche_a = _temps
		var script := _noeud_au_script("histoire_acte2b/graver.gd")
		_pierre = script.get("_pierre") if script != null else null
		if _pierre != null:
			_noter("la pierre est en %s, à %.1f m" % [_pierre.global_position.snappedf(0.1), _heros.global_position.distance_to(_pierre.global_position)])
	if _pierre == null:
		return
	# Elle se pose à la hauteur du héros, quatre mètres devant : sur l'escalier de la cour haute, elle
	# reste en l'air. Dessous, il est trop loin d'elle (2,5 m, hauteur comprise) ; il s'arrête donc dès
	# qu'il est à portée, et s'il l'a dépassée il remonte d'où il vient (047000, quatre minutes dessous).
	var loin: float = _heros.global_position.distance_to(_pierre.global_position)
	if loin <= PIERRE_M:
		_pierre_pres_a = _temps
		return
	if _depart_pierre == Vector3.INF:
		_depart_pierre = _heros.global_position
		_pierre_pres_a = _temps
	if _temps - _pierre_pres_a > 6.0:
		_remonte = true
		_pierre_pres_a = _temps
	if _remonte:
		if _heros.global_position.distance_to(_depart_pierre) > 1.2 and _temps - _pierre_pres_a < 6.0:
			_marcher(_depart_pierre)
			return
		_remonte = false
		_pierre_pres_a = _temps
	_marcher(_pierre.global_position)


# --- Outils ------------------------------------------------------------------------------

func _trouver_le_heros() -> bool:
	var heros := _arbre.get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null:
		return false
	if heros != _heros:
		_heros = heros
		if _mains != null:
			_mains.lacher_tout()
		_mains = Mains.new(_arbre, _heros)
		_mains.noter = noter
		_vivres = Vivres.new(_mains, _arbre, _heros)
		_vivres.noter = noter
	return true


func _image() -> void:
	await _mains.image_suivante()
	_temps += 1.0 / 60.0
	if not is_instance_valid(_heros) or not _heros.is_inside_tree():
		_trouver_le_heros()


func _noeud_au_script(fin: String) -> Node:
	for n: Node in _arbre.root.find_children("*", "", true, false):
		var script: Script = n.get_script()
		if script != null and script.resource_path.ends_with(fin) and n.is_inside_tree():
			return n
	return null


func _vivant() -> bool:
	if not is_instance_valid(_heros) or not _heros.is_inside_tree():
		return _trouver_le_heros() and _heros.get_node("CombatJoueur").est_vivant()
	var combat := _heros.get_node_or_null("CombatJoueur")
	return combat != null and combat.est_vivant()


func _etape_passee(cle: String) -> bool:
	var histoire := _arbre.root.get_node_or_null("Histoire")
	if histoire == null or histoire.get("deroulement") == null:
		return false
	return histoire.deroulement.cle_de_l_etape() != cle


func _arme() -> String:
	return str(_arbre.root.get_node("Joueur").personnage.equipement.obtenir("arme"))


func _barre() -> String:
	var ids: PackedStringArray = []
	for id in ["coup_puissant", "coup_rapide", "blocage", "dash"]:
		ids.append("%s→%s" % [id, str(_mains.case_de(id) + 1) if _mains.case_de(id) >= 0 else "absent"])
	return ", ".join(ids)


func _avancer_l_horloge(secondes: float) -> void:
	_temps += secondes


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q11 : " + texte)
	else:
		print("q11 : " + texte)
