extends PlateformeElement
## =============================================================================
## plateforme.gd (foudre) — Le combat contre l'Élémentaire de foudre
## =============================================================================
## Thème : logique et résolution de problème. Tout tient en deux signes : une boule
## pleine (1) et un anneau vide (0).
##   1 sept portes à ouvrir, et derrière chacune un passage (phase_portes.gd) ;
##   2 au sanctuaire, ses quatre morceaux à faire se percuter deux par deux ; à chaque
##     fois il tombe, et c'est l'examen des dégâts (phase_morceaux.gd) ;
##   3 toutes les portes ensemble : en faire sortir un 1 (phase_assemblage.gd) ;
## puis sa mort et l'autel. Tous les nombres sont dans boss_final/foudre.json.
##
## Ici : qui est là, qui est puni, et l'enchaînement. Les phases décident du reste.
## Toute punition passe par punir(), et toute parade change la charge portée.

## Pour les tests, le pilote et le journal.
signal phase_commencee(rang: int)
signal examen_ouvert

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const Chemin := preload("res://scripts/boss_final/foudre/chemin.gd")
const Annonce := preload("res://scripts/boss_final/foudre/annonce.gd")
const Arene := preload("res://scripts/boss_final/foudre/arene.gd")
const Aimant := preload("res://scripts/boss_final/foudre/aimant.gd")
const Attaques := preload("res://scripts/boss_final/foudre/attaques.gd")
const Ciel := preload("res://scripts/boss_final/foudre/eclairs_du_ciel.gd")
const Elementaire := preload("res://scripts/boss_final/foudre/elementaire.gd")
const Monde := preload("res://scripts/boss_final/foudre/monde/monde_foudre.gd")
const Rafale := preload("res://scripts/boss_final/commun/rafale.gd")
const Tonnerre := preload("res://scripts/boss_final/foudre/tonnerre.gd")
const Autel := preload("res://scripts/boss_final/ossature/autel.gd")
const Etincelle := preload("res://scripts/boss_final/foudre/etincelle.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const PHASES := [
	preload("res://scripts/boss_final/foudre/phase_portes.gd"),
	preload("res://scripts/boss_final/foudre/phase_morceaux.gd"),
	preload("res://scripts/boss_final/foudre/phase_assemblage.gd"),
]
const EXAMENS := 2       # un par paire de morceaux
const A_COTE := 2.2
const DEVANT_L_AUTEL := 6.0

var arene: Node3D
var monde: Node3D    # le ciel, le jour, les montagnes : ce qu'on voit seulement
var chemin: Node3D   # les sept plateformes autour
var attaques: Node3D
var ciel: Node3D     # les éclairs qui en tombent
var elementaire: CharacterBody3D
var aimants := {}    # joueur -> aimant
var phase: Node3D
var rang := 0        # 1 à 3 ; 0 avant le début
var examen: ExamenDegats
var tonnerre: Node3D
var autel: Node3D
var vaincu := false

var _r: Dictionary = Formes.reglages()
var _explications := {}  # erreur -> nombre de fois


func _ready() -> void:
	arene = Arene.new()
	add_child(arene)
	arene.electrocute.connect(punir.bind("terre", "case"))
	monde = Monde.new()
	monde.name = "Monde"
	add_child(monde)
	monde.nuages = arene.nuages()
	chemin = Chemin.new()
	add_child(chemin)
	monde.planter(arene.demi_cote(), chemin.reperes, chemin.rayon())
	monde.dangers = _zones_d_attaque
	# On arrive sur la première plateforme, tourné vers sa porte.
	var arrive := find_child(ARRIVEE, true, false) as Node3D
	arrive.transform = chemin.reperes[0].translated_local(Vector3(0.0, 0.1, chemin.rayon() * 0.5))
	elementaire = Elementaire.new()
	elementaire.name = "ElementaireDeFoudre"  # son nom dans le journal de partie
	add_child(elementaire)
	elementaire.placer(chemin.centre(0) + Vector3.UP * 9.0)
	attaques = Attaques.new()
	attaques.arene = arene
	attaques.auteur = elementaire
	attaques.epargne = en_eclair
	attaques.touche.connect(punir)
	attaques.paree.connect(_sur_parade)
	add_child(attaques)
	ciel = Ciel.new()
	ciel.name = "EclairsDuCiel"  # son nom dans le journal de partie
	ciel.epargne = _sans_defense
	ciel.viser = _ou_frapper
	add_child(ciel)
	examen = ExamenDegats.new()
	add_child(examen)
	examen.fini.connect(_sur_examen)
	examen.seuil_atteint.connect(_conclure)
	elementaire.blesse.connect(func(_degats: int) -> void:
		if elementaire.au_plancher():
			_conclure())


func demarrer(les_joueurs: Array, les_acquis: Array) -> void:
	super(les_joueurs, les_acquis)
	monde.montrer(joueurs)
	for joueur in joueurs:  # on sort d'un nuage
		Rafale.poser(joueur, monde.brume(), 0.0, 0.15, 1.1)
	for cle: String in _r["punitions"]:
		if cle.contains("."):
			punitions.regler(cle.get_slice(".", 0), cle.get_slice(".", 1), _r["punitions"][cle])
	punitions.commencee.connect(_sur_punition)
	punitions.terminee.connect(_sur_fin_de_punition)
	arene.joueurs = joueurs
	attaques.joueurs = joueurs
	ciel.joueurs = joueurs
	for joueur: CharacterBody3D in joueurs:
		var aimant := Aimant.new(joueur)
		aimant.charge_changee.connect(func(charge: int) -> void: noter("charge %s" % ["aucune", "0", "1"][charge + 1]))
		add_child(aimant)
		aimants[joueur] = aimant
		# De l'énergie : on passe au travers. Solide, il tombe sur le joueur et
		# l'enfonce dans le sol.
		elementaire.add_collision_exception_with(joueur)
	elementaire.fin_gagnee = gagner
	# Sa vie, c'est deux examens réussis tout juste : la barre dit où on en est.
	elementaire.personnage.definir_pv_max(ceili(EXAMENS * ExamenDegats.seuil_pour(self, float(_r["examen_s"]))))
	elementaire.personnage.restaurer_tout()
	Formes.son(self, "cri", elementaire.global_position)
	get_tree().create_timer(float(_r["entree_s"]), false, true).timeout.connect(func() -> void:
		if en_cours and rang == 0:
			commencer_phase(1))


# Pour le décor : là où son courant doit se taire. Une case qui s'allume, et c'est tout le sanctuaire.
func _zones_d_attaque() -> Array[Vector4]:
	var zones: Array[Vector4] = []
	for annonce: Node3D in get_tree().get_nodes_in_group(Annonce.GROUPE):
		if is_ancestor_of(annonce) and not annonce.is_queued_for_deletion():
			zones.append(annonce.zone())
	if arene.menacante():
		var milieu: Vector3 = arene.global_position
		zones.push_front(Vector4(milieu.x, milieu.y, milieu.z, arene.demi_cote() * 1.5))
	return zones


func arreter() -> void:
	super()
	monde.rendre()
	if phase != null:
		phase.queue_free()
		phase = null
	if tonnerre != null:
		tonnerre.queue_free()
		tonnerre = null
	attaques.effacer()
	calmer_le_ciel()
	examen.annuler()
	arene.tout_eteindre()
	elementaire.touchable = false
	_retirer_les_aimants()


func _exit_tree() -> void:
	_retirer_les_aimants()


# --- L'enchaînement -------------------------------------------------------------

## Sert aussi à essayer une phase seule.
func commencer_phase(nouveau: int) -> void:
	if phase != null:
		phase.queue_free()
	attaques.effacer()
	calmer_le_ciel()
	arene.tout_eteindre()
	rang = nouveau
	phase = PHASES[rang - 1].new()
	phase.p = self
	add_child(phase)
	phase.finie.connect(_sur_phase_finie, CONNECT_DEFERRED)
	if rang == 2:
		phase.percussion.connect(_ouvrir_l_examen)
	noter("commence")
	phase.commencer()
	phase_commencee.emit(rang)


func _sur_phase_finie() -> void:
	if not en_cours or vaincu:
		return
	if rang < PHASES.size():
		commencer_phase(rang + 1)
	else:
		_mourir()


# Deux morceaux viennent de se percuter : il est à terre, c'est le moment de frapper.
func _ouvrir_l_examen(point: Vector3) -> void:
	elementaire.montrer(true)
	elementaire.tomber(_ou_tomber(point))
	elementaire.plancher = roundi(elementaire.personnage.obtenir_pv_max() * (phase.paires() - 1) / float(EXAMENS))
	# Bouclier levé, on ne peut pas attaquer : il retombe, sinon il coûterait deux des
	# huit secondes.
	for joueur: Node3D in joueurs_debout():
		if joueur.get_node("CombatJoueur").bouclier_leve():
			joueur.get_node("CombatJoueur").interrompre()
		viser(joueur, elementaire)  # à terre : pas de temps perdu à le désigner
	examen.ouvrir(elementaire, float(_r["examen_s"]))
	examen_ouvert.emit()


# Au sol, à côté du joueur : il faut pouvoir l'approcher.
func _ou_tomber(point: Vector3) -> Vector3:
	point.y = arene.global_position.y
	var proche := le_plus_proche(point)
	if proche != null and Formes.a_plat(proche.global_position, point) < A_COTE:
		var loin := Vector3(point.x - proche.global_position.x, 0.0, point.z - proche.global_position.z)
		if loin.length() < 0.1:
			loin = arene.global_position - point + Vector3(0.1, 0.0, 0.1)
		point += loin.normalized() * A_COTE
	return arene.ramener(point, A_COTE)


# Assez de dégâts : on n'attend pas la fin du temps.
func _conclure() -> void:
	examen.fermer.call_deferred()


func _sur_examen(reussi: bool) -> void:
	if not en_cours or vaincu:
		return
	reussi = reussi or elementaire.au_plancher()
	noter("examen %s, %d %% du seuil" % ["réussi" if reussi else "raté", roundi(examen.avance() * 100.0)])
	elementaire.se_relever()
	elementaire.montrer(false)
	perdre_de_vue()
	if reussi:
		# Ce qui manquait encore part avec la paire : la barre reste juste.
		elementaire.personnage.definir_pv(elementaire.plancher)
	else:
		expliquer("examen")
	phase.suite(reussi)


# --- Sa mort, puis l'autel ---------------------------------------------------------

## Le combat finit ici, gagné, où qu'il en soit (/kill) : le grand circuit l'achève.
func gagner() -> void:
	if not en_cours or vaincu:
		return
	examen.annuler()
	if rang == 2:  # ses morceaux partent avec lui
		for morceau: Node3D in phase.morceaux:
			morceau.etat = morceau.Etat.MORT
	for joueur: Node3D in joueurs_debout():
		joueur.get_node("Ciblage").perdre()
	if rang < PHASES.size():
		commencer_phase(PHASES.size())
	_mourir()


func _mourir() -> void:
	vaincu = true
	attaques.effacer()
	calmer_le_ciel()
	elementaire.etat = elementaire.Etat.MORT
	_retirer_les_aimants()
	tonnerre = Tonnerre.new()
	tonnerre.elementaire = elementaire
	tonnerre.fil = phase.fil
	tonnerre.au_noir.connect(_montrer_l_autel)
	tonnerre.tonne.connect(func() -> void:
		arene.souffler_les_nuages(2.0)
		monde.degager(2.0))
	tonnerre.finie.connect(func() -> void: punitions.voix.dire(element, "vaincu", 1))
	add_child(tonnerre)
	miniboss_vaincu.emit()


# L'écran est noir : le circuit ne sert plus, l'autel est au milieu du sanctuaire.
func _montrer_l_autel() -> void:
	phase.queue_free()
	phase = null
	elementaire.montrer(false)
	autel = Autel.new()
	autel.couleur = Formes.couleur("case")
	autel.touche.connect(_sur_autel)
	add_child(autel)
	autel.global_position = arene.global_position
	autel.ouvrir()
	for i in joueurs.size():
		if is_instance_valid(joueurs[i]) and Conduite.vivant(joueurs[i]):
			Conduite.poser(joueurs[i], arene.to_global(Vector3(1.5 * i, 0.1, DEVANT_L_AUTEL)))


# Son énergie n'est pas perdue : elle passe dans le joueur.
func _sur_autel(joueur: Node3D) -> void:
	Formes.eclair(self, autel.global_position + Vector3.UP * 1.8, joueur.global_position + Vector3.UP)
	Formes.son(self, "change", joueur.global_position)
	Etincelle.donner(joueur)
	noter("autel touché")
	for heros in joueurs:  # un nuage les emporte, et se déchire de retour dans le Néant
		if is_instance_valid(heros):
			Rafale.poser(heros, monde.brume(), 0.0, 0.15, 1.1)
	autel_touche.emit(element)


# --- Les éclairs du ciel ------------------------------------------------------------

# Jamais quand le joueur ne peut pas les éviter, ni pendant l'examen : son seuil est
# calculé pour huit secondes d'attaque sans esquive.
func _ou_frapper(joueur: Node3D) -> Dictionary:
	if not en_cours or vaincu or phase == null or examen.ouvert() or _sans_defense(joueur):
		return {}
	return phase.ou_frapper(joueur)


## Porté par le courant, puni ou étourdi : il ne peut rien éviter.
func _sans_defense(joueur: Node3D) -> bool:
	return en_eclair(joueur) or a_l_abri(joueur) or Etourdissement.est_etourdi(joueur)


func calmer_le_ciel() -> void:
	ciel.effacer()
	var comptes: Array = ciel.bilan()
	if comptes[0] > 0:
		noter("éclairs du ciel : %d évités, %d reçus" % [comptes[0] - comptes[1], comptes[1]])


## Une ligne dans le journal de partie : « [boss final] foudre, phase 2 : percussion ».
## Les punitions s'y écrivent toutes seules.
func noter(texte: String) -> void:
	Punitions.noter("foudre, phase %d : %s" % [rang, texte])


## Une attaque de l'Élémentaire part et tombera dans [param dans_s] secondes au plus : le
## journal écrit « lancée », puis « touchée » ou « évitée ». [param nom] : celui de la punition.
func annoncer_attaque(nom: String, dans_s: float) -> void:
	get_node("/root/Debug").noter_attaque(elementaire, nom, dans_s + Attaques.MARGE_S)


# --- Les joueurs --------------------------------------------------------------------

func joueurs_debout() -> Array:
	return joueurs.filter(Conduite.vivant)


## Le joueur vivant le plus proche de [param point], ou null. [param filtre] :
## facultatif, rend vrai pour ceux qui comptent.
func le_plus_proche(point: Vector3, filtre := Callable()) -> Node3D:
	var choisi: Node3D = null
	for joueur: Node3D in joueurs_debout():
		if filtre.is_valid() and not filtre.call(joueur):
			continue
		if choisi == null or joueur.global_position.distance_squared_to(point) \
				< choisi.global_position.distance_squared_to(point):
			choisi = joueur
	return choisi


## Sa vitesse de course, bonus compris (m/s).
func allure(joueur: Node3D) -> float:
	return joueur.vitesse * get_node("/root/Joueur").personnage.effets.facteur("vitesse")


## Tiré en éclair : rien ne le touche.
func en_eclair(joueur: Node3D) -> bool:
	return aimants.has(joueur) and aimants[joueur].intouchable()


## Puni, ou tout juste relevé : rien de plus ne lui arrive.
func a_l_abri(joueur: Node3D) -> bool:
	return punitions.en_cours(joueur) or punitions.protege(joueur)


func punir(joueur: Node3D, esprit: String, erreur: String) -> bool:
	if not en_cours or vaincu or en_eclair(joueur):
		return false
	return punitions.appliquer(joueur, esprit, erreur, elementaire)


## Une erreur qui ne coûte que du temps : l'Esprit de la foudre l'explique quand même.
func expliquer(erreur: String) -> void:
	_explications[erreur] = _explications.get(erreur, 0) + 1
	punitions.voix.dire(element, erreur, _explications[erreur])


func _sur_parade(joueur: Node3D) -> void:
	get_node("/root/Debug").noter_touche(elementaire, "eau/boule")
	noter("boule parée")
	punitions.payer_la_parade(joueur, "eau", "boule", elementaire)
	if aimants.has(joueur):
		aimants[joueur].changer()


func viser(joueur: Node3D, cible: Node3D) -> void:
	var ciblage := joueur.get_node_or_null("Ciblage")
	if ciblage != null:
		ciblage.choisir(cible)


## L'Élémentaire disparaît : sans cela, l'anneau rouge de la cible resterait au sol,
## comme une attaque.
func perdre_de_vue() -> void:
	for joueur: Node3D in joueurs_debout():
		var ciblage := joueur.get_node_or_null("Ciblage")
		if ciblage != null and ciblage.cible_actuelle() == elementaire:
			ciblage.perdre()


func _sur_punition(joueur: Node3D, _esprit: String, _erreur: String, majeure: bool) -> void:
	if majeure:
		_ramener(joueur)
	arene.laisser_au_repos(joueur.global_position)


func _sur_fin_de_punition(joueur: Node3D) -> void:
	arene.laisser_au_repos(joueur.global_position)
	if phase != null:
		phase.fin_de_punition(joueur)


# L'esprit de la foudre le ramène en un éclair, au dernier endroit sûr.
func _ramener(joueur: CharacterBody3D) -> void:
	if aimants.has(joueur):
		aimants[joueur].lacher()
	var point: Vector3 = arene.to_global(Vector3(0.0, 0.1, DEVANT_L_AUTEL)) if vaincu else arrivee().origin
	if phase != null and not vaincu:
		point = phase.point_de_retour(joueur) + Vector3.UP * 0.1
		phase.apres_retour(joueur)
	Conduite.poser(joueur, point)
	Formes.eclair(self, point + Vector3.UP * 20.0, point)


func _physics_process(_delta: float) -> void:
	if not en_cours:
		return
	for joueur: CharacterBody3D in joueurs_debout():
		if arene.to_local(joueur.global_position).y > -float(_r["arene"]["chute_m"]):
			continue
		# Déjà puni ou protégé, il ne paie pas, mais on le repose quand même.
		punir(joueur, "foudre", "chute")
		if arene.to_local(joueur.global_position).y < -1.0 and Conduite.vivant(joueur):
			_ramener(joueur)


func _retirer_les_aimants() -> void:
	for joueur in aimants:
		aimants[joueur].lacher()
		aimants[joueur].queue_free()
	aimants.clear()
