extends SceneTree
## =============================================================================
## test_kill_esprits.gd — /kill contre les esprits du combat final
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_kill_esprits.gd
## Rien ne le protège : il meurt au premier /kill. Sinon la réponse dit pourquoi, et quand
## recommencer ; jamais « à refaire dans un instant ». Les autres ennemis : test_kill.gd.

const Kill := preload("res://scripts/commande_kill.gd")
const VAGUE := "à refaire dans un instant"

var _echecs := 0
var _monde: Node3D
var _joueur: CharacterBody3D
var _p: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _kill(cible: Node3D) -> String:
	get_first_node_in_group("ciblage").choisir(cible)
	var reponse := Kill.executer(self)
	print("  /kill : ", reponse)
	return reponse


func _ouvrir(element: String, acquis: Array) -> void:
	if is_instance_valid(_p):
		_p.arreter()
		_p.free()
	_p = load("res://scenes/boss_final/%s/plateforme.tscn" % element).instantiate()
	_p.position = Vector3(0.0, 600.0, 0.0)
	_monde.add_child(_p)
	_joueur.global_position = _p.arrivee().origin
	_joueur.velocity = Vector3.ZERO
	_p.demarrer([_joueur], acquis)
	await _images(10)


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_monde = Node3D.new()
	root.add_child(_monde)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	await _images(20)
	await _le_griffon()
	await _le_phenix()
	await _le_kraken()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_griffon() -> void:
	print("\n-- Le Griffon --")
	await _ouvrir("air", [])
	var griffon: Node3D = _p.griffon
	griffon.cible.facteur = 0.0
	griffon._temps = 0.0
	var dit := _kill(griffon.cible)
	_verifier(griffon.cible.est_vivant() and "sur son Nid" in dit and " s" in dit and not VAGUE in dit, "ailes refermées : la raison et le délai")
	griffon._regler_la_cible()
	_verifier(griffon.cible.facteur < 1.0, "en vol, il n'encaisse qu'une part des coups")
	_verifier(_kill(griffon.cible) == "1 ennemi tué" and not griffon.cible.est_vivant(), "rien ne le protège : il tombe au premier /kill")


func _le_phenix() -> void:
	print("\n-- Le Phénix --")
	await _ouvrir("feu", ["air"])
	_p.cible.touchable = false
	var dit := _kill(_p.cible)
	_verifier("sous la lave, à refaire dans" in dit, "sous la lave : la raison et le délai")
	_p.cible.touchable = true
	dit = _kill(_p.cible)
	_verifier(_p.etat == _p.Etat.OEUF, "touché en vol, il devient un œuf au premier /kill")
	_verifier("il renaît dans" in dit and not VAGUE in dit, "la réponse dit de briser l'œuf, et en combien de temps")


func _le_kraken() -> void:
	print("\n-- Le Kraken --")
	await _ouvrir("eau", ["air"])
	var dit := _kill(_p.kraken.cible)
	_verifier("encore 3 oursins" in dit, "avant son silence : combien d'oursins il manque")
	_p.avales = _p.voulus
	_p._ouvrir_le_silence()
	dit = _kill(_p.kraken.cible)
	_verifier(_p.kraken.cible.est_vivant() and ("silence" in dit) and not VAGUE in dit, "pendant son silence : son palier, et le prochain silence")
