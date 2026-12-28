extends RefCounted
## =============================================================================
## pilote.gd — Joue tout le combat final à la place d'un joueur (tests et films)
## =============================================================================
##     var pilote := Pilote.new(joueur, combat_final)
##     pilote.jouer(delta)        # à chaque image de physique
##     pilote.lacher_tout()       # à la fin
##
## Il n'utilise que les touches, les sorts et la caméra, et ne lit que ce qu'un joueur
## voit ou entend : la zone rouge, la couleur jaune, la lueur violette, le gong.
## Il se bat à distance (arc), court hors du rouge, pare le jaune au dernier moment.
##
## Les plateformes : le mannequin de l'ossature. Pour une vraie, donner son pilote :
##     pilote.plateformes["feu"] = func(delta): ...

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const FantomeSimple := preload("res://scripts/boss_final/ossature/fantome_simple.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const Incantation := preload("res://scripts/gestes/incantation_regard.gd")
const Etape := CombatFinal.Etape
## Ce qui rend le plus par seconde d'abord. Avec un arc, « coup_puissant » tire.
const SORTS := ["foudre", "boule_de_feu", "coup_puissant", "lancer_poignards"]
const A_PLAT := Vector3(1, 0, 1)
const COURSE := 10.0        # m/s
const REFLEXE_S := 0.35     # ce qu'il garde d'avance sur un danger
const PARADE_S := 0.3       # le bouclier se lève à ce moment avant le coup
const BONNE_DISTANCE := 12.0
const VUE_RAD_S := 2.5
const DEMI_TOUR_RAD_S := 14.0
const TOUR_DU_SOCLE := 1.5   # son rayon et celui du héros
const MARGE_M := 0.7         # autour du coup d'un fantôme
const PLONGEE_DEG := -30.0
const HAUT_DE_L_ECRAN_DEG := 27.0  # la caméra voit à 35° au-dessus de son axe ; en haut, sa barre de vie
const DEMI_COTE := 27       # la carte des trous, en cases d'un mètre
const MANA_DU_BOUCLIER := 20  # jamais dépensée en sorts : sans elle, plus de parade

## élément -> Callable(delta), pour les vraies plateformes.
var plateformes := {}

var _joueur: CharacterBody3D
var _combat: Node
var _final: CombatFinal
var _touches := {}
var _saut := 0
var _atterrissage := Vector3.INF
var _but := Vector3.INF
var _avant_choix := 0.0
var _dos := INF             # cap de la vue pendant le gong, INF sinon
var _vue_tenue := false
var _carte := AStarGrid2D.new()
var _carte_de := []         # le sol que montre _carte
var _socles: Array = []     # où sont les armes de la fin : il en fait le tour
var _saut_prevu := []       # [case d'où sauter, case où arriver, case voulue]
var _elan := false          # il court vers le trou pour sauter


func _init(joueur: CharacterBody3D, combat_final: CombatFinal) -> void:
	_joueur = joueur
	_combat = joueur.get_node("CombatJoueur")
	_final = combat_final


func jouer(delta: float) -> void:
	_relacher_le_saut()
	_vue_tenue = false
	_socles = _final._armes.map(func(socle: Node3D) -> Vector3: return socle.global_position)
	if not _final.en_cours() or not OutilsJoueur.vivant(_joueur):
		lacher_tout()
		return
	var regarde := Vector3.INF
	match _final.etape:
		Etape.PLATEFORME:
			var element: String = _final.plateforme.element
			if plateformes.has(element):
				plateformes[element].call(delta)
				return
			regarde = _sur_la_plateforme_simple()
		Etape.BARRIERE:
			if _final.passage != null:
				regarde = _final.passage.global_position
				_aller(regarde, 0.2)
		Etape.RETOUR:
			regarde = _final.sorcier.global_position
			_arreter()
			if _final.barriere.visible and _final.barriere._matiere.albedo_color.g > 0.8:
				_combat.lancer("blocage")  # elle jaunit une seconde avant d'éclater
		Etape.FIN:
			regarde = _prendre_une_arme()
		_:
			regarde = _final.sorcier.global_position
			_se_battre(delta)
	if regarde != Vector3.INF and not _vue_tenue:
		_tourner_la_vue(regarde, delta)
	_incliner_la_vue(delta)


func lacher_tout() -> void:
	_saut = 0
	Input.action_release("sauter")
	for action: String in _touches.keys():
		_tenir(action, false)
	_but = Vector3.INF
	_atterrissage = Vector3.INF
	_saut_prevu.clear()


# --- Contre le Sorcier ------------------------------------------------------------

func _se_battre(delta: float) -> void:
	var sorcier: Node3D = _final.sorcier
	if sorcier.terrain.en_retournement:
		_arreter()
		_atterrissage = Vector3.INF
		return
	var avant_parade := _avant_le_jaune()
	if avant_parade <= PARADE_S:
		_combat.lancer("blocage")
	if _fuir_son_regard(delta):
		return
	_designer(sorcier)
	var dangers := _dangers()
	var delai := _delai(_joueur.global_position, dangers)
	var loin: float = _plat(sorcier.global_position - _joueur.global_position).length() > BONNE_DISTANCE + 8.0
	if delai == INF and not loin and _atterrissage == Vector3.INF:
		_arreter()
		_attaquer(sorcier, avant_parade - PARADE_S)
		return
	_avant_choix -= delta
	if delai > 0.8 and _atterrissage == Vector3.INF and _le_ver_ecoute():
		_arreter()
		return
	if _but == Vector3.INF or _avant_choix <= 0.0 or _delai(_but, dangers) < INF:
		_but = _meilleure_place(dangers)
		_avant_choix = 0.2
	if _atterrissage != Vector3.INF:
		_aller(_but)
		return
	var trajet := _plat(_but - _joueur.global_position).length() / COURSE + REFLEXE_S
	# Encore le temps de finir, ou de lancer, un sort avant de courir.
	if delai - trajet > _reste_d_incantation():
		_arreter(false)
		_attaquer(sorcier, minf(delai - trajet, avant_parade - PARADE_S))
		if _combat.incante():
			return
	_aller(_but)
	if delai < trajet - REFLEXE_S and _chemin_libre(_joueur.global_position, _joueur.global_position + _joueur.devant() * 7.0):
		_combat.lancer("dash")
	_attaquer(sorcier, 0.0)


# Le regarder jusqu'au gong, puis lui tourner le dos tant qu'il résonne.
func _fuir_son_regard(delta: float) -> bool:
	var incantation: Incantation = _final.sorcier.magies["neant"].incantation
	if not incantation.en_cours():
		_dos = INF
		return false
	_vue_tenue = true
	var avant_le_gong: float = float(incantation.reglages["ouverture_s"]) - incantation._temps
	if incantation.phase == Incantation.Phase.OUVERTURE and avant_le_gong > 0.1:
		return false
	_arreter()
	var vue: Node3D = _joueur.camera_rig
	if _dos == INF:
		_dos = vue.rotation.y + PI
	vue.rotation.y = rotate_toward(vue.rotation.y, _dos, DEMI_TOUR_RAD_S * delta)
	_joueur.cap = vue.rotation.y + PI
	if absf(angle_difference(vue.rotation.y, _dos)) < 0.1:
		_s_ecarter_de_dos()
	return true


# Un fantôme frappe pendant le gong : il court droit devant lui, sans tourner la vue.
func _s_ecarter_de_dos() -> void:
	var ici := _joueur.global_position
	var dangers := _dangers()
	if _delai(ici, dangers) == INF:
		return
	for angle: float in [0.0, 0.4, -0.4, 0.8, -0.8]:
		for loin: float in [4.0, 6.5, 9.0]:
			var but: Vector3 = ici + _joueur.devant().rotated(Vector3.UP, angle) * loin
			if _delai(but, dangers) == INF and _chemin_libre(ici, but):
				_courir(but, 0.3)
				return


# Secondes avant le prochain coup à parer.
func _avant_le_jaune() -> float:
	var sorcier: Node3D = _final.sorcier
	var avant: float = sorcier._reste if sorcier._sorte == "jaune" else INF
	for element: String in _final.fantomes.elements():
		var fantome: Fantome = _final.fantomes.de(element)
		if element in sorcier.reglages["rythme"]["fantomes_jaunes"] and not fantome is FantomeSimple \
				and fantome.en_attaque() and fantome._attente > 0.0:
			avant = minf(avant, fantome._attente)
	return avant


# Ce qu'il ne faut pas toucher : [est-ce que ce point est dedans ?, secondes avant].
func _dangers() -> Array:
	var sorcier: Node3D = _final.sorcier
	var terrain: Terrain = sorcier.terrain
	var liste := []
	if sorcier._sorte == "rouge":
		match sorcier._attaque:
			"lances":
				for zone in sorcier.magies["ombre"]._zones:
					liste.append([_dans_la_zone.bind(zone, 0.8), sorcier._reste])
			"implosion":
				var fiche: Dictionary = sorcier.reglages["vide"]["implosion"]
				# Immobile, on se fait aspirer jusqu'au bout de l'annonce.
				var rayon: float = float(fiche["rayon"]) + 1.0 + float(fiche["aspiration"]) * sorcier._reste
				liste.append([_dans_le_rond.bind(sorcier.magies["vide"]._centre,
					minf(rayon, float(fiche["portee_aspiration"]) + 0.5)), sorcier._reste])
				liste.append([_aspire_dans_un_trou.bind(sorcier.magies["vide"]._centre, fiche), 0.0])
			"rayon":
				liste.append([_dans_la_zone.bind(terrain._zone, 1.4), sorcier._reste])
	if terrain.eclaire():
		liste.append([_sans_dalle_au_dessus, sorcier._avant_bascule])
	var ton_ombre: Node3D = sorcier.magies["ombre"].ton_ombre
	if ton_ombre != null and ton_ombre.est_la():
		liste.append([_dans_le_rond.bind(ton_ombre._copie.global_position, 3.0), 0.0])
	for element: String in _final.fantomes.elements():
		var fantome: Fantome = _final.fantomes.de(element)
		if fantome is FantomeSimple and fantome._repere != null:
			liste.append([_dans_le_rond.bind(fantome._repere.global_position, 4.8), maxf(fantome._attente, 0.0)])
		elif not fantome is FantomeSimple and fantome.en_attaque():
			liste.append_array(_dangers_du_fantome(element, fantome))
	return liste


# Les vrais fantômes suivent le héros, puis se fixent : c'est là qu'il faut sortir.
func _dangers_du_fantome(element: String, fantome: Fantome) -> Array:
	match element:
		"air":
			if is_instance_valid(fantome._ombre) and fantome._ombre.est_coloree:
				return [[_dans_le_rond.bind(fantome._ombre.global_position, float(fantome._fiche["rayon_m"]) + MARGE_M),
					fantome._ombre.restant]]
		"eau":
			if fantome._attente > 0.0 and fantome._attente <= float(fantome._fiche["verrou_s"]):
				return [[_sous_la_bande.bind(fantome), fantome._attente]]
		"terre":
			if fantome._rond.visible:
				return [[_dans_le_rond.bind(fantome._rond.global_position, float(fantome._reglages["jaillir_rayon"]) + MARGE_M), 0.3]]
	return []


func _sous_la_bande(point: Vector3, fantome: Fantome) -> bool:
	var ici: Vector3 = fantome._bande.global_transform.affine_inverse() * point
	return absf(ici.x) < float(fantome._fiche["largeur_m"]) / 2.0 + MARGE_M \
		and absf(ici.z) < float(fantome._fiche["longueur_m"]) / 2.0 + MARGE_M


# Le Ver écoute : ne plus bouger jusqu'à ce qu'il s'en aille.
func _le_ver_ecoute() -> bool:
	var ver: Fantome = _final.fantomes.de("terre")
	return ver != null and not ver is FantomeSimple and ver.en_attaque() and ver._attente < 0.15 \
		and not ver._rond.visible and not ver._corps.visible


func _dans_la_zone(point: Vector3, zone: Array, marge: float) -> bool:
	var ici: Vector3 = _terrain().bas.to_local(point) * A_PLAT
	return zone.all(func(bord: Plane) -> bool: return bord.distance_to(ici) < marge)


# En restant là, l'implosion nous ferait glisser jusqu'à un trou.
func _aspire_dans_un_trou(point: Vector3, centre: Vector3, fiche: Dictionary) -> bool:
	var vers := _plat(centre - point)
	if vers.length() > float(fiche["portee_aspiration"]):
		return false
	var glisse := minf(float(fiche["aspiration"]) * float(_final.sorcier._reste) + 0.6, vers.length())
	return not _chemin_libre(point, point + vers.normalized() * glisse)


func _dans_le_rond(point: Vector3, centre: Vector3, rayon: float) -> bool:
	return _plat(point - centre).length() < rayon


func _sans_dalle_au_dessus(point: Vector3) -> bool:
	var haut := _terrain().haut
	return not Terrain.entoure(haut, haut.to_local(point))


func _delai(point: Vector3, dangers: Array) -> float:
	var delai := INF
	for danger: Array in dangers:
		if danger[0].call(point):
			delai = minf(delai, danger[1])
	return delai


# Parmi des points autour de lui : du sol, aucun danger, près, à bonne distance du
# Sorcier et pas trop au bord.
func _meilleure_place(dangers: Array) -> Vector3:
	var ici := _joueur.global_position
	var choisie := ici
	var moindre := INF
	for rayon: float in [2.0, 4.0, 6.5, 9.0, 13.0, 18.0]:
		for i in 20:
			var point := ici + Vector3.BACK.rotated(Vector3.UP, TAU * i / 20.0) * rayon
			var cout := _cout(point, dangers)
			if cout < moindre:
				moindre = cout
				choisie = point
	return choisie


func _cout(point: Vector3, dangers: Array) -> float:
	var terrain := _terrain()
	if not Terrain.entoure(terrain.bas, terrain.bas.to_local(point)):
		return INF
	var ici := _joueur.global_position
	var cout := _plat(point - ici).length() * 1.5
	cout += maxf(absf(_plat(point - _final.sorcier.global_position).length() - BONNE_DISTANCE) - 3.0, 0.0) * 2.0
	cout += maxf(_plat(point - terrain.global_position).length() - 16.0, 0.0) * 3.0
	for danger: Array in dangers:
		if danger[0].call(point):
			cout += 1000.0
	if not _chemin_libre(ici, point):
		cout += 60.0
	return cout


# [param temps] : ce qu'il a devant lui ; 0 : seulement les sorts lancés en courant.
func _attaquer(cible: Node3D, temps: float) -> void:
	if not cible.touchable or _combat.en_action() or _combat.incante() or _combat.bouclier_leve():
		return
	var arme: String = _personnage().equipement.obtenir("arme")
	var distance: float = _plat(cible.global_position - _joueur.global_position).length()
	for sort: String in SORTS:
		var fiche := Catalogue.capacite_selon_arme(sort, arme)
		if _personnage().obtenir_mana() < int(fiche["cout_mana"]) + MANA_DU_BOUCLIER:
			continue
		var prepare: float = float(fiche.get("incantation_s", 0.0)) * (1.0 - _combat.incantation_en_moins)
		if prepare > 0.0 and prepare > temps or distance > float(fiche["portee"]):
			continue
		if _combat.recharge_restante(sort) <= 0.0 and _combat.lancer(sort):
			return


func _reste_d_incantation() -> float:
	return float(_combat._incantation["incantation_s"]) - _combat._incante if _combat.incante() else 0.0


func _designer(cible: Node3D) -> void:
	var ciblage := _joueur.get_node("Ciblage")
	if cible.touchable and ciblage.cible_actuelle() != cible:
		ciblage.attaquer(cible)


# --- Entre deux duels ---------------------------------------------------------------

func _sur_la_plateforme_simple() -> Vector3:
	var plateforme: Node3D = _final.plateforme
	if plateforme.autel.ouvert:
		var but: Vector3 = plateforme.autel.global_position
		# Le mannequin abattu est au milieu du chemin : passer à côté.
		var corps: Vector3 = plateforme.mannequin.global_position
		if (_joueur.global_position - corps).dot(but - corps) < 0.0:
			but = corps + _plat(but - corps).normalized().cross(Vector3.UP) * 3.0
			but += _plat(plateforme.autel.global_position - corps).normalized()
		if _courir(but, 2.5 if but == plateforme.autel.global_position else 0.3):
			plateforme.autel.toucher(_joueur)
		return plateforme.autel.global_position if is_instance_valid(plateforme.autel) else Vector3.INF
	_arreter()
	if not is_instance_valid(plateforme.mannequin):
		return Vector3.INF
	_designer(plateforme.mannequin)
	_attaquer(plateforme.mannequin, INF)
	return plateforme.mannequin.global_position


func _prendre_une_arme() -> Vector3:
	if _final._armes.is_empty():
		_arreter()
		return _final.sorcier.global_position
	var socle: Node3D = _final._armes[0]
	for autre: Node3D in _final._armes:
		if autre.objet == "arc_neant":
			socle = autre
	if _aller(socle.global_position, 3.0) or not _joueur.en_deplacement:
		socle.toucher(_joueur)  # à portée, même par-dessus un trou
	return socle.global_position


# --- Bouger -------------------------------------------------------------------------

## Vers [param but] sans tomber : contourne les trous, saute quand il n'y a pas
## d'autre chemin. Vrai quand il y est.
func _aller(but: Vector3, pres := 0.5) -> bool:
	var ici := _joueur.global_position
	if _atterrissage != Vector3.INF:  # en l'air : on ne change pas d'avis
		if _joueur.is_on_floor() and _saut == 0:
			_atterrissage = Vector3.INF
			_saut_prevu.clear()
		else:
			_courir(_atterrissage, 0.3)
			return false
	if _plat(but - ici).length() <= pres:
		_arreter()
		return true
	var etape := but if _chemin_libre(ici, but) else _contourner(ici, but)
	var sens := _plat(etape - ici).normalized()
	if _joueur.is_on_floor() and not _sol(ici + sens * minf(1.2, _plat(etape - ici).length())):
		var bords := range(4, 15).map(func(i: int) -> float: return i * 0.5).filter(
			func(m: float) -> bool: return _sol(ici + sens * m) and _sol(ici + sens * (m + 0.8)))
		if bords.is_empty():
			_arreter(false)
			return false
		_atterrissage = ici + sens * (bords[0] + 0.4)
		_sauter()
		_courir(_atterrissage, 0.3)
		return false
	_courir(etape, 0.1)
	return false


func _courir(but: Vector3, pres: float) -> bool:
	var vers := _plat(but - _joueur.global_position)
	if vers.length() <= pres:
		_tenir("avancer", false)
		return true
	_joueur.cap = atan2(vers.x, vers.z)
	_tenir("avancer", true)
	return false


func _arreter(oublier := true) -> void:
	_tenir("avancer", false)
	if oublier:
		_but = Vector3.INF


# Le point le plus loin sur le chemin que l'on peut rejoindre en ligne droite. Sans
# chemin : tout droit, en sautant.
func _contourner(ici: Vector3, but: Vector3) -> Vector3:
	_dessiner_la_carte()
	if not _carte.is_in_boundsv(_case(ici)) or not _carte.is_in_boundsv(_case(but)):
		return but
	var depart := _case_de_depart(ici)
	var fin := _case(but)
	fin = _case_libre(fin)
	var etape := _etape_a_pied(ici, depart, fin)
	return etape if etape != Vector3.INF else _vers_un_saut(ici, depart, fin, but)


# Au bord d'un trou, sa case ne compte pas comme du sol : la plus proche qu'il rejoint
# sans passer au-dessus du vide.
func _case_de_depart(ici: Vector3) -> Vector2i:
	var ici_meme := _case(ici)
	if not _carte.is_point_solid(ici_meme):
		return ici_meme
	var meilleure := _case_libre(ici_meme)
	var prix := INF
	for x in range(-3, 4):
		for z in range(-3, 4):
			var case := ici_meme + Vector2i(x, z)
			var loin := _plat(_point(case) - ici).length()
			if loin < prix and _carte.is_in_boundsv(case) and not _carte.is_point_solid(case) and _chemin_libre(ici, _point(case)):
				prix = loin
				meilleure = case
	return meilleure


# Le point le plus loin qu'il peut rejoindre tout droit, sur le chemin ; INF : aucun chemin.
func _etape_a_pied(ici: Vector3, depart: Vector2i, fin: Vector2i) -> Vector3:
	var chemin := _carte.get_id_path(depart, fin)
	if chemin.is_empty():
		return Vector3.INF
	for i in range(chemin.size() - 1, 0, -1):
		if _chemin_libre(ici, _point(chemin[i])):
			return _point(chemin[i])
	if chemin.size() == 1 or _plat(_point(depart) - ici).length() > 0.3:
		return _point(depart)
	return _point(chemin[1])


# Aucun chemin à pied : il va là où un seul saut passe le trou, puis saute.
func _vers_un_saut(ici: Vector3, depart: Vector2i, fin: Vector2i, but: Vector3) -> Vector3:
	if _saut_prevu.is_empty() or _saut_prevu[2].distance_to(fin) > 3.0 \
			or _elan and _etape_a_pied(ici, depart, _saut_prevu[1]) != Vector3.INF:  # il est passé
		_elan = false
		_saut_prevu = _chercher_un_saut(depart, fin)
		if _saut_prevu.is_empty():
			return but
	var bord := _point(_saut_prevu[0])
	if _elan or _plat(bord - ici).length() < 0.6:
		_elan = true
		return _point(_saut_prevu[1])
	var etape := _etape_a_pied(ici, depart, _saut_prevu[0])
	if etape == Vector3.INF:  # il n'est plus du même côté : à revoir à l'image suivante
		_saut_prevu.clear()
		return but
	return etape


# [case d'où il part, case où il arrive, fin] : le plus court, à pied et en l'air.
func _chercher_un_saut(depart: Vector2i, fin: Vector2i) -> Array:
	var ici := _a_pied_depuis(depart)
	var la_bas := _a_pied_depuis(fin)
	var meilleur := []
	var prix := INF
	for case: Vector2i in ici:  # une fois par trou, pas à chaque image
		for i in 16:
			var sens := Vector2.RIGHT.rotated(TAU * i / 16.0)
			for longueur in range(3, 8):
				var arrivee := case + Vector2i((sens * longueur).round())
				var total: float = ici[case] + longueur * 2.0 + (la_bas[arrivee] if la_bas.has(arrivee) else INF)
				if total < prix:
					prix = total
					meilleur = [case, arrivee, fin]
	return meilleur


# case -> pas pour y aller à pied.
func _a_pied_depuis(depart: Vector2i) -> Dictionary:
	var vues := {depart: 0}
	var suite: Array[Vector2i] = [depart]
	while not suite.is_empty():
		var case: Vector2i = suite.pop_front()
		for vers: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var autre := case + vers
			if not vues.has(autre) and _carte.is_in_boundsv(autre) and not _carte.is_point_solid(autre):
				vues[autre] = vues[case] + 1
				suite.append(autre)
	return vues


func _point(case: Vector2i) -> Vector3:
	return _terrain().global_position + Vector3(case.x, 0.0, case.y)


func _dessiner_la_carte() -> void:
	var terrain := _terrain()
	var sol := [terrain, terrain.fois, snappedf(terrain.bas.surface(), 0.1), _socles.size()]
	if sol == _carte_de:
		return
	_carte_de = sol
	_saut_prevu.clear()
	_carte.region = Rect2i(-DEMI_COTE, -DEMI_COTE, DEMI_COTE * 2 + 1, DEMI_COTE * 2 + 1)
	_carte.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_carte.update()
	for x in range(-DEMI_COTE, DEMI_COTE + 1):
		for z in range(-DEMI_COTE, DEMI_COTE + 1):
			var point := terrain.global_position + Vector3(x, 0.0, z)
			_carte.set_point_solid(Vector2i(x, z), _dans_un_socle(point) or not Terrain.entoure(terrain.bas, terrain.bas.to_local(point)))


# Un but au bord d'un trou, ou au-dessus : la case sûre la plus proche.
func _case_libre(voulue: Vector2i) -> Vector2i:
	for tour in 6:
		for x in range(-tour, tour + 1):
			for z in range(-tour, tour + 1):
				var case := voulue + Vector2i(x, z)
				if maxi(absi(x), absi(z)) == tour and _carte.is_in_boundsv(case) and not _carte.is_point_solid(case):
					return case
	return voulue


func _case(point: Vector3) -> Vector2i:
	var ici := point - _terrain().global_position
	return Vector2i(roundi(ici.x), roundi(ici.z))


func _chemin_libre(depart: Vector3, fin: Vector3) -> bool:
	var pas := ceili(_plat(fin - depart).length() / 0.6)
	return range(1, pas + 1).all(func(i: int) -> bool:
		var point := depart.lerp(fin, float(i) / pas)
		return _sol(point) and not _dans_un_socle(point))


func _dans_un_socle(point: Vector3) -> bool:
	return _socles.any(func(socle: Vector3) -> bool: return _plat(socle - point).length() < TOUR_DU_SOCLE)


func _sol(point: Vector3) -> bool:
	return _terrain().porte(point)


func _terrain() -> Terrain:
	return _final.sorcier.terrain


func _plat(vers: Vector3) -> Vector3:
	return vers * A_PLAT


func _personnage() -> Personnage:
	return _joueur.get_node("/root/Joueur").personnage


# D'assez haut pour que le héros ne cache pas le Sorcier, moins haut quand sa tête
# sortirait de l'écran.
func _incliner_la_vue(delta: float) -> void:
	var vue: Node3D = _joueur.camera_rig
	vue.spring_arm.spring_length = move_toward(vue.spring_arm.spring_length, vue.zoom_max + vue.recul_ajoute, 4.0 * delta)
	var voulue := deg_to_rad(PLONGEE_DEG)
	var sorcier: Node3D = _final.sorcier
	if sorcier != null and _final.etape in [Etape.DUEL, Etape.DERNIER_DUEL]:
		var camera: Vector3 = vue.spring_arm.get_node("Camera3D").global_position
		var tete: Vector3 = sorcier.global_position + Vector3.UP * sorcier.taille - camera
		voulue = clampf(atan2(tete.y, _plat(tete).length()) - deg_to_rad(HAUT_DE_L_ECRAN_DEG), voulue, 0.0)
	vue.pitch_pivot.rotation.x = move_toward(vue.pitch_pivot.rotation.x, voulue, 0.5 * delta)


# Comme une main sur la souris : la vue suit ce qu'il regarde, sans sauter.
func _tourner_la_vue(point: Vector3, delta: float) -> void:
	var vers := _plat(point - _joueur.global_position)
	if vers.length() < 1.0:
		return
	var vue: Node3D = _joueur.camera_rig
	var ecart := angle_difference(vue.rotation.y, atan2(vers.x, vers.z) + PI)
	vue.rotation.y += clampf(ecart * 3.0, -VUE_RAD_S, VUE_RAD_S) * delta


func _tenir(action: String, tenue: bool) -> void:
	if _touches.get(action, false) == tenue:
		return
	_touches[action] = tenue
	if tenue:
		Input.action_press(action)
	else:
		Input.action_release(action)


# Un appui ne compte qu'à l'image d'après : on le garde quelques images.
func _sauter() -> void:
	if _saut == 0:
		_saut = 4
		Input.action_press("sauter")


func _relacher_le_saut() -> void:
	if _saut > 0:
		_saut -= 1
		if _saut == 0:
			Input.action_release("sauter")
