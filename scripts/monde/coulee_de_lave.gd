extends Node3D
## =============================================================================
## coulee_de_lave.gd — Le canyon de lave des terres du Nord : la coulée, qui brûle
## =============================================================================
## La scène (scenes/mondes/canyon_de_lave.tscn) est écrite par outils/mondes/canyon_de_lave.py.
## La coulée est un ruban qui suit [member cours] (x, hauteur de la lave, z, demi-largeur, en mètres
## dans le repère du nœud) et se pose sur le relief de la carte. Le héros qui s'y tient perd une
## part de sa vie, puis encore une à chaque [member toutes_les_s] ; on en sort en marchant, sauter
## par-dessus ne brûle pas. Les deux réglages se changent dans lieux.json (« reglages »).
## Journal de partie : « [lieux] Coulée de lave : le héros entre dans la lave / en sort ».

## Posé par poser_lieux.gd : le monde dont on lit le relief.
var monde := "nord"
@export var cours := PackedVector4Array()
@export var lave: Material
## Part de la vie maximale perdue à chaque brûlure.
@export var part_de_vie := 0.15
@export var toutes_les_s := 1.0
## Au-dessus du relief, pour ne pas clignoter avec lui.
@export var dessus_m := 0.08
## Points de chaque travers du ruban.
@export var travers := 9

const Monde := preload("res://scripts/monde/monde.gd")

var _attente := 0.0
var _dedans := false


func _ready() -> void:
	var coulee := MeshInstance3D.new()
	coulee.name = "Coulee"
	coulee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coulee.mesh = _ruban()
	coulee.material_override = lave
	add_child(coulee)
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("paysage", "canyon de lave posé en (%.0f ; %.0f), coulée de %d m" % [
			global_position.x, global_position.z, int(_longueur())])


func _longueur() -> float:
	var l := 0.0
	for i in cours.size() - 1:
		l += Vector2(cours[i + 1].x - cours[i].x, cours[i + 1].z - cours[i].z).length()
	return l


# Le ruban : un travers par point du cours, posé sur le relief ; UV en mètres, v dans le sens du courant.
func _ruban() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var long := 0.0
	for i in cours.size():
		var a := cours[maxi(i - 1, 0)]
		var b := cours[mini(i + 1, cours.size() - 1)]
		var sens := Vector2(b.x - a.x, b.z - a.z).normalized()
		var p := cours[i]
		if i > 0:
			long += Vector2(p.x - cours[i - 1].x, p.z - cours[i - 1].z).length()
		for k in travers:
			var e := (float(k) / (travers - 1) * 2.0 - 1.0) * p.w
			var local := Vector3(p.x - sens.y * e, 0.0, p.z + sens.x * e)
			var ici := global_transform * local
			local.y = maxf(Monde.hauteur(monde, ici.x, ici.z) - global_position.y + dessus_m, p.y)
			outil.set_uv(Vector2(e, long))
			outil.set_normal(Vector3.UP)
			outil.add_vertex(local)
	for i in cours.size() - 1:
		for k in travers - 1:
			var a := i * travers + k
			outil.add_index(a)
			outil.add_index(a + travers)
			outil.add_index(a + 1)
			outil.add_index(a + 1)
			outil.add_index(a + travers)
			outil.add_index(a + travers + 1)
	outil.generate_normals()
	outil.generate_tangents()
	return outil.commit()


func _physics_process(delta: float) -> void:
	_attente = maxf(_attente - delta, 0.0)
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var dedans := heros != null and dans_la_lave(heros.global_position)
	if dedans != _dedans:
		_dedans = dedans
		var debug := get_node_or_null("/root/Debug")
		if debug != null:
			debug.noter("lieux", "Coulée de lave : le héros %s" % ("entre dans la lave" if dedans else "en sort"))
	if dedans and _attente <= 0.0:
		_attente = toutes_les_s
		var combat := heros.get_node_or_null("CombatJoueur")
		if combat != null and combat.est_vivant():
			combat.recevoir_part_de_vie(part_de_vie, "La coulée de lave")


## Vrai si les pieds posés en [param point] (repère du monde) touchent la lave.
func dans_la_lave(point: Vector3) -> bool:
	var p := to_local(point)
	for i in cours.size() - 1:
		var a := cours[i]
		var b := cours[i + 1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf((Vector2(p.x - a.x, p.z - a.z)).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var ici := a.lerp(b, t)
		if Vector2(p.x - ici.x, p.z - ici.z).length() < ici.w and p.y < Monde.hauteur(monde, point.x, point.z) - global_position.y + 0.4:
			return true
	return false
