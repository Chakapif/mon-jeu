extends PlateformeElement
## =============================================================================
## plateforme_terre.gd — La plateforme de la terre : le Ver géant
## =============================================================================
## Racine de scenes/boss_final/terre/plateforme.tscn. Trois endroits, trois phases
## (nœuds « Sol », « Dos », « Ventre »), un tiers de sa vie chacune :
##   sous nos pieds   il est aveugle et chasse au bruit
##   sur son dos      courir vers la tête
##   dans son ventre  grimper jusqu'au cœur avant l'acide
## Chaque phase finit par l'examen des dégâts. Puis l'autel.
##
## Ce script tient le fil et ce qui sert aux trois : punitions, transport des héros,
## examen, sons. Réglages : bdd/data/boss_final/terre.json.
##
## Erreurs annoncées aux esprits (voix) : terre.trou, terre.dos, terre.acide ;
## air.jaillissement, air.queue ; eau.sable ; feu.racines. Sans punition :
## terre.colonne (longtemps sans l'assommer), terre.examen. Les autres coups ne font que
## du mal : blesser().

## Une phase commence : 0 le sol, 1 le dos, 2 le ventre.
signal phase_commencee(rang: int)
signal autel_ouvert
## L'Esprit de la terre explique, sans punir.
signal conseil_donne(erreur: String)
## Un coup sans punition a porté (blesser()).
signal blesse(joueur: Node3D, nom: String)

const Autel := preload("res://scripts/boss_final/ossature/autel.gd")
const Cible := preload("res://scripts/boss_final/terre/cible_ver.gd")
const Gestes := preload("res://scripts/boss_final/terre/gestes.gd")
const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const COLONNE_QUI_POUSSE := "res://assets/boss_final/ver/colonne_b.glb"  # 5,5 m
const Monde := preload("res://scripts/boss_final/terre/monde/monde_terre.gd")
const Rafale := preload("res://scripts/boss_final/commun/rafale.gd")
const Renvoi := preload("res://scripts/boss_final/terre/renvoi_du_ver.gd")
## Secondes pour que le voile de sable (ou de nuit) couvre la vue, puis se lève.
const VOILE_VIENT := 0.35
const VOILE_PART := 0.5
## À l'arrivée et au départ, il est déjà là : il se déchire en tant de secondes.
const VOILE_ARRIVEE := 1.1
## Ce qui file sous le Ver quand on est sur son dos, en mètres par seconde.
const ALLURE_DU_VER := 14.0

var reglages: Dictionary = Formes.reglages()
var ver: CharacterBody3D
var gestes: Node
var examen: ExamenDegats
var phase: Node3D
var rang := -1
## Le désert, le ciel et le vent autour (monde_terre.gd) : ce qu'on voit, jamais une règle.
var monde: Node3D
## Vie d'une phase : un tiers du Ver.
var vie_par_phase := 0

var _portes := {}   # héros -> {depart, place, temps, duree, ensuite, colonne}
var _masques := {}  # héros -> son masque de collision d'avant
var _continus := {} # nom -> son qui dure
var _temps := 0.0
var _change := false
var _tour := 0  # change quand gagner() coupe court
var _conseils := {} # erreur -> combien de fois
var _renvoi: Node3D  # il recrache le héros : le temps est fini

@onready var _phases: Array = [$Sol, $Dos, $Ventre]


func _ready() -> void:
	element = "terre"
	monde = Monde.new()
	monde.name = "Monde"
	add_child(monde)
	for endroit in _phases:
		endroit.plateforme = self
		endroit.finie.connect(_sur_phase_finie)


func demarrer(les_joueurs: Array, les_acquis: Array) -> void:
	super(les_joueurs.duplicate(), les_acquis)
	for esprit: String in reglages["punitions"]["reglages"]:
		for erreur: String in reglages["punitions"]["reglages"][esprit]:
			punitions.regler(esprit, erreur, reglages["punitions"]["reglages"][esprit][erreur])
	for joueur: CharacterBody3D in joueurs:
		_masques[joueur] = joueur.collision_mask
	gestes = Gestes.new()
	add_child(gestes)
	gestes.suivre(joueurs)
	var fiche: Dictionary = reglages["ver"]
	vie_par_phase = ceili(ExamenDegats.seuil_pour(self, float(fiche["examen_s"])) * float(fiche["vie_en_examens"]))
	ver = Cible.new(str(fiche["nom"]), vie_par_phase * _phases.size(), float(fiche["rayon"]))
	ver.fin_gagnee = gagner
	add_child(ver)
	examen = ExamenDegats.new()
	add_child(examen)
	examen.fini.connect(_sur_examen_fini)
	# Le seuil suffit : bien joué, on n'attend pas la fin du temps.
	examen.seuil_atteint.connect(examen.fermer, CONNECT_DEFERRED)
	for joueur in joueurs:
		_voiler(joueur, Monde.couleur_du_sable(), true)
	_commencer_la_phase(0)


func arreter() -> void:
	if not en_cours:
		return
	super()
	if phase != null:
		phase.arreter()
	if _renvoi != null:
		_renvoi.finir()
	monde.rendre()
	if examen != null:
		examen.annuler()
	if ver != null and ver.est_vivant():
		ver.touchable = false
	for joueur in _portes.keys():
		_deposer(joueur)
	for joueur in _masques:
		if is_instance_valid(joueur):
			joueur.collision_mask = _masques[joueur]
	_masques.clear()
	gestes.lacher()
	for nom in _continus:
		_continus[nom].stop()


func _exit_tree() -> void:
	arreter()


## Le temps est fini : il ressort et recrache le héros (renvoi_du_ver.gd). Mort, il ne peut plus.
func renvoyer() -> float:
	if not en_cours or joueurs.is_empty() or not ver.est_vivant():
		return super()
	if _renvoi == null:
		examen.annuler()
		_tour += 1  # un changement d'endroit déjà commencé s'arrête là
		_change = true
		ver.touchable = false
		phase.en_cours = false
		for joueur in _portes.keys():
			_deposer(joueur)
		noter("le temps est fini, il recrache le héros (il était : %s)" % phase.name)
		_renvoi = Renvoi.new()
		add_child(_renvoi)
		_renvoi.commencer(self, _phases[0].corps)
	return _renvoi.duree()


## Son île, sans aucun combat dessus.
func montrer_le_dehors() -> void:
	phase.arreter()
	_phases[0].montrer_l_ile(true)
	monde.au_sol(joueurs)
	for joueur: Node3D in joueurs:
		joueur.set_physics_process(false)  # la phase vient de le rendre


func couleur_du_voile() -> Color:
	return Monde.couleur_du_sable()


func _physics_process(delta: float) -> void:
	for joueur in _portes.keys():
		_transporter(joueur, delta)
	if not en_cours:
		return
	_temps += delta
	# Un héros mort n'est plus d'ici : le jeu s'en occupe. Plus personne : fini.
	for joueur in joueurs.duplicate():
		if not Gestes.vivant(joueur):
			joueurs.erase(joueur)
			_deposer(joueur)
	if joueurs.is_empty():
		arreter()


# --- Le fil du combat ---------------------------------------------------------------------

func _commencer_la_phase(suivante: int) -> void:
	rang = suivante
	phase = _phases[rang]
	phase.ver = ver
	ver.plancher = vie_par_phase * (_phases.size() - 1 - rang)
	match rang:
		0:
			monde.au_sol(joueurs)
		1:
			monde.sur_le_dos(joueurs, ALLURE_DU_VER, float(reglages["dos"]["rayon_piste"]), phase.hauteur_du_sable())
		2:
			monde.dans_le_ventre()
	phase.commencer()
	noter("%s commence" % phase.name)
	phase_commencee.emit(rang)


## Une ligne au journal de partie, avec les secondes depuis l'arrivée.
func noter(message: String) -> void:
	Punitions.noter("Ver géant, %.0f s : %s" % [_temps, message])


## L'examen des dégâts ; [param corps] : ce qui se fissure. [param duree] : le temps
## dont le seuil est tiré, 0 pour celui du Ver ; [param en_plus] : secondes offertes à
## qui doit aussi esquiver.
func ouvrir_examen(corps: Node3D, duree := 0.0, en_plus := 0.0) -> void:
	ver.apparence = corps
	examen.ouvrir(ver, duree if duree > 0.0 else float(reglages["ver"]["examen_s"]))
	examen.restant += en_plus


func _sur_examen_fini(reussi: bool) -> void:
	if not en_cours:
		return
	noter("examen %s, %d %%" % ["réussi" if reussi else "raté", roundi(examen.avance() * 100.0)])
	if not reussi:
		conseiller("examen")
	phase.examen_fini(reussi)


## Le combat finit ici, gagné, où qu'il en soit (/kill) : dans son ventre, le cœur cède.
func gagner() -> void:
	if not en_cours or not ver.est_vivant():
		return
	examen.annuler()
	_tour += 1  # un changement d'endroit déjà commencé s'arrête là
	_change = false
	var fin := _phases.size() - 1
	if rang < fin:
		phase.arreter()
		_phases[0].montrer_l_ile(false)
		_commencer_la_phase(fin)
	_sur_phase_finie()


func _sur_phase_finie() -> void:
	if _change or not en_cours:
		return
	_change = true
	phase.en_cours = false
	ver.touchable = false
	if rang == _phases.size() - 1:
		ver.plancher = 0
		ver.mourir()
		son("mort", ver.global_position)
		noter("vaincu")
		punitions.voix.dire(element, "vaincu", 1)
		miniboss_vaincu.emit()
	else:
		ver.personnage.definir_pv(ver.plancher)
		son("avale" if rang == 1 else "jaillit", ver.global_position)
	# Un nuage de sable, ou la nuit de sa gueule, cache le changement d'endroit.
	for joueur in joueurs:
		_voiler(joueur, Monde.couleur_du_sable() if rang != 1 else Color("0d0503"))
	var tour := _tour
	await get_tree().create_timer(VOILE_VIENT, false, true).timeout
	if tour != _tour or not en_cours or not is_inside_tree():
		return
	_change = false
	phase.arreter()
	if rang == 0:
		_phases[0].montrer_l_ile(false)
	if rang < _phases.size() - 1:
		_commencer_la_phase(rang + 1)
	else:
		_recracher()


# Mort, il recrache tout le monde sur son île, et l'autel sort du sable.
func _recracher() -> void:
	_phases[0].montrer_l_ile(true)
	monde.au_sol(joueurs)
	var angle := 0.0
	for joueur in joueurs:
		var place := global_position + Vector3(sin(angle), 0.0, cos(angle)) * 6.0 + Vector3.UP * 1.0
		poser(joueur, place, global_position + Vector3.UP - place)
		lancer(joueur, float(reglages["fin"]["recrache_vitesse"]))
		angle += TAU / joueurs.size()
	son("jaillit", global_position)
	Formes.nuage(self, global_position, 6.0)
	await get_tree().create_timer(float(reglages["fin"]["autel_apres_s"]), false, true).timeout
	if en_cours and is_inside_tree():
		_ouvrir_l_autel()


func _ouvrir_l_autel() -> void:
	var autel := Autel.new()
	autel.name = "Autel"
	autel.couleur = Formes.couleur("autel")
	autel.touche.connect(func(_joueur: Node3D) -> void:
		# La rafale les emporte, et se déchire une fois de retour dans le Néant.
		for joueur in joueurs:
			if is_instance_valid(joueur):
				_voiler(joueur, Monde.couleur_du_sable(), true)
		autel_touche.emit(element))
	add_child(autel)
	autel.position.y = -3.0
	var sortie := autel.create_tween()
	sortie.tween_property(autel, "position:y", 0.0, 1.0).set_ease(Tween.EASE_OUT)
	sortie.tween_callback(autel.ouvrir)
	son("pierre", global_position)
	autel_ouvert.emit()


# --- Les punitions ---------------------------------------------------------------------------

## Vrai si la punition a pris. « air » : le vent le lance, à lui de choisir où il
## retombe. « terre » : la phase le repose ensuite avec porter().
func punir(joueur: Node3D, esprit: String, erreur: String) -> bool:
	if not en_cours or not Gestes.vivant(joueur) or porte(joueur) \
			or not punitions.appliquer(joueur, esprit, erreur, ver):
		return false
	if esprit == "air" and Gestes.vivant(joueur):
		lancer(joueur, float(reglages["punitions"]["lancer_vitesse"]))
	return true


## Un coup qui ne fait que du mal : ni étourdi, ni déplacé. [param part] : part de sa
## vie, comme le prix des punitions. Jamais sur un héros puni, porté ou protégé.
func blesser(joueur: Node3D, part: float, nom: String) -> bool:
	if not en_cours or not Gestes.vivant(joueur) or occupe(joueur) or punitions.protege(joueur):
		return false
	Punitions.annoncer(ver, nom)
	noter("%s, %d %% de vie" % [nom, roundi(part * 100.0)])
	joueur.get_node("CombatJoueur").stats.blesser(
		ceili(get_node("/root/Joueur").personnage.pv_max_sans_equipement() * part))
	blesse.emit(joueur, nom)
	return true


## Le temps perdu n'est pas une faute : l'esprit le dit, sans rien prendre.
func conseiller(erreur: String) -> void:
	_conseils[erreur] = _conseils.get(erreur, 0) + 1
	punitions.voix.dire(element, erreur, _conseils[erreur])
	conseil_donne.emit(erreur)


## Puni ou porté en ce moment : aucune attaque ne le vise.
func occupe(joueur: Node3D) -> bool:
	return porte(joueur) or punitions.en_cours(joueur)


## Quelqu'un paie : ce qui monte ou s'enfonce tout seul attend, pour ne jamais
## punir deux fois la même erreur.
func quelqu_un_paie() -> bool:
	return joueurs.any(func(j) -> bool: return occupe(j))


# --- Déplacer un héros --------------------------------------------------------------------------

func lancer(joueur: CharacterBody3D, vitesse: float) -> void:
	joueur.velocity = Vector3(joueur.velocity.x, vitesse, joueur.velocity.z)
	# Il quitte le sol tout de suite, sinon player.gd remet sa vitesse à zéro.
	joueur.move_and_slide()


## D'un coup, sans glissade. [param devant] : où il regarde, caméra derrière lui.
func poser(joueur: CharacterBody3D, place: Vector3, devant := Vector3.ZERO) -> void:
	joueur.global_position = place
	joueur.velocity = Vector3.ZERO
	if devant != Vector3.ZERO:
		joueur.cap = atan2(devant.x, devant.z)
		joueur.knight.rotation.y = joueur.cap
		joueur.camera_rig.rotation.y = joueur.cap + PI
	joueur.reset_physics_interpolation()


func porte(joueur: Node3D) -> bool:
	return _portes.has(joueur)


## Une colonne de pierre pousse sous lui et l'emmène à [param place] : un point, ou
## une fonction si l'endroit bouge. [param ensuite] est appelée à l'arrivée.
func porter(joueur: CharacterBody3D, place: Variant, ensuite := Callable(), duree := 0.0) -> void:
	_deposer(joueur)
	if not Gestes.vivant(joueur):
		if ensuite.is_valid():
			ensuite.call()
		return
	var colonne: Node3D = null
	if duree <= 0.0:
		colonne = Node3D.new()  # son milieu est 6 m sous les pieds du héros
		var fut := Formes.ruine(COLONNE_QUI_POUSSE)
		fut.scale = Vector3(0.95, 12.0 / 5.5, 0.95)
		fut.position.y = -6.0
		colonne.add_child(fut)
		add_child(colonne)
		son("pierre", joueur.global_position)
	joueur.set_physics_process(false)
	joueur.velocity = Vector3.ZERO
	_portes[joueur] = {"depart": joueur.global_position, "place": place, "temps": 0.0,
		"duree": duree if duree > 0.0 else float(reglages["punitions"]["colonne_montee_s"]),
		"ensuite": ensuite, "colonne": colonne}


func _transporter(joueur, delta: float) -> void:
	if not is_instance_valid(joueur):
		_portes.erase(joueur)
		return
	var trajet: Dictionary = _portes[joueur]
	trajet["temps"] += delta
	var part := minf(trajet["temps"] / trajet["duree"], 1.0)
	var but: Vector3 = trajet["place"].call() if trajet["place"] is Callable else trajet["place"]
	joueur.global_position = trajet["depart"].lerp(but, smoothstep(0.0, 1.0, part))
	if trajet["colonne"] != null:
		trajet["colonne"].global_position = joueur.global_position + Vector3.DOWN * 6.0
	if part >= 1.0:
		_deposer(joueur)


func _deposer(joueur) -> void:
	if not _portes.has(joueur):
		return
	var trajet: Dictionary = _portes[joueur]
	_portes.erase(joueur)
	if trajet["colonne"] != null:
		var fin: Tween = trajet["colonne"].create_tween()
		fin.tween_property(trajet["colonne"], "position:y", trajet["colonne"].position.y - 12.0, 1.0)
		fin.tween_callback(trajet["colonne"].queue_free)
	if is_instance_valid(joueur):
		joueur.velocity = Vector3.ZERO
		joueur.set_physics_process(true)
	if trajet["ensuite"].is_valid():
		trajet["ensuite"].call()


# Une rafale de sable (ou la nuit de sa gueule) passe devant ses yeux. [param deja_la] : elle
# couvre tout dès la première image, puis se déchire.
func _voiler(joueur: Node3D, teinte: Color, deja_la := false) -> void:
	Rafale.poser(joueur, teinte, 0.0 if deja_la else VOILE_VIENT * 0.8, VOILE_VIENT * 0.4,
		VOILE_ARRIVEE if deja_la else VOILE_PART)


# --- Les sons --------------------------------------------------------------------------------------

func son(nom: String, point: Vector3) -> void:
	var lecteur := _lecteur(nom)
	lecteur.finished.connect(lecteur.queue_free)
	add_child(lecteur)
	lecteur.global_position = point
	lecteur.play()


## Un son qui dure, entendu de partout pareil : le grondement. Son silence compte
## autant que lui.
func son_continu(nom: String, allume: bool) -> void:
	if not _continus.has(nom):
		if not allume:
			return
		var lecteur := _lecteur(nom)
		lecteur.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		lecteur.finished.connect(lecteur.play)
		add_child(lecteur)
		_continus[nom] = lecteur
	if allume and not _continus[nom].playing:
		_continus[nom].play()
	elif not allume:
		_continus[nom].stop()


func _lecteur(nom: String) -> AudioStreamPlayer3D:
	var fiche: Dictionary = reglages["sons"][nom]
	var lecteur := AudioStreamPlayer3D.new()
	lecteur.stream = load(str(fiche["fichier"]))
	lecteur.pitch_scale = float(fiche["ton"])
	lecteur.volume_db = float(fiche["volume_db"])
	lecteur.unit_size = 25.0
	if AudioServer.get_bus_index("Bruitages") >= 0:
		lecteur.bus = &"Bruitages"
	return lecteur
