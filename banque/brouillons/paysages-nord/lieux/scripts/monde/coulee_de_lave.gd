extends Node3D
## =============================================================================
## coulee_de_lave.gd — La lave du canyon brûle qui marche dedans
## =============================================================================
## La coulée est un ruban qui suit [member cours] : x, hauteur de la lave, z et
## demi-largeur, en mètres dans le repère du nœud. Le héros qui s'y tient perd une
## part de sa vie, puis encore une à chaque [member toutes_les_s]. Les berges sont en
## pente douce : on en sort en marchant. Sauter par-dessus ne brûle pas.
## Les deux réglages se changent dans lieux.json (« reglages »).

@export var cours := PackedVector4Array()
## Part de la vie maximale perdue à chaque brûlure.
@export var part_de_vie := 0.15
@export var toutes_les_s := 1.0

var _attente := 0.0
var _dedans := false


func _physics_process(delta: float) -> void:
	_attente = maxf(_attente - delta, 0.0)
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var dedans := heros != null and dans_la_lave(heros.global_position)
	if dedans != _dedans:
		_dedans = dedans
		get_node("/root/Debug").noter("lieux", "Coulée de lave : le héros %s" % ("entre dans la lave" if dedans else "en sort"))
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
		if Vector2(p.x - ici.x, p.z - ici.z).length() < ici.w and p.y < ici.y + 0.1:
			return true
	return false
