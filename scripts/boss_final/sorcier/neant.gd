extends "res://scripts/boss_final/sorcier/magie.gd"
## =============================================================================
## neant.gd — La magie du néant : il efface
## =============================================================================
## Rouge, le RAYON : il part du Sorcier, passe là où est le joueur, et efface le sol
## pour tout le combat. Jaune, le SCEAU : touché, le joueur perd 10 s le dernier sort
## qu'il a lancé (ni dash ni bouclier) ; paré, c'est le Sorcier qui perd la magie dont
## il vient de se servir. Grand sort, le REGARD : incantation_regard.gd.

const Incantation := preload("res://scripts/gestes/incantation_regard.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const SUIT_LA_VUE := 3     # images : sur chaque dalle, ce qu'il montre suit la vue vingt fois par seconde

var incantation: Incantation

var _marque: EffetZone      # la lumière du sceau, sous celui qui doit parer
var _signe: MeshInstance3D
var _rayon: EffetZone       # il part de la pointe de son épée, et y reste attaché après le coup
var _dernier_sort := {}    # joueur -> la case de son dernier sort


func _init() -> void:
	allure = "neant"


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
	if not capacite.get("effet", "") in CombatsDynamiques.ESQUIVES + ["blocage"]:
		# Avec un arc, « tir puissant » part de la case de « coup puissant ».
		_dernier_sort[joueur] = capacite.get("remplace", capacite["id"])


func _physics_process(_delta: float) -> void:
	# Tombé dans un trou en pleine incantation : c'est le vide qui le punit. Étourdi, il
	# ne pourrait plus se retourner.
	if l_occupe() and (_visee == null or not OutilsJoueur.vivant(_visee) or Etourdissement.est_etourdi(_visee)
			or _visee.global_position.y < sorcier.terrain.hauteur_du_sol(_visee.global_position) - 2.0):
		couper()
	if incantation.phase == Incantation.Phase.RESONANCE:
		_montrer_ce_qui_tombera(Engine.get_physics_frames() % SUIT_LA_VUE)


func couper() -> void:
	super()
	incantation.annuler()


# --- Rouge : le rayon -----------------------------------------------------------------

# Il part du Sorcier ; si le joueur est plus loin que sa longueur, il finit sur lui.
func _zones_rayon(ici: Vector3) -> Array:
	var fiche: Dictionary = reglages["rayon"]
	var depart: Vector3 = sorcier.global_position
	var loin := ((ici - depart) * Vector3(1, 0, 1)).length()
	var sens := vers(ici)
	return [zone_droite(depart + sens * maxf(loin - float(fiche["longueur"]), 0.0), sens,
		a_sa_taille(fiche, "largeur"), float(fiche["longueur"]))]


func _process(_delta: float) -> void:
	if is_instance_valid(_rayon):
		_rayon.foyer = sorcier.depart_des_sorts()


func _annoncer_rayon() -> void:
	if annoncer_la_zone("rayon") and not _au_sol.is_empty():
		_rayon = _au_sol[0][0]
	sorcier.jouer("rayon")  # l'épée reculée, puis poussée d'estoc à l'instant où il part


func _frapper_rayon() -> void:
	sonner("rayon", sorcier.global_position)
	frapper_la_zone(reglages["rayon"], "rayon")


# --- Jaune : le sceau --------------------------------------------------------------------

func _annoncer_sceau() -> void:
	_marque = eclairer_la_visee(float(reglages["sceau"]["rayon"]))
	var anneau := CylinderMesh.new()
	anneau.top_radius = 1.0
	anneau.bottom_radius = 1.0
	anneau.height = 0.42       # les signes y gardent leur forme
	anneau.radial_segments = 48
	anneau.cap_top = false
	anneau.cap_bottom = false
	_signe = dessiner(anneau, Color.WHITE)
	var lumiere := ShaderMaterial.new()
	lumiere.shader = preload("res://scripts/boss_final/sorcier/sceau.gdshader")
	lumiere.set_shader_parameter("gravure", preload("res://assets/boss_final/neant/gravure.png"))
	# Les couleurs du Néant : l'or « à parer » n'est que dans le cercle au sol (_marque).
	lumiere.set_shader_parameter("lumiere", couleur("sceau"))
	lumiere.set_shader_parameter("vif", couleur("sceau_vif"))
	_signe.material_override = lumiere
	_suivre_sceau(0.0, 0.0)
	sorcier.jouer("sort")


func _suivre_sceau(part: float, _delta: float) -> void:
	if OutilsJoueur.vivant(_visee):
		_marque.global_position = au_sol(_visee)
		_marque.suivre(part)
		_signe.global_position = _visee.global_position + Vector3.UP * lerpf(5.0, 1.0, part * part)
		_signe.scale = Vector3.ONE * lerpf(2.0, 1.0, part)


func _frapper_sceau() -> void:
	laisser_finir(_marque)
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
	return float(incantation.reglages["ouverture_s"]) + float(incantation.reglages["tolerance_gong_s"])


func l_occupe() -> bool:
	return incantation.en_cours()


func lancer_le_grand() -> bool:
	_visee = cible()
	if _visee == null or Etourdissement.est_etourdi(_visee):
		return false
	# Toujours au milieu, pour qu'on sache où il est. Pas sur le joueur : il faut pouvoir lui
	# tourner le dos.
	sorcier.se_placer(sorcier.terrain.global_position, sorcier.largeur_au_sol() + float(reglages["regard"]["ecart_m"]), true)
	incantation.commencer(_visee, points_du_sorcier)
	_placer_l_oeil()
	sorcier.tenir_le_geste()
	return true


## Ses pieds, son corps et sa tête, sur toute sa largeur, s'ils sont à l'écran : c'est la caméra
## qui regarde. Rien quand on lui tourne le dos, même si la caméra, derrière le joueur, le voit
## encore. Au ras des bords (« bord_ecran », une part de l'écran), il ne compte pas : la marge
## est pour le joueur.
func points_du_sorcier() -> Array:
	var camera := Incantation.camera_de(_visee)
	var points := []
	if (sorcier.global_position - _visee.global_position).dot(-camera.global_basis.z * Vector3(1, 0, 1)) <= 0.0:
		return points
	var ecran := camera.get_viewport().get_visible_rect()
	var dedans := ecran.grow_individual(-ecran.size.x * _bord(), -ecran.size.y * _bord(), -ecran.size.x * _bord(), -ecran.size.y * _bord())
	var travers: Vector3 = camera.global_basis.x * sorcier.rayon_corps
	for part in [0.05, 0.5, 0.95]:
		for cote in [-1.0, 0.0, 1.0]:
			var point: Vector3 = sorcier.global_position + Vector3.UP * sorcier.taille * part + travers * cote
			if not camera.is_position_behind(point) and dedans.has_point(camera.unproject_position(point)):
				points.append(point)
	return points


func _bord() -> float:
	return float(reglages["regard"]["bord_ecran"])


## L'angle, en degrés, entre là où la caméra regarde et le Sorcier, à plat.
func angle_de_la_camera() -> float:
	var camera := Incantation.camera_de(_visee)
	var vers: Vector3 = (sorcier.global_position - camera.global_position) * Vector3(1, 0, 1)
	return rad_to_deg((-camera.global_basis.z * Vector3(1, 0, 1)).angle_to(vers))


## Ce qui tomberait à cet instant, sur chaque dalle : [[dalle, sa zone, où elle tient], ...].
## C'est ce que l'écran du joueur en montre, s'il regarde encore le Sorcier ; sinon rien, sur
## aucune des deux dalles. Sous le Sorcier, le sol tient.
func ce_qui_se_voit() -> Array:
	if not incantation.vu():
		return []
	var terrain: Terrain = sorcier.terrain
	var ecran := Incantation.camera_de(_visee).get_frustum()
	var tiennent := [zone_ronde(sorcier.global_position, sorcier.largeur_au_sol() + 0.3)]
	return [[terrain.bas, terrain.bas.zone_vue(ecran), tiennent], [terrain.haut, terrain.haut.zone_vue(ecran), []]]


# Entre le gong et la fin du délai, ce qui va tomber s'éclaire, et suit la vue. [param rang] : la
# seule dalle à refaire à cette image, 0 en bas, 1 en haut ; les deux d'un coup, c'est trop long.
func _montrer_ce_qui_tombera(rang := -1) -> void:
	var part: float = incantation._temps / float(incantation.reglages["tolerance_gong_s"])
	var vues := ce_qui_se_voit()
	if vues.is_empty():
		effacer_les_dessins()  # il ne le regarde plus : rien ne tombera
		return
	if sorcier.terrain.bas is DalleEnMorceaux:
		for i in vues.size():
			if rang == i or rang < 0:
				var vue: Array = vues[i]
				allumer(vue[0], vue[0].numeros_frappes([vue[1]], vue[2] + vue[0].protegees), lerpf(0.4, 1.0, part))
		return
	effacer_les_dessins()
	for vue: Array in vues:
		var image := dessiner(Dalle.nappe(vue[0].morceaux_frappes([vue[1]], vue[2] + vue[0].protegees), AU_SOL),
			Color(couleur("vide"), lerpf(0.35, 0.8, part)))
		image.global_transform = vue[0].global_transform


# À la fin du délai, tout ce que montre l'écran tombe, d'un coup et pour de bon.
func _juger(nom: String) -> void:
	effacer_les_dessins()
	var vues := ce_qui_se_voit()
	var parties: Array = vues.map(func(vue: Array) -> float: return sorcier.terrain.effacer(vue[0], [vue[1]], vue[2]))
	if parties.is_empty():
		parties = [0.0, 0.0]
	var reste: Array = sorcier.terrain.parts()
	sorcier.noter("regard %s, %s ; caméra à %.0f° de lui, %s ; tombé %.0f %% en bas, %.0f %% en haut, il reste %.0f %% et %.0f %%" % [
		nom, incantation.marge, angle_de_la_camera(), "il le regarde" if not vues.is_empty() else "il ne le regarde pas, rien ne tombe",
		parties[0] * 100.0, parties[1] * 100.0, reste[0] * 100.0, reste[1] * 100.0])
	if not vues.is_empty():
		sorcier.sol_parti("regard")
	if not vues.is_empty() and sorcier.terrain.porte(_visee.global_position):  # au pied d'une arche
		sorcier.terrain.pousser_dans_le_vide(_visee)


func _placer_l_oeil() -> void:
	var vers: Vector3 = ((_visee.global_position - sorcier.global_position) * Vector3(1, 0, 1)).normalized()
	incantation.scale = Vector3.ONE * clampf(sorcier.taille / 3.0, 1.0, 4.0) * Vector3(1.0, 0.03, 1.0)
	incantation.global_position = sorcier.global_position - vers * (sorcier.rayon_corps + 3.0) \
		+ Vector3.UP * (sorcier.taille + 2.0)
	incantation.look_at(incantation.global_position - vers, Vector3.UP)
	incantation.reset_physics_interpolation()
