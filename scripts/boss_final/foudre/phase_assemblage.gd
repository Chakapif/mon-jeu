extends "res://scripts/boss_final/foudre/phase.gd"
## =============================================================================
## phase_assemblage.gd — 3 : toutes les portes ensemble, pour activer le sanctuaire
## =============================================================================
## Le grand circuit (assemblage.gd) sort du sol au nord du sanctuaire. L'Élémentaire,
## vidé mais pas éteint, plane au-dessus et attaque encore, sans qu'on puisse le
## toucher. Le sommet allumé, le courant passe : c'est lui qui le termine.

const Assemblage := preload("res://scripts/boss_final/foudre/assemblage.gd")

var assemblage: Node3D
## Le chemin du courant, pour sa mort (tonnerre.gd).
var fil: MeshInstance3D

var _r: Dictionary = Formes.reglages()["assemblage"]


func commencer() -> void:
	for ligne in _r["suite"]:
		_suite.append([ligne, _r["attaque_chaque_s"]])
	_attente = float(_r["premiere_attaque_s"])
	assemblage = Assemblage.new(randi())
	assemblage.joueurs = p.joueurs
	assemblage.aimants = p.aimants
	assemblage.position.z = -float(_r["tableau_m"])
	assemblage.fige = true
	add_child(assemblage)
	assemblage.reussie.connect(_sur_resolu)
	assemblage.ratee.connect(_sur_ratee)
	p.noter("assemblage, graine %d, %d solutions sur 16" % [assemblage.graine, assemblage.logique.gagnants().size()])
	p.elementaire.montrer(true)
	p.elementaire.bondir(assemblage.to_global(Vector3(0.0, float(_r["plane_m"]), -4.0)))
	# Il sort du sol ; pendant ce temps, on peut déjà le lire.
	assemblage.position.y = -float(_r["sort_de_m"])
	var monter := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	monter.tween_property(assemblage, "position:y", 0.0, float(_r["sort_du_sol_s"]))
	monter.tween_callback(func() -> void: assemblage.fige = false)
	Formes.son(self, "cri", p.elementaire.global_position)


func _physics_process(delta: float) -> void:
	var proche: Node3D = p.le_plus_proche(p.elementaire.global_position)
	if proche == null or assemblage.ouverte:
		return
	p.elementaire.regarder(proche.global_position)
	_derouler(delta, p.elementaire)


func _sur_resolu() -> void:
	p.noter("assemblage résolu")
	fil = assemblage.courant()
	finie.emit()


func _sur_ratee(point: Vector3) -> void:
	p.noter("assemblage : mauvaises charges")
	p.ciel.annoncer(point, float(_r["decharge_m"]))
