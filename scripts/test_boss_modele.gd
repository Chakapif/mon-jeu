extends SceneTree
## =============================================================================
## test_boss_modele.gd — La scène du dragon boss : animations, taille, gueule
## =============================================================================
##   godot --headless --path . -s res://scripts/test_boss_modele.gd

const SCENE := "res://scenes/boss_dragon.tscn"
const ANIMATIONS := {
	"attente": true, "marche": true, "attaque": false, "mort": false, "coup_de_pied": false,
	"recul_tete": false, "crache": true, "balance_tete": false, "charge": true,
	"essouffle": true,
}

var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du modèle du boss ===")
	var boss: Node3D = load(SCENE).instantiate()
	root.add_child(boss)
	await process_frame
	var lecteur: AnimationPlayer = boss.get_node_or_null("Modele/AnimationPlayer")
	_verifier(lecteur != null, "Modele/AnimationPlayer")
	for nom in ANIMATIONS:
		var a := lecteur.get_animation(nom) if lecteur.has_animation(nom) else null
		_verifier(a != null and (a.loop_mode != Animation.LOOP_NONE) == ANIMATIONS[nom],
				"%s : %.2f s%s" % [nom, a.length if a else 0.0, ", en boucle" if ANIMATIONS[nom] else ""])
	_verifier(boss.find_children("*", "CollisionObject3D", true, false).is_empty(), "sans collision")

	var gueule: Marker3D = boss.find_child("Gueule", true, false)
	lecteur.play("crache")
	lecteur.advance(0.0)
	await process_frame
	await process_frame
	var p := gueule.global_position
	_verifier(p.z > 2.0 and p.y > 2.0 and gueule.global_basis.z.normalized().z > 0.8,
			"gueule devant, souffle vers +Z : %s" % p.snapped(Vector3.ONE * 0.01))
	lecteur.play("recul_tete")
	lecteur.seek(2.5, true)
	await process_frame
	await process_frame
	var recul := p.distance_to(gueule.global_position)
	_verifier(recul > 2.0, "recul de la tête visible : la gueule bouge de %.1f m" % recul)
	print("     impacts : attaque %s s, coup de pied %s s" % [
			boss.get_meta("impact_attaque"), boss.get_meta("impact_coup_de_pied")])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)
