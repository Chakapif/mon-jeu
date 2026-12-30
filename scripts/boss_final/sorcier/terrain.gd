extends "res://scripts/gestes/deux_dalles.gd"
## =============================================================================
## terrain.gd — Le sol du Néant : deux dalles qui se retournent et qui s'usent
## =============================================================================
## Prend la place du disque de dalle_neant.gd, qui garde le ciel, les éléments posés
## et les chutes. Ce que ses attaques effacent ne revient jamais : ce nœud vit aussi
## longtemps que le combat, pendant les passages aussi.
##
## Une attaque de zone fixe d'abord ce qui tombera, avec prevoir() : elle le peint en rouge,
## puis effondrer() le retire. Rien d'autre ne casse le sol, et rien ne le sauve : c'est au
## joueur de se placer pour en garder.

## Ce joueur vient de passer sous le sol.
signal tombe(joueur: Node3D)
## Un groupe de morceaux ne touche plus sa dalle : il flotte (ilot_de_dalle.gd).
signal ilot_detache(ilot: Node3D)

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Reception := preload("res://scripts/boss_final/sorcier/reception.gd")
const SolNeant := preload("res://scripts/boss_final/decor/sol_neant.gd")
const SAUT_M := 5.0       # au-delà, en une image, c'est qu'on a été posé là
const SOUS_LE_SOL_M := 1.5  # avant que le combat final ne le rattrape
const LOIN_M := 100.0       # au-delà, il est sur une plateforme, pas dans le Néant
const PAS_M := 1.5         # la carte de cases_sures()
const PAS_FIN_M := 0.5     # le long d'une ligne, d'un contrôle du sol au suivant
const A_COTE_M := 0.4      # à cette distance d'une zone, on n'est plus touché
const DECALE := Vector2(0.25, 0.25)  # en pas : aucun de ses points n'est sur le joint de deux carreaux
const TOUR_DU_CORPS := 12 # les points de son bord où l'on cherche du sol sous un grand corps
const PART_SOMBRE := 0.55 # le milieu de la dalle n'est à aucun élément
const FONDU_M := 9.0      # d'un secteur à l'autre, la couleur s'éteint sur cette largeur

## Ceux qui se battent, et les éléments posés, donnés par le Sorcier à chaque image.
var joueurs: Array = []
var elements: Array = []
## Ceux qui se posent sans moteur physique, et leur poids (un héros pèse 1) : [[corps, poids], ...].
## Les îlots les portent et s'enfoncent sous eux.
var lourds: Array = []
## Ce qu'un grand corps garde de sol en plus autour de lui, en m : donné par le Sorcier.
var marge_du_corps := 0.0
## dalle -> {élément -> le pied de son arche, dans le repère de la dalle} (arches.gd).
var lieux := {}
## La chute après une bascule.
var reception: Reception

var _neant: Node3D
var _entieres := {}       # dalle -> sa surface au début du combat
var _peints := []         # les éléments déjà peints
var _places := {}         # joueur -> où il était à l'image d'avant
var _dessous := {}        # joueur -> vrai tant qu'il est sous le sol
var _sures := {}          # dalle -> [ses changements, ses cases sûres]
var _appuis := {}         # dalle en morceaux -> {case -> les morceaux sous ses pieds}
var _portent := {}        # corps lourd -> [son îlot, où cet îlot était à l'image d'avant]
var _sauts := {}          # longueur d'un saut -> les cases à sa portée
var _ilots: Array = []    # {case: vrai} pour chaque morceau de sol d'un seul tenant déjà cherché
var _ilots_de := []       # [la dalle, ses changements] de ces morceaux
var _a_portee := []       # [[la dalle, ses changements, d'où, l'élan], les places où l'on peut aller]
var _carte := AStarGrid2D.new()  # les chemins d'un grand corps
var _carte_pour := []     # [la dalle, ses changements, le rayon] de cette carte
var _vols := {}           # joueur jeté hors d'une zone -> [d'où, où, part faite]


func installer(neant: Node3D) -> void:
	_neant = neant
	_entieres = {bas: bas.surface(), haut: haut.surface()}
	if neant is CollisionObject3D:
		neant.collision_layer = 0
	for enfant in neant.get_children():
		if enfant is MeshInstance3D and (enfant.mesh is CylinderMesh or enfant.mesh is TorusMesh):
			enfant.visible = false
	retournees.connect(_repeindre)
	for dalle: Dalle in [bas, haut]:
		if dalle is DalleEnMorceaux:
			dalle.ilot_detache.connect(ilot_detache.emit)
			cases_sures(dalle)  # le plus long, une fois pour toutes
	reception = Reception.new(self, reglages["reception"])
	add_child(reception)
	retournees.connect(func() -> void: reception.suivre(joueurs.filter(OutilsJoueur.vivant)))
	SolNeant.habiller(self)


# Les joueurs restent juste sous leur dalle, la tête en bas : ils tombent de tout là-haut.
func _hauteur_du_lacher(corps: Node3D) -> float:
	return float(reglages["ecart_dalles_m"]) / 2.0 - float(reglages["sous_la_dalle_m"]) if corps in joueurs else 0.0


## Vrai si le demi-tour emporte ce corps en ce moment : il ne peut rien esquiver.
func transporte(corps: Node3D) -> bool:
	return en_retournement and _portes.any(func(porte_la: Array) -> bool: return porte_la[0] == corps)


func _physics_process(delta: float) -> void:
	super(delta)
	_porter_les_lourds()
	_porter_les_jetes(delta)
	if _peints != elements and not en_retournement:
		_repeindre()
	_decaler_ceux_qu_on_pose()
	_guetter_les_chutes()


func _guetter_les_chutes() -> void:
	for joueur in joueurs:
		if en_retournement or not OutilsJoueur.vivant(joueur):
			continue
		var ici: Vector3 = joueur.global_position
		var dessous := ici.y < hauteur_du_sol(ici) - SOUS_LE_SOL_M and ici.distance_to(global_position) < LOIN_M
		if dessous and not _dessous.get(joueur, false):
			tombe.emit(joueur)
		_dessous[joueur] = dessous


# Le combat pose un joueur à un endroit fixe (arrivée, bord) : s'il n'y a plus de sol
# là, il est mis à la place sûre la plus proche.
func _decaler_ceux_qu_on_pose() -> void:
	for joueur in joueurs:
		if not OutilsJoueur.vivant(joueur):
			continue
		var ici: Vector3 = joueur.global_position
		var pose: bool = ici.distance_to(_places.get(joueur, ici)) > SAUT_M \
			and absf(ici.y - hauteur_du_sol(ici)) < 1.0
		if pose and not entoure(bas, bas.to_local(ici)):
			var place := sol_le_plus_proche(ici)
			if place != Vector3.INF:
				ici = place
				joueur.global_position = ici
				joueur.reset_physics_interpolation()
		_places[joueur] = ici


# --- Ce que les attaques de zone effacent -------------------------------------------------

## Ce que des zones vont emporter. Fixé à l'annonce : tout ce qui est rouge tombera, rien
## d'autre.
class Effondrement:
	extends RefCounted

	var dalle: Dalle
	var zones: Array = []      # chacune une liste de plans, dans le repère de la dalle ; voir retrait_m
	var numeros := PackedInt32Array()  # d'un sol en morceaux : ceux qui tomberont
	var _tomberont := {}       # les mêmes, pour les retrouver vite

	func _init(la_dalle: Dalle, les_zones: Array) -> void:
		dalle = la_dalle
		zones = les_zones
		if dalle is DalleEnMorceaux:
			zones = les_zones.map(func(zone: Array) -> Array[Plane]:
				var visee: Array[Plane] = []
				for bord: Plane in zone:
					visee.append(Plane(bord.normal, bord.d - dalle.retrait_m))
				return visee)
			numeros = dalle.numeros_frappes(zones)
			for i in numeros:
				_tomberont[i] = true

	## Vrai si une zone frappe ce point du monde.
	func touche(point: Vector3) -> bool:
		var ici := dalle.to_local(point)
		if dalle is DalleEnMorceaux:
			var i: int = dalle.morceau_sous(ici)
			if i >= 0:
				return _tomberont.has(i)  # l'îlot a pu bouger depuis, pas la réponse
		return dalle.frappe(zones, ici)

	## La même chose, à [param marge] près.
	func emporte(point: Vector3, marge := 0.0) -> bool:
		return touche(point) or marge > 0.0 and range(8).any(func(i: int) -> bool:
			return touche(point + Vector3(marge, 0.0, 0.0).rotated(Vector3.UP, i * PI / 4.0)))

	## Tout ce qui va disparaître, à peindre.
	func morceaux() -> Array:
		return dalle.morceaux_frappes(zones)

	## Les mêmes, rangés par ce qui les porte : [[la dalle ou un îlot, ses morceaux], ...], le
	## plus grand sol d'abord. Une annonce posée dessus bouge avec lui.
	func par_porteur() -> Array:
		if not dalle is DalleEnMorceaux:
			return [[dalle, morceaux()]]
		var sols: Array = dalle.par_repere(numeros)
		sols.sort_custom(func(a: Array, b: Array) -> bool: return a[1].size() > b[1].size())
		return sols


func prevoir(zones: Array) -> Effondrement:
	return Effondrement.new(bas, zones)


## Le sol prévu tombe, pour de bon. Rend la part de cette dalle qui vient de partir.
func effondrer(plan: Effondrement) -> float:
	if plan.dalle != bas:
		return 0.0  # tout s'est retourné entre-temps
	if bas is DalleEnMorceaux:
		return bas.casser_ceux(plan.numeros, plan.zones) / float(_entieres[bas])
	return effacer(bas, plan.zones)


## Ces zones de cette dalle tombent, sauf dans celles de [param tiennent]. Rend la part partie.
func effacer(dalle: Dalle, zones: Array, tiennent := []) -> float:
	return dalle.casser(zones, tiennent) / float(_entieres[dalle])


## La part du sol de départ qui reste : [en bas, en haut].
func parts() -> Array:
	return [bas.surface() / float(_entieres[bas]), haut.surface() / float(_entieres[haut])]


# --- Où l'on peut aller --------------------------------------------------------------------

## La hauteur du sol à cet endroit, dans le monde. La même partout, sauf sur un îlot qui flotte.
## Tout le combat la demande ici.
func hauteur_du_sol(point: Vector3) -> float:
	if en_retournement or not bas is DalleEnMorceaux or bas.ilots.is_empty():
		return global_position.y
	return global_position.y + bas.hauteur(bas.to_local(point))


## Ce qui porte ce point du monde : la dalle, ou l'îlot qui flotte là.
func porteur(point: Vector3) -> Node3D:
	var i: int = bas.morceau_sous(bas.to_local(point)) if bas is DalleEnMorceaux else -1
	return bas.repere_de(i) if i >= 0 else bas


# Un corps posé sans moteur physique suit l'îlot qui le porte, et pèse dessus.
func _porter_les_lourds() -> void:
	if not bas is DalleEnMorceaux:
		return
	bas.charges = joueurs.filter(OutilsJoueur.vivant).map(func(joueur: Node3D) -> Array: return [joueur, 1.0]) + lourds
	haut.charges = []
	var portent := {}
	for lourd: Array in lourds if not en_retournement else []:
		var corps: Node3D = lourd[0]
		var avant: Array = _portent.get(corps, [null])
		if is_instance_valid(avant[0]):
			corps.global_position = avant[0].global_transform * (avant[1].affine_inverse() * corps.global_position)
		var i: int = bas.morceau_sous(bas.to_local(corps.global_position))
		if i < 0:
			continue
		corps.global_position.y = hauteur_du_sol(corps.global_position)
		var ilot: Node3D = bas.repere_de(i)
		if ilot != bas:
			portent[corps] = [ilot, ilot.global_transform]
	_portent = portent


## La place libre au-dessus du sol, jusqu'à la dalle d'en face.
func sous_le_plafond() -> float:
	return float(reglages["ecart_dalles_m"]) - float(reglages["sous_la_dalle_m"])


## La place sûre la plus proche de [param but] où un joueur, en [param depuis], peut
## aller à pied et en sautant (« saut_sur_m » au plus). INF : il n'y en a pas.
## [param a_pied] : sans jamais sauter. [param elan] : les mètres qu'un dash ajoute à un saut.
func place_a_portee(but: Vector3, depuis: Vector3, a_pied := false, elan := 0.0) -> Vector3:
	var depart: Variant = _la_plus_proche(cases_sures(bas), depuis)
	if depart == null:
		return Vector3.INF
	return _au_pas(_la_plus_proche(_groupe_de(cases_sures(bas).duplicate(), depart, a_pied, elan), but))


## Vrai si ce joueur a de quoi sortir de ce qui va tomber : du sol sauf, qu'il rejoint à pied et
## en sautant dans ces [param secondes], à [param vitesse] m/s. [param elan] : les mètres que
## son dash lui fait gagner sur la course, au sol comme en plein saut (0 : pas prêt).
func peut_en_sortir(plan: Effondrement, joueur: Node3D, secondes: float, vitesse: float, elan := 0.0) -> bool:
	var ici := joueur.global_position
	var depart: Variant = _la_plus_proche(cases_sures(bas), ici)
	if depart == null:
		return false
	var d_ici := [bas, bas.changements, depart, elan]
	if _a_portee.is_empty() or _a_portee[0] != d_ici:
		_a_portee = [d_ici, _groupe_de(cases_sures(bas).duplicate(), depart, false, elan).map(_au_pas)]
	return _a_portee[1].any(func(la: Vector3) -> bool:
		return _a_plat(la, ici) <= vitesse * secondes + elan and not plan.emporte(la, A_COTE_M))


## Celle où l'on tient debout, la plus proche de ce point. INF : plus de sol.
func sol_le_plus_proche(point: Vector3) -> Vector3:
	var case: Variant = _la_plus_proche(cases_sures(bas), point)
	return _au_pas(case) if case != null else Vector3.INF


## La plus proche de ce point qui a du sol en bas, et si possible en haut. INF : plus de sol.
func place_sure(pres_de: Vector3) -> Vector3:
	var en_face := cases_sures(haut)
	var doubles := cases_sures(bas).keys().filter(func(sienne: Vector2i) -> bool: return en_face.has(sienne))
	var case: Variant = _la_plus_proche(doubles if not doubles.is_empty() else cases_sures(bas).keys(), pres_de)
	return _au_pas(case) + Vector3.UP * 0.1 if case != null else Vector3.INF


func _la_plus_proche(cases: Variant, point: Vector3) -> Variant:
	var choisie: Variant = null
	var loin := INF
	var ici := monde.to_local(point)
	for case: Vector2i in cases:
		var ecart := _a_plat(_dans_le_monde(case), ici)
		if ecart < loin:
			loin = ecart
			choisie = case
	return choisie


## Celles où l'on tient debout sur cette dalle, une tous les PAS_M : case -> vrai. Elles
## tournent avec les dalles : la même case, en bas et en haut, est en face.
func cases_sures(dalle: Dalle) -> Dictionary:
	if _sures.has(dalle) and _sures[dalle][0] == dalle.changements:
		return _sures[dalle][1]
	var candidates: Array = []
	if _sures.has(dalle):
		candidates = _sures[dalle][1].keys()  # le sol ne revient jamais
	else:
		var demi := ceili(float(reglages["rayon_dalle_m"]) / PAS_M)
		for x in range(-demi, demi + 1):
			for z in range(-demi, demi + 1):
				candidates.append(Vector2i(x, z))
	var sures := {}
	if dalle is DalleEnMorceaux:
		if not _appuis.has(dalle):
			_appuis[dalle] = {}
			for case: Vector2i in candidates:
				var sous := PackedInt32Array()
				for i in 4:
					sous.append(dalle.morceau_sous(dalle.transform.affine_inverse() * _dans_le_monde(case) + Vector3(PIEDS, 0.0, 0.0).rotated(Vector3.UP, i * PI / 2.0)))
				_appuis[dalle][case] = sous
		for case: Vector2i in candidates:
			var tenue: int = dalle.tenus_par(_appuis[dalle][case])
			if tenue >= 0:
				sures[case] = tenue
		_sures[dalle] = [dalle.changements, sures]
		return sures
	for case: Vector2i in candidates:
		var ici := dalle.transform.affine_inverse() * _dans_le_monde(case)
		if range(4).all(func(i: int) -> bool: return dalle.a_du_sol(ici + Vector3(PIEDS, 0.0, 0.0).rotated(Vector3.UP, i * PI / 2.0))):
			sures[case] = true
	_sures[dalle] = [dalle.changements, sures]
	return sures


## Vrai si un corps de ce rayon, en ce point du monde, a du sol sous lui tout entier.
func tient(point: Vector3, rayon: float) -> bool:
	var ici := bas.to_local(point)
	if not bas.a_du_sol(ici):
		return false
	for part: float in [1.0, 0.5]:
		for i in TOUR_DU_CORPS:
			if not bas.a_du_sol(ici + Vector3(rayon * part, 0.0, 0.0).rotated(Vector3.UP, TAU * i / TOUR_DU_CORPS)):
				return false
	return true


# Un bord irrégulier peut mordre sur le cercle du corps sans toucher le plus grand, celui de sa
# marge : les deux doivent tenir, sinon il ne tiendrait pas à la place qu'on lui a trouvée.
func _tient_avec_sa_marge(point: Vector3, rayon: float) -> bool:
	return tient(point, rayon) and tient(point, maxf(rayon - marge_du_corps, 0.0))


## La place la plus proche de [param but] où un corps de ce rayon tient tout entier, à
## [param ecart] m au moins de chaque joueur. INF : aucune. [param chez] : seulement sur le
## morceau de sol de ce point, là où l'on va de lui sans sauter. [param fixe] : pas sur un îlot.
func place_du_corps(but: Vector3, rayon: float, ecart := 0.0, chez := Vector3.INF, fixe := false) -> Vector3:
	but.y = hauteur_du_sol(but)
	var loin_d_eux := func(point: Vector3) -> bool:
		return joueurs.all(func(joueur: Node3D) -> bool:
			return not OutilsJoueur.vivant(joueur) or _a_plat(joueur.global_position, point) >= ecart)
	var cases: Array = cases_sures(bas).keys()
	if chez != Vector3.INF:
		var depart: Variant = _la_plus_proche(cases, chez)
		cases = _ilot_de(depart).keys() if depart != null else []
	elif loin_d_eux.call(but) and _tient_avec_sa_marge(but, rayon) and not (fixe and porteur(but) != bas):
		return but
	var rangees := PackedVector3Array()  # [sa distance, sa case], pour que sort() les range
	var la_bas := monde.to_local(but)
	for case: Vector2i in cases:
		rangees.append(Vector3(_a_plat(_dans_le_monde(case), la_bas), case.x, case.y))
	rangees.sort()
	for rangee in rangees:
		var point := _au_pas(Vector2i(roundi(rangee.y), roundi(rangee.z)))
		if loin_d_eux.call(point) and _tient_avec_sa_marge(point, rayon) and not (fixe and porteur(point) != bas):
			return point
	return Vector3.INF


## Par où un corps de ce rayon va de [param depuis] à [param but] sans quitter le sol, en
## contournant les trous. Vide : il n'y a pas de chemin.
func chemin_du_corps(depuis: Vector3, but: Vector3, rayon: float) -> Array:
	but.y = hauteur_du_sol(but)
	if _ligne_libre(depuis, but, rayon):
		return [but]
	var carte := _carte_du_corps(rayon)
	var cases := cases_sures(bas).keys().filter(func(case: Vector2i) -> bool: return not carte.is_point_solid(case))
	var depart: Variant = _la_plus_proche(cases, depuis)
	var fin: Variant = _la_plus_proche(cases, but)
	if depart == null or _a_plat(_au_pas(fin), but) > PAS_M * 2.0:
		return []  # le but est lui-même au-dessus d'un trou
	var points: Array = Array(carte.get_id_path(depart, fin)).map(_au_pas)
	while points.size() > 1 and _ligne_libre(depuis, points[1], rayon):
		points.pop_front()  # droit vers le plus loin qu'il peut rejoindre
	return points


func _ligne_libre(a: Vector3, b: Vector3, rayon: float) -> bool:
	var pas := ceili(_a_plat(a, b) / PAS_FIN_M)
	return range(1, pas + 1).all(func(i: int) -> bool: return tient(a.lerp(b, float(i) / pas), rayon))


# Les cases où ce corps tient : celles qui n'ont que du sol dans ce rayon autour d'elles.
func _carte_du_corps(rayon: float) -> AStarGrid2D:
	var pour := [bas, bas.changements, rayon]
	if pour == _carte_pour:
		return _carte
	_carte_pour = pour
	var demi := ceili(float(reglages["rayon_dalle_m"]) / PAS_M)
	_carte.region = Rect2i(-demi, -demi, 2 * demi + 1, 2 * demi + 1)
	_carte.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_carte.update()
	_carte.fill_solid_region(_carte.region)
	var autour: Array = []
	var loin := ceili(rayon / PAS_M)
	for x in range(-loin, loin + 1):
		for z in range(-loin, loin + 1):
			if Vector2(x, z).length() * PAS_M < rayon:
				autour.append(Vector2i(x, z))
	var sures := cases_sures(bas)
	for case: Vector2i in sures:
		if autour.all(func(ecart: Vector2i) -> bool: return sures.has(case + ecart) and sures[case + ecart] == sures[case]):
			_carte.set_point_solid(case, false)
	return _carte


# Celles où l'on va de celle-ci sans sauter, gardées tant que le sol ne change pas.
func _ilot_de(case: Vector2i) -> Dictionary:
	if _ilots_de != [bas, bas.changements]:
		_ilots_de = [bas, bas.changements]
		_ilots.clear()
	for connu: Dictionary in _ilots:
		if connu.has(case):
			return connu
	var ilot := {}
	for sienne: Vector2i in _groupe_de(cases_sures(bas).duplicate(), case, true):
		ilot[sienne] = true
	_ilots.append(ilot)
	return ilot


# Celles où l'on va depuis celle-ci, à pied et en sautant, chaque saut allongé de [param elan]
# mètres. Les retire de [param restantes].
func _groupe_de(restantes: Dictionary, depart: Vector2i, a_pied := false, elan := 0.0) -> Array:
	if not _sauts.has(elan):
		_sauts[elan] = []
		# D'un appui sûr à l'autre : le trou, et la place des pieds de chaque côté.
		var portee := (float(reglages["saut_sur_m"]) + elan + 2.0 * PIEDS) / PAS_M
		for x in range(-floori(portee), floori(portee) + 1):
			for z in range(-floori(portee), floori(portee) + 1):
				if Vector2(x, z).length() <= portee and maxi(absi(x), absi(z)) > 1:
					_sauts[elan].append(Vector2i(x, z))
	var toutes := restantes.duplicate()
	restantes.erase(depart)
	var trouvees := [depart]
	var rang := 0
	while rang < trouvees.size():
		var case: Vector2i = trouvees[rang]
		rang += 1
		var au_bord := false
		for x in range(-1, 2):
			for z in range(-1, 2):
				var voisine := case + Vector2i(x, z)
				# D'un îlot à son voisin, même tout près, il faut sauter.
				if a_pied and toutes.has(voisine) and toutes[voisine] != toutes[case]:
					continue
				if restantes.erase(voisine):
					trouvees.append(voisine)
				elif not toutes.has(voisine):
					au_bord = true
		if au_bord and not a_pied:  # au milieu du sol, sauter ne mène nulle part de plus
			for saut: Vector2i in _sauts[elan]:
				if restantes.erase(case + saut):
					trouvees.append(case + saut)
	return trouvees


func _arche_la_plus_proche(ici: Vector3) -> String:
	var choisie := ""
	var loin := INF
	for element: String in lieux.get(bas, {}):
		var ecart := _a_plat(lieux[bas][element], ici)
		if ecart < loin:
			loin = ecart
			choisie = element
	return choisie


# De combien de mètres cette arche est plus proche que la suivante.
func _marge(ici: Vector3, element: String) -> float:
	var suivante := INF
	for autre: String in lieux[bas]:
		if autre != element:
			suivante = minf(suivante, _a_plat(lieux[bas][autre], ici))
	return suivante - _a_plat(lieux[bas][element], ici)


## Pris dans une zone qui fait tomber : poussé là où il n'y a plus de sol. Le sol protégé d'une
## arche, lui, ne tombe pas, mais n'abrite personne : on est poussé dans le vide juste à côté.
func pousser_dans_le_vide(joueur: CharacterBody3D) -> void:
	for loin: float in [1.0, 2.0, 3.0, 4.0, 5.0]:
		for i in 16:
			var la := joueur.global_position + Vector3(loin, 0.0, 0.0).rotated(Vector3.UP, TAU * i / 16.0)
			if range(4).all(func(cote: int) -> bool: return not porte(la + Vector3(PIEDS, 0.0, 0.0).rotated(Vector3.UP, cote * PI / 2.0))):
				_vols[joueur] = [joueur.global_position, la + Vector3.DOWN * 0.5, 0.0]
				return


## Touché par une zone : le coup le jette à l'endroit sûr le plus proche. Son erreur lui
## coûte de la vie, pas une chute en plus.
func jeter_a_l_abri(joueur: CharacterBody3D) -> void:
	var place := sol_le_plus_proche(joueur.global_position)
	if place != Vector3.INF and not entoure(bas, bas.to_local(joueur.global_position)):
		_vols[joueur] = [joueur.global_position, place + Vector3.UP * 0.1, 0.0]


func _porter_les_jetes(delta: float) -> void:
	for joueur: CharacterBody3D in _vols.keys():
		if not OutilsJoueur.vivant(joueur) or en_retournement:
			_vols.erase(joueur)
			continue
		var vol: Array = _vols[joueur]
		vol[2] = minf(vol[2] + delta / float(reglages["jete_s"]), 1.0)
		joueur.global_position = vol[0].lerp(vol[1], vol[2]) + Vector3.UP * sin(vol[2] * PI) * 1.5
		joueur.velocity = Vector3.ZERO
		if vol[2] >= 1.0:
			_vols.erase(joueur)


func _au_pas(case: Vector2i) -> Vector3:
	var ici := monde.to_global(_dans_le_monde(case))
	return Vector3(ici.x, hauteur_du_sol(ici), ici.z)


static func _dans_le_monde(case: Vector2i) -> Vector3:
	return Vector3(case.x + DECALE.x, 0.0, case.y + DECALE.y) * PAS_M


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# Le secteur de chaque élément se peint sur les cases elles-mêmes : une image posée
# par-dessus cacherait les trous. Chacun entoure son arche : il tourne avec sa dalle.
func _repeindre() -> void:
	_peints = elements.duplicate()
	for case: Vector2i in haut.cases():
		haut.peindre(case, haut.teintes[posmod(case.x + case.y, haut.teintes.size())])
	var arches: Dictionary = ReglagesBossFinal.lire("decor")["arches"]
	var rayon: float = reglages["rayon_dalle_m"]
	for case: Vector2i in bas.cases():
		var teinte: Color = bas.teintes[posmod(case.x + case.y, bas.teintes.size())]
		var ici := bas.milieu(case)
		var element := _arche_la_plus_proche(ici)
		if element in elements:
			# De plus en plus près de l'arche : ni ligne vers le milieu, ni ligne entre deux voisins.
			var part := smoothstep(rayon * PART_SOMBRE, rayon * 0.85, Vector2(ici.x, ici.z).length())
			part *= smoothstep(0.0, FONDU_M, _marge(ici, element))
			# La même poussière que sur la pierre de l'arche : givre, sable, cendre.
			var poussiere := Color(str(arches[element]["poussiere"]))
			teinte = teinte.lerp(poussiere / maxf(poussiere.r, maxf(poussiere.g, poussiere.b)), 0.45 * part)
		bas.peindre(case, teinte)
	for element in elements:
		var secteur := _neant.get_node_or_null("Secteur_" + element)
		if secteur != null:
			for enfant in secteur.get_children():
				if enfant is MeshInstance3D:
					enfant.visible = false
