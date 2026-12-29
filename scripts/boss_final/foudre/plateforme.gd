extends PlateformeElement
## =============================================================================
## plateforme.gd (foudre) — Le combat contre l'Élémentaire de foudre
## =============================================================================
## Le joueur est un aimant (aimant.gd). Trois phases, chacune close par un examen
## des dégâts pendant qu'il est à terre :
##   1 les pylônes, 2 les deux moitiés, 3 le circuit ; puis sa mort et l'autel.
## Un examen raté : les coups restent acquis, on ne refait qu'une petite partie de
## la phase. Tous les nombres sont dans scripts/bdd/data/boss_final/foudre.json.
##
## Ici : qui est là, qui est puni, et l'enchaînement. Les phases décident du reste.
## Toute punition passe par punir(), et toute parade change la charge.

## Pour les tests et le journal.
signal phase_commencee(rang: int, rappel: bool)
signal examen_ouvert(rang: int)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const Arene := preload("res://scripts/boss_final/foudre/arene.gd")
const Aimant := preload("res://scripts/boss_final/foudre/aimant.gd")
const Attaques := preload("res://scripts/boss_final/foudre/attaques.gd")
const Ciel := preload("res://scripts/boss_final/foudre/eclairs_du_ciel.gd")
const Pylone := preload("res://scripts/boss_final/foudre/pylone.gd")
const Elementaire := preload("res://scripts/boss_final/foudre/elementaire.gd")
const Tonnerre := preload("res://scripts/boss_final/foudre/tonnerre.gd")
const Autel := preload("res://scripts/boss_final/ossature/autel.gd")
const Etincelle := preload("res://scripts/boss_final/foudre/etincelle.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const PHASES := [
	preload("res://scripts/boss_final/foudre/phase_pylones.gd"),
	preload("res://scripts/boss_final/foudre/phase_moities.gd"),
	preload("res://scripts/boss_final/foudre/phase_circuit.gd"),
]
const ESPRITS_DU_CIRCUIT := ["air", "eau", "feu", "terre"]
const HAUTEUR_D_ENTREE := 9.0
const PLACE_LIBRE := 5.5
const A_COTE := 2.2
const PERCHE := 2.0  # plus haut que ça au-dessus de l'arène, on est sur un socle

var arene: Node3D
var attaques: Node3D
var ciel: Node3D  # les éclairs qui en tombent
var elementaire: CharacterBody3D
var pylones: Array = []
var aimants := {}  # joueur -> aimant
var phase: Node3D
var rang := 0      # 1 à 3 ; 0 avant le début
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
	for i in 4:
		var pylone := Pylone.new(_r["pylones"]["couleurs"][i])
		var place: Vector3 = Arene.COINS[i] * float(_r["pylones"]["place_m"])
		pylone.position = place - arene.morceaux[i].position
		pylone.aimants = aimants
		pylone.fige = true
		pylone.electrocute.connect(punir.bind("feu", "etincelles"))
		pylone.eteint.connect(func() -> void: noter("pylône %s éteint" % pylone.couleur))
		arene.morceaux[i].add_child(pylone)
		pylones.append(pylone)
	elementaire = Elementaire.new()
	add_child(elementaire)
	elementaire.placer(arene.to_global(Vector3(0, HAUTEUR_D_ENTREE, -6)))
	attaques = Attaques.new()
	attaques.arene = arene
	attaques.epargne = en_eclair
	attaques.touche.connect(punir)
	attaques.paree.connect(_sur_parade)
	add_child(attaques)
	ciel = Ciel.new()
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
	for cle: String in _r["punitions"]:
		if cle.contains("."):
			punitions.regler(cle.get_slice(".", 0), cle.get_slice(".", 1), _r["punitions"][cle])
	punitions.commencee.connect(_sur_punition)
	punitions.terminee.connect(_sur_fin_de_punition)
	arene.joueurs = joueurs
	attaques.joueurs = joueurs
	ciel.joueurs = joueurs
	for joueur: CharacterBody3D in joueurs:
		var aimant := Aimant.new(joueur, arene)
		aimant.poles = pylones
		aimant.accroche.connect(_sur_accroche.bind(joueur))
		aimant.repousse.connect(func(_pole: Node3D) -> void: punir(joueur, "air", "meme_couleur"))
		aimant.couleur_changee.connect(func(couleur: String) -> void: noter("charge " + couleur))
		add_child(aimant)
		aimants[joueur] = aimant
		# De l'énergie : on passe au travers. Solide, il tombe sur le joueur et
		# l'enfonce dans le sol.
		elementaire.add_collision_exception_with(joueur)
	# Sa vie, c'est trois examens réussis tout juste : la barre dit où on en est.
	elementaire.personnage.definir_pv_max(ceili(3.0 * ExamenDegats.seuil_pour(self, float(_r["examen_s"]))))
	elementaire.personnage.restaurer_tout()
	Formes.son(self, "cri", elementaire.global_position)
	get_tree().create_timer(float(_r["entree_s"]), false, true).timeout.connect(func() -> void:
		if en_cours:
			commencer_phase(1))


func arreter() -> void:
	super()
	if phase != null:
		phase.queue_free()
		phase = null
	if tonnerre != null:
		tonnerre.queue_free()
		tonnerre = null
	attaques.effacer()
	_calmer_le_ciel()
	examen.annuler()
	arene.tout_eteindre()
	elementaire.touchable = false
	_retirer_les_aimants()


func _exit_tree() -> void:
	_retirer_les_aimants()


# --- L'enchaînement -------------------------------------------------------------

## [param rappel] : après un examen raté. Sert aussi à essayer une phase seule.
func commencer_phase(nouveau: int, rappel := false) -> void:
	if phase != null:
		phase.queue_free()
	rang = nouveau
	phase = PHASES[rang - 1].new()
	phase.p = self
	add_child(phase)
	phase.finie.connect(_sur_phase_finie)
	if rang == 1:
		phase.pare.connect(_sur_parade.bind("plongeon"))
	elif rang == 3:
		phase.morceau_commence.connect(func(morceau: int) -> void:
			punitions.voix.dire(ESPRITS_DU_CIRCUIT[morceau], "circuit", 1))
	noter("commence" + (", après un examen raté" if rappel else ""))
	phase.commencer(rappel)
	phase_commencee.emit(rang, rappel)


func _sur_phase_finie() -> void:
	phase.suspendre()
	attaques.effacer()
	_calmer_le_ciel()
	arene.tout_eteindre()
	var point: Vector3 = elementaire.global_position
	match rang:
		2:
			point = phase.point_du_choc
		3:
			point = phase.borne.move_toward(arene.morceaux[0].global_position, 4.0)
	point = _ou_tomber(point)
	if rang < 3:  # le circuit, lui, reste jusqu'à la fin
		phase.queue_free()
		phase = null
	elementaire.montrer(true)
	elementaire.tomber(point)
	elementaire.plancher = roundi(elementaire.personnage.obtenir_pv_max() * (3 - rang) / 3.0)
	# Bouclier levé, on ne peut pas attaquer : il retombe, sinon la parade qui vient
	# de le mettre à terre coûterait deux des huit secondes.
	for joueur: Node3D in joueurs_debout():
		if joueur.get_node("CombatJoueur").bouclier_leve():
			joueur.get_node("CombatJoueur").interrompre()
		viser(joueur, elementaire)  # à terre : pas de temps perdu à le désigner
	examen.ouvrir(elementaire, float(_r["examen_s"]))
	examen_ouvert.emit(rang)


# Au sol, à côté du joueur et jamais dans un socle : il faut pouvoir l'approcher.
func _ou_tomber(point: Vector3) -> Vector3:
	point.y = arene.global_position.y
	var proche := le_plus_proche(point)
	if proche != null and Formes.a_plat(proche.global_position, point) < A_COTE:
		var loin := Vector3(point.x - proche.global_position.x, 0.0, point.z - proche.global_position.z)
		if loin.length() < 0.1:
			loin = arene.global_position - point + Vector3(0.1, 0.0, 0.1)
		point += loin.normalized() * A_COTE
	for pylone: Node3D in pylones:
		if Formes.a_plat(point, pylone.global_position) < PLACE_LIBRE:
			var pied := Vector3(pylone.global_position.x, point.y, pylone.global_position.z)
			var milieu: Vector3 = arene.morceaux[pylones.find(pylone)].global_position if rang == 3 \
				else arene.global_position
			point = pied + (milieu - pied).normalized() * PLACE_LIBRE
	return point


# Assez de dégâts : on n'attend pas la fin du temps.
func _conclure() -> void:
	examen.fermer.call_deferred()


func _sur_examen(reussi: bool) -> void:
	if not en_cours or vaincu:
		return
	reussi = reussi or elementaire.au_plancher()
	noter("examen %s, %d %% du seuil" % ["réussi" if reussi else "raté", roundi(examen.avance() * 100.0)])
	elementaire.se_relever()
	if not reussi:
		expliquer("examen")
		commencer_phase(rang, true)
	elif rang < 3:
		# Ce qui manquait encore part avec la phase : la barre reste juste.
		elementaire.personnage.definir_pv(elementaire.plancher)
		commencer_phase(rang + 1)
	else:
		_mourir()


# --- Sa mort, puis l'autel ---------------------------------------------------------

func _mourir() -> void:
	vaincu = true
	elementaire.etat = elementaire.Etat.MORT
	_retirer_les_aimants()
	tonnerre = Tonnerre.new()
	tonnerre.elementaire = elementaire
	tonnerre.fil = phase.fil
	tonnerre.au_noir.connect(_montrer_l_autel)
	tonnerre.tonne.connect(func() -> void: arene.souffler_les_nuages(2.0))
	tonnerre.finie.connect(func() -> void: punitions.voix.dire(element, "vaincu", 1))
	add_child(tonnerre)
	miniboss_vaincu.emit()


# L'écran est noir : l'arène se referme, le fil et les pylônes ne servent plus.
func _montrer_l_autel() -> void:
	phase.queue_free()
	phase = null
	elementaire.montrer(false)
	arene.reunir(0.0)
	autel = Autel.new()
	autel.couleur = Formes.couleur("case")
	autel.touche.connect(_sur_autel)
	add_child(autel)
	autel.global_position = arene.global_position
	autel.ouvrir()
	for i in joueurs.size():
		if is_instance_valid(joueurs[i]) and Conduite.vivant(joueurs[i]):
			Conduite.poser(joueurs[i], arrivee().origin + Vector3.RIGHT * 1.5 * i)


# Son énergie n'est pas perdue : elle passe dans le joueur.
func _sur_autel(joueur: Node3D) -> void:
	Formes.eclair(self, autel.global_position + Vector3.UP * 1.8, joueur.global_position + Vector3.UP)
	Formes.son(self, "change", joueur.global_position)
	Etincelle.donner(joueur)
	noter("autel touché")
	autel_touche.emit(element)


# --- Les éclairs du ciel ------------------------------------------------------------

# Tout le temps, sauf quand le joueur ne peut pas les éviter, et pendant l'examen :
# son seuil est calculé pour huit secondes d'attaque sans esquive.
func _ou_frapper(joueur: Node3D, secondes: float) -> Dictionary:
	if not en_cours or vaincu or phase == null or examen.ouvert() or _sans_defense(joueur) \
			or not aimants.has(joueur) or aimants[joueur].etat != Aimant.Etat.LIBRE:
		return {}
	if rang < 3 and arene.to_local(joueur.global_position).y > PERCHE:
		return {}
	return phase.ou_frapper(joueur, secondes)


## Porté par le courant, puni ou étourdi : il ne peut rien éviter.
func _sans_defense(joueur: Node3D) -> bool:
	return en_eclair(joueur) or a_l_abri(joueur) or Etourdissement.est_etourdi(joueur)


func _calmer_le_ciel() -> void:
	ciel.effacer()
	var comptes: Array = ciel.bilan()
	if comptes[0] > 0:
		noter("éclairs du ciel : %d évités, %d reçus" % [comptes[0] - comptes[1], comptes[1]])


## Une ligne dans le journal de partie : « [boss final] foudre, phase 2 : examen réussi ».
## Les punitions s'y écrivent toutes seules.
func noter(texte: String) -> void:
	Punitions.noter("foudre, phase %d : %s" % [rang, texte])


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


## Tiré par un pôle : rien ne le touche.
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


func _sur_parade(joueur: Node3D, erreur := "boule") -> void:
	punitions.payer_la_parade(joueur, "eau", erreur, elementaire)
	if aimants.has(joueur):
		aimants[joueur].changer()


# Arrivé sur un pylône : il devient la cible, un seul coup suffit.
func _sur_accroche(pole: Node3D, joueur: Node3D) -> void:
	if pole in pylones:
		viser(joueur, pole)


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


# L'esprit de la foudre le ramène en un éclair.
func _ramener(joueur: CharacterBody3D) -> void:
	if aimants.has(joueur):
		aimants[joueur].lacher()
	var point: Vector3 = arrivee().origin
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
