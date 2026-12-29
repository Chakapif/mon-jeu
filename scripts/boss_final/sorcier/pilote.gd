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
## Il joue comme un bon joueur : un quart de seconde pour réagir, un gong visé à peu près. Il
## place les zones (pilote_sol.gd) : il les attire loin du chemin de la prochaine arche.
##
## Pour savoir si le combat est assez dur, le rendre maladroit : il voit chaque danger en
## retard, et rate un geste de temps en temps. Il doit alors perdre le plus souvent.
## Le gong, lui, s'attend : il le vise, à « erreur_au_gong_s » près.
##     pilote.retard_s = 0.4
##     pilote.part_ratee = 0.2
##
## Les plateformes : le mannequin de l'ossature. Pour une vraie, donner son pilote :
##     pilote.plateformes["feu"] = func(delta): ...

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const FantomeSimple := preload("res://scripts/boss_final/ossature/fantome_simple.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const PiloteSol := preload("res://scripts/boss_final/sorcier/pilote_sol.gd")
const Incantation := preload("res://scripts/gestes/incantation_regard.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Etape := CombatFinal.Etape
## Ce qui rend le plus par seconde d'abord. Avec un arc, « coup_puissant » tire.
const SORTS := ["foudre", "boule_de_feu", "coup_puissant", "lancer_poignards"]
const A_PLAT := Vector3(1, 0, 1)
const COURSE := 10.0        # m/s
const REFLEXE_S := 0.35     # ce qu'il garde d'avance sur un danger
const PARADE_S := 0.3       # le bouclier se lève à ce moment avant le coup
const DASH_S := 0.32        # et il dashe à ce moment avant de toucher le sol, après une bascule
const DASH_M := 6.0
const SAUT_S := 0.35        # il saute à ce moment avant que le cercle de lances n'arrive
const BONNE_DISTANCE := 12.0
const VUE_RAD_S := 2.5
const DEMI_TOUR_RAD_S := 14.0
const DEVANT_LE_COFFRE_S := 1.5  # il le regarde avant de l'ouvrir
const MARGE_M := 0.7         # autour du coup d'un fantôme
const PLONGEE_DEG := -30.0
const SAUT_M := 7.0          # d'un appui à l'autre, un saut sûr
const APPUIS_M := 1.3        # d'une case sûre à l'autre, ce qui s'ajoute au plus large trou qu'il passe
const RETENUE := 0.03        # si près de la barrière (part de la vie du Sorcier), il regarde où est l'arche
const RETENUE_MAX_S := 90.0 # au-delà, il se résigne : coupé de l'arche, le dernier coup du duel perd le combat
const PRES_DE_LA_FIN := 0.08 # à cette part de sa vie de la barrière, il va au pied de l'arche : ce sol-là ne casse jamais
const ISOLE_A := 0.65        # part de la dalle : au-dessus, il ne reste presque aucun îlot
const PATIENCE_S := 6.0      # au pied de l'arche, il laisse au Sorcier ce temps pour revenir à portée
const BEAUCOUP_DE_SOL := 0.5 # part de la dalle : tant qu'il en reste autant, il se bat de près
const DE_LOIN_M := 32.0      # ensuite, tant que ses sorts portent, il ne court pas après lui
const LARGE_M := 2.0         # du sol tout autour de l'endroit où il retombe : il glisse encore un peu
const PEU_DE_SORTIES := 3    # sur douze : moins, un coup qui tombe sur lui le touche
const OMBRE_M := 1.4         # de part et d'autre d'un tir que son ombre va refaire
const A_L_AISE_M := 6.0     # il se rapproche d'autant de plus que la portée de ses sorts
const PLACE_TOUTES_LES_S := 0.8  # il revoit alors où faire tomber les prochaines zones
const ALLER_LOIN_M := 16.0   # jusqu'où il va chercher cette place
const PLACES_REVUES := 4     # les meilleures, qu'il regarde de plus près
const PAS_EN_PLUS := 0.8     # ce que coûte un mètre à courir, contre une case de sol
const ZONES := { "lances": 0.2, "croix": 0.2, "implosion": 0.2, "rayon": 0.4 }  # ce qui sort, et combien
const PLUS_LARGE_M := 0.6    # au bord d'une zone, le sol qui reste ne porte plus personne
const HAUT_DE_L_ECRAN_DEG := 27.0  # la caméra voit à 35° au-dessus de son axe ; en haut, sa barre de vie
const MANA_GARDEE := 35     # jamais dépensée en sorts : sans elle, plus de parade ni de dash

## Faux : il ne pense pas au sol que ses zones vont détruire (pour comparer).
var se_place := true
## Le temps qu'il met à réagir à ce qu'il voit, et la part des gestes qu'il ne fait pas.
var retard_s := 0.25
var part_ratee := 0.0
## Il voit l'œil s'ouvrir et se prépare au gong : son erreur de temps, en plus ou en moins.
var erreur_au_gong_s := 0.2
## Les gestes qu'il a ratés exprès.
var rates: Array = []
## Les secondes où il a gardé ses coups, faute de pouvoir atteindre l'arche.
var retenue_s := 0.0
## Ce qu'il fait en ce moment contre le Sorcier, en un mot, pour les mesures.
var occupation := ""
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
var _avant_place := 0.0
var _sauts := {}            # portée -> les sauts d'une case à l'autre, par-dessus un trou
var _dash_au_vol := false   # le trou est trop large pour un saut seul
var _pilote_sol: PiloteSol
var _presse := false        # il fuit : droit devant, en sautant et en dashant par-dessus un trou
var _dash_permis := false   # rien ne le menace : il peut le dépenser en l'air pour passer un trou
var _mes_tirs: Array = []   # [d'où, vers où, quand, combien de bascules] : son ombre les refera
var _mes_pas: Array = []    # [où, quand, combien de bascules] : elle repassera par là
var _retenu := false        # il garde ses derniers coups : l'arche est hors d'atteinte
var _retenu_s := 0.0
var _sol_vu := []           # [la dalle, ses changements] : le sol quand il a regardé l'arche
var _avant_arche := 0.0
var _vers_l_arche := Vector3.INF
var _zones_vues := [-1, 0, ""]  # [la bascule, combien de zones depuis, la dernière vue]
var _offrande := Vector3.INF  # la place où attendre la prochaine zone, pour perdre peu de sol
var _d_ou_tirer := Vector3.INF  # la place d'où il pourra toucher le Sorcier, INF s'il le peut d'ici
var _avant_tir := 0.0
var _patience := 0.0
var _retour := Vector3.INF  # le sol relié à l'arche qu'il rejoint
var _avant_retour := 0.0
var _dos := INF             # cap de la vue pendant le gong, INF sinon
var _bord := Vector3.INF    # où il court pendant que l'œil s'ouvre
var _vue_tenue := false
var _carte := AStarGrid2D.new()
var _carte_de := []         # le sol que montre _carte
var _depuis_la_fin := 0.0
var _saut_prevu := []       # [case d'où sauter, case où arriver, case voulue]
var _sans_saut := []        # [case, case voulue, portées] : aucun saut n'y mène, sur ce sol
var _elan := false          # il court vers le trou pour sauter
var _heure := 0.0
var _signes := {}           # signe d'un danger -> [quand il l'a vu, s'il va rater ce geste]
var _gongs := 0
var _avant_le_gong := 0.0
var _demi_tour_a := 0.0     # secondes après le gong (négatif : avant)
var _oublie_le_gong := false
var _hasard := RandomNumberGenerator.new()  # à lui : le combat, lui, tire les mêmes attaques


func _init(joueur: CharacterBody3D, combat_final: CombatFinal) -> void:
	_joueur = joueur
	_combat = joueur.get_node("CombatJoueur")
	_final = combat_final
	_hasard.seed = randi()
	_combat.capacite_appliquee.connect(_retenir_mon_tir)


func jouer(delta: float) -> void:
	_heure += delta
	_relacher_le_saut()
	_vue_tenue = false
	if not _final.en_cours() or not OutilsJoueur.vivant(_joueur):
		_vider_le_coffre(delta)
		return
	_depuis_la_fin = 0.0
	_presse = false
	_compter_les_zones()
	_dash_permis = false
	if _pilote_sol == null or _pilote_sol.terrain != _terrain():
		_pilote_sol = PiloteSol.new(_terrain())  # un nouvel essai a de nouvelles dalles
	var regarde := Vector3.INF
	if _final.etape != Etape.PLATEFORME and _se_recevoir(delta):
		_tourner_la_vue(_final.sorcier.global_position, delta)
		_incliner_la_vue(delta)
		return
	if _final.etape in [Etape.BARRIERE, Etape.PLATEFORME, Etape.RETOUR]:
		_retenu = false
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
			if _final.barriere.visible and _final.barriere._matiere.albedo_color.g > 0.8 and _reagit("explosion %d" % _final._tour):
				_combat.lancer("blocage")  # elle jaunit une seconde avant d'éclater
		Etape.FIN:
			_arreter()  # la vue se tourne toute seule vers la scène
			return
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
	occupation = "porté" if sorcier.terrain.en_retournement else "fuit"
	if sorcier.terrain.en_retournement:
		_reagit("chute %d" % (sorcier.terrain.fois + 1))  # il sait déjà qu'il va tomber
		_arreter()
		_atterrissage = Vector3.INF
		_avant_arche = 0.0
		return
	var avant_parade := _avant_le_jaune()
	if avant_parade <= PARADE_S and not _combat.bouclier_leve():
		_combat.lancer("blocage")  # tenu 2 s : il arrête aussi la seconde griffe
	if _fuir_son_regard(delta):
		occupation = "regard"
		return
	var avant_geste := _avant_le_geste()
	if avant_geste <= 0.0 and sorcier._attaque == "cercle" and _joueur.is_on_floor():
		_sauter()
	var libre := minf(avant_parade - PARADE_S, avant_geste)
	_regarder_l_arche(sorcier, delta)
	_designer(sorcier)
	var dangers := _dangers()
	var delai := _delai(_joueur.global_position, dangers)
	_presse = delai < INF
	if _retenu and _combat.incante():
		_tenir("avancer", true)  # un pas annule le sort : il aurait dressé la barrière
		return
	if _retenu and delai == INF and _atterrissage == Vector3.INF:
		occupation = "se retient"
		if _plat(_vers_l_arche - _joueur.global_position).length() < 0.8:
			_arreter()
		else:
			_aller(_vers_l_arche)
		return
	if delai == INF and _atterrissage == Vector3.INF and (_rejoindre_le_bon_sol(delta) or _se_rapprocher(sorcier, delta)):
		occupation = "rejoint"
		_attaquer(sorcier, 0.0)
		return
	var loin: bool = _plat(sorcier.global_position - _joueur.global_position).length() > _assez_pres()
	if delai == INF and not loin and _atterrissage == Vector3.INF:
		# Au dernier assaut, dix secondes : le sol ne servira plus, chaque sort compte.
		if se_place and _final.etape != Etape.DERNIER_DUEL and _aller_se_placer(sorcier, delta):
			occupation = "se place"
			_attaquer(sorcier, 0.0)
			return
		occupation = "incante" if _combat.incante() else "sur place"
		_arreter()
		_attaquer(sorcier, libre)
		return
	_offrande = Vector3.INF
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
		_attaquer(sorcier, minf(delai - trajet, libre))
		if _combat.incante():
			return
	_aller(_but)
	if delai < trajet - REFLEXE_S and _joueur.is_on_floor() and _chemin_libre(_joueur.global_position, _joueur.global_position + _joueur.devant() * 7.0):
		_combat.lancer("dash")
	_attaquer(sorcier, 0.0)


# Son morceau de sol n'est plus relié à l'arche, sur cette dalle ou sur celle d'en face : plus il
# attend, plus les trous s'élargissent. Il y retourne tout de suite, un dash en plein saut s'il
# le faut. Vrai tant qu'il y va.
func _rejoindre_le_bon_sol(delta: float) -> bool:
	_avant_retour -= delta
	if not se_place or _combat.incante() or not _joueur.is_on_floor() or _terrain().parts()[0] > ISOLE_A or _trou_permis() <= 0.0:
		_retour = Vector3.INF
		return false
	if _avant_retour <= 0.0:
		_avant_retour = PLACE_TOUTES_LES_S
		_retour = _bon_sol_le_plus_proche()
	if _retour == Vector3.INF or _plat(_retour - _joueur.global_position).length() < 0.8:
		return false
	_dash_permis = true
	_aller(_retour)
	return true


# D'abord relié des deux côtés ; sinon sur la dalle d'en face, où la bascule le mettra ; sinon ici.
# INF : il y est déjà, ou rien n'est à sa portée.
func _bon_sol_le_plus_proche() -> Vector3:
	var terrain := _terrain()
	var ici := _joueur.global_position
	if _prochaine_arche() == Vector3.INF or _ecart_du_bon_sol(ici) == 0.0:
		return Vector3.INF
	var cases := terrain.cases_sures(terrain.bas)
	var depart: Variant = terrain._la_plus_proche(cases, ici)
	if depart == null:
		return Vector3.INF
	var a_portee: Array = terrain._groupe_de(cases.duplicate(), depart, false, OutilsJoueur.elan_du_dash(_joueur, INF))
	var en_bas := _pilote_sol.reliees(terrain.bas, _prochaine_arche())
	var en_haut := _pilote_sol.reliees(terrain.haut, _prochaine_arche(terrain.haut))
	for assez: Callable in [
			func(case: Vector2i) -> bool: return en_bas.has(case) and en_haut.has(case),
			func(case: Vector2i) -> bool: return en_haut.has(case),
			func(case: Vector2i) -> bool: return en_bas.has(case)]:
		if assez.call(depart):
			return Vector3.INF
		var bonnes := a_portee.filter(assez)
		if not bonnes.is_empty():
			return terrain._au_pas(terrain._la_plus_proche(bonnes, ici))
	return Vector3.INF


# Trop loin, ou une arche entre eux : aucun sort ne part. Comme un joueur, il va d'îlot en îlot
# jusqu'à la place la plus proche d'où il le touche. Vrai tant qu'il y va.
func _se_rapprocher(sorcier: Node3D, delta: float) -> bool:
	_avant_tir -= delta
	if _au_pied_de_l_arche(sorcier):
		_patience += delta
		if _patience < PATIENCE_S:
			return false
	else:
		_patience = 0.0
	if _combat.incante() or not _joueur.is_on_floor():
		return false
	if _avant_tir <= 0.0:
		_avant_tir = PLACE_TOUTES_LES_S
		_d_ou_tirer = Vector3.INF if _touche_depuis(_joueur.global_position, sorcier, 0.0) else _place_pour_tirer(sorcier)
	if _d_ou_tirer == Vector3.INF:
		return false
	_aller(_d_ou_tirer)
	return true


# La fin du duel approche, et il est là d'où il passera l'arche.
func _au_pied_de_l_arche(sorcier: Node3D) -> bool:
	return _finit_le_duel(sorcier) and _plat(_prochaine_arche() - _joueur.global_position).length() < 8.0


func _finit_le_duel(sorcier: Node3D) -> bool:
	return se_place and _prochaine_arche() != Vector3.INF and _reste_du_duel(sorcier) < PRES_DE_LA_FIN


func _touche_depuis(ici: Vector3, sorcier: Node3D, marge: float) -> bool:
	var portee := float(Catalogue.capacite_selon_arme(SORTS[0], _personnage().equipement.obtenir("arme"))["portee"])
	return ici.distance_to(sorcier.global_position) - sorcier.rayon_corps <= portee - marge \
		and Explosion.voit(_joueur.get_parent(), ici + _combat.HAUTEUR_TIR, sorcier.global_position + _combat.HAUTEUR_TIR, sorcier)


# INF : le sol qu'il peut rejoindre n'en a pas.
func _place_pour_tirer(sorcier: Node3D) -> Vector3:
	var terrain := _terrain()
	var ici := _joueur.global_position
	var cases := terrain.cases_sures(terrain.bas)
	var depart: Variant = terrain._la_plus_proche(cases, ici)
	if depart == null:
		return Vector3.INF
	var places: Array = terrain._groupe_de(cases.duplicate(), depart).map(terrain._au_pas)
	places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(ici) < b.distance_squared_to(ici))
	for place: Vector3 in places:
		if _touche_depuis(place, sorcier, A_L_AISE_M):
			return place
	# Aucune n'est assez près : au moins celle qui l'est le plus.
	var mieux := terrain.place_a_portee(sorcier.global_position, ici)
	return mieux if _plat(mieux - ici).length() > 1.0 else Vector3.INF


# Il tombe d'une bascule : il se dirige vers du sol libre, et dashe juste avant de toucher.
func _se_recevoir(delta: float) -> bool:
	var reste := _terrain().reception.avant_de_toucher(_joueur)
	if reste == INF:
		return false
	if _avant_le_jaune() <= PARADE_S and not _combat.bouclier_leve():
		_combat.lancer("blocage")
	_atterrissage = Vector3.INF
	var ici := _joueur.global_position * A_PLAT + Vector3.UP * _terrain().global_position.y
	var dangers := _dangers()
	_avant_choix -= delta
	if _but == Vector3.INF or _avant_choix <= 0.0:
		_but = _meilleure_place(dangers, LARGE_M)
		_avant_choix = 0.2
	_courir(_but, 0.5)
	if reste <= DASH_S and _reagit("chute %d" % _terrain().fois) and not _combat.dashe():
		var mieux := INF
		for i in 16:
			var sens := Vector3.BACK.rotated(Vector3.UP, TAU * i / 16.0)
			var prix := _cout(ici + sens * DASH_M, dangers, LARGE_M)
			if prix < mieux:
				mieux = prix
				_joueur.cap = atan2(sens.x, sens.z)
		_combat.lancer("dash")
	return true


# Ses zones tombent où il se tient : entre deux, il va là où elles détruiront le moins de
# sol, au bord ou contre un trou. Vrai tant qu'il y va.
func _aller_se_placer(sorcier: Node3D, delta: float) -> bool:
	_avant_place -= delta
	if sorcier._sorte == "rouge" or sorcier.moment != sorcier.Moment.COMBAT or _combat.incante() or not _joueur.is_on_floor():
		_offrande = Vector3.INF
		return false
	if _avant_place <= 0.0:
		_avant_place = PLACE_TOUTES_LES_S
		_offrande = _place_a_offrir(sorcier)
	if _offrande == Vector3.INF or _plat(_offrande - _joueur.global_position).length() < 0.8:
		return false
	_aller(_offrande)
	return true


func _place_a_offrir(sorcier: Node3D) -> Vector3:
	var terrain := _terrain()
	var ici := _joueur.global_position
	if _finit_le_duel(sorcier) and _pilote_sol.mene_a(terrain.bas, _prochaine_arche(), ici):
		return _prochaine_arche()
	var places: Array = []  # [prix, place]
	var en_face := terrain.cases_sures(terrain.haut)
	for case: Vector2i in terrain.cases_sures(terrain.bas):
		if case.x % 2 != 0 or case.y % 2 != 0 or not en_face.has(case):  # la prochaine bascule n'attend pas
			continue
		var place := terrain._au_pas(case)
		var loin := _plat(place - ici).length()
		if loin <= ALLER_LOIN_M:
			places.append([_prix_d_une_place(sorcier, place) + loin * PAS_EN_PLUS, place])
	places.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var choisie := Vector3.INF
	var moindre := _prix_d_une_place(sorcier, ici) + _prix_du_risque(sorcier, ici) - 4.0  # pas la peine de bouger pour si peu
	var revues := 0
	for place: Array in places:
		if revues == PLACES_REVUES or place[0] >= moindre:
			break
		if not _pilote_sol.droit(ici, place[1], _trou_permis()):
			continue
		revues += 1
		var prix: float = place[0] + _prix_du_risque(sorcier, place[1])
		if prix < moindre:
			moindre = prix
			choisie = place[1]
	return choisie


# Ce qu'il perdrait à attendre là la prochaine zone : le sol qui tombera sur la dalle où elle
# viendra, surtout celui qui mène aux arches à venir ; et ses sorts, s'il est trop loin de lui.
func _prix_d_une_place(sorcier: Node3D, ici: Vector3) -> float:
	var terrain := _terrain()
	var prix := 0.0
	var arches := _arches_a_venir()
	var dalles := _ou_tombera_la_prochaine()
	for attaque: String in ZONES:
		var tombent := _ce_que_prendrait(attaque, sorcier, ici)
		for dalle: Node3D in dalles:
			prix += ZONES[attaque] * dalles[dalle] * _pilote_sol.valeur_de(tombent, _pilote_sol.a_garder(dalle, terrain.global_position, arches))
	return prix + maxf(_plat(ici - sorcier.global_position).length() - _assez_pres(), 0.0) * 4.0


# Un îlot d'où l'on ne peut plus fuir ; pas de sol en face ; coupé de l'arche de ce duel, déjà, ou
# si telle attaque tombe là.
func _prix_du_risque(sorcier: Node3D, ici: Vector3) -> float:
	var terrain := _terrain()
	var prix := _ecart_du_bon_sol(ici) + maxi(PEU_DE_SORTIES - _pilote_sol.sorties(ici, _trou_permis()), 0) * 12.0
	if not Terrain.entoure(terrain.haut, terrain.haut.to_local(ici)):
		prix += 15.0
	var dalles := _ou_tombera_la_prochaine()
	for attaque: String in ZONES:
		var tombent := _ce_que_prendrait(attaque, sorcier, ici)
		for dalle: Node3D in dalles:
			if dalles[dalle] > 0.2 and _pilote_sol.couperait(tombent, dalle, _prochaine_arche(dalle), ici):
				prix += ZONES[attaque] * dalles[dalle] * PiloteSol.COUPE
	return prix


# Il a vu ces attaques cent fois : il sait ce que chacune prend, et que le Sorcier vient à lui.
func _ce_que_prendrait(attaque: String, sorcier: Node3D, ici: Vector3) -> Dictionary:
	var vers := _plat(ici - sorcier.global_position)
	var pas: Dictionary = sorcier.reglages["deplacement"]
	var pres := float(pas["distance"]) + float(pas["distance_par_metre"]) * float(sorcier.taille)
	var depart := ici - vers.normalized() * minf(vers.length(), pres)
	var sens := vers.normalized() if vers.length() > 0.5 else Vector3.BACK
	var magie: Node3D = sorcier.magies[sorcier._magie_de[attaque]]
	var fiche: Dictionary = magie.reglages[attaque]
	match attaque:
		"implosion":
			return _pilote_sol.cases_de([], [[ici, magie.a_sa_taille(fiche, "rayon") + PLUS_LARGE_M]])
		"rayon":
			return _pilote_sol.cases_de([[depart, depart + sens * float(fiche["longueur"]), magie.a_sa_taille(fiche, "largeur") + PLUS_LARGE_M * 2.0]], [])
	var long: float = magie.a_sa_taille(fiche, "longueur")
	var large: float = magie.a_sa_taille(fiche, "largeur") + PLUS_LARGE_M * 2.0
	var bandes := []
	if attaque == "lances":
		for i in int(fiche["nombre"]):
			var de_cote := deg_to_rad(float(fiche["ecart_deg"])) * (i - (int(fiche["nombre"]) - 1) / 2.0)
			bandes.append([depart, depart + sens.rotated(Vector3.UP, de_cote) * long, large])
	else:
		for i in 2:
			var branche := sens.rotated(Vector3.UP, PI / 2.0 * i) * long
			bandes.append([ici - branche, ici + branche, large])
	return _pilote_sol.cases_de(bandes, [])


# Il compte les zones qu'il voit s'annoncer depuis la dernière bascule.
func _compter_les_zones() -> void:
	var sorcier: Node3D = _final.sorcier
	if sorcier == null or not "terrain" in sorcier:
		return
	if _zones_vues[0] != sorcier.terrain.fois:
		_zones_vues = [sorcier.terrain.fois, 0, _zones_vues[2]]
	if sorcier._sorte == "rouge" and ZONES.has(sorcier._attaque):
		var elle := "%s %d" % [sorcier._attaque, sorcier._faites[sorcier._attaque]]
		if elle != _zones_vues[2]:
			_zones_vues = [sorcier.terrain.fois, _zones_vues[1] + 1, elle]


# dalle -> la chance que la prochaine zone y tombe. Le Sorcier casse le sol dès qu'il arrive sur
# une dalle, rarement deux fois de suite, et toujours la moins cassée des deux : ça se voit.
func _ou_tombera_la_prochaine() -> Dictionary:
	var terrain := _terrain()
	var restes := terrain.parts()
	if terrain.eclaire() or restes[0] < restes[1] - 0.02 or _zones_vues[1] > 1:
		return {terrain.haut: 1.0}
	if _zones_vues[1] == 0:
		return {terrain.bas: 1.0, terrain.haut: 0.2}
	return {terrain.bas: 0.4, terrain.haut: 0.6} if _final.regles.poses.size() < 2 else {terrain.bas: 0.1, terrain.haut: 0.9}


# Le pied de chacune, sur notre dalle, dans l'ordre où elles s'allumeront.
func _arches_a_venir() -> Array:
	var arches: Node = _final.sorcier.arches
	var element := _final.regles.suivant()
	if element == "":
		return []
	return ReglagesBossFinal.ELEMENTS.slice(ReglagesBossFinal.ELEMENTS.find(element)).map(
		func(lui: String) -> Vector3: return arches.seuil(arches.de(_terrain().bas, lui)))


# Coupé de l'arche sur cette dalle, ou sur celle où la prochaine bascule le mettra.
func _ecart_du_bon_sol(ici: Vector3) -> float:
	var terrain := _terrain()
	var ecart := 0.0
	for dalle: Node3D in [terrain.bas, terrain.haut]:
		if not _pilote_sol.mene_a(dalle, _prochaine_arche(dalle), ici):
			ecart += 30.0
	return ecart


# Tant qu'il reste du sol, de près : tous ses sorts portent. Ensuite, d'îlot en îlot, courir après
# le Sorcier coûte plus de sol et de coups que ça ne rapporte.
func _assez_pres() -> float:
	return BONNE_DISTANCE + 8.0 if _terrain().parts()[0] > BEAUCOUP_DE_SOL else DE_LOIN_M


# Ce qui lui reste avant la barrière, en part de sa vie : sa barre le montre.
func _reste_du_duel(sorcier: Node3D) -> float:
	return float(sorcier.personnage.obtenir_pv() - sorcier.plancher) / sorcier.personnage.obtenir_pv_max()


# Devant l'arche qui s'allumera à la fin de ce duel : les esprits viennent toujours dans le
# même ordre. INF au dernier duel. Coupée du reste, on n'y va plus : rien ne comble un trou.
func _prochaine_arche(dalle: Node3D = _terrain().bas) -> Vector3:
	var element := _final.regles.suivant()
	var arches: Node = _final.sorcier.arches
	return arches.seuil(arches.de(dalle, element)) if element != "" else Vector3.INF


# Le dernier coup d'un duel dresse la barrière, et plus rien ne se retourne : coupé de l'arche,
# il y resterait. Il garde donc ce coup, et cherche une place qui sera du bon côté sur l'autre
# dalle, après la bascule ; sinon, la plus proche de l'arche.
func _regarder_l_arche(sorcier: Node3D, delta: float) -> void:
	var element := _final.regles.suivant()
	if not se_place or element == "" or _reste_du_duel(sorcier) > RETENUE:
		_retenu = false
		_retenu_s = 0.0
		return
	_retenu_s += delta if _retenu else 0.0
	retenue_s += delta if _retenu else 0.0
	_avant_arche -= delta
	var sol := [_terrain().bas, _terrain().bas.changements]
	if sol != _sol_vu:
		_sol_vu = sol
		_avant_arche = 0.0  # du sol vient de tomber : le chemin aussi, peut-être
	if _avant_arche > 0.0 or not _joueur.is_on_floor():
		return
	_avant_arche = PLACE_TOUTES_LES_S
	var ici := _joueur.global_position
	var dash := OutilsJoueur.elan_du_dash(_joueur, INF)
	_retenu = _retenu_s < RETENUE_MAX_S and sorcier.arches.acces(element, ici, dash) == "hors d'atteinte"
	if not _retenu:
		return
	var terrain := _terrain()
	var devant := _prochaine_arche()
	var en_face := terrain.cases_sures(terrain.haut)
	var arrivee: Variant = terrain._la_plus_proche(en_face, devant)
	var bonnes := {}
	for case: Vector2i in terrain._groupe_de(en_face.duplicate(), arrivee, false, dash) if arrivee != null else []:
		bonnes[case] = true
	var depart: Variant = terrain._la_plus_proche(terrain.cases_sures(terrain.bas), ici)
	var miennes: Array = terrain._groupe_de(terrain.cases_sures(terrain.bas).duplicate(), depart, false) if depart != null else []
	var communes := miennes.filter(func(case: Vector2i) -> bool: return bonnes.has(case))
	if not communes.is_empty():
		_vers_l_arche = terrain._au_pas(terrain._la_plus_proche(communes, ici))
	else:
		_vers_l_arche = terrain.place_a_portee(devant, ici)
	if _vers_l_arche == Vector3.INF:
		_vers_l_arche = ici


# Voit-il ce danger, et fait-il le geste ? Un même signe, une même réponse. À demander dès
# que le danger se voit : son retard part de là.
func _reagit(signe: String) -> bool:
	if retard_s <= 0.0 and part_ratee <= 0.0:
		return true
	if not _signes.has(signe):
		_signes[signe] = [_heure, _hasard.randf() < part_ratee]
		if _signes[signe][1]:
			rates.append(signe)
	return not _signes[signe][1] and _heure - float(_signes[signe][0]) >= retard_s


func _signe_de_l_attaque() -> String:
	var sorcier: Node3D = _final.sorcier
	# Les deux temps de la croix se lisent l'un après l'autre.
	return "%s %d.%d" % [sorcier._attaque, sorcier._faites[sorcier._attaque], sorcier.coup if sorcier._attaque == "croix" else 0]


# Courir au bord, puis lui tourner le dos avant la fin du gong : tout ce que montre l'écran
# tombe, et au bord il ne montre presque rien de la dalle.
func _fuir_son_regard(delta: float) -> bool:
	var incantation: Incantation = _final.sorcier.magies["neant"].incantation
	if not incantation.en_cours():
		_dos = INF
		_bord = Vector3.INF
		_avant_le_gong = 0.0
		return false
	var avant_le_gong: float = float(incantation.reglages["ouverture_s"]) - incantation._temps
	if incantation.phase == Incantation.Phase.OUVERTURE and avant_le_gong > _avant_le_gong:
		_prevoir_son_demi_tour()  # l'œil vient de s'ouvrir
		_bord = _bord_le_plus_proche() if se_place else Vector3.INF
	_avant_le_gong = avant_le_gong
	var depuis_le_gong: float = incantation._temps if incantation.phase == Incantation.Phase.RESONANCE else -avant_le_gong
	if _oublie_le_gong:
		return false
	var menace := _delai(_joueur.global_position, _dangers()) < INF  # un fantôme frappe aussi
	if depuis_le_gong < _demi_tour_a:
		if menace or _bord == Vector3.INF:
			return false
		_aller(_bord)
		return true
	_vue_tenue = true
	var vue: Node3D = _joueur.camera_rig
	if _dos == INF:
		var dehors := _plat(_joueur.global_position - _final.sorcier.global_position)
		_dos = atan2(dehors.x, dehors.z) + PI
	vue.rotation.y = rotate_toward(vue.rotation.y, _dos, DEMI_TOUR_RAD_S * delta)
	if menace:
		return false  # il esquive sans tourner la vue
	if _atterrissage != Vector3.INF:
		_aller(_atterrissage)
	else:
		_arreter()
		_joueur.cap = vue.rotation.y + PI
	return true


# Le bord de la dalle qu'il rejoint sans sauter, au plus court.
func _bord_le_plus_proche() -> Vector3:
	var terrain := _terrain()
	var ici := _joueur.global_position
	var rayon := float(terrain.reglages["rayon_dalle_m"]) - 1.6
	var choisi := Vector3.INF
	var moindre := INF
	for i in 32:
		var point := terrain.global_position + Vector3.BACK.rotated(Vector3.UP, TAU * i / 32.0) * rayon
		if not Terrain.entoure(terrain.bas, terrain.bas.to_local(point)):
			continue
		var loin := _plat(point - ici).length() + (0.0 if _chemin_libre(ici, point) else 12.0) + _trop_pres_de_l_arche(point)
		if loin < moindre:
			moindre = loin
			choisi = point
	return choisi


# Tout ce qu'il verra tombera : pas devant la prochaine arche.
func _trop_pres_de_l_arche(point: Vector3) -> float:
	var devant := _prochaine_arche()
	return 25.0 * exp(-_plat(point - devant).length() / 8.0) if devant != Vector3.INF else 0.0


# Un gong s'attend, contrairement à un coup : il ne réagit pas en retard, il vise plus ou
# moins juste.
func _prevoir_son_demi_tour() -> void:
	_gongs += 1
	_demi_tour_a = -0.1
	_oublie_le_gong = false
	if retard_s > 0.0 or part_ratee > 0.0:
		_demi_tour_a = _hasard.randf_range(-erreur_au_gong_s, erreur_au_gong_s)
		_oublie_le_gong = _hasard.randf() < part_ratee
		if _oublie_le_gong:
			rates.append("gong %d" % _gongs)


# Secondes avant le prochain coup à parer.
func _avant_le_jaune() -> float:
	var sorcier: Node3D = _final.sorcier
	var avant := INF
	var jaune: Array = sorcier.jaune_annoncee()
	if not jaune.is_empty() and _reagit("%s %d" % [jaune[0], sorcier._faites[jaune[0]]]):  # un seul geste pour deux griffes
		avant = jaune[1]
	for element: String in _final.fantomes.elements():
		var fantome: Fantome = _final.fantomes.de(element)
		if element in sorcier.reglages["rythme"]["fantomes_jaunes"] and not fantome is FantomeSimple \
				and fantome.en_attaque() and fantome._attente > 0.0 and _reagit("%s %d" % [element, _final.fantomes._rang]):
			avant = minf(avant, fantome._attente)
	return avant


# Secondes avant un geste qu'il ne peut pas faire plus tôt : sauter le cercle quand il arrive.
func _avant_le_geste() -> float:
	var sorcier: Node3D = _final.sorcier
	if sorcier._sorte == "rouge" and sorcier._attaque == "cercle" and _reagit(_signe_de_l_attaque()):
		return sorcier._reste - SAUT_S
	return INF


# Ce qu'il ne faut pas toucher : [est-ce que ce point est dedans ?, secondes avant].
func _dangers() -> Array:
	var sorcier: Node3D = _final.sorcier
	var terrain: Terrain = sorcier.terrain
	var liste := []
	if sorcier._sorte == "rouge" and _reagit(_signe_de_l_attaque()):
		match sorcier._attaque:
			"lances", "croix", "rayon":
				var plan: Terrain.Effondrement = sorcier.magies[sorcier._magie_en_cours].plan_annonce()
				if plan != null:
					liste.append([plan.emporte.bind(1.0), sorcier._reste])
			"implosion":
				var plan: Terrain.Effondrement = sorcier.magies["vide"].plan_annonce()
				if plan != null:
					liste.append([plan.emporte.bind(1.0), sorcier._reste])
				var fiche: Dictionary = sorcier.reglages["vide"]["implosion"]
				# Immobile, on se fait aspirer jusqu'au bout de l'annonce.
				var rayon: float = sorcier.magies["vide"].a_sa_taille(fiche, "rayon") + 1.0 + float(fiche["aspiration"]) * sorcier._reste
				liste.append([_dans_le_rond.bind(sorcier.magies["vide"]._centre,
					minf(rayon, float(fiche["portee_aspiration"]) + 0.5)), sorcier._reste])
				liste.append([_aspire_dans_un_trou.bind(sorcier.magies["vide"]._centre, fiche), 0.0])
	if terrain.eclaire() and _reagit("bascule %d" % terrain.fois):
		liste.append([_sans_dalle_au_dessus, sorcier._avant_bascule])
	var ton_ombre: Node3D = sorcier.magies["ombre"].ton_ombre
	if ton_ombre != null and ton_ombre.est_la() and ton_ombre.sur_la_dalle_de(_joueur):
		liste.append([_dans_le_rond.bind(ton_ombre._copie.global_position, 3.0), 0.0])
	for pas: Array in _pas_a_refaire(ton_ombre):
		liste.append([_dans_le_rond.bind(pas[0], OMBRE_M + 0.6), pas[1] - _heure])
	for tir: Array in _tirs_a_refaire(ton_ombre):
		liste.append([_sous_mon_tir.bind(tir), maxf(tir[2] - _heure, 0.0)])
	for element: String in _final.fantomes.elements():
		var fantome: Fantome = _final.fantomes.de(element)
		if fantome is FantomeSimple and fantome._repere != null:
			liste.append([_dans_le_rond.bind(fantome._repere.global_position, 4.8), maxf(fantome._attente, 0.0)])
		elif not fantome is FantomeSimple and fantome.en_attaque():
			var ses_dangers := _dangers_du_fantome(element, fantome)
			if not ses_dangers.is_empty() and _reagit("%s %d" % [element, _final.fantomes._rang]):
				liste.append_array(ses_dangers)
	return liste


# Elle repasse là où il était : rester sur place, ou revenir sur ses pas, c'est la toucher.
func _pas_a_refaire(ton_ombre: Node3D) -> Array:
	var fois := _terrain().fois
	if ton_ombre == null:
		_mes_pas.clear()
		return []
	if _mes_pas.is_empty() or _heure + float(ton_ombre._reglages["retard_s"]) - _mes_pas[-1][1] > 0.15:
		_mes_pas.append([_joueur.global_position, _heure + float(ton_ombre._reglages["retard_s"]), fois])
	_mes_pas = _mes_pas.filter(func(pas: Array) -> bool: return pas[1] >= _heure and pas[2] == fois)
	return _mes_pas.filter(func(pas: Array) -> bool: return pas[1] - _heure < 0.8)


# Il se souvient d'où il a tiré : son ombre le refera, au même endroit, dans la même direction. Un
# tir s'arrête sur le Sorcier.
func _retenir_mon_tir(capacite: Dictionary) -> void:
	var ton_ombre: Node3D = _final.sorcier.magies["ombre"].ton_ombre if _final.sorcier != null and "magies" in _final.sorcier else null
	if ton_ombre == null or not capacite.get("effet", "") in ["projectile", "eclair"]:
		return
	var vers := _plat(_final.sorcier.global_position - _joueur.global_position).normalized()
	_mes_tirs.append([_joueur.global_position, vers * float(capacite.get("portee", 0.0)),
		_heure + float(ton_ombre._reglages["retard_s"]), _terrain().fois])


# Ceux de la seconde qui vient, sur cette dalle-ci.
func _tirs_a_refaire(ton_ombre: Node3D) -> Array:
	var fois := _terrain().fois
	_mes_tirs = _mes_tirs.filter(func(tir: Array) -> bool: return ton_ombre != null and tir[2] > _heure - 0.05 and tir[3] == fois)
	return _mes_tirs.filter(func(tir: Array) -> bool: return tir[2] - _heure < 1.0)


func _sous_mon_tir(point: Vector3, tir: Array) -> bool:
	var bout: Vector3 = tir[0] + tir[1]
	var lui := Geometry3D.get_closest_point_to_segment(_final.sorcier.global_position, tir[0], bout)
	if _plat(lui - _final.sorcier.global_position).length() < _final.sorcier.rayon_corps:
		bout = lui
	return _plat(Geometry3D.get_closest_point_to_segment(point, tir[0], bout) - point).length() < OMBRE_M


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
		and not ver._rond.visible and not ver._corps.visible and _reagit("écoute %d" % _final.fantomes._rang)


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
func _meilleure_place(dangers: Array, large := 0.0) -> Vector3:
	var ici := _joueur.global_position
	var choisie := ici
	var moindre := _cout(ici, dangers, large)  # rester là peut être le mieux, le temps qu'un coup tombe
	for rayon: float in [2.0, 4.0, 6.5, 9.0, 13.0, 18.0]:
		for i in 20:
			var point := ici + Vector3.BACK.rotated(Vector3.UP, TAU * i / 20.0) * rayon
			var cout := _cout(point, dangers, large)
			if cout < moindre:  # un îlot d'où l'on ne peut plus fuir ne vaut rien
				cout += maxi(PEU_DE_SORTIES - _pilote_sol.sorties(point, _trou_permis()), 0) * 15.0
			if cout < moindre:
				moindre = cout
				choisie = point
	return choisie


func _cout(point: Vector3, dangers: Array, large := 0.0) -> float:
	var terrain := _terrain()
	if not Terrain.entoure(terrain.bas, terrain.bas.to_local(point)):
		return INF
	var ici := _joueur.global_position
	var cout := _plat(point - ici).length() * 1.5
	var a_lui := _plat(point - _final.sorcier.global_position).length()
	cout += (maxf(BONNE_DISTANCE - 3.0 - a_lui, 0.0) + maxf(a_lui - _assez_pres() + 5.0, 0.0)) * 2.0
	if terrain.parts()[0] > BEAUCOUP_DE_SOL:
		cout += maxf(_plat(point - terrain.global_position).length() - 16.0, 0.0) * 3.0
	if se_place:
		cout += _ecart_du_bon_sol(point)
	if _finit_le_duel(_final.sorcier):  # il s'écarte du coup, pas de l'arche
		cout += _plat(_prochaine_arche() - point).length() * 1.5
	if large > 0.0 and not terrain.tient(point, large):
		cout += 40.0
	var sans_saut := _chemin_libre(ici, point)
	var tout_droit := sans_saut or _pilote_sol.droit(ici, point, _trou_permis())
	for danger: Array in dangers:
		# Le coup le plus proche compte le plus : on a le temps d'éviter les autres ensuite.
		var poids := 2500.0 / maxf(float(danger[1]), 0.5)
		if danger[0].call(point):
			cout += poids
		elif _surpris_en_route(ici, point, danger) or not tout_droit and float(danger[1]) < 1.0:
			cout += poids / 2.0  # risqué (par où fera-t-il le tour ?), mais mieux que d'y rester
	if not tout_droit:
		cout += 60.0
	elif not sans_saut:
		cout += 10.0
	return cout


# Sera-t-il dedans quand le coup tombera ? À quelques mètres près : il peut être freiné,
# aspiré, ou courir plus vite avec ses bonus.
func _surpris_en_route(ici: Vector3, point: Vector3, danger: Array) -> bool:
	return [0.6, 0.8, 1.0, 1.2, 1.4].any(func(allure: float) -> bool:
		return danger[0].call(ici.move_toward(point, COURSE * allure * float(danger[1]))))


# [param temps] : ce qu'il a devant lui ; 0 : seulement les sorts lancés en courant.
func _attaquer(cible: Node3D, temps: float) -> void:
	if _retenu or not cible.touchable or _combat.en_action() or _combat.incante() or _combat.bouclier_leve():
		return
	var arme: String = _personnage().equipement.obtenir("arme")
	var distance: float = _plat(cible.global_position - _joueur.global_position).length()
	for sort: String in SORTS:
		var fiche := Catalogue.capacite_selon_arme(sort, arme)
		if _personnage().obtenir_mana() < int(fiche["cout_mana"]) + MANA_GARDEE:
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
	if _retenu:
		if ciblage.cible_actuelle() != null:
			ciblage.perdre()  # sinon l'arc continue tout seul
	elif cible.touchable and ciblage.cible_actuelle() != cible:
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


# Le combat est gagné : il marche jusqu'au coffre du Néant, l'ouvre et prend l'arc.
func _vider_le_coffre(delta: float) -> void:
	_depuis_la_fin += delta
	if not is_instance_valid(_final.coffre) or not OutilsJoueur.vivant(_joueur) or _depuis_la_fin < DEVANT_LE_COFFRE_S:
		lacher_tout()
		return
	var but: Node3D = _final.coffre
	for arme: Node3D in _final.coffre.armes:
		if arme.objet == "arc_neant":
			but = arme
	_tourner_la_vue(but.global_position, delta)
	if _courir(but.global_position, 1.8):
		but.toucher(_joueur)


# --- Bouger -------------------------------------------------------------------------

## Vers [param but] sans tomber : contourne les trous, saute quand il n'y a pas
## d'autre chemin. Vrai quand il y est.
func _aller(but: Vector3, pres := 0.5) -> bool:
	var ici := _joueur.global_position
	if _atterrissage != Vector3.INF:  # en l'air : on ne change pas d'avis
		if _joueur.is_on_floor() and _saut == 0:
			_atterrissage = Vector3.INF
			_saut_prevu.clear()
			_dash_au_vol = false
		else:
			_courir(_atterrissage, 0.3)
			if _dash_au_vol and not _joueur.is_on_floor():
				_dash_au_vol = false
				_combat.lancer("dash")
			return false
	if _plat(but - ici).length() <= pres:
		_arreter()
		return true
	if not _joueur.is_on_floor():  # il a sauté sur place : pas un pas au-dessus du vide
		if _sol(ici + _plat(but - ici).limit_length(1.5)):
			_courir(but, 0.1)
		else:
			_tenir("avancer", false)
		return false
	var etape := but if _chemin_libre(ici, but) or _presse and _pilote_sol.droit(ici, but, _trou_permis()) else _contourner(ici, but)
	var sens := _plat(etape - ici).normalized()
	if _joueur.is_on_floor() and not _sol(ici + sens * minf(1.2, _plat(etape - ici).length())):
		var bords := range(2, floori(_portees()[-1] * 2.0) + 1).map(func(i: int) -> float: return i * 0.5).filter(
			func(m: float) -> bool: return _sol(ici + sens * m) and _sol(ici + sens * (m + 0.8)))
		if bords.is_empty():
			_arreter(false)
			return false
		if bords[0] > SAUT_M + OutilsJoueur.elan_du_dash(_joueur, INF) and _sol(ici + sens * 0.5):
			_courir(etape, 0.1)  # le plus long saut se prend au ras du vide
			return false
		_dash_au_vol = bords[0] > SAUT_M
		if _dash_au_vol and _combat.recharge_restante("dash") > 0.0:
			_arreter(false)  # il l'attend au bord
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


# Le trou qu'il ose sauter en se battant. Aucun tant que tomber tue (sans l'Esprit du vent), ni
# pendant l'effondrement : il aspire aussi celui qui est en l'air, qui manque alors le bord.
func _trou_permis() -> float:
	if not "air" in _final.regles.poses or _final.sorcier._sorte == "rouge" and _final.sorcier._attaque == "implosion":
		return 0.0
	return PiloteSol.TROU_M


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


# Aucun chemin à pied : il va au bord du premier trou à passer, puis saute.
func _vers_un_saut(ici: Vector3, depart: Vector2i, fin: Vector2i, but: Vector3) -> Vector3:
	if _saut_prevu.is_empty() or _saut_prevu[2].distance_to(fin) > 3.0 \
			or _elan and _etape_a_pied(ici, depart, _saut_prevu[1]) != Vector3.INF:  # il est passé
		_elan = false
		var essai := [depart, fin, _portees()]
		if essai == _sans_saut:
			return but  # déjà cherché en vain : le refaire à chaque image prendrait des heures
		_saut_prevu = _chercher_un_saut(depart, fin)
		if _saut_prevu.is_empty():
			_sans_saut = essai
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


# Jusqu'où il saute : sans dash d'abord. Il le dépense en l'air, pour passer un trou plus large,
# quand rien ne le menace ou quand la barrière est levée : plus rien n'attaque. Alors, en dernier
# recours, il tente le plus long saut qu'il sache faire : rester là, c'est perdre aussi.
func _portees() -> Array:
	var barriere: bool = _final.etape == Etape.BARRIERE
	var dash := OutilsJoueur.elan_du_dash(_joueur, INF) if barriere or _dash_permis else 0.0
	if dash <= 0.0:
		return [SAUT_M]
	return [SAUT_M, SAUT_M + dash] + ([OutilsJoueur.plus_long_saut(_joueur) + APPUIS_M] if barriere else [])


# Le premier saut du chemin : [case d'où il part, case où il arrive, fin]. Une fois par trou,
# pas à chaque image.
func _chercher_un_saut(depart: Vector2i, fin: Vector2i) -> Array:
	for portee: float in _portees():
		var trouve := _chercher_un_saut_de(portee, depart, fin)
		if not trouve.is_empty():
			return trouve
	return []


# Celui du chemin qui en demande le moins, puis du plus court.
func _chercher_un_saut_de(portee: float, depart: Vector2i, fin: Vector2i) -> Array:
	var ici := _a_pied_depuis({depart: 0.0})
	var la_bas := _a_pied_depuis({fin: 0.0})
	while true:
		var meilleur := []
		var prix := INF
		var entre := {}  # les cases d'où un seul saut mène là-bas
		for case: Vector2i in la_bas:
			for saut: Vector2i in _sauts_depuis(case, portee):
				var bord := case + saut
				if not _libre(bord) or la_bas.has(bord):
					continue
				var reste: float = la_bas[case] + saut.length() * 2.0
				entre[bord] = minf(entre.get(bord, INF), reste)
				if ici.has(bord) and ici[bord] + reste < prix:
					prix = ici[bord] + reste
					meilleur = [bord, case, fin]
		if not meilleur.is_empty() or entre.is_empty():
			return meilleur
		la_bas.merge(_a_pied_depuis(entre))  # encore un trou avant ces morceaux de sol
	return []


# Les sauts possibles depuis cette case : au milieu du sol, sauter ne mène nulle part de plus.
func _sauts_depuis(case: Vector2i, portee: float) -> Array:
	if not _sauts.has(portee):
		_sauts[portee] = []
		for x in range(-ceili(portee), ceili(portee) + 1):
			for z in range(-ceili(portee), ceili(portee) + 1):
				if Vector2(x, z).length() >= 1.4 and Vector2(x, z).length() <= portee:
					_sauts[portee].append(Vector2i(x, z))
	for x in range(-1, 2):
		for z in range(-1, 2):
			if not _libre(case + Vector2i(x, z)):
				return _sauts[portee]
	return []


# case -> pas pour y aller à pied, depuis une de celles-ci ([param departs] : case -> prix).
func _a_pied_depuis(departs: Dictionary) -> Dictionary:
	var vues := departs.duplicate()
	var suite := departs.keys()
	var rang := 0
	while rang < suite.size():
		var case: Vector2i = suite[rang]
		rang += 1
		for vers: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var autre := case + vers
			if _libre(autre) and vues.get(autre, INF) > vues[case] + 1.0:
				vues[autre] = vues[case] + 1.0
				suite.append(autre)
	return vues


func _libre(case: Vector2i) -> bool:
	return _carte.is_in_boundsv(case) and not _carte.is_point_solid(case)


func _point(case: Vector2i) -> Vector3:
	return _terrain().global_position + Vector3(case.x, 0.0, case.y)


func _dessiner_la_carte() -> void:
	var terrain := _terrain()
	var sol := [terrain, terrain.fois, snappedf(terrain.bas.surface(), 0.1)]
	if sol == _carte_de:
		return
	_carte_de = sol
	_saut_prevu.clear()
	_sans_saut.clear()
	var demi := ceili(float(terrain.reglages["rayon_dalle_m"])) + 2  # en cases d'un mètre
	_carte.region = Rect2i(-demi, -demi, demi * 2 + 1, demi * 2 + 1)
	_carte.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_carte.update()
	for x in range(-demi, demi + 1):
		for z in range(-demi, demi + 1):
			var point := terrain.global_position + Vector3(x, 0.0, z)
			_carte.set_point_solid(Vector2i(x, z), not Terrain.entoure(terrain.bas, terrain.bas.to_local(point)))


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
		return _sol(depart.lerp(fin, float(i) / pas)))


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
