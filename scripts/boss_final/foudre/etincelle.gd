extends RefCounted
## =============================================================================
## etincelle.gd — Ce que le joueur emporte : l'énergie de l'Élémentaire
## =============================================================================
## Elle brûlait sur l'autel, elle passe en lui : il crépite, quelques éclats sous
## ses pas, le temps de revenir la poser sur la dalle. Elle part toute seule.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const NOM := "EtincelleDeFoudre"


static func donner(joueur: Node3D) -> void:
	if joueur.has_node(NOM):
		return
	var grain := BoxMesh.new()
	grain.size = Vector3.ONE * 0.07
	grain.material = Formes.lumineuse(Formes.couleur("case"))
	var eclats := CPUParticles3D.new()
	eclats.name = NOM
	eclats.mesh = grain
	eclats.amount = 10
	eclats.lifetime = 0.5
	eclats.local_coords = false
	eclats.spread = 70.0
	eclats.direction = Vector3.UP
	eclats.initial_velocity_min = 1.0
	eclats.initial_velocity_max = 2.5
	eclats.position.y = 0.1
	var duree := Timer.new()
	duree.wait_time = float(Formes.reglages()["mort"]["etincelle_s"])
	duree.autostart = true
	duree.timeout.connect(eclats.queue_free)
	eclats.add_child(duree)
	joueur.add_child(eclats)
