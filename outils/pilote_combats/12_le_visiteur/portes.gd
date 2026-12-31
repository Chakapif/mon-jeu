extends RefCounted
## =============================================================================
## portes.gd — Quête 12 : passer une porte de la cour, battre qui garde l'autre côté, revenir
## =============================================================================
## Pour 12_le_visiteur.gd, étapes « arene », « sabres » et « labyrinthe ». Au clavier et à la
## souris (16_les_cinq_prisonniers/mains.gd) ; il lit le jeu, il n'écrit rien.
##   var portes := Portes.new(mains, etape)
##   portes.jouer(delta)   à chaque image ; faux : il ne sait plus quoi faire (« echec »)
## Sur la carte : à pied jusque devant la porte du monde de l'étape, puis dedans. Là-bas : à pied
## jusqu'au combat, le duel (Benkei, Talos), puis le portail du retour. Les gardes du lieu
## (les morts des rives, defense.gd) se battent avant le duel, pas pendant.
## Les duels viennent de pilote_benkei.gd et pilote_talos.gd (les pilotes des tests, qui écrivent
## le cap et lancent par le code), pour une arme de tir : de loin contre l'un, dessous l'autre.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Mains10 := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Defense := preload("res://outils/pilote_combats/defense.gd")
const Chemin := preload("res://outils/pilote_combats/chemin.gd")
const Livre := preload("res://outils/pilote_combats/12_le_visiteur/livre.gd")
const Garlon := preload("res://outils/pilote_combats/12_le_visiteur/garlon.gd")
const ALOeil := preload("res://outils/pilote_combats/12_le_visiteur/a_l_oeil.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const TIRS := ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant", "lancer_poignards"]
const REACTION := 0.3
const DE_LOIN_M := 8.0        # les coups de Benkei portent à quatre mètres, sauf la hache et la saisie
const BORD_M := 1.9           # les rambardes du pont
const BOUT_M := 13.5
const SANS_PORTE_S := 25.0
const PORTE_Z := 54.0         # la porte au fil au sud, celle de la mer au nord (test_monde_labyrinthe.gd)
const PARVIS_Z := -60.0

var echec := ""
var _garlon = null
var _livre = null
var _tombe_vide_s := 0.0
var _ici_vaincu := ""        # le monde où il vient de gagner
var _egare := ""             # le monde où une autre porte l'a mené
var _dedans := false
var _combattu := false       # depuis qu'il est entré
var _vains := 0
const VAINS_MAX := 3
var _garlon_tombe := false
var _duel_a := 0.0
var a_l_oeil := false     # sans lire le plan du labyrinthe (a_l_oeil.gd)
var _oeil = null
var _oeil_dit := false

var _mains: Mains
var _joueur: CharacterBody3D
var _combat: Node
var _monde_voulu := ""
var _a_vaincre := false
var _temps := 0.0
var _sans_porte := 0.0
var _portes: Node = null
var _duel: Node3D
var _zone: Array = []
var _attaque := ""
var _vue := 0.0
var _clic_a := -10.0
var _coince_ici := Vector3.INF
var _coince_s := 0.0
var _coince := 0
var _dit := ""
var _bas := 1.0
var _dans_la_porte := 0.0
var _ressort := 0.0
var _defense: Defense
var _vivres


func _init(mains: Mains, etape: Dictionary) -> void:
	_mains = mains
	_monde_voulu = str(etape.get("monde", ""))
	_a_vaincre = etape.has("vaincu")


func vie_au_plus_bas() -> int:
	return roundi(_bas * 100.0)


## Pour qui marche dans la cour avec d'autres mains (parler.gd, tenir.gd) : le même pas, à côté des
## portes ouvertes au lieu de dedans.
func a_cote_des_portes(joueur: CharacterBody3D, pas: Vector3) -> Vector3:
	if not is_instance_valid(_portes) or _portes.is_queued_for_deletion():
		_portes = joueur.get_tree().root.find_child("PortailsDeMorvan", true, false)
	return _contourner(joueur.global_position, pas)


func lacher() -> void:
	if _defense != null:
		_defense.lacher(_mains)


func jouer(delta: float) -> bool:
	_joueur = _mains.joueur()
	_combat = _joueur.get_node("CombatJoueur")
	_temps += delta
	_mains.tic(delta)
	var p = _mains.pilote._personnage()
	_bas = minf(_bas, float(p.obtenir_pv()) / maxf(p.obtenir_pv_max(), 1.0))
	var passage: Node = PassageMonde.de(_joueur)
	if passage == null:
		echec = "pas de passage entre les mondes sur cette carte"
		return false
	if _defense == null:
		var mains := Mains10.new(_joueur.get_tree(), _joueur)
		mains.noter = _mains.noter
		var vivres := Vivres.new(mains, _joueur.get_tree(), _joueur)
		vivres.noter = _mains.noter
		_defense = Defense.new(mains, vivres, _joueur.get_tree(), _joueur)
		_vivres = Vivres.new(_mains, _joueur.get_tree(), _joueur)
		_vivres.noter = _mains.noter
	if echec != "":
		return false
	if passage.ailleurs() and is_instance_valid(passage.monde) and passage.monde.has_method("dans_la_lumiere"):
		if _dans_la_tombe(passage.monde, delta):
			return true
	elif not _en_duel(passage) and _defense.jouer_a_la_place_de(_mains, delta):
		return true
	if not passage.ailleurs():
		if _dedans:
			_dedans = false
			_egare = ""
			if _a_vaincre and not _combattu:
				_vains += 1
				if _vains >= VAINS_MAX:
					echec = "%d allers et retours vers « %s » sans combat" % [_vains, _monde_voulu]
					return false
			_combattu = false
		return _vers_la_porte(delta)
	_dedans = true
	var monde: Node3D = passage.monde
	# Entré par une autre porte que la sienne : il ressort si elle le laisse, sinon il gagne d'abord. Ce
	# duel-là ne vaut pas pour le sien (048224 : Garlon battu, et Benkei plus jamais combattu, 118 fois).
	var ailleurs_que_voulu: bool = _monde_voulu != "" and passage.nom != _monde_voulu
	var retenu: bool = monde.get("combat") != null and monde.has_method("retour_permis") and not monde.retour_permis()
	if ailleurs_que_voulu and passage.nom != _egare:
		_egare = passage.nom
		_mains.noter("q12 : pris par la porte de « %s », il allait à « %s » : %s" % [passage.nom, _monde_voulu, "il doit gagner pour sortir" if retenu else "il ressort"])
	if retenu if ailleurs_que_voulu else (_a_vaincre and not _gagne()):
		_duel = monde.get("combat") as Node3D
		_combattu = true
		if _duel == null:
			echec = "personne à battre dans « %s »" % passage.nom
			return false
		if _en_duel(passage):
			if _vivres.image(true):
				_mains.arreter()  # une demi-seconde, le sac ouvert : une potion
				return true
			_vivres.boire_si_il_faut()
		if monde.get("sapins") != null:
			_contre_garlon(monde, delta)
		elif _duel.get("armes") != null:
			_contre_benkei(monde, delta)
		else:
			_contre_talos(monde, delta)
		return true
	_dire("il repart par le portail du retour")
	var portail: Node3D = passage.portail
	if portail == null or not is_instance_valid(portail):
		_mains.arreter()
		return true
	_traverser(portail, delta)
	return true


# Benkei réveillé, Talos en marche : leurs gardes ne bougent plus, il n'y a plus qu'eux.
func _en_duel(passage: Node) -> bool:
	if not passage.ailleurs() or not is_instance_valid(passage.monde):
		return false
	if passage.nom == _monde_voulu and (not _a_vaincre or _gagne()) or passage.nom != _monde_voulu and passage.monde.retour_permis():
		return false
	var duel := passage.monde.get("combat") as Node3D
	if duel == null:
		return false
	return duel.etat != (duel.Etat.STATUE if duel.get("armes") != null else duel.Etat.ATTEND)


func _gagne() -> bool:
	if _ici_vaincu != "" and _ici_vaincu == _monde_voulu:
		return true
	var histoire: Object = _mains.pilote._histoire
	return is_instance_valid(histoire) and histoire.deroulement.memoire().sait("fait:vaincu_" + _monde_voulu)


func _vers_la_porte(delta: float) -> bool:
	if not is_instance_valid(_portes) or _portes.is_queued_for_deletion():
		_portes = _joueur.get_tree().root.find_child("PortailsDeMorvan", true, false)
	var portes: Node = _portes
	for porte: Dictionary in (portes.portails if portes != null else []):
		if str(porte["fiche"].get("monde", "")) == _monde_voulu and bool(porte["ouvert"]) and is_instance_valid(porte["noeud"]):
			_sans_porte = 0.0
			_dire("il marche vers la porte de « %s »" % _monde_voulu)
			_traverser(porte["noeud"], delta)
			return true
	_mains.arreter()
	_sans_porte += delta
	if _sans_porte > SANS_PORTE_S:
		echec = "aucune porte ouverte vers « %s »" % _monde_voulu
		return false
	return true


# Devant d'abord (l'axe de la porte), puis tout droit au milieu.
func _traverser(porte: Node3D, delta: float) -> void:
	var ici := porte.to_local(_joueur.global_position)
	# Au milieu depuis trop longtemps (revenu dedans) : il en ressort, puis reprend de face.
	_dans_la_porte = _dans_la_porte + delta if absf(ici.z) < 1.0 and absf(ici.x) < 1.6 else 0.0
	if _dans_la_porte > 2.0:
		_ressort = 0.8
	if _ressort > 0.0:
		_ressort -= delta
		var dehors := porte.global_basis.z * Vector3(1, 0, 1)
		_mains.tourner_vers(_joueur.global_position + dehors * 3.0)
		_mains.courir(dehors)
		return
	var cote := 1.0 if ici.z >= 0.0 else -1.0
	if absf(ici.x) > 0.6 or absf(ici.z) > 4.5:
		_marcher(porte.to_global(Vector3(0.0, 0.0, 3.0 * cote)), 0.5, delta)
		return
	var vers := (porte.global_position - _joueur.global_position) * Vector3(1, 0, 1)
	if vers.length() < 0.3:
		vers = -porte.global_basis.z * cote
	_mains.tourner_vers(_joueur.global_position + vers * 3.0)
	_mains.courir(vers)
	_debloquer(vers, delta)


# Par les chemins de la carte où il est. Vrai une fois arrivé.
func _marcher(but: Vector3, pres: float, delta: float) -> bool:
	var ici := _joueur.global_position
	if Vector2(but.x - ici.x, but.z - ici.z).length() <= pres:
		_mains.arreter()
		return true
	var pas := but
	var passage: Node = PassageMonde.de(_joueur)
	var carte: Node = passage.monde.get("navigation") as Node if passage != null and passage.ailleurs() else Navigation.pour(_joueur)
	if carte != null and carte.est_prete():
		var route: Array = Array(carte.chemin(ici, but))
		# La carte des chemins d'un autre monde (celle qu'il a quittée) mène ailleurs : tout droit.
		if route.is_empty() or (route[-1] as Vector3).distance_to(but) > 4.0 or (route[0] as Vector3).distance_to(ici) > 4.0:
			route = []
		for point: Vector3 in route:
			if Vector2(point.x - ici.x, point.z - ici.z).length() > 0.9:
				pas = point
				break
	pas = _contourner(ici, pas)
	var vers := Vector3(pas.x - ici.x, 0.0, pas.z - ici.z)
	_mains.tourner_vers(pas)
	_mains.courir(vers)
	_debloquer(vers, delta)
	return false


# Une autre porte ouverte sur le chemin l'emporterait : il passe à côté.
func _contourner(ici: Vector3, pas: Vector3) -> Vector3:
	if not is_instance_valid(_portes) or _portes.is_queued_for_deletion():
		return pas
	for porte: Dictionary in _portes.portails:
		var noeud: Variant = porte["noeud"]
		if not is_instance_valid(noeud) or not (noeud as Node3D).is_inside_tree() \
				or str(porte["fiche"].get("monde", "")) == _monde_voulu:
			continue
		@warning_ignore("integer_division")
		var devie := Chemin.a_cote(noeud, ici, pas, (_coince / 2) % 2 == 1)
		if devie != Vector3.INF:
			return devie
	return pas


func _debloquer(vers: Vector3, delta: float) -> void:
	var ici := _joueur.global_position
	if _coince_ici == Vector3.INF or ici.distance_to(_coince_ici) > 0.4:
		_coince_ici = ici
		_coince_s = 0.0
		return
	_coince_s += delta
	if _coince_s < 1.0:
		return
	if _coince_s < 1.5:
		_mains.courir(vers.cross(Vector3.UP) * (1.0 if _coince % 2 == 0 else -1.0))
		return
	_coince_s = 0.0
	_coince += 1
	_mains.sauter()


# --- Ce que les deux duels ont en commun ------------------------------------------------------

func _plan(monde: Node3D, point: Vector3) -> Vector2:
	var p := monde.to_local(point)
	return Vector2(p.x, p.z)


func _aller(monde: Node3D, but: Vector2) -> void:
	var la := monde.to_global(Vector3(but.x, monde.to_local(_joueur.global_position).y, but.y))
	_mains.courir(la - _joueur.global_position)


# Tourné vers où il fuit, pour y dasher dès qu'il est dans l'axe.
func _filer(monde: Node3D, but: Vector2, dash := true) -> void:
	var la := monde.to_global(Vector3(but.x, monde.to_local(_joueur.global_position).y, but.y))
	var vers := (la - _joueur.global_position) * Vector3(1, 0, 1)
	if vers.length() < 0.15:
		_mains.arreter()
		return
	_mains.tourner_vers(la)
	_mains.courir(vers)
	if dash and vers.length() > 2.4 and vers.angle_to(_joueur.devant() * Vector3(1, 0, 1)) < 0.35:
		_mains.lancer("dash")


func _tirer(cible: Node3D, temps := 0.0) -> void:
	_mains.tourner_vers(cible.global_position)
	if cible.get("touchable") == false:
		return
	if _mains.cible_actuelle() != cible:
		if _temps - _clic_a > 0.4:
			_clic_a = _temps
			_mains.designer(cible)
		return
	if _combat.en_action() or _combat.incante() or _combat.bouclier_leve():
		return
	if temps > 1.7 and not _mains.en_mouvement() and _mains.lancer("boule_de_feu"):
		return
	for sort: String in TIRS:
		if _mains.lancer(sort):
			return


func _nouvelle_attaque(nom: String) -> bool:
	if nom != _attaque:
		_attaque = nom
		_vue = _temps
	return _temps - _vue >= REACTION


# --- Benkei ------------------------------------------------------------------------------------

func _contre_benkei(monde: Node3D, delta: float) -> void:
	var ici := _plan(monde, _joueur.global_position)
	if _duel.etat == _duel.Etat.STATUE:
		_dire("il monte sur le pont, vers la statue")
		# Par le bout du pont, dans son axe : tout droit, il passerait dessous, dans la rivière.
		if (absf(ici.y) > 1.6 or monde.to_local(_joueur.global_position).y < -0.8) or absf(ici.x) > 19.5:
			_marcher(monde.to_global(Vector3(18.5 * (1.0 if ici.x >= 0.0 else -1.0), 0.0, 0.0)), 0.8, delta)
			return
		var vers := (_duel.global_position - _joueur.global_position) * Vector3(1, 0, 1)
		_mains.tourner_vers(_duel.global_position)
		_mains.courir(vers)  # il se réveille quand on approche
		_debloquer(vers, delta)
		return
	_dire("le duel sur le pont")
	if _duel._forme != _zone:  # chaque coup d'une série se lit à part
		_zone = _duel._forme.duplicate()
		_vue = _temps
	var lui: Vector2 = _duel.ici()
	if _vague_pres(ici) and _joueur.is_on_floor():
		_mains.sauter()
	if _duel.attaque == "or":
		_parer(monde, ici, lui)
		return
	var annonce: bool = _duel.etat in [_duel.Etat.ANNONCE, _duel.Etat.RUEE] or _duel.attaque == "hache"
	if annonce and _duel.attaque != "" and _temps - _vue >= REACTION and _marge(ici) < 0.35:
		_filer(monde, _sortie(ici))
		return
	# Hors de portée de ses bras, tourné vers lui ; dos au bout du pont, il repasse au large.
	var ecart := ici.x - lui.x
	var cote := signf(ecart) if ecart != 0.0 else 1.0
	var libre: float = 8.0 if _duel.vulnerable() else 0.0
	if not _duel.vulnerable() and absf(ecart) < DE_LOIN_M - 1.0 and absf(ici.x) < BOUT_M - 1.0:
		_aller(monde, Vector2(ici.x + cote * 3.0, ici.y * 0.5))
	elif not _duel.vulnerable() and absf(ecart) < 4.5 and absf(ici.x) >= BOUT_M - 1.0:
		_filer(monde, Vector2(lui.x - cote * 5.0, -signf(lui.y if lui.y != 0.0 else 1.0) * (BORD_M - 0.2)))
		return
	else:
		_mains.arreter()
	_tirer(_duel.cible, libre)


func _parer(monde: Node3D, ici: Vector2, lui: Vector2) -> void:
	var fiche: Dictionary = _duel.reglages["attaques"]["or"]
	var reste: float = float(fiche["annonce_s"]) + float(fiche["elan_s"]) - _duel._temps if _duel.etat == _duel.Etat.ANNONCE else 0.05
	if reste <= 0.45 and not _combat.bouclier_leve() and not _mains.lancer("blocage") and ici.distance_to(lui) < 4.0:
		_filer(monde, ici + (ici - lui).normalized() * 4.0)
		return
	_mains.arreter()
	_tirer(_duel.cible)


func _vague_pres(ici: Vector2) -> bool:
	if not is_instance_valid(_duel._vague) or _duel._vague.is_queued_for_deletion() or not _duel._vague.en_route():
		return false
	return _duel._vague.fronts().any(func(x: float) -> bool: return absf(x - ici.x) < 2.2 and absf(x - ici.x) > 0.2)


# À combien du bord de la zone annoncée, dehors ; négatif dedans.
func _marge(point: Vector2) -> float:
	var marge := INF
	for boucle: PackedVector2Array in _duel._forme:
		if Geometry2D.is_point_in_polygon(point, boucle):
			return -1.0
		for i in boucle.size():
			marge = minf(marge, Geometry2D.get_closest_point_to_segment(point, boucle[i], boucle[(i + 1) % boucle.size()]).distance_to(point))
	return marge


func _sortie(ici: Vector2) -> Vector2:
	var choisie := Vector2.INF
	for x in range(-24, 25):
		for z in range(-4, 5):
			var point := Vector2(ici.x + x * 0.25, z * BORD_M / 4.0)
			if absf(point.x) < BOUT_M + 1.0 and _marge(point) > 0.45 and point.distance_to(ici) < choisie.distance_to(ici):
				choisie = point
	return choisie if choisie != Vector2.INF else ici


# --- La tombe du Livre ----------------------------------------------------------------------------

# Vrai tant qu'il reste un mort debout ; ensuite il repart par le portail, comme des autres mondes.
func _dans_la_tombe(monde: Node3D, delta: float) -> bool:
	if Livre.reste(monde).is_empty():
		_tombe_vide_s += delta  # ils naissent un instant après l'arrivée ; déjà tous abattus, il ressort
		if _livre == null and _tombe_vide_s < 3.0:
			return true
		_garlon_tombe = true  # gagné : même suite que Garlon, il ressort
		_ici_vaincu = _monde_voulu
		return false
	_tombe_vide_s = 0.0
	_dire("les morts du Livre : le rayon entre eux et lui")
	if _livre == null:
		_livre = Livre.new(self)
	if _vivres.image(true):
		_mains.arreter()
		return true
	_vivres.boire_si_il_faut()
	_livre.jouer(monde, delta)
	return true


# --- Garlon --------------------------------------------------------------------------------------

func _contre_garlon(monde: Node3D, delta: float) -> void:
	_dire("le duel de la clairière")
	if _garlon == null:
		_garlon = Garlon.new(self)
		_duel_a = _temps
	if _duel.etat == _duel.Etat.MORT:
		_garlon_tombe = true
		_ici_vaincu = "clairiere"
		_mains.arreter()
		_mains.noter("q12 : Garlon vaincu en %.0f s, vie au plus bas %d %%, coups vus %s, %s" % [_temps - _duel_a, vie_au_plus_bas(), _garlon.esquives, _duel.compte])
		return
	# Dans ce duel, à un point de vie, le jeu recommence tout : ce n'est pas une victoire sans mort.
	if _mains.pilote._personnage().obtenir_pv() <= 1:
		echec = "à bout contre Garlon (%d %% de sa vie), en %.0f s" % [roundi(100.0 * _duel._part_de_vie()), _temps - _duel_a]
	_garlon.jouer(monde, _duel, delta)


# --- Talos ---------------------------------------------------------------------------------------

func _contre_talos(monde: Node3D, delta: float) -> void:
	var ici := _plan(monde, _joueur.global_position)
	if _duel.etat == _duel.Etat.ATTEND:
		_dire("il traverse le labyrinthe jusqu'au parvis")
		if ici.y > PARVIS_Z:
			_traverser_le_labyrinthe(monde, ici, delta)
		else:
			# Le parvis est nu : tout droit vers lui (sa cible : le nœud du combat, lui, est resté au milieu
			# du monde, et ramenait le héros dans les murs, 045776).
			var lui: Vector3 = _duel.cible.global_position
			var vers := (lui - _joueur.global_position) * Vector3(1, 0, 1)
			_mains.tourner_vers(lui)
			_mains.courir(vers)
			_debloquer(vers, delta)
		return
	if _oeil != null and not _oeil_dit:
		_oeil_dit = true
		_mains.noter("q12 : sorti du labyrinthe à l'œil, %.0f s après être entré : %s" % [_temps, _oeil.bilan()])
	_dire("le duel du parvis")
	if _duel.etat == _duel.Etat.MORT:
		_mains.arreter()
		return
	if _nouvelle_attaque(_duel.attaque) and _repondre_a_talos(monde, ici):
		return
	if _duel.vulnerable():
		var talon := _plan(monde, _duel.cible.global_position)
		if ici.distance_to(talon) > 9.0:
			_aller(monde, talon)
		else:
			_mains.arreter()
		_tirer(_duel.cible, 8.0 if _duel.etat == _duel.Etat.GENOU else 0.0)
		return
	var but: Vector2 = _duel.ici()
	if _duel.phase == 1 and ici.distance_to(but) >= 6.0:
		but = _duel._centre + Vector2.from_angle(_duel._ronde + 1.3) * float(_duel.reglages["ronde"]["rayon_m"])
	elif _duel.phase == 2:
		but -= Vector2.from_angle(_duel._cap) * 2.5
	if ici.distance_to(but) > 1.5:
		_aller(monde, but)
	else:
		_mains.arreter()
	_tirer(_duel.cible)


# De case en case, par les passages ouverts en ce moment (murs.gd, trajet : les murs bougent toutes
# les vingt-quatre secondes, il refait sa route à chaque pas). D'abord au milieu de sa case : il ne
# coupe pas le coin d'un pilier. La porte au sud, la sortie au nord, vers la mer.
func _traverser_le_labyrinthe(monde: Node3D, ici: Vector2, delta: float) -> void:
	var murs: Node = monde.get("murs")
	if murs == null:
		_marcher(_duel.global_position, 2.0, delta)
		return
	var case: int = murs.case_de(ici.x, ici.y)
	var but := Vector2(0.0, PORTE_Z) if ici.y > 0.0 else Vector2(0.0, PARVIS_Z - 6.0)
	if case >= 0:
		var sortie: int = murs.case_de(0.0, -PORTE_Z)
		var route: Array = []
		if a_l_oeil:
			if _oeil == null:
				_oeil = ALOeil.new(murs, monde, _joueur)
				_mains.noter("q12 : il ne connaît pas le plan : à l'œil")
			var suivante: int = sortie if case == sortie else _oeil.prochaine(ici, sortie, delta)
			route = [case] if case == sortie else ([case, suivante] if suivante >= 0 else [])
		else:
			route = murs.trajet(case, sortie)
		if route.is_empty():
			_mains.arreter()  # enfermé : les murs rebougeront
			return
		but = Vector2(0.0, PARVIS_Z - 6.0) if route.size() == 1 else murs.milieu(route[1])
		var coeur: Vector2 = murs.milieu(case)
		var axe := (but - coeur).normalized()
		if absf(axe.cross(ici - coeur)) > 1.2:
			but = coeur + axe * clampf(axe.dot(ici - coeur), 0.0, 3.0)
	var la := monde.to_global(Vector3(but.x, monde.to_local(_joueur.global_position).y, but.y))
	var vers := (la - _joueur.global_position) * Vector3(1, 0, 1)
	_mains.tourner_vers(la)
	_mains.courir(vers)
	_debloquer(vers, delta)


func _repondre_a_talos(monde: Node3D, ici: Vector2) -> bool:
	var nom: String = _duel.attaque
	if nom == "":
		return false
	var fiche: Dictionary = _duel.reglages["attaques"][nom]
	var lui: Vector2 = _duel.ici()
	match nom:
		"ecrasement", "paume":
			if ici.distance_to(_duel._vise) < float(fiche["rayon_m"]) + 1.2:
				var talon := _plan(monde, _duel.cible.global_position)
				var vers: Vector2 = talon - ici if talon.distance_to(_duel._vise) > 2.0 else ici - _duel._vise
				_filer(monde, ici + (vers.normalized() if vers.length() > 0.1 else Vector2.RIGHT) * 6.0)
				return true
		"balayage":
			if _duel.etat != _duel.Etat.ANNONCE:
				return false
			var reste: float = _duel._duree - _duel._temps
			_mains.arreter()
			_mains.tourner_vers(monde.to_global(Vector3(lui.x, 0.0, lui.y)))
			if reste < 0.45 and not _combat.bouclier_leve() and not _mains.lancer("blocage") and reste < 0.25:
				_mains.sauter()
			return true
		"rocher":
			if _duel.etat == _duel.Etat.COUP and ici.distance_to(_duel._vise) < float(fiche["rayon_m"]) + 1.5:
				_filer(monde, ici + (ici - lui).orthogonal().normalized() * 6.0)
				return true
		"brulant":
			var loin: float = float(fiche["rayon_m"]) + 2.0
			if ici.distance_to(lui) < loin:
				_filer(monde, ici + ((ici - lui).normalized() if ici.distance_to(lui) > 0.5 else Vector2.RIGHT) * 6.0)
			else:
				_mains.arreter()
				_tirer(_duel.cible)
			return true
		"main":
			var abri: Vector2 = lui - Vector2.from_angle(_duel._cap) * 1.5
			if ici.distance_to(abri) > 1.0:
				_filer(monde, abri, ici.distance_to(abri) > 4.0)
			else:
				_mains.arreter()
				_tirer(_duel.cible)
			return true
	return false


func _dire(texte: String) -> void:
	if texte != _dit:
		_dit = texte
		_mains.noter("q12 : " + texte)
