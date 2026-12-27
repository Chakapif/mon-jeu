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
## air.jaillissement, air.queue, air.epines ; eau.sable, eau.onde ; feu.racines,
## feu.onde.

## Une phase commence : 0 le sol, 1 le dos, 2 le ventre.
signal phase_commencee(rang: int)
signal autel_ouvert

const Cible := preload("res://scripts/boss_final/terre/cible_ver.gd")
const Gestes := preload("res://scripts/boss_final/terre/gestes.gd")
const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
## Secondes pour que le voile de sable (ou de nuit) couvre la vue, puis se lève.
const VOILE_VIENT := 0.35
const VOILE_PART := 0.5

var reglages: Dictionary = Formes.reglages()
var ver: CharacterBody3D
var gestes: Node
var examen: ExamenDegats
var phase: Node3D
var rang := -1
## Vie d'une phase : un tiers du Ver.
var vie_par_phase := 0

var _portes := {}   # héros -> {depart, place, temps, duree, ensuite, colonne}
var _masques := {}  # héros -> son masque de collision d'avant
var _continus := {} # nom -> son qui dure
var _change := false

@onready var _phases: Array = [$Sol, $Dos, $Ventre]


func _ready() -> void:
	element = "terre"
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
	add_child(ver)
	examen = ExamenDegats.new()
	add_child(examen)
	examen.fini.connect(_sur_examen_fini)
	# Le seuil suffit : bien joué, on n'attend pas la fin du temps.
	examen.seuil_atteint.connect(examen.fermer, CONNECT_DEFERRED)
	_commencer_la_phase(0)


func arreter() -> void:
	if not en_cours:
		return
	super()
	if phase != null:
		phase.arreter()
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


func _physics_process(delta: float) -> void:
	for joueur in _portes.keys():
		_transporter(joueur, delta)
	if not en_cours:
		return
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
	phase.commencer()
	phase_commencee.emit(rang)


## L'examen des dégâts ; [param corps] : ce qui se fissure.
func ouvrir_examen(corps: Node3D) -> void:
	ver.apparence = corps
	examen.ouvrir(ver, float(reglages["ver"]["examen_s"]))


func _sur_examen_fini(reussi: bool) -> void:
	if en_cours:
		phase.examen_fini(reussi)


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
		miniboss_vaincu.emit()
	else:
		ver.personnage.definir_pv(ver.plancher)
		son("avale" if rang == 1 else "jaillit", ver.global_position)
	# Un nuage de sable, ou la nuit de sa gueule, cache le changement d'endroit.
	for joueur in joueurs:
		_voiler(joueur, Formes.couleur("sable") if rang != 1 else Color("0d0503"))
	await get_tree().create_timer(VOILE_VIENT, false, true).timeout
	if not en_cours or not is_inside_tree():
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
	var autel := Area3D.new()
	autel.name = "Autel"
	autel.collision_layer = 0
	autel.collision_mask = 1  # le héros est sur le calque du décor
	var forme := CylinderShape3D.new()
	forme.radius = float(reglages["fin"]["autel_rayon"])
	forme.height = 3.0
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position.y = 1.5
	autel.add_child(collision)
	var socle := CylinderMesh.new()
	socle.top_radius = 1.0
	socle.bottom_radius = 1.4
	socle.height = 1.0
	socle.radial_segments = 6
	var pierre := Formes.maille(socle, Formes.matiere(Formes.couleur("pierre")))
	pierre.position.y = 0.5
	autel.add_child(pierre)
	var gemme := PrismMesh.new()
	gemme.size = Vector3(0.8, 1.2, 0.8)
	var coeur := Formes.maille(gemme, Formes.matiere(Color("c98a3c"), 1.8))
	coeur.position.y = 1.9
	autel.add_child(coeur)
	add_child(autel)
	autel.body_entered.connect(func(corps: Node3D) -> void:
		if corps in joueurs and en_cours:
			autel.set_deferred("monitoring", false)
			autel_touche.emit(element))
	var sortie := autel.create_tween()
	autel.position.y = -3.0
	sortie.tween_property(autel, "position:y", 0.0, 1.0).set_ease(Tween.EASE_OUT)
	son("pierre", global_position)
	autel_ouvert.emit()


# --- Les punitions ---------------------------------------------------------------------------

## Vrai si la punition a pris. « air » : le vent le lance, à lui de choisir où il
## retombe. « terre » : la phase le repose ensuite avec porter().
func punir(joueur: Node3D, esprit: String, erreur: String) -> bool:
	if not en_cours or not Gestes.vivant(joueur) or porte(joueur) \
			or not punitions.appliquer(joueur, esprit, erreur):
		return false
	if esprit == "air" and Gestes.vivant(joueur):
		lancer(joueur, float(reglages["punitions"]["lancer_vitesse"]))
	return true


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
	var colonne: MeshInstance3D = null
	if duree <= 0.0:
		var fut := CylinderMesh.new()
		fut.top_radius = 0.9
		fut.bottom_radius = 1.1
		fut.height = 12.0
		fut.radial_segments = 7
		colonne = Formes.maille(fut, Formes.matiere(Formes.couleur("pierre")))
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


# Une bulle autour de sa tête et de sa caméra : rien n'est dessiné sur l'écran.
func _voiler(joueur: Node3D, teinte: Color) -> void:
	var bulle := SphereMesh.new()
	bulle.radius = 10.0
	bulle.height = 20.0
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.no_depth_test = true
	matiere.render_priority = 100
	matiere.albedo_color = Color(teinte, 0.0)
	var voile := Formes.maille(bulle, matiere)
	voile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	joueur.add_child(voile)
	var fondu := voile.create_tween()
	fondu.tween_property(matiere, "albedo_color:a", 1.0, VOILE_VIENT * 0.8)
	fondu.tween_interval(VOILE_VIENT * 0.4)
	fondu.tween_property(matiere, "albedo_color:a", 0.0, VOILE_PART)
	fondu.tween_callback(voile.queue_free)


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
