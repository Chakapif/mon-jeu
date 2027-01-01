extends RefCounted
## =============================================================================
## sorcier.gd — Le duel contre le Sorcier, au clavier et à la souris (quêtes 16 et 17)
## =============================================================================
##     var mains := Mains.new(pilote)                   # mains.gd : touches et souris
##     var duel := Duel.new(mains, combat_final)
##     duel.jouer(delta)        # à chaque image de physique
##     duel.lacher_tout()       # à la fin
##
## Inspiré du pilote du test (scripts/boss_final/sorcier/pilote.gd), qui reste aux tests : il
## lit le même état du jeu (la zone rouge, la couleur jaune, la lueur violette, le gong, le sol
## qui reste, l'arche qui s'allume), mais il n'écrit rien. Ni cap, ni caméra, ni cible posée,
## ni autel touché par le code : tout passe par mains.gd. Le cap tourne à la souris (bouton
## droit tenu), on court en huit directions (W, S, Q, E), les sorts partent de leur touche, la
## cible se prend d'un clic droit bref, l'autel et le coffre avec F.
## Il se bat à distance (arbalète), court hors du rouge, pare le jaune au dernier moment. Son
## ombre d'abord, dès qu'elle est à sa portée : elle ne part que morte.
## La barrière levée, il court à l'arche allumée ; revenu, il pare l'explosion dorée.
##
## Les plateformes : un module par esprit (plateformes[element] = Callable(delta)), sinon le
## mannequin de l'ossature.

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const FantomeSimple := preload("res://scripts/boss_final/ossature/fantome_simple.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const PiloteSol := preload("res://scripts/boss_final/sorcier/pilote_sol.gd")
const Incantation := preload("res://scripts/gestes/incantation_regard.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Passeur := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/passeur.gd")
const RELAIS_S := 2.0
const RELAIS_AU_PLUS_S := 15.0
const UN_SAUT_ET_UN_DASH_M := 14.0
const BOIRE_SUR_LA_PLATEFORME := 0.45
const BOIRE_CALME_S := 1.4     # le sac s'ouvre et se ferme en une bonne demi-seconde, sans bouger
const Etape := CombatFinal.Etape
## Ce qui rend le plus par seconde d'abord, parmi ceux de sa barre. Avec un arc, « coup_puissant »
## tire ; les quatre premiers viennent des talents de l'elfe, ceux que le pilote prend à l'arbalète.
const SORTS := ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant",
	"foudre", "boule_de_feu", "lancer_poignards"]
const SOIN_SOUS := 0.6       # part de sa vie : dessous, au calme, il se soigne (une seconde sans bouger)
const A_PLAT := Vector3(1, 0, 1)
const COURSE := 10.0        # m/s
const REFLEXE_S := 0.35     # ce qu'il garde d'avance sur un danger
const PARADE_S := 0.3       # le bouclier se lève à ce moment avant le coup
const DASH_S := 0.32        # et il dashe à ce moment avant de toucher le sol, après une bascule
const DASH_M := 6.0
const SE_TOURNER_S := 0.25
const ALIGNE_POUR_DASH_RAD := 0.35  # le dash part devant : pas plus de 20° d'écart avec la fuite
const TOURNER_AVANT_DASH_S := 0.4  # le temps de tourner le cap à la souris avant un dash
const SAUT_S := 0.35        # il saute à ce moment avant que le cercle de lances n'arrive
const BONNE_DISTANCE := 12.0
const OMBRE_M := 16.0       # plus loin, il laisse son ombre venir
const VUE_RAD_S := 2.5
const DEMI_TOUR_RAD_S := 14.0
const DEVANT_LE_COFFRE_S := 1.5  # il le regarde avant de l'ouvrir
const MARGE_M := 0.7         # autour du coup d'un fantôme
const PLONGEE_DEG := -30.0
const SAUT_M := 7.0          # d'un appui à l'autre, un saut sûr
const RETENUE := 0.03        # si près de la barrière (part de la vie du Sorcier), il regarde où est l'arche
const RETENUE_MAX_S := 90.0 # au-delà, il se résigne : coupé de l'arche, le dernier coup du duel perd le combat
const PRES_DE_LA_FIN := 0.08 # à cette part de sa vie de la barrière, il va au pied de l'arche : ce sol-là ne casse jamais
const ISOLE_A := 0.65        # part de la dalle : au-dessus, il ne reste presque aucun îlot
const PATIENCE_S := 6.0      # au pied de l'arche, il laisse au Sorcier ce temps pour revenir à portée
const BEAUCOUP_DE_SOL := 0.5 # part de la dalle : tant qu'il en reste autant, il se bat de près
const DE_LOIN_M := 32.0      # ensuite, tant que ses sorts portent, il ne court pas après lui
const LARGE_M := 2.0         # du sol tout autour de l'endroit où il retombe : il glisse encore un peu
const PEU_DE_SORTIES := 3    # sur douze : moins, un coup qui tombe sur lui le touche
const A_L_AISE_M := 6.0     # il se rapproche d'autant de plus que la portée de ses sorts
const PLACE_TOUTES_LES_S := 0.8  # il revoit alors où faire tomber les prochaines zones
const HAUT_DE_L_ECRAN_DEG := 27.0  # la caméra voit à 35° au-dessus de son axe ; en haut, sa barre de vie
const CLIC_TOUTES_LES_S := 0.4  # un clic qui n'a rien pris se refait, pas à chaque image
const GARDES := ["blocage", "dash"]  # leur prix n'est jamais dépensé en sorts : la parade et le dash passent avant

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
## élément -> Callable(delta), pour les vraies plateformes.
var plateformes := {}

var _mains: Mains
var _vivres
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
var _pas_refuses := 0       # images où aucun des huit sens ne portait
var _presse := false        # il fuit : droit devant, en sautant et en dashant par-dessus un trou
var _dash_permis := false   # rien ne le menace : il peut le dépenser en l'air pour passer un trou
var _retenu := false        # il garde ses derniers coups : l'arche est hors d'atteinte
var _retenu_s := 0.0
var _sol_vu := []           # [la dalle, ses changements] : le sol quand il a regardé l'arche
var _avant_arche := 0.0
var _vers_l_arche := Vector3.INF
var _offrande := Vector3.INF  # la place où attendre la prochaine zone, pour perdre peu de sol
var _d_ou_tirer := Vector3.INF  # la place d'où il pourra toucher le Sorcier, INF s'il le peut d'ici
var _avant_tir := 0.0
var _patience := 0.0
var _retour := Vector3.INF  # le sol relié à l'arche qu'il rejoint
var _avant_retour := 0.0
var _dos := INF             # cap de la vue pendant le gong, INF sinon
var _vue_tenue := false
var _carte := AStarGrid2D.new()
var _carte_de := []         # le sol que montre _carte
var _depuis_la_fin := 0.0
var _saut_prevu := []       # [case d'où sauter, case où arriver, case voulue]
var _sans_saut := []        # [case, case voulue, portées] : aucun saut n'y mène, sur ce sol
var _passeur: Passeur
var _relais_tour := -1
var _relais_debut := 0.0
var _relais_a := 0.0
var _relais_ici := Vector3.INF
var _force := false         # il saute droit dans l'arche
var _pietine_ici := Vector3.INF
var _pietine_a := 0.0
var _pietine_tour := -1
var _en_l_air_m := 0.0      # jusqu'où il peut encore dériver avant de toucher
var _elan := false          # il court vers le trou pour sauter
var _heure := 0.0
var _clic_a := -10.0        # l'heure du dernier clic de cible
var _signes := {}           # signe d'un danger -> [quand il l'a vu, s'il va rater ce geste]
var _gongs := 0
var _avant_le_gong := 0.0
var _demi_tour_a := 0.0     # secondes après le gong (négatif : avant)
var _oublie_le_gong := false
var _hasard := RandomNumberGenerator.new()  # à lui : le combat, lui, tire les mêmes attaques


func _init(mains: Mains, combat_final: CombatFinal) -> void:
	_mains = mains
	_joueur = mains.joueur()
	_combat = _joueur.get_node("CombatJoueur")
	_final = combat_final
	_hasard.seed = randi()
	_vivres = Vivres.new(mains, _joueur.get_tree(), _joueur)
	_vivres.noter = mains.noter


func jouer(delta: float) -> void:
	_heure += delta
	_mains.tic(delta)
	_saut = maxi(_saut - 1, 0)
	_vue_tenue = false
	if not _final.en_cours() or not OutilsJoueur.vivant(_joueur):
		_vider_le_coffre(delta)
		return
	_depuis_la_fin = 0.0
	_presse = false
	_dash_permis = false
	if _pilote_sol == null or _pilote_sol.terrain != _terrain():
		_pilote_sol = PiloteSol.new(_terrain())  # un nouvel essai a de nouvelles dalles
	_surveiller_la_chute()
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
				if _vivres.image(true):
					_mains.arreter()  # une demi-seconde, le sac ouvert : une potion
					return
				if _personnage().obtenir_pv() < _personnage().obtenir_pv_max() * BOIRE_SUR_LA_PLATEFORME and _vivres.boire_si_il_faut():
					_mains.arreter()
					return
				plateformes[element].call(delta)
				return
			regarde = _sur_la_plateforme_simple()
		Etape.BARRIERE:
			if _final.passage != null:
				regarde = _final.passage.global_position
				_entrer_dans_l_arche(regarde)
		Etape.RETOUR:
			regarde = _final.sorcier.global_position
			_arreter()
			if _final.barriere.a_parer and _reagit("explosion %d" % _final._tour):
				_mains.lancer("blocage")  # elle est dorée une seconde avant d'éclater
		Etape.FIN:
			_arreter()  # la vue se tourne toute seule vers la scène
			return
		_:
			regarde = _final.sorcier.global_position
			_se_battre(delta)
	if regarde != Vector3.INF and not _vue_tenue:
		_tourner_la_vue(regarde, delta)
	_incliner_la_vue(delta)


# L'arche se traverse de face : venu le long du bord, il buterait sur un de ses piliers. Il va
# donc d'abord devant elle (le seuil), puis dedans.
func _entrer_dans_l_arche(passage: Vector3) -> void:
	var ici := _joueur.global_position
	if _passer_d_ilot_en_ilot(ici, passage):
		return
	if _forcer_le_passage(ici, passage):
		return
	var seuil := _prochaine_arche()
	if seuil != Vector3.INF:
		var axe := _plat(seuil - passage)
		if axe.length() < 0.5:
			axe = _plat(_terrain().global_position - passage)
		axe = axe.normalized()
		var d_elle := _plat(ici - passage)
		var devant := passage + axe * 2.6
		if d_elle.length() < 7.0 and absf(d_elle.cross(axe).y) > 0.8 and _sol(devant):
			_aller(devant, 0.3)
			return
		if d_elle.length() >= 7.0 and _sol(devant):
			_aller(devant, 0.6)
			return
	_aller(passage, 0.2)


# La façon ordinaire s'arrête parfois au coin d'un trou, et n'en repart plus : le chrono finit, un
# élément tombe. Immobile RELAIS_S, ou RELAIS_AU_PLUS_S sans arriver : passeur.gd, jusqu'à l'arche.
func _passer_d_ilot_en_ilot(ici: Vector3, passage: Vector3) -> bool:
	if _relais_tour != _final._tour:
		_relais_tour = _final._tour
		_relais_debut = _heure
		_relais_a = _heure
		_relais_ici = ici
		_passeur = null
	if _passeur == null:
		if ici.distance_to(_relais_ici) > 1.5:
			_relais_ici = ici
			_relais_a = _heure
		if _heure - _relais_a < RELAIS_S and _heure - _relais_debut < RELAIS_AU_PLUS_S or not _joueur.is_on_floor():
			return false
		_passeur = Passeur.new(_mains, _terrain())
		_atterrissage = Vector3.INF
		_mains.noter("l'arche est à %.0f m et il n'avance plus : d'îlot en îlot" % _plat(passage - ici).length())
	_vue_tenue = true
	var axe := _plat(_terrain().global_position - passage).normalized()
	var devant := passage + axe * 2.6
	if _plat(ici - passage).length() < 3.6 and _joueur.is_on_floor():
		_mains.tourner_vers(passage)
		_mains.courir(_plat(passage - ici))
		return true
	_passeur.aller(devant if _sol(devant) else passage)
	return true


# Il piétine devant l'arche (un trou de travers, un bord sans place où prendre son élan) : le chrono
# court et prendrait un élément. Face à elle, jusqu'au bord, il saute droit dedans, dash compris.
func _forcer_le_passage(ici: Vector3, passage: Vector3) -> bool:
	if _pietine_tour != _final._tour:
		_pietine_tour = _final._tour
		_pietine_a = _heure
		_pietine_ici = ici
		_force = false
	if not _force:
		if ici.distance_to(_pietine_ici) > 1.5 or _atterrissage != Vector3.INF:
			_pietine_ici = ici
			_pietine_a = _heure
		if _heure - _pietine_a < 3.0 or _plat(passage - ici).length() > UN_SAUT_ET_UN_DASH_M:
			return false  # trop loin pour un saut : l'autre façon cherche d'îlot en îlot
		_force = true
		_mains.noter("piétine à %.1f m de l'arche : il saute droit dedans" % _plat(passage - ici).length())
	if _heure - _pietine_a > 12.0:  # pas passé : il reprend l'autre façon un moment
		_force = false
		_pietine_a = _heure
		return false
	if _atterrissage != Vector3.INF or not _joueur.is_on_floor():
		_aller(passage, 0.2)
		return true
	var vers := _plat(passage - ici)
	var sens := vers.normalized()
	_mains.tourner_vers(passage)
	_vue_tenue = true
	if _plat(_joueur.devant()).normalized().angle_to(sens) > 0.2:
		_mains.arreter()
	elif _sol(ici + sens * 1.2):
		_mains.courir(vers)
	elif vers.length() > 8.0 and _combat.recharge_restante("dash") > 0.0:
		_mains.arreter()
	else:
		_dash_au_vol = vers.length() > 8.0
		_atterrissage = passage + sens * 0.5
		_sauter()
		_mains.courir(vers)
	return true


# Chaque chute, une ligne : d'où il est parti, si le sol y est encore (non : effacé sous lui ;
# oui : il en est sorti), ce qu'il tenait, ce que faisait le Sorcier.
var _dernier_sol := Vector3.INF
var _chute_notee := true
var chutes := 0


func _surveiller_la_chute() -> void:
	var ici := _joueur.global_position
	if _joueur.is_on_floor():
		_dernier_sol = ici
		_chute_notee = false
		return
	if _chute_notee or _dernier_sol == Vector3.INF or ici.y > _dernier_sol.y - 3.0:
		return
	_chute_notee = true
	chutes += 1
	var sorcier: Node3D = _final.sorcier
	_mains.noter("tombe (%d) : parti de (%.1f, %.1f, %.1f), là le sol %s ; à %.1f m du centre ; touches %s ; dash %s ; Sorcier : %s %s ; but %s ; atterrissage %s ; cap %.2f, voulu %s" % [
		chutes, _dernier_sol.x, _dernier_sol.y, _dernier_sol.z,
		"porte encore" if _sol(_dernier_sol) else "n'est plus",
		_plat(_dernier_sol - sorcier.global_position).length(), _mains.touches_tenues(),
		"en cours" if _combat.geste_du_dash() else "non", str(sorcier.get("_attaque")), str(sorcier.get("_sorte")),
		"aucun" if _but == Vector3.INF else "(%.1f, %.1f)" % [_but.x, _but.z],
		"aucun" if _atterrissage == Vector3.INF else "(%.1f, %.1f)" % [_atterrissage.x, _atterrissage.z],
		float(_joueur.cap), _mains.cap_voulu_texte()])


# Une ligne par attaque rouge : ce qu'il en sait quand il la voit (au journal, pour comprendre
# une chute) ; une autre la première fois qu'il se sait dedans.
var _vue_notee := ""
var _dedans_note := ""


func _noter_ce_qu_il_voit(sorcier: Node3D, dangers: Array, delai: float) -> void:
	if sorcier._sorte != "rouge":
		return
	var signe := _signe_de_l_attaque()
	var ici := _joueur.global_position
	if signe != _vue_notee:
		_vue_notee = signe
		_mains.noter("voit %s : %d danger(s), %.1f s avant ; lui en (%.1f, %.1f), %s" % [signe, dangers.size(),
			float(sorcier._reste), ici.x, ici.z, "dedans" if delai < INF else "hors de la zone"])
	if delai < INF and signe != _dedans_note:
		_dedans_note = signe
		var but := _meilleure_place(dangers)
		_mains.noter("dedans (%s) : %.1f s ; fuit vers (%.1f, %.1f), %.1f m, sûr là : %s" % [signe, delai,
			but.x, but.z, _plat(but - ici).length(), "oui" if _delai(but, dangers) == INF else "non"])


func pas_refuses() -> int:
	return _pas_refuses


func lacher_tout() -> void:
	_saut = 0
	_mains.lacher_tout()
	_but = Vector3.INF
	_atterrissage = Vector3.INF
	_saut_prevu.clear()


# --- Contre le Sorcier ------------------------------------------------------------

func _se_battre(delta: float) -> void:
	var sorcier: Node3D = _final.sorcier
	if sorcier.terrain.en_retournement:
		_reagit("chute %d" % (sorcier.terrain.fois + 1))  # il sait déjà qu'il va tomber
		_arreter()
		_atterrissage = Vector3.INF
		_avant_arche = 0.0
		return
	var avant_parade := _avant_le_jaune()
	if avant_parade <= PARADE_S and not _combat.bouclier_leve():
		_mains.lancer("blocage")  # tenu 2 s : il arrête aussi la seconde griffe
	if _fuir_son_regard(delta):
		return
	var avant_geste := _avant_le_geste()
	if avant_geste <= 0.0 and sorcier._attaque == "cercle" and _joueur.is_on_floor():
		_sauter()
	var libre := minf(avant_parade - PARADE_S, avant_geste)
	_regarder_l_arche(sorcier, delta)
	var cible := _a_frapper(sorcier)
	_designer(cible)
	var dangers := _dangers()
	var delai := _delai(_joueur.global_position, dangers)
	_presse = delai < INF
	if _vivres.image(true):
		_arreter()  # au sac, une potion
		return
	if delai > BOIRE_CALME_S and libre > BOIRE_CALME_S and _atterrissage == Vector3.INF and _joueur.is_on_floor() \
			and not _combat.incante() and _vivres.boire_si_il_faut():
		_arreter()
		return
	_noter_ce_qu_il_voit(sorcier, dangers, delai)
	if _retenu and _combat.incante():
		_mains.courir(_joueur.devant())  # un pas annule le sort : il aurait dressé la barrière
		return
	if _retenu and delai == INF and _atterrissage == Vector3.INF:
		if _plat(_vers_l_arche - _joueur.global_position).length() < 0.8:
			_arreter()
		else:
			_aller(_vers_l_arche)
		return
	if delai == INF and _atterrissage == Vector3.INF and (_rejoindre_le_bon_sol(delta) or _se_rapprocher(sorcier, delta)):
		_attaquer(sorcier, 0.0)
		return
	var loin: bool = _plat(sorcier.global_position - _joueur.global_position).length() > _assez_pres()
	if delai == INF and not loin and _atterrissage == Vector3.INF:
		if se_place and _aller_se_placer(sorcier, delta):
			_attaquer(cible, 0.0)
			return
		_arreter()
		_attaquer(cible, libre)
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
	# Il se tourne avant de courir (à reculons, il n'irait qu'aux deux tiers) : un quart de seconde.
	var trajet := _plat(_but - _joueur.global_position).length() / COURSE + REFLEXE_S + SE_TOURNER_S
	# Encore le temps de finir, ou de lancer, un sort avant de courir.
	if delai - trajet > _reste_d_incantation():
		_arreter(false)
		_attaquer(cible, minf(delai - trajet, libre))
		if _combat.incante():
			return
	_aller(_but)
	# Le dash part devant lui : pressé, il se tourne d'abord vers où il fuit (souris), et ne
	# dashe qu'aligné, le chemin libre et l'arrivée hors du danger. Sinon il courrait dans le coup.
	var ici := _joueur.global_position
	var fuite := _plat(_but - ici)
	if fuite.length() > 1.0:
		_mains.tourner_vers(_but)  # il court face à où il va, pas à reculons
		_vue_tenue = true
	if delai < trajet - REFLEXE_S and _joueur.is_on_floor() and fuite.length() > 1.0:
		var devant := _plat(_joueur.devant()).normalized()
		if devant.angle_to(fuite.normalized()) < ALIGNE_POUR_DASH_RAD and _chemin_libre(ici, ici + devant * 7.0) \
				and _delai(ici + devant * DASH_M, dangers) == INF:
			_mains.lancer("dash")
	_attaquer(cible, 0.0)


# L'ombre la plus proche ; mais le Sorcier à terre passe avant tout.
func _a_frapper(sorcier: Node3D) -> Node3D:
	var choisie := sorcier
	var loin := OMBRE_M
	for ombre: Node3D in sorcier.magies["ombre"].ombres if sorcier.moment == sorcier.Moment.COMBAT else []:
		var ecart := _plat(ombre.global_position - _joueur.global_position).length()
		if ecart < loin and not ombre.bouclier_leve():
			loin = ecart
			choisie = ombre
	return choisie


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
	var portee := float(Catalogue.capacite_selon_arme("coup_puissant", _personnage().equipement.obtenir("arme"))["portee"])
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
		_mains.lancer("blocage")
	_atterrissage = Vector3.INF
	var ici := _joueur.global_position * A_PLAT + Vector3.UP * _terrain().global_position.y
	var dangers := _dangers()
	_avant_choix -= delta
	_en_l_air_m = reste * COURSE * 0.9 + (DASH_M if _combat.recharge_restante("dash") <= reste else 0.0)
	if _but == Vector3.INF or _avant_choix <= 0.0:
		_but = _meilleure_place(dangers, LARGE_M)
		_avant_choix = 0.2
	_courir(_but, 0.5)
	if reste <= DASH_S + TOURNER_AVANT_DASH_S and _reagit("chute %d" % _terrain().fois) and not _combat.dashe():
		# Le dash part droit devant : la souris tourne le héros vers le meilleur côté, d'avance.
		var mieux := INF
		var cap_du_dash: float = _joueur.cap
		for i in 16:
			var sens := Vector3.BACK.rotated(Vector3.UP, TAU * i / 16.0)
			var prix := _cout(ici + sens * DASH_M, dangers, LARGE_M)
			if prix < mieux:
				mieux = prix
				cap_du_dash = atan2(sens.x, sens.z)
		_mains.tourner_vers_cap(cap_du_dash)
		_vue_tenue = true
		if reste <= DASH_S and (_mains.cap_atteint() or reste <= DASH_S * 0.5):
			_mains.lancer("dash")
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
	var choisie := Vector3.INF
	var moindre := _prix_d_une_place(sorcier, ici) - 4.0  # pas la peine de bouger pour si peu
	for rayon: float in [5.0, 10.0]:
		for i in 8:
			var point := ici + Vector3.BACK.rotated(Vector3.UP, TAU * (i + rayon / 10.0) / 8.0) * rayon
			if not Terrain.entoure(terrain.bas, terrain.bas.to_local(point)) or not _pilote_sol.droit(ici, point, _trou_permis()):
				continue
			var prix := _prix_d_une_place(sorcier, point) + rayon * 0.8
			if prix < moindre:
				moindre = prix
				choisie = point
	return choisie


# Ce qu'il perdrait à attendre là la prochaine zone : le sol qui tombera, surtout celui qui mène
# à l'arche ; l'arche coupée, ici ou sur l'autre dalle ; un îlot d'où l'on ne peut plus fuir.
func _prix_d_une_place(sorcier: Node3D, ici: Vector3) -> float:
	var terrain := _terrain()
	var devant := _prochaine_arche()
	var prix := 0.0
	for attaque: Array in [["ombre", "lances"], ["vide", "implosion"], ["neant", "rayon"]]:
		prix += _pilote_sol.prix(terrain.prevoir(sorcier.magies[attaque[0]].zones(attaque[1], ici)), devant, ici) / 3.0
	prix += _ecart_du_bon_sol(ici)
	prix += maxf(_plat(terrain.place_sure(ici) - ici).length() - 6.0, 0.0) * 10.0  # la prochaine bascule n'attend pas
	prix += maxf(_plat(ici - sorcier.global_position).length() - _assez_pres(), 0.0) * 4.0
	prix += maxi(PEU_DE_SORTIES - _pilote_sol.sorties(ici, _trou_permis()), 0) * 12.0
	return prix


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


# Lui tourner le dos avant la fin du gong : qui ne le regarde plus ne perd rien. D'ici là, il
# se bat comme d'habitude.
func _fuir_son_regard(delta: float) -> bool:
	var incantation: Incantation = _final.sorcier.magies["neant"].incantation
	if not incantation.en_cours():
		_dos = INF
		_avant_le_gong = 0.0
		return false
	var avant_le_gong: float = float(incantation.reglages["ouverture_s"]) - incantation._temps
	if incantation.phase == Incantation.Phase.OUVERTURE and avant_le_gong > _avant_le_gong:
		_prevoir_son_demi_tour()  # l'œil vient de s'ouvrir
	_avant_le_gong = avant_le_gong
	var depuis_le_gong: float = incantation._temps if incantation.phase == Incantation.Phase.RESONANCE else -avant_le_gong
	if _oublie_le_gong:
		return false
	var menace := _delai(_joueur.global_position, _dangers()) < INF  # un fantôme frappe aussi
	if depuis_le_gong < _demi_tour_a:
		return false
	_vue_tenue = true
	if _dos == INF:
		var dehors := _plat(_joueur.global_position - _final.sorcier.global_position)
		_dos = atan2(dehors.x, dehors.z) + PI  # la vue, derrière le héros : son cap regarde dehors
		_mains.noter("le gong : il tourne le dos au Sorcier")
	_mains.tourner_vers_cap(_dos + PI)
	if menace:
		return false  # il esquive en tournant
	if _atterrissage != Vector3.INF:
		_aller(_atterrissage)
	else:
		_arreter()
	return true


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
	for ombre: Node3D in sorcier.magies["ombre"].ombres:
		if ombre._annonce != null and ombre._impact_dans > 0.0 and _reagit("ombre %d %d" % [ombre.fantome["id"], ombre.coups_dores]):
			avant = minf(avant, ombre._impact_dans)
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
	for element: String in _final.fantomes.elements():
		var fantome: Fantome = _final.fantomes.de(element)
		if fantome is FantomeSimple and fantome._repere != null:
			liste.append([_dans_le_rond.bind(fantome._repere.global_position, 4.8), maxf(fantome._attente, 0.0)])
		elif not fantome is FantomeSimple and fantome.en_attaque():
			var ses_dangers := _dangers_du_fantome(element, fantome)
			if not ses_dangers.is_empty() and _reagit("%s %d" % [element, _final.fantomes._rang]):
				liste.append_array(ses_dangers)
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
			if fantome._rond != null and fantome._rond.visible:
				return [[_dans_le_rond.bind(fantome._rond.global_position, float(fantome._reglages["jaillir_rayon"]) + MARGE_M), 0.3]]
	return []


func _sous_la_bande(point: Vector3, fantome: Fantome) -> bool:
	var ici: Vector3 = fantome._bande.affine_inverse() * point
	return absf(ici.x) < float(fantome._fiche["largeur_m"]) / 2.0 + MARGE_M \
		and absf(ici.z) < float(fantome._fiche["longueur_m"]) / 2.0 + MARGE_M


# Le Ver écoute : ne plus bouger jusqu'à ce qu'il s'en aille.
func _le_ver_ecoute() -> bool:
	var ver: Fantome = _final.fantomes.de("terre")
	return ver != null and not ver is FantomeSimple and ver.en_attaque() and ver._attente < 0.15 \
		and not (ver._rond != null and ver._rond.visible) and not ver._corps.visible and _reagit("écoute %d" % _final.fantomes._rang)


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
	# L'implosion aspire aussi en l'air : un saut y retombe court, dans le trou (047394, toute sa vie, au
	# premier duel). Il court là où le sol mène, et ne saute que si tout ce sol-là va tomber.
	# Un trou de quatre mètres se passe encore. Et rester sur le sol qui va tomber, c'est mourir : plutôt
	# n'importe quel saut (048355, resté sur son îlot à un mètre et demi du centre).
	if _final.sorcier._sorte == "rouge" and _final.sorcier._attaque == "implosion":
		if not sans_saut:
			cout += 2500.0 if _plat(point - ici).length() <= 5.0 else 6000.0
		var plan: Terrain.Effondrement = _final.sorcier.magies["vide"].plan_annonce()
		if plan != null and plan.emporte(point, 0.6):
			cout += 5000.0
	for danger: Array in dangers:
		# Le coup le plus proche compte le plus : on a le temps d'éviter les autres ensuite.
		var poids := 2500.0 / maxf(float(danger[1]), 0.5)
		if danger[0].call(point):
			cout += poids
		elif _surpris_en_route(ici, point, danger) or not tout_droit and float(danger[1]) < 1.0:
			cout += poids / 2.0  # risqué (par où fera-t-il le tour ?), mais mieux que d'y rester
	if large > 0.0:  # il tombe : un trou en route ne l'arrête pas, la distance oui
		cout += 60.0 if _plat(point - ici).length() > _en_l_air_m else 0.0
	elif not tout_droit:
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
	if _retenu or not _touchable(cible) or _combat.en_action() or _combat.incante() or _combat.bouclier_leve():
		return
	var arme: String = _personnage().equipement.obtenir("arme")
	var distance: float = _plat(cible.global_position - _joueur.global_position).length()
	var barre: Array = _personnage().sorts.obtenir_barre()
	var gardee := 0
	for sort: String in GARDES:
		if sort in barre:
			gardee += _prix_en_mana(Catalogue.obtenir_capacite(sort))
	# Le soin, d'abord : seulement s'il a le temps de le finir sans bouger.
	if "soin" in barre and temps > 1.3 and _personnage().obtenir_pv() < _personnage().obtenir_pv_max() * SOIN_SOUS \
			and _combat.recharge_restante("soin") <= 0.0 and _mains.lancer("soin"):
		return
	for sort: String in SORTS:
		var fiche := Catalogue.capacite_selon_arme(sort, arme)
		if not sort in barre or _personnage().obtenir_mana() < _prix_en_mana(fiche) + gardee:
			continue
		var prepare: float = float(fiche.get("incantation_s", 0.0)) * (1.0 - _combat.incantation_en_moins)
		if prepare > 0.0 and prepare > temps or distance > float(fiche["portee"]):
			continue
		if _combat.recharge_restante(sort) <= 0.0 and _mains.lancer(sort):
			return


# Ce que ce sort coûte à ce héros : le prix grandit avec son niveau (personnage.gd, presser).
func _prix_en_mana(fiche: Dictionary) -> int:
	return int(_personnage().presser(fiche).get("cout_mana", 0))


func _reste_d_incantation() -> float:
	return float(_combat._incantation["incantation_s"]) - _combat._incante if _combat.incante() else 0.0


func _designer(cible: Node3D) -> void:
	var ciblage := _joueur.get_node("Ciblage")
	if _heure - _clic_a < CLIC_TOUTES_LES_S:
		return
	if _retenu:
		if ciblage.cible_actuelle() != null:
			_clic_a = _heure
			_mains.perdre_la_cible()  # sinon l'arc continue tout seul
	elif _touchable(cible) and ciblage.cible_actuelle() != cible:
		_clic_a = _heure
		_mains.designer(cible)


# Une ombre est un ennemi ordinaire : elle se touche toujours.
func _touchable(cible: Node3D) -> bool:
	return cible.get("touchable") != false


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
		if _courir(but, 2.0 if but == plateforme.autel.global_position else 0.3):
			_mains.fouiller()  # F tout près : l'autel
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
	if _courir(but.global_position, 1.5):
		_mains.fouiller()  # F tout près : l'arme du coffre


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
				_mains.lancer("dash")
			return false
	if _plat(but - ici).length() <= pres:
		_arreter()
		return true
	if not _joueur.is_on_floor():  # il a sauté sur place : pas un pas au-dessus du vide
		if _sol(ici + _plat(but - ici).limit_length(1.5)):
			_courir(but, 0.1)
		else:
			_mains.arreter()
		return false
	var etape := but if _chemin_libre(ici, but) or _presse and _pilote_sol.droit(ici, but, _trou_permis()) else _contourner(ici, but)
	var sens := _plat(etape - ici).normalized()
	if _joueur.is_on_floor() and not _sol(ici + sens * minf(1.2, _plat(etape - ici).length())):
		var bords := range(2, floori(_portees()[-1] * 2.0) + 1).map(func(i: int) -> float: return i * 0.5).filter(
			func(m: float) -> bool: return _sol(ici + sens * m) and _sol(ici + sens * (m + 0.8)))
		if bords.is_empty():
			_arreter(false)
			return false
		_dash_au_vol = bords[0] > SAUT_M
		if _dash_au_vol and _combat.recharge_restante("dash") > 0.0:
			_arreter(false)  # il l'attend au bord
			return false
		if _dash_au_vol:
			# Le dash en l'air part devant lui : tourné vers l'autre bord avant de sauter.
			_mains.tourner_vers(ici + sens * 10.0)
			_vue_tenue = true
			if _plat(_joueur.devant()).normalized().angle_to(sens) >= ALIGNE_POUR_DASH_RAD:
				_arreter(false)
				return false
		_atterrissage = ici + sens * (bords[0] + 0.4)
		_sauter()
		_courir(_atterrissage, 0.3)
		return false
	_courir(etape, 0.1)
	return false


# W, S, Q, E vers ce point, sans tourner le cap : la vue reste où il regarde.
# Des huit sens des touches, le plus proche du but qui ne mène pas dans un trou : au sol, le pas
# d'1,5 m devant lui doit porter. Aucun : il s'arrête (un joueur ne court pas dans le vide).
func _courir(but: Vector3, pres: float) -> bool:
	var ici := _joueur.global_position
	var vers := _plat(but - ici)
	if vers.length() <= pres:
		_mains.arreter()
		return true
	var choisi := -1
	var meilleur := PI * 0.5 + 0.01
	for h in 8:
		var sens := _mains.sens(h)
		var ecart := sens.angle_to(vers.normalized())
		if ecart >= meilleur:
			continue
		var pas := minf(1.5, vers.length() + 0.6)
		if _joueur.is_on_floor() and not (_sol(ici + sens * 0.6) and _sol(ici + sens * pas)):
			continue
		meilleur = ecart
		choisi = h
	if choisi < 0:
		_mains.arreter()
		_pas_refuses += 1
		return false
	_mains.tourner_vers(ici + vers)  # face à où il va, comme pilote.gd (qui pose le cap)
	_mains.courir_huitieme(choisi)
	return false


func _arreter(oublier := true) -> void:
	_mains.arreter()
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
# quand rien ne le menace ou quand la barrière est levée : plus rien n'attaque.
func _portees() -> Array:
	var dash := OutilsJoueur.elan_du_dash(_joueur, INF) if _final.etape == Etape.BARRIERE or _dash_permis else 0.0
	return [SAUT_M, SAUT_M + dash] if dash > 0.0 else [SAUT_M]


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


# La vue garde son inclinaison : un joueur ne la règle pas sans cesse, et rien ici ne l'écrit.
func _incliner_la_vue(_delta: float) -> void:
	pass


# Comme une main sur la souris : le cap, et la vue derrière lui, se tournent vers ce point.
func _tourner_la_vue(point: Vector3, _delta: float) -> void:
	# Comme pilote.gd, qui tourne la vue seule : il court face à où il va, et ne se retourne
	# vers ce qu'il regarde qu'une fois arrêté (la souris ne tient qu'un cap à la fois).
	if _plat(point - _joueur.global_position).length() < 1.0 or _mains.en_mouvement():
		return
	_mains.tourner_vers(point)


func _tenir(action: String, tenue: bool) -> void:
	_mains.tenir(action, tenue)


# Un appui ne compte qu'à l'image d'après : les mains le gardent quelques images.
func _sauter() -> void:
	if _saut == 0 and _mains.sauter():
		_saut = 4
