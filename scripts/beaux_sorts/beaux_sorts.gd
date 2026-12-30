extends Node3D
## =============================================================================
## beaux_sorts.gd — Boule de feu et foudre plus réalistes
## =============================================================================
## Purement visuel : aucun dégât, aucune portée, aucun son n'est décidé ici.
## Présent sur la carte seulement si le système « beaux_sorts » est actif
## (main.gd). Sans lui, effets_sorts.gd et projectile.gd gardent leurs effets.
##
## Qui demande quoi :
##   - effets_sorts.gd : explosion(), eclair() et etincelle() ;
##   - projectile.gd   : vol() ;
##   - ce nœud observe l'incantation des héros (groupe "joueur") et tient la
##     charge dans leur main (charge.gd).
## Seul vol() renvoie faux quand l'effet n'est pas de ceux de beaux_sorts.json
## ("effets") : le projectile garde alors le sien.
##
## Réutiliser (boss, météorites), depuis n'importe quel script :
##     var beaux := get_tree().get_first_node_in_group("beaux_sorts")
##     if beaux != null:
##         beaux.exploser(monde, centre, rayon, "ennemi")
##         beaux.frapper(monde, depart, arrivee, "ennemi", cible)
## [param camp] choisit les couleurs ("palettes" de beaux_sorts.json).

const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const Vol := preload("res://scripts/beaux_sorts/vol.gd")
const Charge := preload("res://scripts/beaux_sorts/charge.gd")
const Eclair := preload("res://scripts/beaux_sorts/eclair.gd")
const ArcsCorps := preload("res://scripts/beaux_sorts/arcs_corps.gd")
const Sol := preload("res://scripts/beaux_sorts/sol.gd")
const Souffle := preload("res://scripts/beaux_sorts/souffle.gd")
const PremierDessin := preload("res://scripts/premier_dessin.gd")

const ECLATEMENT_M := 2.0  # le rayon pour lequel « eclatement » est réglé (effets_heros.json)
const PLANCHE := preload("res://scripts/beaux_sorts/planche.gdshader")
const Barres := preload("res://scripts/beaux_sorts/barres.gd")
const TRAIT := preload("res://scripts/beaux_sorts/trait.gdshader")
const SOL := preload("res://scripts/beaux_sorts/sol.gdshader")

const CHEMIN_REGLAGES := "res://scripts/bdd/data/beaux_sorts.json"
const GROUPE_EFFETS := "effets_sorts"
## Nom -> [fichier, images de la planche]. "halo", sans fichier, est calculé.
const TEXTURES := {
	"boule": ["res://assets/effets/unity_labs/boule_8x8.webp", Vector2(8, 8)],
	"explosion": ["res://assets/effets/unity_labs/explosion_5x5.webp", Vector2(5, 5)],
	"explosion_sombre": ["res://assets/effets/unity_labs/explosion_sombre_5x5.webp", Vector2(5, 5)],
	"flamme": ["res://assets/effets/unity_labs/flamme_16x4.webp", Vector2(16, 4)],
	"fumee": ["res://assets/effets/unity_labs/fumee_8x8.webp", Vector2(8, 8)],
	"brulure": ["res://assets/effets/particules/scorch_03.png", Vector2.ONE],
	"marque_foudre": ["res://assets/effets/beaux_sorts/marque_foudre.png", Vector2.ONE],
}
## Épaisseur donnée aux images d'explosion (voir "relief" dans planche.gdshader).
const RELIEF := {"explosion": 0.7, "explosion_sombre": 0.6, "fumee": 0.6, "halo": 0.7}
## Un départ de foudre plus près que cela d'une main part de cette main.
const PRES_DE_LA_MAIN := 2.5
const OS_MAIN := "handslot.r"

var reglages := {}
var _textures := {}
var _matieres := {}    # gardées : une matière jetée serait recompilée
var _mailles := {}
var _lampes: Array[OmniLight3D] = []
var _explosions: Array[Node3D] = []
var _charges := {}     # combat du héros -> sa charge
var _sorts_partis := {}  # combat du héros -> le sort a quitté l'incantation
var _barres := Barres.new()
var _tour_du_sol := 0  # image du dernier calcul de Sol.maille(), voir marquer()
var _a_poser: Array[Array] = []  # [rang, image, explosion, couche], voir _poser_ensuite()
var _image_du_coeur := -1        # image où une explosion a commencé


func _enter_tree() -> void:
	reglages = _lire(CHEMIN_REGLAGES)
	for nom in TEXTURES:
		var chemin: String = TEXTURES[nom][0]
		_textures[nom] = load(chemin) if ResourceLoader.exists(chemin) else null
	if reglages.is_empty() or null in _textures.values():
		noter("effets absents (réglages ou texture introuvables) : anciens effets")
		return
	add_to_group("beaux_sorts")


func _ready() -> void:
	add_child(_barres)
	if is_in_group("beaux_sorts") and DisplayServer.get_name() != "headless":
		_prechauffer()


# --- Ce que le jeu demande ----------------------------------------------------

## Effet d'une explosion de sort. [param chemin] : l'ancien effet du sort ; vide ou inconnu,
## un choc sans feu.
func explosion(monde: Node3D, centre: Vector3, rayon: float, chemin: String, camp: String) -> void:
	if not _connu(chemin, "feu"):
		eclater(monde, centre, rayon)
		return
	var au_sol := exploser(monde, centre, rayon, camp)
	noter("boule de feu (%s) : nouvelle explosion, zone de %.1f m, trace au sol %s" % [
		camp, rayon, "de %.1f m" % au_sol if au_sol > 0.0 else "absent (trop haut)"])


## Un choc sans feu ni foudre, comme une flèche qui éclate : des éclats, des étincelles et de
## la poussière partent de tous les côtés.
func eclater(monde: Node3D, centre: Vector3, rayon: float) -> void:
	var effet := EffetsHeros.jouer(monde, "eclatement", centre)
	if effet != null:
		effet.scale = Vector3.ONE * rayon / ECLATEMENT_M


## Effet de la foudre. [param cible] : l'ennemi touché, ou null. [param chemin] vide ou
## inconnu : un éclair d'orage, qui part d'où on le dit et non d'une main.
func eclair(monde: Node3D, depart: Vector3, arrivee: Vector3, chemin: String, cible: Node3D,
		camp := "joueur") -> void:
	if not _connu(chemin, "foudre"):
		frapper(monde, depart, arrivee, camp, cible, "orage")
		return
	frapper(monde, _main_proche(depart), arrivee, "joueur", cible)
	noter("foudre : nouvel éclair de %.1f m, %s" % [depart.distance_to(arrivee),
		"arcs sur la cible" if cible != null else "aucune cible"])


## Une gerbe d'étincelles : « foudre », un arc qui claque ; « metal », un bouclier qui arrête.
func etincelle(monde: Node3D, point: Vector3, genre: String) -> void:
	if genre == "metal":
		EffetsHeros.jouer(monde, "parade", point)
	else:
		petit_impact(monde, point, "foudre", "joueur")


# Vrai si [param chemin] est de cette famille. Un nom qu'on ne connaît pas se signale : c'est
# une ligne oubliée dans beaux_sorts.json (« effets »).
func _connu(chemin: String, genre: String) -> bool:
	if chemin != "" and famille(chemin) == "":
		push_warning("beaux_sorts.gd : effet inconnu « %s »" % chemin)
	return famille(chemin) == genre


## Habille un projectile. Faux : il garde son ancien effet.
func vol(projectile: Node3D, chemin: String, camp: String) -> bool:
	var genre := famille(chemin)
	# Sans carte courante, ennemi.gd pose son tir sous la racine : pas de décor à éclairer.
	if genre == "" or not projectile.get_parent() is Node3D:
		return false
	var habit := Vol.new()
	habit.preparer(self, projectile, genre, camp)
	return true


## "feu", "foudre", ou "" quand ce n'est pas un effet connu.
func famille(chemin: String) -> String:
	return reglages.get("effets", {}).get(chemin, "")


# --- Les effets ---------------------------------------------------------------

## Explosion de feu, à la taille exacte de sa zone de dégâts. Renvoie le rayon
## de sa trace au sol (0 : pas de sol sous l'explosion).
func exploser(monde: Node3D, centre: Vector3, rayon: float, camp := "joueur") -> float:
	var r: Dictionary = reglages["feu"]["explosion"]
	var racine := racine_effet(monde, "BelleExplosion", centre, r["marque_s"])
	_explosions = _explosions.filter(func(e) -> bool: return is_instance_valid(e))
	var complete: bool = _explosions.size() < int(reglages["explosions_completes_max"])
	var marqueur := Node3D.new()  # l'explosion ne compte que le temps du feu
	racine.add_child(marqueur)
	marqueur.create_tween().tween_callback(marqueur.queue_free).set_delay(r["boule_s"])
	_partager_la_lumiere(racine, centre, rayon)
	marqueur.set_meta(&"zone", [centre, rayon])
	_explosions.append(marqueur)

	# La boule d'abord ; le reste suit, image après image.
	if _image_du_coeur != Engine.get_process_frames():
		_image_du_coeur = Engine.get_process_frames()
		_coeur_d_explosion(racine, rayon, camp)
	else:
		_poser_ensuite(0, racine, _coeur_d_explosion.bind(racine, rayon, camp))
	_poser_ensuite(1, racine, _petites_explosions.bind(racine, rayon, camp, complete))
	_poser_ensuite(2, racine, _etincelles.bind(racine, rayon, camp, complete))
	if complete:
		_poser_ensuite(4, racine, _fumee.bind(racine, rayon, camp))
	_barres.montrer(centre, rayon, maxf(r["boule_s"], r["fumee_s"]))

	var pied := Sol.sous(monde, centre, maxf(Sol.DESCENTE, rayon))
	if pied.is_empty():
		return 0.0
	var au_sol := Sol.rayon_au_sol(rayon, centre.y - pied.position.y)
	_poser_ensuite(3, racine, _trace_du_souffle.bind(racine, monde, centre, au_sol, camp, complete))
	return au_sol


# Plusieurs boules au même endroit : chacune éclaire moins, sinon l'image devient blanche.
# Une boule seule garde toute sa lumière. Celles qui brûlent déjà baissent aussi.
func _partager_la_lumiere(racine: Node3D, centre: Vector3, rayon: float) -> void:
	var voisines := _explosions.filter(func(e: Node3D) -> bool:
		var zone: Array = e.get_meta(&"zone")
		return centre.distance_to(zone[0]) < (rayon + zone[1]) * 1.5)
	var part := 1.0 / (1.0 + float(reglages["feu"]["explosion"]["ensemble"]) * mini(voisines.size(), 4))
	racine.set_meta(&"part", part)
	for voisine: Node3D in voisines:
		var autre := voisine.get_parent()
		autre.set_meta(&"part", minf(part, autre.get_meta(&"part")))
		for feu: Array in autre.get_meta(&"feux", []):
			if is_instance_valid(feu[0]):
				feu[0].material_override = matiere(feu[1], "feu", feu[2], feu[3], feu[4] * autre.get_meta(&"part"))


# Ce qui brûle dans une explosion, pour pouvoir le baisser ensuite.
func _feu(racine: Node3D, texture: String, camp: String, opacite: float, energie: float,
		options: Dictionary, allure: String) -> void:
	var avec := matiere(texture, "feu", camp, opacite, energie * racine.get_meta(&"part"))
	var p := particules(racine, avec, options, allure, true)
	racine.set_meta(&"feux", racine.get_meta(&"feux", []) + [[p, texture, camp, opacite, energie]])


# La zone se lit au sol : herbe roussie, brins couchés et braises jusqu'au bord exact,
# fumée basse. Aucun anneau de couleur : le doré est réservé à la parade.
func _trace_du_souffle(racine: Node3D, monde: Node3D, centre: Vector3, rayon: float, camp: String, complete: bool) -> void:
	var r: Dictionary = reglages["feu"]["explosion"]
	var t: Dictionary = r["trace"]
	var braise := couleur("feu", camp, "sombre").lerp(couleur("feu", camp, "milieu"), 0.75)
	var sol: ArrayMesh = await marquer(racine, monde, centre, rayon, "brulure", "feu", camp, {
		"rayon_marque": rayon * r["part_marque"], "duree_onde": r["onde_s"], "coeur": braise, "couleur": braise, "energie": 1.0,
		"duree_braises": r["braises_s"], "duree_marque": r["marque_s"], "graine": randf() * 50.0})
	if sol == null:
		return
	var m := Souffle.poser(racine, sol, rayon, {"herbe": Color(t["herbe"]), "cendre": Color(t["cendre"]),
		"braise": braise, "braise_mourante": couleur("feu", camp, "sombre"), "duree_onde": r["onde_s"],
		"duree_braises": r["braises_s"], "duree": r["marque_s"]})
	racine.create_tween().tween_method(func(age: float) -> void:
		m.set_shader_parameter("age", age), 0.0, float(r["marque_s"]), r["marque_s"])
	var points := Souffle.points_du_bord(sol, rayon, t["fumee_m"] * 0.45)
	if not complete or points.is_empty():
		return
	var fumee := particules(racine, matiere("fumee", "", camp, 1.0, 1.0), {
		"amount": clampi(roundi(t["fumees"] * rayon / Souffle.RAYON_D_UNE_COPIE), 4, 30),
		"lifetime": t["fumee_s"], "lifetime_randomness": 0.4, "explosiveness": 0.75,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_POINTS, "emission_points": points,
		"scale_amount_min": t["fumee_m"] * 0.65, "scale_amount_max": t["fumee_m"], "angle_max": 360.0,
		"direction": Vector3.UP, "spread": 40.0, "initial_velocity_min": 0.15, "initial_velocity_max": 0.45,
		"color": Color(0.2, 0.19, 0.18, t["fumee_opacite"])}, "fumee", true)
	fumee.sorting_offset = -2.0  # derrière le feu, devant le sol


# Une grande explosion au centre et sa lumière. Tout reste dans la zone.
func _coeur_d_explosion(racine: Node3D, rayon: float, camp: String) -> void:
	var r: Dictionary = reglages["feu"]["explosion"]
	_feu(racine, "halo", camp, 0.0, r["force_eclair"], _eclat(rayon * r["part_eclair"], r["eclair_s"]), "eteint")
	var boule: float = rayon * r["part_boule"]
	_feu(racine, "explosion", camp, 1.0, r["force_boule"], {
		"amount": 1, "lifetime": r["boule_s"], "scale_amount_min": boule * 2.0,
		"scale_amount_max": boule * 2.0, "angle_max": 360.0}, "gonfle")
	eclairer(racine, "feu", camp, r["lumiere"] * pow(racine.get_meta(&"part"), 2.0), rayon * 2.2, r["lumiere_s"])


func _petites_explosions(racine: Node3D, rayon: float, camp: String, complete: bool) -> void:
	var r: Dictionary = reglages["feu"]["explosion"]
	_feu(racine, "explosion_sombre", camp, 1.0, r["force_bouffees"], {
		"amount": 7 if complete else 3, "lifetime": r["boule_s"] * 0.9, "lifetime_randomness": 0.35,
		"scale_amount_min": rayon * 0.55, "scale_amount_max": rayon * 0.85, "angle_max": 360.0,
		"direction": Vector3.UP, "spread": 100.0, "initial_velocity_min": rayon * 0.9,
		"initial_velocity_max": rayon * 1.7, "damping_min": rayon * 2.2, "damping_max": rayon * 2.6,
		"gravity": Vector3.UP}, "gonfle")


func _etincelles(racine: Node3D, rayon: float, camp: String, complete: bool) -> void:
	var r: Dictionary = reglages["feu"]["explosion"]
	particules(racine, matiere_trait("feu", camp), {
		"amount": int(r["etincelles"]) if complete else int(r["etincelles"] / 3.0),
		"lifetime": 0.75, "lifetime_randomness": 0.5, "direction": Vector3.UP, "spread": 85.0,
		"initial_velocity_min": rayon * 0.8, "initial_velocity_max": rayon * 1.9,
		"damping_min": rayon * 0.6, "damping_max": rayon * 1.0, "gravity": Vector3.DOWN * 7.0,
		"scale_amount_min": 0.6, "scale_amount_max": 1.3}, "eteint", true, Vector2(0.07, 0.55))


func _fumee(racine: Node3D, rayon: float, camp: String) -> void:
	var r: Dictionary = reglages["feu"]["explosion"]
	var fumee := particules(racine, matiere("fumee", "", camp, 1.0, 1.0), {
		"amount": 6, "lifetime": r["fumee_s"], "lifetime_randomness": 0.3, "explosiveness": 0.8,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_SPHERE, "emission_sphere_radius": rayon * 0.35,
		"scale_amount_min": rayon * 0.6, "scale_amount_max": rayon * 0.95, "angle_max": 360.0,
		"direction": Vector3.UP, "spread": 25.0, "initial_velocity_min": 2.0,
		"initial_velocity_max": 3.5, "gravity": Vector3.UP * 2.0,  # vite au-dessus des têtes
		"color": Color(0.3, 0.29, 0.28, r["fumee_opacite"])}, "fumee", true)
	fumee.sorting_offset = -1.0  # derrière le feu


# Trois boules qui éclatent au même instant feraient une saccade : leurs couches se posent
# sur les images suivantes, « couches_par_image » à la fois, les plus voyantes d'abord.
func _poser_ensuite(rang: int, racine: Node3D, couche: Callable) -> void:
	_a_poser.append([rang, Engine.get_process_frames(), racine, couche])


func _poser_la_suite() -> void:
	for n in int(reglages["couches_par_image"]):
		var choix := -1
		for i in _a_poser.size():
			if _a_poser[i][1] < Engine.get_process_frames() and (choix < 0 or _a_poser[i][0] < _a_poser[choix][0]):
				choix = i
		if choix < 0:
			return
		var suivante: Array = _a_poser.pop_at(choix)
		if is_instance_valid(suivante[2]):
			suivante[3].call()


## Un seul éclair, ramifié, tiré au sort à chaque coup (extension ArcFlux).
## [param fiche] : sa taille, dans "foudre" de beaux_sorts.json.
func frapper(monde: Node3D, depart: Vector3, arrivee: Vector3, camp := "joueur",
		cible: Node3D = null, fiche := "coup") -> void:
	var r: Dictionary = reglages["foudre"][fiche]
	var racine := racine_effet(monde, "BelEclair", arrivee, r["marque_s"])
	var longueur := depart.distance_to(arrivee)
	var arc := Eclair.new()
	arc.autoplay = false
	arc.palette = palette_arcs(camp)
	arc.light_enabled = false      # la nôtre, comptée dans "lumieres_max"
	arc.impact_flare = false       # les siens passent à travers les murs
	arc.source_flare = false
	arc.flare_occlusion_mask = 0
	arc.restrikes = 0              # un seul éclat : aucun clignotement
	arc.flicker_time = 0.06
	arc.leader_time = 0.03
	arc.afterglow = r["braise_s"]
	arc.width = r["largeur"]
	arc.chaos = r["irregularite"]
	arc.branches = r["branches"]
	arc.segment_length = clampf(longueur / 64.0, 0.12, 0.6)
	arc.impact_sparks = 0
	racine.add_child(arc)
	arc.frapper(monde, depart, arrivee)

	_halo(racine, "foudre", camp, r["eclat"], 0.16)
	particules(racine, matiere_trait("foudre", camp), {
		"amount": int(r["etincelles"]), "lifetime": 0.5, "lifetime_randomness": 0.5,
		"direction": (depart - arrivee).normalized() + Vector3.UP * 0.5, "spread": 80.0,
		"initial_velocity_min": 2.5, "initial_velocity_max": 7.0, "gravity": Vector3.DOWN * 9.8,
		"scale_amount_min": 0.5, "scale_amount_max": 1.0}, "eteint", true, Vector2(0.05, 0.4))
	eclairer(racine, "foudre", camp, r["lumiere"], r["portee_lumiere"], r["lumiere_s"])
	if is_instance_valid(cible):
		var arcs := ArcsCorps.new()
		arcs.preparer(cible, palette_arcs(camp), r["arcs_s"])
		racine.add_child(arcs)
	marquer(racine, monde, arrivee, r["marque"], "marque_foudre", "foudre", camp,
		{"rayon_marque": r["marque"], "duree_marque": r["marque_s"], "noirceur": 0.85,
		"tache": 0.22, "epaisseur": 0.55, "duree_braises": 0.9, "energie": 2.2,
		"tord": 1.0, "graine": randf() * 50.0}, false)


## La foudre tombe du ciel sur [param cible] : un gros éclair, et un éclat bref à l'écran.
func foudroyer(monde: Node3D, ici: Vector3, cible: Node3D) -> void:
	var r: Dictionary = reglages["foudre"]["ciel"]
	frapper(monde, ici + Vector3.UP * float(r["hauteur"]), ici, "joueur", cible, "ciel")
	var calque := CanvasLayer.new()
	calque.name = "EclatDeFoudre"
	calque.add_to_group(GROUPE_EFFETS)
	var voile := ColorRect.new()
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	voile.color = Color(couleur("foudre", "joueur", "lumiere"), float(r["voile"]))
	calque.add_child(voile)
	monde.add_child(calque)
	var t := voile.create_tween()  # un seul éclat, qui retombe : rien ne clignote
	t.tween_property(voile, "color:a", 0.0, float(r["voile_s"])).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(calque.queue_free)
	noter("foudre du ciel : éclair de %d m sur %s" % [int(r["hauteur"]), cible.name])


## Fin de course d'un tir sans zone : petit, et sans trace au sol.
func petit_impact(monde: Node3D, point: Vector3, genre: String, camp: String) -> void:
	var r: Dictionary = reglages[genre]["petit_impact"]
	var racine := racine_effet(monde, "PetitImpact", point, 1.2)
	_halo(racine, genre, camp, r["taille"] * 1.4, 0.15)
	if genre == "feu":
		particules(racine, matiere("explosion_sombre", genre, camp, 1.0, 1.5), {
			"amount": 2, "lifetime": 0.6, "scale_amount_min": r["taille"] * 0.8,
			"scale_amount_max": r["taille"], "angle_max": 360.0, "initial_velocity_max": 0.6,
			"gravity": Vector3.UP}, "gonfle", true)
	particules(racine, matiere_trait(genre, camp), {
		"amount": int(r["etincelles"]), "lifetime": 0.45, "lifetime_randomness": 0.5, "spread": 180.0,
		"initial_velocity_min": 2.0, "initial_velocity_max": 5.0, "gravity": Vector3.DOWN * 9.8,
		"scale_amount_min": 0.4, "scale_amount_max": 0.8}, "eteint", true, Vector2(0.05, 0.4))
	eclairer(racine, genre, camp, r["lumiere"], r["taille"] * 4.0, 0.25)


# --- Briques ------------------------------------------------------------------

## Nœud posé en [param point], qui s'efface tout seul.
func racine_effet(monde: Node3D, nom: String, point: Vector3, duree: float) -> Node3D:
	var racine := Node3D.new()
	racine.name = nom
	racine.add_to_group(GROUPE_EFFETS)
	racine.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	monde.add_child(racine, true)
	racine.global_position = point
	get_tree().create_timer(duree, false, true).timeout.connect(racine.queue_free)
	return racine


## Émetteur de particules. [param options] : propriétés de CPUParticles3D.
## [param allure] : voir _allure(). [param forme] : taille du rectangle.
func particules(parent: Node3D, avec: Material, options: Dictionary, allure := "",
		une_fois := false, forme := Vector2.ONE) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _rectangle(forme)
	p.material_override = avec
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.gravity = Vector3.ZERO
	p.spread = 180.0
	p.anim_speed_min = 1.0  # la planche se lit une fois dans la vie
	p.anim_speed_max = 1.0
	if avec is ShaderMaterial and avec.shader == TRAIT:
		p.particle_flag_align_y = true
	if une_fois:
		p.one_shot = true
		p.explosiveness = 1.0
	_allure(p, allure)
	for cle in options:
		p.set(cle, options[cle])
	parent.add_child(p)
	p.emitting = true
	return p


func matiere(texture: String, genre: String, camp: String, opacite: float, energie: float) -> ShaderMaterial:
	var cle := "%s|%s|%s|%s|%s" % [texture, genre, camp, opacite, energie]
	if not _matieres.has(cle):
		var m := ShaderMaterial.new()
		m.shader = PLANCHE
		if texture == "halo":
			m.set_shader_parameter("halo", 1.0)
		else:
			m.set_shader_parameter("planche", _textures[texture])
			m.set_shader_parameter("cases", TEXTURES[texture][1])
		m.set_shader_parameter("relief", RELIEF.get(texture, 0.0))
		if texture.begins_with("explosion"):
			m.set_shader_parameter("suie", reglages["feu"]["explosion"]["fumee_opacite"])
			m.set_shader_parameter("brasier", 1.0)
			m.set_shader_parameter("premiere", 4.0 if texture == "explosion" else 1.0)
		m.set_shader_parameter("opacite", opacite)
		m.set_shader_parameter("energie", energie)
		m.set_shader_parameter("fond_noir", 1.0 if texture == "boule" else 0.0)
		if genre != "":
			for nom in ["sombre", "milieu", "clair"]:
				m.set_shader_parameter(nom, couleur(genre, camp, nom))
			var teinte := 1.0 if texture == "halo" or texture.begins_with("explosion") or genre == "foudre" \
					else float(reglages["palettes"][camp][genre].get("recolore", 0.0))
			m.set_shader_parameter("recolore", teinte)
		_matieres[cle] = m
	return _matieres[cle]


func matiere_trait(genre: String, camp: String) -> ShaderMaterial:
	var cle := "trait|%s|%s" % [genre, camp]
	if not _matieres.has(cle):
		var m := ShaderMaterial.new()
		m.shader = TRAIT
		m.set_shader_parameter("couleur", couleur(genre, camp, "milieu"))
		m.set_shader_parameter("coeur", couleur(genre, camp, "clair"))
		_matieres[cle] = m
	return _matieres[cle]


func palette_arcs(camp: String) -> ArcfluxPalette:
	var cle := "arcs|" + camp
	if not _matieres.has(cle):
		var p := ArcfluxPalette.new()
		p.core_color = couleur("foudre", camp, "clair")
		p.glow_color = couleur("foudre", camp, "milieu")
		p.spark_color = couleur("foudre", camp, "milieu")
		_matieres[cle] = p
	return _matieres[cle]


func couleur(genre: String, camp: String, nom: String) -> Color:
	return Color(reglages["palettes"][camp][genre][nom])


## Une lampe, ou null si trop brillent déjà : chaque lampe redessine le décor.
func lampe(parent: Node3D, genre: String, camp: String, portee: float) -> OmniLight3D:
	_lampes = _lampes.filter(func(l) -> bool: return is_instance_valid(l) and not l.is_queued_for_deletion())
	if _lampes.size() >= int(reglages["lumieres_max"]):
		return null
	var l := OmniLight3D.new()
	l.light_color = couleur(genre, camp, "lumiere")
	l.omni_range = portee
	l.omni_attenuation = 1.3
	l.light_specular = 0.3
	l.shadow_enabled = false
	l.light_energy = 0.0
	parent.add_child(l)
	_lampes.append(l)
	return l


## Un éclat de lumière qui retombe une seule fois.
func eclairer(racine: Node3D, genre: String, camp: String, force: float, portee: float, duree: float) -> void:
	var l := lampe(racine, genre, camp, portee)
	if l == null:
		return
	l.position = Vector3.UP * 0.4
	l.light_energy = force
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, duree).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(l.queue_free)


## Herbe roussie, braises et marque au sol. [param coupee] : la forme est une zone de
## dégâts, coupée par les murs. Renvoie le maillage posé, ou null.
func marquer(racine: Node3D, monde: Node3D, centre: Vector3, rayon: float, texture: String,
		genre: String, camp: String, valeurs: Dictionary, coupee := true) -> ArrayMesh:
	# Un seul calcul par image : cinq boules au même instant feraient une saccade.
	_tour_du_sol = maxi(_tour_du_sol + 1, Engine.get_process_frames())
	var tour := _tour_du_sol
	while Engine.get_process_frames() < tour:
		await get_tree().process_frame
	if not is_instance_valid(racine):
		return null
	var forme := Sol.maille(monde, centre, rayon, coupee)
	if forme == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = SOL
	m.set_shader_parameter("marque", _textures[texture])
	m.set_shader_parameter("couleur", couleur(genre, camp, "milieu"))
	m.set_shader_parameter("coeur", couleur(genre, camp, "clair"))
	m.set_shader_parameter("rayon", rayon)
	for nom in valeurs:
		m.set_shader_parameter(nom, valeurs[nom])
	var trace := MeshInstance3D.new()
	trace.name = "Sol"
	trace.mesh = forme
	trace.material_override = m
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trace.sorting_offset = -4.0  # dessiné avant le feu et la fumée
	racine.add_child(trace)
	var duree: float = valeurs["duree_marque"]
	trace.create_tween().tween_method(func(age: float) -> void:
		m.set_shader_parameter("age", age), 0.0, duree, duree)
	return forme


func noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("effets", message)


func _halo(racine: Node3D, genre: String, camp: String, taille: float, duree: float) -> void:
	particules(racine, matiere("halo", genre, camp, 0.0, 1.6), _eclat(taille, duree), "eteint", true)


func _eclat(taille: float, duree: float) -> Dictionary:
	return {"amount": 1, "lifetime": duree, "scale_amount_min": taille * 2.0, "scale_amount_max": taille * 2.0}


func _rectangle(forme: Vector2) -> QuadMesh:
	if not _mailles.has(forme):
		var maille := QuadMesh.new()
		maille.size = forme
		_mailles[forme] = maille
	return _mailles[forme]


# Comment une particule grandit et s'efface au long de sa vie.
func _allure(p: CPUParticles3D, nom: String) -> void:
	match nom:
		"gonfle":
			p.scale_amount_curve = _courbe(nom, [Vector2(0, 0.55), Vector2(0.18, 0.88), Vector2(1, 1.0)])
			p.color_ramp = _voile(nom, [0.0, 0.6, 1.0], [1.0, 0.85, 0.0])
		"eteint":
			p.color_ramp = _voile(nom, [0.0, 0.35, 1.0], [1.0, 0.8, 0.0])
		"flamme":
			p.scale_amount_curve = _courbe(nom, [Vector2(0, 0.75), Vector2(0.2, 1.0), Vector2(1, 0.25)])
			p.color_ramp = _voile(nom, [0.0, 0.1, 0.5, 1.0], [0.0, 1.0, 0.7, 0.0])
		"fumee":
			p.scale_amount_curve = _courbe(nom, [Vector2(0, 0.5), Vector2(1, 1.0)])
			p.color_ramp = _voile(nom, [0.0, 0.2, 0.55, 1.0], [0.0, 0.8, 0.6, 0.0])


## Couleurs d'une flamme qui refroidit en s'éteignant (traînée).
func refroidir(camp: String) -> Gradient:
	var cle := "flamme|" + camp
	if not _mailles.has(cle):
		var tiede := couleur("feu", camp, "milieu")
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.08, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE,
			Color(Color.WHITE.lerp(tiede, 0.75), 0.9), Color(tiede.darkened(0.45), 0.0)])
		_mailles[cle] = g
	return _mailles[cle]


func _courbe(nom: String, points: Array) -> Curve:
	var cle := "courbe|" + nom
	if not _mailles.has(cle):
		var c := Curve.new()
		for point in points:
			c.add_point(point)
		_mailles[cle] = c
	return _mailles[cle]


func _voile(nom: String, temps: Array, opacites: Array) -> Gradient:
	var cle := "voile|" + nom
	if not _mailles.has(cle):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array(temps)
		g.colors = PackedColorArray(opacites.map(func(o) -> Color: return Color(1, 1, 1, o)))
		_mailles[cle] = g
	return _mailles[cle]


# --- L'incantation ------------------------------------------------------------

func _process(_delta: float) -> void:
	_poser_la_suite()
	if not is_in_group("beaux_sorts"):
		return
	for joueur in get_tree().get_nodes_in_group("joueur"):
		var combat := joueur.get_node_or_null("CombatJoueur")
		if combat == null or not combat.has_method("incantation"):
			continue
		if not combat.has_meta(&"beaux_sorts"):
			combat.set_meta(&"beaux_sorts", true)
			combat.capacite_lancee.connect(func(c: Dictionary) -> void:
				_sorts_partis[combat] = famille(c.get("effet_visuel", "")) != "")
			combat.capacite_appliquee.connect(func(c: Dictionary) -> void:
				if famille(c.get("effet_visuel", "")) != "":
					_finir_charge(combat, true))
		var etat: Dictionary = combat.incantation()
		var charge = _charges.get(combat)
		if not is_instance_valid(charge):
			_charges.erase(combat)
			var genre := famille(etat.get("effet_visuel", ""))
			if genre != "":
				_sorts_partis[combat] = false
				var neuve := Charge.new()
				neuve.preparer(self, joueur, genre, "joueur")
				_charges[combat] = neuve
		elif not etat.is_empty():
			charge.avancer(etat["part"])
		elif not _sorts_partis.get(combat, false) or not combat.en_action():
			_finir_charge(combat, false)


func _finir_charge(combat: Node, lancee: bool) -> void:
	var charge = _charges.get(combat)
	_charges.erase(combat)
	if is_instance_valid(charge):
		charge.finir(lancee)


## Où est la main droite d'un personnage (celle qui lance les sorts) : celle que l'on
## voit, même si le chevalier porte un autre corps (heros_visible.gd).
func main_de(personnage: Node3D) -> Vector3:
	var squelette = personnage.get_meta(&"squelette_main") if personnage.has_meta(&"squelette_main") else null
	if not is_instance_valid(squelette):
		squelette = null
		for s: Skeleton3D in personnage.find_children("*", "Skeleton3D", true, false):
			if s.find_bone(OS_MAIN) >= 0:
				squelette = s
				personnage.set_meta(&"squelette_main", s)
				break
	if squelette == null:
		return personnage.global_position + Vector3.UP * 1.3
	return squelette.get_global_transform_interpolated() \
			* HerosVisible.pose(squelette, OS_MAIN).origin


func _main_proche(depart: Vector3) -> Vector3:
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var main := main_de(joueur)
		if main.distance_to(depart) < PRES_DE_LA_MAIN:
			return main
	return depart


# --- Premier dessin -----------------------------------------------------------

# gl_compatibility compile une matière à son premier dessin : le premier sort
# ferait une saccade. Chaque effet est donc joué une fois, sans être vu
# (premier_dessin.gd), pendant l'écran « Chargement… » (prechauffage.gd) s'il est là.
func _prechauffer() -> void:
	if get_tree().get_first_node_in_group("prechauffage") == null:
		await get_tree().process_frame
	while get_viewport().disable_3d:
		await get_tree().process_frame
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var temoin := Node3D.new()
	temoin.name = "PremierDessin"
	add_child(temoin)
	temoin.global_position = camera.global_position
	# Le décor éclairé par une lampe a sa propre version de chaque matière.
	var l := lampe(temoin, "feu", "joueur", 60.0)
	if l != null:
		l.light_energy = 0.01
	var ecart := 0.0
	for camp in ["joueur", "ennemi"]:
		for genre in ["feu", "foudre"]:
			for texture in (["boule", "explosion", "explosion_sombre", "flamme", "halo"] if genre == "feu" else ["halo"]):
				_echantillon(temoin, matiere(texture, genre, camp, 1.0, 1.0), ecart)
				ecart += 0.05
			_echantillon(temoin, matiere_trait(genre, camp), ecart)
	_echantillon(temoin, matiere("fumee", "", "joueur", 1.0, 1.0), ecart)
	var arc := ArcfluxBolt3D.new()
	arc.autoplay = false
	arc.light_enabled = false
	arc.palette = palette_arcs("joueur")
	temoin.add_child(arc)
	for texture in ["brulure", "marque_foudre"]:
		var m := ShaderMaterial.new()
		m.shader = SOL
		m.set_shader_parameter("marque", _textures[texture])
		var carre := MeshInstance3D.new()
		carre.mesh = _rectangle(Vector2.ONE * 0.2)
		carre.material_override = m
		temoin.add_child(carre)
	var brins := MeshInstance3D.new()
	brins.mesh = Souffle.modele()
	brins.material_override = ShaderMaterial.new()
	brins.material_override.shader = Souffle.SOUFFLE
	temoin.add_child(brins)
	var barre := MeshInstance3D.new()
	barre.mesh = _rectangle(Vector2.ONE * 0.1)
	var devant := ShaderMaterial.new()
	devant.shader = Barres.shader_devant()
	barre.material_override = devant
	temoin.add_child(barre)
	for i in 8:
		if not is_instance_valid(camera) or not is_instance_valid(temoin):
			return
		# Dans le dos de la caméra, qui tourne pendant ce temps.
		temoin.global_transform = PremierDessin.derriere(camera)
		if i % 3 == 0:
			arc.strike(temoin.global_position, temoin.global_position + Vector3.UP)
		PremierDessin.garder(temoin)
		await get_tree().process_frame
	temoin.queue_free()


func _echantillon(parent: Node3D, avec: Material, ecart: float) -> void:
	var p := particules(parent, avec, {"amount": 1, "lifetime": 5.0, "scale_amount_min": 0.2,
		"scale_amount_max": 0.2, "local_coords": true}, "", true)
	p.position = Vector3(ecart - 0.4, 0, 0)


static func _lire(chemin: String) -> Dictionary:
	var donnees = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return donnees if donnees is Dictionary else {}
