extends ArcfluxBolt3D
## =============================================================================
## eclair.gd — L'éclair de la foudre, qui ne s'enfonce pas dans le sol
## =============================================================================
## L'extension ArcFlux tord le tracé de tous les côtés, de plus d'un mètre sur
## dix. Lancé à hauteur de main, il passerait à moitié sous l'herbe : ici, ce
## qui descend trop bas rebondit au-dessus du sol.

const Sol := preload("res://scripts/beaux_sorts/sol.gd")

## Le sol est cherché à autant d'endroits, de la main à la cible.
const SONDES := 8
## Le tracé reste au moins à cette hauteur, sauf là où il frappe le sol.
const GARDE := 0.2
const PAS_DE_SOL := -1000.0

var _plancher := PackedFloat32Array()  # hauteur du sol à chaque sonde


func frapper(monde: Node3D, depart: Vector3, arrivee: Vector3) -> void:
	_plancher.clear()
	for i in SONDES + 1:
		var point := depart.lerp(arrivee, float(i) / SONDES)
		var pied := Sol.sous(monde, point)
		if pied.is_empty():
			_plancher.append(PAS_DE_SOL)
		else:
			_plancher.append(pied.position.y + minf(GARDE, maxf(point.y - pied.position.y, 0.0) * 0.5))
	strike(depart, arrivee)


## Tous les points du tracé, branches comprises, dans le repère du monde.
func points() -> PackedVector3Array:
	var tous := PackedVector3Array()
	for brin in _strands:
		for point in brin.points:
			tous.append(to_global(point))
	return tous


func _rebuild_mesh() -> void:
	if not _plancher.is_empty():
		var place := global_transform
		for brin in _strands:
			var trace: PackedVector3Array = brin.points  # à part : changé sur place, il serait recopié à chaque point
			for i in trace.size():
				trace[i] = _au_dessus(trace[i], place)
			brin.points = trace
	super()


func _au_dessus(point: Vector3, place: Transform3D) -> Vector3:
	var axe := _to - _from
	var ou := clampf((point - _from).dot(axe) / maxf(axe.length_squared(), 0.0001), 0.0, 1.0) * SONDES
	var i := mini(int(ou), SONDES - 1)
	var plancher := lerpf(_plancher[i], _plancher[i + 1], ou - i)
	var ici := place * point
	if ici.y >= plancher:
		return point
	ici.y = plancher + (plancher - ici.y) * 0.8
	return to_local(ici)
