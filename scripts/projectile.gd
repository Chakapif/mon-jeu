extends Node3D
## =========================================================================
## projectile.gd — Projectile en ligne droite (poignard lancé...)
## =========================================================================
## Créé par combat_joueur.gd (joueur) ou ennemi.gd (tireur), qui remplit les
## variables ci-dessous avec les données de l'attaque. Il s'arrête au premier
## obstacle, blesse celui-ci s'il sait encaisser (ennemi ou joueur), et
## disparaît au bout de sa portée. Il file droit : on l'esquive en bougeant.
## Avec "traverse", les ennemis ne l'arrêtent pas.

const Calques := preload("res://scripts/calques.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const PassageLibre := preload("res://scripts/passage_libre.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")

## Émis quand il touche quelque chose (pas quand il s'éteint en bout de course).
signal arrive(point: Vector3)
## Émis quand ce qu'il touche est un ennemi.
signal touche_ennemi
## Émis pour chaque ennemi blessé, explosion comprise.
signal coup_porte(cible: Node3D, degats: int)

## Tir du joueur : décor, arbres et personnages.
const MASQUE_JOUEUR := Calques.OBSTACLES | Calques.PERSONNAGES
## Tir d'un ennemi : décor (le joueur y est) et arbres. Il traverse les ennemis.
const MASQUE_ENNEMI := Calques.OBSTACLES

var direction := Vector3.FORWARD
var vitesse := 0.0
var portee := 0.0
var degats := 0
var critiquable := true  # faux : ce coup est déjà doublé (la flèche dorée)
## Qui l'a tiré, pour l'écran de fin.
var cause := ""
var acharnement := 0.0  # touché, un ennemi poursuit au moins ce temps (s)
var fiche := {}         # le sort : ce qu'il fait subir, en plus, de plein fouet (controles_ennemi.gd)
var chemin_modele := ""
var dessinee_ailleurs := false  # ni modèle ni traînée ici : un autre dessin la montre
var son := ""  # nom sonore du tir (voir sons_jeu.gd)
var masque := MASQUE_JOUEUR
var camp := ""  # un corps de ce groupe l'arrête sans être blessé
var tireur := RID()  # ne se touche pas lui-même
var id_tireur := ""  # l'ennemi qui l'a lancé (Debug.id_de), pour le journal
var chemin_effet := ""  # scène d'effet qui suit le projectile (feu, foudre...)
# Rayon nul : pas d'explosion. Le groupe dit quel camp elle blesse.
var rayon_explosion := 0.0
var degats_explosion := 0
var groupe_explosion := "ennemis"
var rayon_autour := 0.0  # attaque 1 en zone (test) : voir autour()
## Ce qu'il fait de plus à chaque famille d'ennemis, fixé au départ (Styles.contre).
var contre := {}
## Tir du joueur : nom écrit au journal avec ce qu'il a touché ("" : rien).
var sort := ""

# Ennemi suivi jusqu'à le toucher (null : tout droit, esquivable). Les autres
# personnages sont traversés ; le décor arrête toujours.
var cible: Node3D
var distance_guidee := 0.0  # vol maximal en suivant la cible
## Au-dessus de zéro, il ne s'arrête plus aux ennemis : il blesse une fois tous ceux qui
## sont à tant de mètres de sa ligne au plus, et continue tout droit après sa
## cible, jusqu'au bout de sa portée ou au premier mur.
var traverse := 0.0
## Combien il en blesse au plus, puis il s'éteint ; sa cible garde toujours sa place, même
## au bout de la file. 0 : tous.
var touches_max := 0
## Ceux que "traverse" peut blesser (pouvoirs.gd). Sa cible en fait toujours partie.
var atteignables := Callable()

var parcouru := 0.0
var _but_vu := Vector3.INF  # où était la cible suivie à l'image d'avant
var _traverses: Array[RID] = []
var _perces := {}  # les ennemis traversés
var _depart := Vector3.ZERO
var _touches: Array = []  # pour journaliser()
var _vise: Node3D  # sa cible au départ

## Ce que les talents de l'arc changent à cette flèche (talents_arc.gd).
var surprise := 1.0        # force, sur un ennemi qui n'a rien vu
var perce := false         # traverse les ennemis en les blessant
var rebonds := 0           # combien d'ennemis de plus elle ira toucher
var rayon_de_rebond := 0.0
var part_du_rebond := 1.0  # force gardée à chaque rebond
var part_seul := 0.0       # personne d'autre : le même la reprend, avec cette part
var _deja: Array = []      # ceux qu'elle a blessés, une fois chacun
var _trainee := false  # tir du héros au dessin soigné (effets_heros.gd)


func _ready() -> void:
	_vise = cible
	_depart = global_position
	_orienter()
	if chemin_modele != "":
		var modele := (load(chemin_modele) as PackedScene).instantiate() as Node3D
		modele.rotation.x = -PI / 2.0  # lame du modèle vers +Y -> vers l'avant
		add_child(modele)
	# Orienté après son entrée dans la scène : ne pas glisser depuis avant.
	reset_physics_interpolation()
	var beaux := Effets.beaux_sorts(self)
	if beaux != null and beaux.vol(self, chemin_effet,
			"ennemi" if masque == MASQUE_ENNEMI else "joueur"):
		pass  # habillé par scripts/beaux_sorts/vol.gd
	elif chemin_effet != "" and ResourceLoader.exists(chemin_effet):
		add_child((load(chemin_effet) as PackedScene).instantiate())
	elif rayon_explosion > 0.0:
		_ajouter_boule()
	if is_in_group("projectiles_joueur") and EffetsHeros.actifs():
		var nom := EffetsHeros.nom_du_tir(fiche)
		_trainee = nom != ""
		if _trainee:
			if not dessinee_ailleurs:
				EffetsHeros.suivre(get_parent(), self, nom)


func _physics_process(delta: float) -> void:
	var limite := portee
	var reste := INF  # distance à la cible suivie
	if is_instance_valid(cible) and cible.est_vivant():
		var but := cible.global_position + Explosion.HAUTEUR_CORPS
		reste = global_position.distance_to(but)
		if reste > 0.01:
			direction = (but - global_position) / reste
			_orienter()
		limite = maxf(portee, distance_guidee)
	# Un tir guidé avance en plus de ce que sa cible a bougé : il la rattrape même
	# si elle vole plus vite que lui.
	var suivi := 0.0
	if reste != INF:
		var but_ici := cible.global_position + Explosion.HAUTEUR_CORPS
		suivi = 0.0 if _but_vu == Vector3.INF else _but_vu.distance_to(but_ici)
		_but_vu = but_ici
	var pas := clampf(vitesse * delta + suivi, 0.0, maxf(limite - parcouru, 0.0))
	var arrivee := global_position + direction * pas
	var requete := PhysicsRayQueryParameters3D.create(
		global_position, arrivee, _masque_en_vol(), [tireur] + _traverses)
	var touche := _corps_au_depart(requete) if parcouru == 0.0 else {}
	if touche.is_empty():
		touche = get_world_3d().direct_space_state.intersect_ray(requete)
	if traverse > 0.0:
		_blesser_la_file(arrivee if touche.is_empty() else touche.position)
		if touches_max > 0 and _perces.size() >= touches_max:
			_finir()
			return
	if not touche.is_empty():
		if touche.collider in _deja or is_instance_valid(cible) and touche.collider != cible \
				and touche.collider is CharacterBody3D and not (perce and touche.collider.is_in_group("ennemis")):
			_traverses.append(touche.collider.get_rid())
			return
		# Un peu en retrait de la surface : le mur touché doit abriter ce qui
		# est derrière lui.
		_frapper(touche.collider, touche.position + touche.normal * 0.1)
		return
	# Déjà contre la cible : le rayon, parti de son intérieur, ne la verrait pas. Percée avec
	# la file, à l'instant, elle n'est plus suivie.
	if reste <= maxf(pas, 0.4) and is_instance_valid(cible):
		if traverse == 0.0:
			_frapper(cible, global_position)
			return
		_transpercer(cible, global_position)
	global_position = arrivee
	parcouru += pas
	if parcouru >= limite:
		_au_bout()


# Rien touché, sa portée est finie.
func _au_bout() -> void:
	_annoncer_l_attaque()
	_finir()


# Le héros se tient dans un ennemi (passage_libre.gd) : un rayon parti de
# l'intérieur d'un corps ne le voit pas, sauf si on le demande.
func _corps_au_depart(requete: PhysicsRayQueryParameters3D) -> Dictionary:
	if not PassageLibre.ouvert():
		return {}
	requete.hit_from_inside = true
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	requete.hit_from_inside = false
	var corps: Node = touche.get("collider")
	return touche if corps != null and touche.normal == Vector3.ZERO \
		and (corps.is_in_group("ennemis") or corps.is_in_group("joueur")) else {}


# Dragon toujours ciblable en vol (carte d'essai) : le sort le suit jusqu'au bout,
# à travers le décor. La vue a été vérifiée au lancement, et il a bougé depuis.
func _masque_en_vol() -> int:
	var masque := self.masque & ~Calques.PERSONNAGES if traverse > 0.0 else self.masque
	if is_instance_valid(cible) and cible.has_method("suivi_en_vol") and cible.suivi_en_vol():
		return masque & ~Calques.OBSTACLES
	return masque


func _frapper(touche: Node, point: Vector3) -> void:
	_toucher(touche, point)
	journaliser(get_tree(), sort, _vise, _touches)
	_touches = []
	if touche.is_in_group("ennemis") and _continuer(touche as Node3D, point):
		_vise = cible
	else:
		queue_free()


# Ceux que frôle ce bout de vol, jusqu'à [param fin], du premier au dernier. Ni derrière un
# mur, ni dans le dos du tireur.
func _blesser_la_file(fin: Vector3) -> void:
	var file := []  # [mètres depuis ici, ennemi, point]
	for ennemi: Node3D in atteignables.call():
		var corps := ennemi.global_position + Explosion.HAUTEUR_CORPS
		var point := Geometry3D.get_closest_point_to_segment(corps, global_position, fin)
		if Explosion.distance_au_corps(point, ennemi) > traverse:
			continue
		var derriere := (corps - _depart).dot(direction) < 0.0 and Explosion.distance_au_corps(_depart, ennemi) > 0.0
		if not derriere and Explosion.voit(get_parent(), point, corps, ennemi):
			file.append([global_position.distance_to(corps), ennemi, point])
	file.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for frole: Array in file:
		_transpercer(frole[1], frole[2])


# Une seule fois chacun, « touches_max » au plus. Sa cible touchée, il ne la suit plus.
func _transpercer(ennemi: Node3D, point: Vector3) -> void:
	if ennemi == cible:
		cible = null
	var gardee := 1 if is_instance_valid(cible) and cible.est_vivant() else 0
	if _perces.has(ennemi.get_instance_id()) or touches_max > 0 and _perces.size() + gardee >= touches_max:
		return
	_perces[ennemi.get_instance_id()] = true
	_toucher(ennemi, point)


func _finir() -> void:
	journaliser(get_tree(), sort, _vise, _touches)
	queue_free()


func _toucher(touche: Node, point: Vector3) -> void:
	arrive.emit(point)
	if camp != "" and touche.is_in_group(camp):
		queue_free()
		return
	if surprise > 1.0 and touche.has_method("n_a_rien_vu") and touche.n_a_rien_vu():
		degats = roundi(degats * surprise)
		get_node("/root/Debug").noter("talents", "guetteur : coup double")
	surprise = 1.0
	if _trainee:
		EffetsHeros.impact(get_parent(), touche, point, direction, EffetsHeros.tir_fort(fiche))
	if touche.has_method("subir_degats"):
		touche_ennemi.emit()
	if is_in_group("projectiles_joueur"):
		get_tree().call_group("runes_boss", "sur_tir", touche, sort)
	if acharnement > 0.0 and touche.has_method("provoquer"):
		touche.provoquer(acharnement)
	if sort != "":
		get_node("/root/Debug").annoncer_coup(sort, fiche.get("lancer", {}))
	_annoncer_l_attaque()
	if masque == MASQUE_ENNEMI and touche.is_in_group("joueur"):
		_laisser_renvoyer(touche)
	var donnes := Explosion.blesser(touche, Explosion.force_contre(touche, degats, contre), critiquable, cause)
	Controles.appliquer(touche, fiche, direction)
	var touches: Array = []
	if touche.has_method("subir_degats"):
		touches.append([touche, donnes, 0.0])
	if rayon_explosion > 0.0:
		for blesse in Explosion.declencher(get_parent(), point, rayon_explosion, degats_explosion,
				groupe_explosion, touche, chemin_effet, contre):
			touches.append([blesse[0], blesse[2], blesse[1]])
	if touche.has_method("subir_degats"):
		touches += autour(get_parent(), touche, rayon_autour, degats)
	for t: Array in touches:
		coup_porte.emit(t[0], t[1])
	# Leur nom tout de suite : une flèche qui traverse finit après leur mort.
	for t: Array in touches:
		_touches.append([get_node("/root/Debug").id_de(t[0]), t[1], t[2]])


# Après un ennemi : elle le traverse, ou rebondit sur un autre. Vrai si elle vole encore.
func _continuer(touche: Node3D, point: Vector3) -> bool:
	_deja.append(touche)
	if touche is CollisionObject3D:
		_traverses.append(touche.get_rid())
	if perce:
		if touche == cible:
			cible = null
		distance_guidee = 0.0
		portee = maxf(portee, parcouru + 0.1)
		global_position = point
		return true
	if rebonds <= 0:
		return false
	rebonds -= 1
	var suivant := _le_suivant(point)
	if suivant == null:
		if _deja.size() == 1 and touche.est_vivant():
			_reprendre(touche)
		return false
	degats = maxi(roundi(degats * part_du_rebond), 1)
	cible = suivant
	_but_vu = Vector3.INF
	parcouru = 0.01  # pas un départ : _corps_au_depart ne sert qu'à l'arc
	portee = rayon_de_rebond * 1.5
	distance_guidee = rayon_de_rebond * 3.0
	global_position = point
	reset_physics_interpolation()
	return true


func _le_suivant(point: Vector3) -> Node3D:
	var mieux: Node3D = null
	var ecart := rayon_de_rebond
	for autre: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if autre in _deja or not autre.has_method("est_vivant") or not autre.est_vivant():
			continue
		var loin := Explosion.distance_au_corps(point, autre)
		if loin < ecart and Explosion.voit(get_parent(), point, autre.global_position + Explosion.HAUTEUR_CORPS, autre):
			ecart = loin
			mieux = autre
	return mieux


# Seul : la flèche ricoche sur lui, moins fort.
func _reprendre(touche: Node3D) -> void:
	var donnes := Explosion.blesser(touche, Explosion.force_contre(touche, maxi(roundi(degats * part_seul), 1), contre),
		critiquable, cause)
	coup_porte.emit(touche, donnes)
	journaliser(get_tree(), sort, touche, [[touche, donnes, 0.0]])


# « Renvoi » (talents_epee.gd) : le bouclier levé retourne la flèche à celui qui l'a tirée.
func _laisser_renvoyer(heros: Node) -> void:
	var combat := heros.get_node_or_null("CombatJoueur")
	if combat == null or combat.sorts_talents == null:
		return
	var celui_ci: Node3D = null
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is CollisionObject3D and ennemi.get_rid() == tireur:
			celui_ci = ennemi
	combat.sorts_talents.epee.renvoyer(self, celui_ci)


func _annoncer_l_attaque() -> void:
	if id_tireur != "":
		get_node("/root/Debug").annoncer_attaque(id_tireur, "tir")


## Attaque 1 en zone, outil de test (regle_degats.gd) : les mêmes dégâts à
## [param rayon] m autour de [param cible], déjà servie. 0 : éteint. Renvoie les
## touchés en plus, pour journaliser().
static func autour(monde: Node3D, cible: Node3D, rayon: float, coup: int) -> Array:
	if rayon <= 0.0:
		return []
	var touches := Explosion.declencher(monde, cible.global_position + Explosion.HAUTEUR_CORPS,
		rayon, coup, "ennemis", cible).map(func(t: Array) -> Array: return [t[0], t[2], t[1]])
	var debug := monde.get_node("/root/Debug")
	debug.noter("combat", "attaque 1 en zone (test) : %.1f m autour de %s, %d en plus" % [
		rayon, debug.id_de(cible), touches.size()])
	return touches


## Une ligne de journal par sort. [param touches] : [nœud ou son nom, dégâts, distance
## au point d'impact].
static func journaliser(arbre: SceneTree, nom: String, vise, touches: Array) -> void:
	var debug := arbre.root.get_node_or_null("Debug")
	var journal: Node = debug.module("log") if debug != null else null
	if nom == "" or journal == null:
		return
	var liste := PackedStringArray()
	for t in touches:
		liste.append("%s %d à %.1f m" % [t[0] if t[0] is String else debug.id_de(t[0]), t[1], t[2]])
	journal.info("combat", "sort %s : cible %s ; touchés : %s" % [nom,
		debug.id_de(vise) if is_instance_valid(vise) else "aucune",
		", ".join(liste) if not liste.is_empty() else "personne"])


func _orienter() -> void:
	look_at(global_position + direction,
		Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT)


# Sans scène d'effet : une boule orange et sa traînée de particules.
func _ajouter_boule() -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(1.0, 0.45, 0.05)
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.material = matiere
	var coeur := MeshInstance3D.new()
	coeur.mesh = sphere
	add_child(coeur)
	var eclat := BoxMesh.new()
	eclat.size = Vector3.ONE * 0.12
	eclat.material = matiere
	var trainee := CPUParticles3D.new()
	trainee.mesh = eclat
	trainee.amount = 24
	trainee.lifetime = 0.3
	trainee.local_coords = false
	trainee.spread = 180.0
	trainee.initial_velocity_min = 0.3
	trainee.initial_velocity_max = 0.8
	trainee.scale_amount_min = 0.3
	add_child(trainee)
