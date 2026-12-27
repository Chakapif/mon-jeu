extends Node3D
## =============================================================================
## regard.gd — Geste à essayer : se retourner au gong
## =============================================================================
## Une cible flotte sur son morceau de sol et incante. La règle, l'œil et les sons
## sont dans incantation_regard.gd ; ici, ce qui arrive ensuite :
##   trop tôt : elle se replace devant le joueur et recommence ;
##   trop tard, ou un coup d'œil : le sol du joueur s'efface ;
##   réussi : c'est elle qui perd son sol et tombe.
## Tous les nombres sont dans data/gestes/regard.json.

signal fini(reussi: bool)
signal message(texte: String)
signal note(texte: String)
## Pour qui veut suivre une incantation : "reussi", "trop_tot", "trop_tard",
## "coup_d_oeil" ou "hors_ecran".
signal issue(nom: String)

const Dalle := preload("res://scripts/gestes/dalle.gd")
const Etoiles := preload("res://scripts/gestes/etoiles.gd")
const Incantation := preload("res://scripts/gestes/incantation_regard.gd")
const SCENE_CIBLE := preload("res://scenes/mannequin.tscn")
const REGLAGES := "res://scripts/bdd/data/gestes/regard.json"
const HAUTEUR_OEIL := 4.5
const RETARD_S := 1.0      # après, c'est la chute qui lui cache la cible

enum Phase { REPOS, INCANTATION, CIBLE_TOMBE, JOUEUR_TOMBE }

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
var phase := Phase.REPOS
var reussites := 0
var comptes := {}          # issue -> combien de fois, pour le journal
var cible: CharacterBody3D
var sol := Dalle.new()
var incantation := Incantation.new(reglages)

var _joueur: CharacterBody3D
var _temps := 0.0          # depuis le début de la phase
var _repos := 0.0          # durée du repos en cours
var _retard := false       # trop tard : on guette son demi-tour, pour le journal
var _socle := StaticBody3D.new()


func _ready() -> void:
	process_physics_priority = 10
	sol.taille_case = reglages["case_m"]
	sol.remplir(reglages["rayon_sol_m"])
	add_child(sol)
	_creer_le_socle()
	add_child(Etoiles.creer(int(reglages["etoiles"]), 2))
	incantation.sols = [sol]
	incantation.issue.connect(_juger)
	add_child(incantation)
	cible = SCENE_CIBLE.instantiate()
	# Jamais sous le joueur : debout sur elle, il serait lancé en l'air quand elle part.
	cible.position = Vector3(0.0, reglages["hauteur_cible_m"], -float(reglages["distance_cible_m"]))
	add_child(cible)


func demarrer(joueur: Node3D) -> void:
	_joueur = joueur
	_joueur.global_position = global_position + Vector3.UP * 0.1
	message.emit(reglages["phrase"])
	_placer_la_cible()
	_se_reposer(reglages["repos_s"])


func arreter() -> void:
	set_physics_process(false)
	incantation.annuler()
	_joueur = null


## Après une chute ou une mort : tout le sol revient et l'incantation reprend.
func revenir(joueur: Node3D) -> void:
	joueur.global_position = global_position + Vector3.UP * 0.1
	incantation.annuler()
	_placer_la_cible()
	_se_reposer(reglages["repos_apres_erreur_s"])


func _physics_process(delta: float) -> void:
	if _joueur == null:
		return
	_temps += delta
	if phase == Phase.REPOS and _temps >= _repos:
		_changer(Phase.INCANTATION)
		incantation.commencer(_joueur, points_de_la_cible)
	elif phase == Phase.JOUEUR_TOMBE and _retard and _temps < RETARD_S and not incantation.vu():
		_retard = false
		note.emit("demi-tour %.2f s trop tard" % _temps)
	elif phase == Phase.CIBLE_TOMBE and _temps >= float(reglages["chute_cible_s"]):
		_apres_la_reussite()
	if _joueur != null and _joueur.global_position.y < global_position.y - float(reglages["chute_du_geste_m"]):
		if phase != Phase.JOUEUR_TOMBE:
			_dire("hors_ecran")
		revenir(_joueur)
		_joueur.velocity = Vector3.ZERO
		_joueur.reset_physics_interpolation()


## Ses pieds, son corps et sa tête.
func points_de_la_cible() -> Array:
	return [0.1, 1.0, 1.9].map(func(y: float) -> Vector3: return cible.global_position + Vector3.UP * y)


func _juger(nom: String) -> void:
	match nom:
		"trop_tot":
			_placer_la_cible()
			_se_reposer(reglages["repos_apres_erreur_s"])
		"reussi":
			_changer(Phase.CIBLE_TOMBE)
			reussites += 1
			# La cible tombe toute seule, avec sa gravité : ni socle ni dalle dessous.
			_poser_le_socle(false)
			sol.cacher_autour(cible.global_position, reglages["trou_sous_la_cible_m"])
		_:
			_changer(Phase.JOUEUR_TOMBE)
			_retard = nom == "trop_tard"
			# Assez large pour qu'un saut ou un dash ne sauve pas.
			sol.cacher_autour(_joueur.global_position, reglages["trou_sous_le_joueur_m"])
	_dire(nom)


func _apres_la_reussite() -> void:
	if reussites >= int(reglages["reussites_pour_finir"]):
		set_physics_process(false)
		fini.emit(true)
		return
	_placer_la_cible()
	_se_reposer(reglages["repos_s"])


func _se_reposer(duree: float) -> void:
	_changer(Phase.REPOS)
	_repos = duree
	sol.tout_montrer()


func _changer(nouvelle: Phase) -> void:
	phase = nouvelle
	_temps = 0.0


func _dire(nom: String) -> void:
	comptes[nom] = int(comptes.get(nom, 0)) + 1
	message.emit(reglages["phrase_" + nom])
	if nom != "hors_ecran":
		note.emit("%s : %s" % [nom, incantation.marge])
	issue.emit(nom)


func bilan() -> String:
	return "réussi %d fois sur %d ; trop tôt %d, trop tard %d, coup d'œil %d, sorti du sol %d" % [
		reussites, reglages["reussites_pour_finir"], comptes.get("trop_tot", 0),
		comptes.get("trop_tard", 0), comptes.get("coup_d_oeil", 0), comptes.get("hors_ecran", 0)]


## La cible, son socle et l'œil, bien en face de la caméra.
func _placer_la_cible() -> void:
	var devant: Vector3 = (-_joueur.camera_rig.global_basis.z * Vector3(1, 0, 1)).normalized()
	var ici: Vector3 = _joueur.global_position + devant * float(reglages["distance_cible_m"])
	ici.y = global_position.y + float(reglages["hauteur_cible_m"])
	_socle.global_position = ici
	_socle.reset_physics_interpolation()
	_poser_le_socle(true)
	cible.velocity = Vector3.ZERO
	cible.deplacer_poste(ici + Vector3.UP * 0.05)
	cible.look_at(ici + devant, Vector3.UP)  # les modèles regardent vers +Z : vers le joueur
	incantation.global_position = ici + devant * 4.0 + Vector3.UP * HAUTEUR_OEIL
	incantation.look_at(incantation.global_position + devant, Vector3.UP)
	incantation.reset_physics_interpolation()


func _poser_le_socle(present: bool) -> void:
	_socle.visible = present
	_socle.collision_layer = 1 if present else 0


func _creer_le_socle() -> void:
	var cote: float = reglages["cote_socle_m"]
	var image := MeshInstance3D.new()
	var bloc := BoxMesh.new()
	bloc.size = Vector3(cote, 0.6, cote)
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.5, 0.48, 0.58)
	bloc.material = matiere
	image.mesh = bloc
	image.position.y = -0.3
	_socle.add_child(image)
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = bloc.size
	forme.shape = boite
	forme.position.y = -0.3
	_socle.add_child(forme)
	add_child(_socle)
