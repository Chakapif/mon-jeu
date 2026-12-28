extends "res://scripts/boss_final/sorcier/magie.gd"
## =============================================================================
## neant.gd — La magie du néant : il efface
## =============================================================================
## Rouge, le RAYON : il part du Sorcier, passe là où est le joueur, et efface le sol
## pour tout le combat. Jaune, le SCEAU : touché, le joueur perd 10 s le dernier sort
## qu'il a lancé (ni dash ni bouclier) ; paré, c'est le Sorcier qui perd la magie dont
## il vient de se servir. Grand sort, le REGARD : incantation_regard.gd.

const Incantation := preload("res://scripts/gestes/incantation_regard.gd")

var incantation: Incantation

var _marque: MeshInstance3D
var _signe: MeshInstance3D
var _avant_rayon := 0.0
var _dernier_sort := {}    # joueur -> la case de son dernier sort


func _ready() -> void:
	incantation = Incantation.new(sorcier.reglages_du_geste("regard"))
	incantation.top_level = true
	incantation.issue.connect(_juger)
	add_child(incantation)


## Les sorts de ces joueurs, à suivre depuis le début du combat.
func ecouter(joueurs: Array) -> void:
	for joueur in joueurs:
		OutilsJoueur.combat(joueur).capacite_lancee.connect(_retenir_le_sort.bind(joueur))


func _retenir_le_sort(capacite: Dictionary, joueur: Node3D) -> void:
	if not capacite.get("effet", "") in ["dash", "blocage"]:
		# Avec un arc, « tir puissant » part de la case de « coup puissant ».
		_dernier_sort[joueur] = capacite.get("remplace", capacite["id"])


func _physics_process(delta: float) -> void:
	_avant_rayon -= delta
	# Tombé dans un trou en pleine incantation : c'est le vide qui le punit.
	if l_occupe() and (_visee == null or not OutilsJoueur.vivant(_visee)
			or _visee.global_position.y < sorcier.terrain.global_position.y - 2.0):
		incantation.annuler()


func prete(attaque: String) -> bool:
	return attaque != "rayon" or _avant_rayon <= 0.0


func couper() -> void:
	super()
	sorcier.terrain.annuler_le_rayon()
	incantation.annuler()


# --- Rouge : le rayon -----------------------------------------------------------------

# Il part du Sorcier ; si le joueur est plus loin que sa longueur, il finit sur lui.
func _annoncer_rayon() -> void:
	_avant_rayon = reglages["rayon"]["toutes_les_s"]
	var terrain: Node3D = sorcier.terrain
	var depart: Vector3 = sorcier.global_position
	var vers: Vector3 = (_visee.global_position - depart) * Vector3(1, 0, 1)
	var sens := vers.normalized() if vers.length() > 0.5 else (sorcier.apparence as Node3D).global_basis.z
	var demi: float = float(terrain.reglages["rayon_longueur_m"]) / 2.0
	terrain.annoncer_le_rayon(depart + sens * maxf(vers.length() - demi, demi), sens)
	sorcier.jouer("Staff_Attack")


func _frapper_rayon() -> void:
	sorcier.terrain.effacer_le_rayon()
	sorcier.sol_parti("rayon")
	sonner("rayon", sorcier.global_position)


# --- Jaune : le sceau --------------------------------------------------------------------

func _annoncer_sceau() -> void:
	_marque = rond(reglages["sceau"]["rayon"], Color(couleur("jaune"), 0.45))
	var anneau := TorusMesh.new()
	anneau.inner_radius = 0.8
	anneau.outer_radius = 1.0
	_signe = dessiner(anneau, couleur("jaune"))
	_suivre_sceau(0.0, 0.0)
	sorcier.jouer("Spell1")


func _suivre_sceau(part: float, _delta: float) -> void:
	if OutilsJoueur.vivant(_visee):
		_marque.global_position = sous(_visee)
		_signe.global_position = _visee.global_position + Vector3.UP * lerpf(5.0, 1.0, part * part)
		_signe.scale = Vector3.ONE * lerpf(2.0, 1.0, part)


func _frapper_sceau() -> void:
	effacer_les_dessins()
	if not OutilsJoueur.vivant(_visee):
		return
	sonner("sceau", _visee.global_position)
	if pare(_visee):
		sorcier.sceller(sorcier.magie_d_avant)
	elif _dernier_sort.has(_visee):
		sorcier.noter("sort scellé : %s" % _dernier_sort[_visee])
		OutilsJoueur.combat(_visee).geler(_dernier_sort[_visee], reglages["sceau"]["duree_s"])
		sorcier.conseiller(reglages["sceau"]["erreur"])


# --- Grand sort : le regard ----------------------------------------------------------------

func duree_du_grand() -> float:
	return float(reglages["regard"]["duree_s"])


func l_occupe() -> bool:
	return incantation.en_cours()


func lancer_le_grand() -> bool:
	_visee = cible()
	if _visee == null:
		return false
	incantation.sols = [sorcier.terrain.bas]
	incantation.commencer(_visee, points_du_sorcier)
	if not incantation.vu() or _trop_pres():
		_se_placer_devant()
	_placer_l_oeil()
	sorcier.tenir_le_geste()
	return true


# La caméra est derrière le joueur : à moins que ça, elle verrait encore le Sorcier une
# fois le joueur retourné, et le geste serait impossible.
func _trop_pres() -> bool:
	var ecart: Vector3 = (sorcier.global_position - _visee.global_position) * Vector3(1, 0, 1)
	return ecart.length() < _visee.camera_rig.spring_arm.spring_length + sorcier.rayon_corps \
		+ float(reglages["regard"]["derriere_la_camera"])


## Ses pieds, son corps et sa tête, sur toute sa largeur.
func points_du_sorcier() -> Array:
	var travers: Vector3 = Incantation.camera_de(_visee).global_basis.x * sorcier.rayon_corps
	var points := []
	for part in [0.05, 0.5, 0.95]:
		for cote in [-1.0, 0.0, 1.0]:
			points.append(sorcier.global_position + Vector3.UP * sorcier.taille * part + travers * cote)
	return points


func _juger(nom: String) -> void:
	sorcier.noter("regard %s, %s" % [nom, incantation.marge])
	match nom:
		"trop_tot":
			sorcier.conseiller(["air", "regard_trop_tot"])
			_se_placer_devant()
			if sorcier.temps_libre() > duree_du_grand():
				lancer_le_grand()
		"reussi":
			sorcier.perdre_son_sol()
		_:
			# Son sort finit : le sol sous le joueur s'efface, pour de bon.
			var bas: Dalle = sorcier.terrain.bas
			var cote: float = reglages["regard"]["trou"]
			bas.effacer(Dalle.rectangle(bas.to_local(_visee.global_position) * Vector3(1, 0, 1),
				Vector3.BACK, cote, cote))
			sorcier.sol_parti("regard")


func _se_placer_devant() -> void:
	var devant := (-Incantation.camera_de(_visee).global_basis.z * Vector3(1, 0, 1)).normalized()
	var fiche: Dictionary = reglages["regard"]
	var ici: Vector3 = _visee.global_position + devant * (float(fiche["distance"])
		+ float(fiche["distance_par_metre"]) * sorcier.taille)
	ici.y = sorcier.terrain.global_position.y
	sorcier.global_position = ici
	sorcier.reset_physics_interpolation()
	EffetsSorts.explosion(sorcier.get_parent(), ici + Vector3.UP * sorcier.taille / 2.0, sorcier.taille / 2.0)


func _placer_l_oeil() -> void:
	var vers: Vector3 = ((_visee.global_position - sorcier.global_position) * Vector3(1, 0, 1)).normalized()
	incantation.scale = Vector3.ONE * clampf(sorcier.taille / 3.0, 1.0, 4.0) * Vector3(1.0, 0.03, 1.0)
	incantation.global_position = sorcier.global_position - vers * (sorcier.rayon_corps + 3.0) \
		+ Vector3.UP * (sorcier.taille + 2.0)
	incantation.look_at(incantation.global_position - vers, Vector3.UP)
	incantation.reset_physics_interpolation()
