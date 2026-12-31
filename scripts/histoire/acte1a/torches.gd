extends Node3D
## =============================================================================
## torches.gd — Quête 2 : des torches dans la cour et à chaque porte, la nuit
## =============================================================================
## Enfant de acte1a.gd. Quand la nuit tombe sur la forteresse (nuit.gd), les torches
## s'allument : une perche, un pot de fer, sa flamme et sa vraie lumière. Dans la cour
## aux places de « cour », et de part et d'autre de chaque porte du château, dedans et
## dehors. Le jour revenu, elles s'éteignent et disparaissent. Pas de collision : elles
## ne gênent personne. Réglages : data/essai/histoire/acte1a.json, clé « torches ».

const Village := preload("res://scripts/histoire/acte1a/village_vide.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const FLAMME := "res://scenes/effets/flamme_nord.tscn"
const VEILLE_S := 0.5

var acte: Node  # acte1a.gd
var reglages: Dictionary
var allumees := false
var _veille := 0.0
var _lumieres: Array[OmniLight3D] = []
var _tween: Tween


func _ready() -> void:
	visible = false


func _process(delta: float) -> void:
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	var voulue: bool = acte.nuit != null and acte.nuit.tombee
	if voulue == allumees:
		return
	if voulue and get_child_count() == 0 and not _planter():
		return
	allumees = voulue
	if _tween != null:
		_tween.kill()
	visible = true
	_tween = create_tween().set_parallel()
	for lumiere in _lumieres:
		_tween.tween_property(lumiere, "light_energy", float(reglages["energie"]) if voulue else 0.0, float(reglages["allume_s"]))
	if not voulue:
		_tween.chain().tween_callback(func() -> void: visible = false)
	acte.noter("torches : %s" % ("%d allumées, dans la cour et aux portes" % _lumieres.size() if voulue else "éteintes, le jour revient"))


## Les places : la cour, puis deux de chaque côté de chaque porte. Faux sans château.
func _planter() -> bool:
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	if chateau == null:
		return false
	var places: Array[Vector3] = []
	for xz: Array in reglages["cour"]:
		places.append(Vector3(float(xz[0]), 0.0, float(xz[1])))
	var ecart := float(reglages["porte_ecart_m"])
	var recul := float(reglages["porte_recul_m"])
	for porte: Node3D in chateau.portes.values():
		var t := porte.global_transform.orthonormalized()
		var large: float = porte.ouverture.x / 2.0 + ecart
		for cote in [-1.0, 1.0]:
			for dehors in [-1.0, 1.0]:
				places.append(t.origin + t.basis.x * large * cote + t.basis.z * recul * dehors)
	var bois := Village.bois("bois", "4a3b2c")
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color("2b2a28")
	fer.metallic = 0.7
	fer.roughness = 0.6
	var flamme: PackedScene = load(FLAMME) if ResourceLoader.exists(FLAMME) else null
	var haut := float(reglages["hauteur_m"])
	for i in places.size():
		var ici := places[i]
		var y: Variant = PlaceDeCombat.terrain(acte, Vector3(ici.x, ici.y + 6.0, ici.z))
		ici.y = y if y != null else ici.y
		var torche := Node3D.new()
		torche.name = "Torche%d" % (i + 1)
		add_child(torche)
		torche.global_position = ici
		var perche := MeshInstance3D.new()
		var tige := CylinderMesh.new()
		tige.top_radius = 0.05
		tige.bottom_radius = 0.07
		tige.height = haut
		perche.mesh = tige
		perche.material_override = bois
		perche.position.y = haut / 2.0
		torche.add_child(perche)
		var pot := MeshInstance3D.new()
		var coupe := CylinderMesh.new()
		coupe.top_radius = 0.16
		coupe.bottom_radius = 0.08
		coupe.height = 0.22
		pot.mesh = coupe
		pot.material_override = fer
		pot.position.y = haut + 0.08
		torche.add_child(pot)
		if flamme != null:
			var feu: Node3D = flamme.instantiate()
			feu.position.y = haut + 0.2
			torche.add_child(feu)
		var lumiere := OmniLight3D.new()
		lumiere.light_color = Color(reglages["couleur"])
		lumiere.light_energy = 0.0
		lumiere.omni_range = float(reglages["portee_m"])
		lumiere.omni_attenuation = 1.2
		lumiere.shadow_enabled = false
		lumiere.position.y = haut + 0.45
		torche.add_child(lumiere)
		_lumieres.append(lumiere)
	acte.noter("torches : %d plantées, %d dans la cour, %d aux %d portes" % [places.size(), reglages["cour"].size(),
		places.size() - reglages["cour"].size(), chateau.portes.size()])
	return true
