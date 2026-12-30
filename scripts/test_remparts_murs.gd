extends SceneTree
## L'enceinte de la Forteresse du Nord (carte d'essai) : chaque pierre qu'on voit arrête
## un corps. Un balayage de tous les murs, tours d'angle et porte, du dehors et du dedans,
## du pied au haut des créneaux : un rayon contre le dessin, un autre contre les vraies
## collisions. Là où le dessin est plein (plus de 0,35 m) et où rien n'arrête, le mur
## se traverse : chaque endroit est listé, par pièce et par hauteur.
##   godot --headless --path . -s res://scripts/test_remparts_murs.gd
## Code de sortie 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const COUCHE_VU := 1 << 22   # libre : l'enceinte telle qu'on la voit
const PLEIN := 0.35          # m de pierre au moins : une poutre, une planche ne comptent pas
## Une vraie collision à moins de cela de la pierre touchée : on n'entre pas plus dans le dessin.
## Le pied élargi des murs (0,35 m) déborde de leur collision : on y pose le pied, c'est voulu.
const ENFONCE := 0.45
const PAS := 0.25            # m entre deux rayons, le long des murs
const HAUTEURS := [0.4, 1.2, 2.5, 4.0, 5.5, 6.5, 6.9, 7.3, 7.6]
## Les quatre côtés : l'axe du mur (x ou z constant), de quel bout à quel bout, et le dedans.
const COTES := {
	"ouest": {"axe": "x", "a": 60.0, "de": -34.0, "vers": 34.0, "dedans": 1.0},
	"est": {"axe": "x", "a": 120.0, "de": -34.0, "vers": 34.0, "dedans": -1.0},
	"nord": {"axe": "z", "a": -30.0, "de": 56.0, "vers": 124.0, "dedans": 1.0},
	"sud": {"axe": "z", "a": 30.0, "de": 56.0, "vers": 124.0, "dedans": -1.0},
}
const LOIN := 6.0  # m de l'axe : on part du dehors, ou de la cour (au-delà des escaliers)

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	for i in 10:
		await physics_frame


func _lancer() -> void:
	print("=== Remparts : chaque mur de l'enceinte arrête un corps ===")
	await _ouvrir("essai")
	var chateau: Node3D = current_scene.get_node("Chateau")
	_verifier(chateau.scene_file_path == "res://scenes/chateau_nord.tscn", "la Forteresse du Nord est en place")
	var pieces := chateau.get_children().filter(func(n: Node) -> bool:
		var nom := String(n.name)
		return nom.begins_with("Mur_") or nom.begins_with("Corner_") or nom == "Porte_Ouest")
	_verifier(pieces.size() == 12, "%d pièces d'enceinte : 7 pans, 4 angles, la porte" % pieces.size())
	for piece: Node3D in pieces:
		_doubler(piece)
	for i in 3:
		await physics_frame
	var traverses := {}  # "pièce, côté, hauteur" -> [points]
	var rayons := 0
	for cote: String in COTES:
		for sens: float in [-1.0, 1.0]:  # du dehors, puis du dedans
			for haut: float in HAUTEURS:
				var c: Dictionary = COTES[cote]
				# De la cour, on ne longe pas l'intérieur des murs voisins : on s'arrête à 1,2 m d'eux.
				var t: float = c["de"] if sens < 0 else c["de"] + 5.2
				var fin: float = c["vers"] if sens < 0 else c["vers"] - 5.2
				while t <= fin:
					rayons += 1
					var depart := _point(c, t, haut, sens * c["dedans"] * LOIN)
					var arrivee := _point(c, t, haut, 0.0)
					var trou := _traverse(depart, arrivee)
					if not trou.is_empty():
						var cle := "%s (%s, %s, à %.1f m)" % [trou["piece"], cote, "du dehors" if sens < 0 else "de la cour", haut]
						traverses[cle] = traverses.get(cle, []) + [trou["point"]]
					t += PAS
	print("  %d rayons" % rayons)
	for cle: String in traverses:
		var points: Array = traverses[cle]
		print("  se traverse : %s, %d rayons, de %s à %s" % [cle, points.size(), points[0].snappedf(0.1), points[-1].snappedf(0.1)])
	_verifier(traverses.is_empty(), "aucun mur ni créneau de l'enceinte ne se traverse (%d endroits)" % traverses.size())
	_verifier(_debout_dans_un_creneau().is_empty(), "le héros ne tient pas debout dans les merlons du rempart ouest %s" % [_debout_dans_un_creneau()])
	print("\n=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _point(c: Dictionary, t: float, haut: float, ecart: float) -> Vector3:
	if c["axe"] == "x":
		return Vector3(c["a"] + ecart, haut, t)
	return Vector3(t, haut, c["a"] + ecart)


# Le dessin de la pièce, en corps à part sur une couche que rien d'autre ne regarde.
func _doubler(piece: Node3D) -> void:
	for maille: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		var forme: ConcavePolygonShape3D = maille.mesh.create_trimesh_shape()
		forme.backface_collision = true
		var corps := StaticBody3D.new()
		corps.collision_layer = COUCHE_VU
		corps.collision_mask = 0
		corps.set_meta("piece", String(piece.name))
		var collision := CollisionShape3D.new()
		collision.shape = forme
		corps.add_child(collision)
		current_scene.add_child(corps)
		corps.global_transform = maille.global_transform


func _espace() -> PhysicsDirectSpaceState3D:
	return (current_scene as Node3D).get_world_3d().direct_space_state


func _rayon(de: Vector3, vers: Vector3, masque: int) -> Dictionary:
	var requete := PhysicsRayQueryParameters3D.create(de, vers, masque)
	requete.exclude = [current_scene.get_node("Player").get_rid()]
	return _espace().intersect_ray(requete)


# {} si le premier plein du dessin arrête un corps ; sinon {piece, point}.
func _traverse(de: Vector3, vers: Vector3) -> Dictionary:
	var sens := (vers - de).normalized()
	var ici := de
	for essai in 8:  # une poutre fine devant : on regarde derrière elle
		var vu := _rayon(ici, vers, COUCHE_VU)
		if vu.is_empty():
			return {}
		var entree: Vector3 = vu["position"]
		var sortie := _rayon(entree + sens * 0.01, vers + sens * 3.0, COUCHE_VU)
		var bout: Vector3 = sortie["position"] if not sortie.is_empty() else entree + sens * 3.0
		if (bout - entree).length() >= PLEIN:
			if _pres_d_une_collision(entree):
				return {}
			return {"piece": vu["collider"].get_meta("piece"), "point": entree}
		ici = bout + sens * 0.01
	return {}


func _pres_d_une_collision(ici: Vector3) -> bool:
	var boule := PhysicsShapeQueryParameters3D.new()
	boule.shape = SphereShape3D.new()
	boule.shape.radius = ENFONCE
	boule.transform.origin = ici
	boule.collision_mask = Calques.DECOR
	boule.exclude = [current_scene.get_node("Player").get_rid()]
	return not _espace().intersect_shape(boule, 1).is_empty()


# Le cas vu en jeu : le héros debout dans les blocs du rempart ouest.
func _debout_dans_un_creneau() -> Array:
	var pris := []
	var capsule := PhysicsShapeQueryParameters3D.new()
	capsule.shape = CapsuleShape3D.new()
	capsule.shape.radius = 0.35
	capsule.shape.height = 1.7
	capsule.collision_mask = Calques.DECOR
	capsule.exclude = [current_scene.get_node("Player").get_rid()]
	for z: float in [14.5, 15.5, 16.3, 17.1, 18.0]:
		capsule.transform.origin = Vector3(59.3, 6.2 + 0.9, z)
		if _espace().intersect_shape(capsule, 1).is_empty():
			pris.append(z)
	return pris
