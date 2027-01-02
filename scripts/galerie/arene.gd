extends Node3D
## =============================================================================
## arene.gd — L'arène où l'on vient voir les modèles : pierre, montreur, sécurité
## =============================================================================
## Système « galerie », carte d'essai seulement, posé par main.gd. Place et mesures :
## « arene » de data/galerie.json. Dans le repère de l'arène, l'entrée est vers +Z.
##   - on y vient à pied, ou par /galerie, qui ramène ensuite d'où l'on vient ;
##   - le montreur (pnjs.json) ouvre la fenêtre où l'on choisit quoi voir ;
##   - rien n'est montré, ni chargé, tant qu'on ne lui a rien demandé (exposition.gd) ;
##   - dedans, le héros est à l'abri, et la série de vagues attend dehors avec les ennemis :
##     la carte des chemins contourne l'arène.

const Calques := preload("res://scripts/calques.gd")
const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Exposition := preload("res://scripts/galerie/exposition.gd")
const Fenetre := preload("res://scripts/galerie/fenetre_montreur.gd")
const FenetreNoter := preload("res://scripts/galerie/fenetre_noter.gd")
const SOL := preload("res://scripts/galerie/sol_arene.gdshader")
const PNJ_AMICAL := preload("res://scenes/pnj_amical.tscn")
const COMMANDES := "res://scripts/commandes_terminal.gd"  # manque aux versions publiées
const REGLAGES := "res://scripts/bdd/data/galerie.json"
const SYSTEME := "galerie"
const PARTS := 72               # facettes du cercle
const SOUS_TERRE := 2.5         # m : la pierre descend sous le sol, quel que soit le relief
const RONDE := 0.25             # s entre deux regards sur qui est là
const LOIN := 25.0              # m au-delà du mur : ce qui était montré s'efface
const REPOUSSE := 14.0          # m au-delà du mur : là où vont les postes d'ennemis trop proches
const LOIN_DE_LA_GARE := 40.0   # m du milieu de son quai : aucun poste repoussé n'arrive plus près
const PAS_DE_COTE := deg_to_rad(10.0)

## D'où le héros est venu par /galerie ; vide s'il est venu à pied.
static var _venu_de := {}

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
var mesures: Dictionary = reglages["arene"]
var exposition: Exposition
var fenetre: Fenetre
var fenetre_noter: FenetreNoter
var montreur: Node3D
var dedans := false
var eloignes: Array[Vector3] = []  # où sont allés les postes d'ennemis trop proches

var _corps: StaticBody3D
var _sol: ShaderMaterial         # le même pour les dalles, le seuil et la rampe
var _ronde := 0.0
var _vagues: Node


func _init() -> void:
	name = "Galerie"
	position = Vector3(mesures["x"], mesures["sol_y"], mesures["z"])
	rotation_degrees.y = mesures["entree_deg"]
	add_to_group(Navigation.CONSTRUCTIONS)


func _ready() -> void:
	_batir()
	montreur = PNJ_AMICAL.instantiate()
	montreur.name = "Montreur"
	montreur.id_pnj = "pnj_montreur"
	montreur.position = Vector3(3.0, 0.0, float(mesures["rayon_m"]) - 5.0)
	add_child(montreur)
	exposition = Exposition.new(reglages)
	add_child(exposition)
	fenetre = Fenetre.new(self)
	add_child(fenetre)
	fenetre_noter = FenetreNoter.new(exposition, reglages)
	add_child(fenetre_noter)
	fenetre.noter_demande.connect(fenetre_noter.ouvrir)
	if ResourceLoader.exists(COMMANDES):
		load(COMMANDES).ajouter("galerie", "à l'arène, devant le montreur, pour voir les modèles à choisir ; la même commande te ramène",
			func(_mots: PackedStringArray) -> String: return aller_ou_revenir())
	_eloigner_les_postes.call_deferred()


func _exit_tree() -> void:
	if ResourceLoader.exists(COMMANDES):
		load(COMMANDES).oublier("galerie")
	if dedans:
		_personnage().repit = false


# --- Y aller, en revenir --------------------------------------------------------------------

func aller_ou_revenir() -> String:
	var heros := _heros()
	if heros == null:
		return "Pas de héros sur cette carte."
	if est_dedans(heros.global_position):
		if _venu_de.is_empty():
			return "Tu es déjà dans l'arène, et tu y es venu à pied."
		return revenir()
	_venu_de = {"place": heros.global_position, "cap": heros.cap}
	OutilsJoueur.poser(heros, montreur.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 2.4)))
	_noter("le héros arrive par /galerie")
	return "Te voilà devant le montreur : clic droit pour lui parler. /galerie te ramènera où tu étais."


## Là où il était, si c'est toujours sûr ; sinon au plus près (retour_sur.gd).
func revenir() -> String:
	var heros := _heros()
	if heros == null or _venu_de.is_empty():
		return "Sors par la porte : tu es venu à pied."
	var place: Vector3 = _venu_de["place"]
	heros.cap = _venu_de["cap"]
	_venu_de = {}
	fenetre.fermer()
	exposition.vider()
	var abri := get_tree().get_first_node_in_group("retour_sur")
	var ou := "là où tu étais"
	if abri != null:
		ou = abri.mettre_a_l_abri(heros, place)
	else:
		OutilsJoueur.poser(heros, Transform3D(Basis(Vector3.UP, heros.cap + PI), place))
	_regarder_qui_est_la()
	return "Te voilà %s." % ou


func est_dedans(point: Vector3) -> bool:
	return _loin_du_mur(point) < 0.0


# Mètres jusqu'au bord extérieur ; moins de 0 : dedans.
func _loin_du_mur(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length() \
		- float(mesures["rayon_m"]) - float(mesures["mur_m"])


# --- À l'abri ---------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if dedans:
		_personnage().repit = true  # retour_sur.gd l'éteint quand son temps à lui est fini
	_ronde -= delta
	if _ronde <= 0.0:
		_ronde = RONDE
		_regarder_qui_est_la()


func _regarder_qui_est_la() -> void:
	var heros := _heros()
	if heros == null:
		return
	var ecart := _loin_du_mur(heros.global_position)
	if (ecart < 0.0) != dedans:
		_passer(ecart < 0.0)
	if ecart > LOIN and exposition.occupee():
		exposition.vider()
		_noter("le héros est loin : l'arène est vidée")
	if dedans:
		for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
			if ennemi is CharacterBody3D and "poste" in ennemi and ennemi.est_vivant() and est_dedans(ennemi.global_position):
				ennemi.global_position = ennemi.poste
				ennemi.reset_physics_interpolation()
				_noter("un ennemi est renvoyé à son poste")


func _passer(oui: bool) -> void:
	dedans = oui
	if _vagues == null:
		_vagues = get_tree().get_first_node_in_group("vagues")
	if _vagues != null:
		_vagues.process_mode = Node.PROCESS_MODE_DISABLED if oui else Node.PROCESS_MODE_INHERIT
	if not oui:
		fenetre.fermer()
		exposition.sortir()
		var abri := get_tree().get_first_node_in_group("retour_sur")
		if abri != null:
			abri.proteger("sortie de l'arène")
		else:
			_personnage().repit = false
	_noter("le héros entre : à l'abri, les vagues attendent" if oui else "le héros sort : les vagues reprennent")


# Les ennemis qui attendaient trop près attendent un peu plus loin, sur le sol. Repoussés vers la
# gare, ils tournent autour de l'arène jusqu'à en être assez loin.
func _eloigner_les_postes() -> void:
	await get_tree().physics_frame
	var bord: float = mesures["rayon_m"] + mesures["mur_m"]
	var gare := get_tree().get_first_node_in_group(&"gare")
	var quai: Node3D = gare.get_node_or_null("Quai") if gare != null else null
	for postes: Node in get_tree().get_nodes_in_group("postes_ennemis"):
		for poste in postes._postes:
			var ou: Vector3 = poste.transforme.origin
			if _loin_du_mur(ou) > REPOUSSE:
				continue
			var vers := (ou - global_position) * Vector3(1, 0, 1)
			# Chacun garde son écart avec les autres : ils ne se retrouvent pas au même point.
			vers = vers.normalized() * (REPOUSSE + bord + (vers.length() - bord + REPOUSSE) * 0.3)
			var neuf := Vector3(global_position.x, ou.y, global_position.z) + vers
			for essai in 35:
				if quai == null or Vector2(neuf.x - quai.global_position.x, neuf.z - quai.global_position.z).length() >= LOIN_DE_LA_GARE:
					break
				# À droite, à gauche, chaque fois un pas plus loin.
				var tour := PAS_DE_COTE * ceilf((essai + 1) / 2.0) * (1.0 if essai % 2 == 0 else -1.0)
				neuf = Vector3(global_position.x, ou.y, global_position.z) + vers.rotated(Vector3.UP, tour)
			var touche := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
				neuf + Vector3.UP * 30.0, neuf + Vector3.DOWN * 30.0, Calques.DECOR))
			if not touche.is_empty():
				poste.transforme.origin = touche["position"] + Vector3.UP * 0.05
				eloignes.append(poste.transforme.origin)
				_noter("poste éloigné : %s, à %.0f m du mur" % [poste.nom, _loin_du_mur(neuf)])


# --- La carte des chemins (groupe « constructions » de navigation_ennemis.gd) -----------------

func cacher_aux_chemins(oui: bool) -> void:
	_corps.collision_layer = 0 if oui else Calques.DECOR


func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	var contour := PackedVector3Array()
	var bord: float = float(mesures["rayon_m"]) + float(mesures["mur_m"]) + 1.0
	for i in 32:
		contour.append(global_position + Vector3(cos(i * TAU / 32.0), 0.0, -sin(i * TAU / 32.0)) * bord)
	geometrie.add_projected_obstruction(contour, global_position.y - 10.0, 30.0, true)


# --- La pierre ----------------------------------------------------------------------------------

# Un sol, un mur en gradins ouvert à l'entrée, une rampe : trois mailles, une par matière.
func _batir() -> void:
	_corps = StaticBody3D.new()
	_corps.name = "Pierre"
	_corps.collision_layer = Calques.DECOR
	_corps.collision_mask = 0
	add_child(_corps)
	var rayon: float = mesures["rayon_m"]
	var sol := CylinderMesh.new()
	sol.top_radius = rayon + 0.2
	sol.bottom_radius = rayon + 0.2
	sol.height = SOUS_TERRE
	sol.radial_segments = PARTS
	sol.rings = 0
	_poser("Sol", sol, "sol", Vector3(0.0, -SOUS_TERRE / 2.0, 0.0))
	_poser("Gradins", _gradins(rayon), "mur", Vector3.ZERO)
	var rampe := PrismMesh.new()  # monte vers -Z, une fois tournée
	rampe.left_to_right = 1.0
	rampe.size = Vector3(float(mesures["rampe_m"]), float(mesures["sol_y"]) + 1.0, float(mesures["entree_m"]))
	var bout: float = rayon + float(mesures["mur_m"]) - 0.1  # le seuil finit là où la rampe commence : aucune marche
	var ou := Vector3(0.0, -rampe.size.y / 2.0, bout + rampe.size.x / 2.0)
	_poser("Rampe", rampe, "sol", ou, PI / 2.0)
	var seuil := BoxMesh.new()
	seuil.size = Vector3(float(mesures["entree_m"]), SOUS_TERRE, bout - rayon + 0.4)
	# Un demi-centimètre sous les dalles, pour ne pas scintiller avec elles.
	_poser("Seuil", seuil, "sol", Vector3(0.0, -SOUS_TERRE / 2.0 - 0.005, bout - seuil.size.z / 2.0))


func _poser(nom: String, forme: Mesh, matiere: String, ou: Vector3, tour := 0.0) -> void:
	var maille := MeshInstance3D.new()
	maille.name = nom
	maille.mesh = forme
	if matiere == "sol":
		maille.material_override = _matiere_du_sol()
	else:
		maille.material_override = Matieres.pierre(matiere)
		maille.material_override.vertex_color_use_as_albedo = false
		maille.material_override.uv1_world_triplanar = true
	maille.position = ou
	maille.rotation.y = tour
	add_child(maille)
	var collision := CollisionShape3D.new()
	collision.shape = forme.create_trimesh_shape()
	collision.position = ou
	collision.rotation.y = tour
	_corps.add_child(collision)


func _matiere_du_sol() -> ShaderMaterial:
	if _sol == null:
		_sol = ShaderMaterial.new()
		_sol.shader = SOL
		for paire: Array in [["sable", "terre"], ["dalle", "mur"]]:
			_sol.set_shader_parameter(paire[0], load(Matieres.TEXTURES % paire[1]))
			_sol.set_shader_parameter(paire[0] + "_relief", load(Matieres.TEXTURES % (paire[1] + "_relief")))
		_sol.set_shader_parameter("centre", Vector2(mesures["x"], mesures["z"]))
	return _sol


# Trois marches vers le haut en s'éloignant du sol, un mur droit au dehors, deux bouts
# fermés de chaque côté de l'entrée.
func _gradins(rayon: float) -> ArrayMesh:
	var marches: int = 3
	var large: float = float(mesures["mur_m"]) / marches
	var haut: float = float(mesures["mur_haut_m"]) / marches
	var profil: Array[Vector2] = [Vector2(rayon, -SOUS_TERRE)]  # (distance au centre, hauteur)
	for i in marches:
		profil.append(Vector2(rayon + large * i, haut * (i + 1)))
		profil.append(Vector2(rayon + large * (i + 1), haut * (i + 1)))
	profil.append(Vector2(rayon + large * marches, -SOUS_TERRE))
	var ouvert := asin(float(mesures["entree_m"]) / 2.0 / rayon)
	var pierre := SurfaceTool.new()
	pierre.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PARTS:
		var a := ouvert + (TAU - 2.0 * ouvert) * i / PARTS
		var b := ouvert + (TAU - 2.0 * ouvert) * (i + 1) / PARTS
		for k in profil.size() - 1:
			_carre(pierre, _au_tour(profil[k], a), _au_tour(profil[k], b), _au_tour(profil[k + 1], b), _au_tour(profil[k + 1], a))
	for bout: Array in [[ouvert, false], [TAU - ouvert, true]]:
		for i in marches:
			var bas := -SOUS_TERRE
			var coins := [Vector2(rayon + large * i, bas), Vector2(rayon + large * i, haut * (i + 1)),
				Vector2(rayon + large * (i + 1), haut * (i + 1)), Vector2(rayon + large * (i + 1), bas)]
			if bout[1]:
				coins.reverse()
			var p := coins.map(func(c: Vector2) -> Vector3: return _au_tour(c, bout[0]))
			_carre(pierre, p[0], p[1], p[2], p[3])
	pierre.generate_normals()
	pierre.generate_tangents()
	return pierre.commit()


static func _au_tour(point: Vector2, angle: float) -> Vector3:
	return Vector3(sin(angle) * point.x, point.y, cos(angle) * point.x)


static func _carre(pierre: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	pierre.set_smooth_group(-1)  # des arêtes franches
	for point: Vector3 in [a, b, c, a, c, d]:
		pierre.set_uv(Vector2(point.x + point.z, point.y))
		pierre.add_vertex(point)


# --- Outils ---------------------------------------------------------------------------------------

func _heros() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D


func _personnage() -> Personnage:
	return get_node("/root/Joueur").personnage


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("galerie", texte)
