extends SceneTree
## =============================================================================
## test_pieds_au_sol.gd — La mesure des pieds au sol, sur des cas connus
## =============================================================================
##   godot --headless --path . -s res://scripts/test_pieds_au_sol.gd
## Un sol plat à y = 0 et quatre personnages faits à la main (scripts/pieds_au_sol.gd) :
## « bon », posé, avec un socle haut de 1,9 m à sa place (comme les mannequins du maître
## d'armes), un toit au-dessus et des particules qui débordent sous lui ; « centre », un
## maillage dont l'origine est en son milieu, posé ; « flotte », 0,3 m trop haut ;
## « enfonce », 0,5 m trop bas. Seuls les deux derniers doivent sortir, avec leur écart.
## Code 1 si échec.

const PiedsAuSol := preload("res://scripts/pieds_au_sol.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(vrai: bool, texte: String) -> void:
	print("[OK]    " if vrai else "[ECHEC] ", texte)
	if not vrai:
		_echecs += 1


func _corps(nom: String, x: float, decalage: float, origine_au_centre: bool) -> CharacterBody3D:
	var corps := CharacterBody3D.new()
	corps.name = nom
	corps.add_to_group("pnj")
	var forme := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	forme.shape = capsule
	forme.position.y = 0.9
	corps.add_child(forme)
	var maillage := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = Vector3(0.6, 1.8, 0.4)
	maillage.mesh = boite
	# Une BoxMesh a son origine en son milieu : posée, elle monte de 0,9 m.
	maillage.position.y = 0.9 if not origine_au_centre else 0.0
	corps.add_child(maillage)
	corps.position = Vector3(x, decalage + (0.9 if origine_au_centre else 0.0), 0.0)
	return corps


func _lancer() -> void:
	var monde := Node3D.new()
	monde.name = "Monde"
	root.add_child(monde)
	current_scene = monde
	var sol := StaticBody3D.new()
	var dalle := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(60, 1, 60)
	dalle.shape = boite
	dalle.position.y = -0.5
	sol.add_child(dalle)
	monde.add_child(sol)

	var bon := _corps("bon", 0.0, 0.0, false)
	monde.add_child(bon)
	var socle := StaticBody3D.new()  # comme PassageGauche : un cylindre de 1,9 m, frère du mannequin
	var cylindre := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.height = 1.9
	c.radius = 0.4
	cylindre.shape = c
	cylindre.position.y = 0.95
	socle.add_child(cylindre)
	monde.add_child(socle)
	var toit := StaticBody3D.new()
	var plafond := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(4, 0.2, 4)
	plafond.shape = b
	toit.add_child(plafond)
	toit.position.y = 3.0
	monde.add_child(toit)
	var nuage := GPUParticles3D.new()  # sa boîte descend à -4 m
	nuage.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	bon.add_child(nuage)

	monde.add_child(_corps("centre", 4.0, 0.0, true))
	monde.add_child(_corps("flotte", 8.0, 0.3, false))
	monde.add_child(_corps("enfonce", 12.0, -0.5, false))
	for i in 3:
		await physics_frame

	var zones := [{"nom": "essai", "centre": Vector2(6, 0), "rayon": 20.0}]
	var ecarts: Array = await PiedsAuSol.controler(self, zones)
	var par_nom := {}
	for e: Dictionary in ecarts:
		par_nom[e["nom"]] = e["ecart"]
		print("  ", e["nom"], " : ", e["ecart"])
	_verifier(not par_nom.has("bon"), "posé, malgré son socle, le toit et ses particules : pas dans la liste")
	_verifier(not par_nom.has("centre"), "posé, origine du maillage en son milieu : pas dans la liste")
	_verifier(par_nom.has("flotte") and absf(par_nom["flotte"] - 0.3) < 0.02, "flotte de 0,30 m : %s" % par_nom.get("flotte", "absent"))
	_verifier(par_nom.has("enfonce") and absf(par_nom["enfonce"] + 0.5) < 0.02, "s'enfonce de 0,50 m : %s" % par_nom.get("enfonce", "absent"))
	_verifier(ecarts.size() == 2, "deux écarts en tout : %d" % ecarts.size())
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
