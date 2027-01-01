extends SceneTree
## =============================================================================
## test_kill_esprits.gd — Un seul /kill gagne chaque combat du boss final
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_kill_esprits.gd
## Où qu'en soit le combat : l'esprit meurt, son combat est gagné, l'autel s'ouvre et le
## joueur est debout. Les autres ennemis et les deux dragons : test_kill.gd.

const Kill := preload("res://scripts/commande_kill.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Etape := CombatFinal.Etape
const LIEU := Vector3(0.0, 600.0, 0.0)

var _echecs := 0
var _monde: Node3D
var _joueur: CharacterBody3D
var _p: Node3D
var _gagnes := 0
var _autels := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _kill(cible: Node3D) -> String:
	get_first_node_in_group("ciblage").choisir(cible)
	var reponse := Kill.executer(self)
	print("  /kill : ", reponse)
	return reponse


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("boss_final", true)
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	_monde.add_child(sol)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	await _images(20)
	await _le_griffon()
	await _le_kraken()
	await _le_phenix()
	await _le_ver()
	await _l_elementaire()
	await _le_sorcier()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ouvrir(element: String, acquis: Array) -> void:
	if is_instance_valid(_p):
		_p.arreter()
		_p.free()
	_joueur.get_node("StatsVitales").soigner(100000)
	_p = load("res://scenes/boss_final/%s/plateforme.tscn" % element).instantiate()
	_p.position = LIEU
	_monde.add_child(_p)
	_gagnes = 0
	_autels = 0
	_p.miniboss_vaincu.connect(func() -> void: _gagnes += 1)
	_p.autel_touche.connect(func(_e: String) -> void: _autels += 1)
	_joueur.global_position = _p.arrivee().origin
	_joueur.velocity = Vector3.ZERO
	_p.demarrer([_joueur], acquis)
	await _images(10)


# Tue, puis attend l'autel et le touche : c'est la suite normale d'un combat gagné.
# [param autel] : le rend une fois ouvert, null avant.
func _un_seul_coup(quand: String, cible: Node3D, autel: Callable) -> void:
	_verifier(_kill(cible) == "1 ennemi tué", "%s : la réponse" % quand)
	_verifier(not is_instance_valid(cible) or not cible.est_vivant(), "%s : mort du premier coup" % quand)
	_verifier(_gagnes == 1, "%s : son combat est gagné, une seule fois (%d)" % [quand, _gagnes])
	_verifier(await _jusqu_a(func() -> bool:
		_joueur.get_node("StatsVitales").soigner(100000)
		return autel.call() != null, 40.0), "%s : l'autel s'ouvre" % quand)
	if autel.call() != null:
		_joueur.global_position = autel.call().global_position + Vector3(0.0, 0.2, 1.8)
		_joueur.reset_physics_interpolation()
		autel.call().toucher(_joueur)
		await _images(5)
	_verifier(_autels == 1 and _joueur.get_node("CombatJoueur").est_vivant(), "%s : on touche l'autel, vivant, et on continue" % quand)


func _autel_simple() -> Node:
	return _p.autel if is_instance_valid(_p.autel) and _p.autel.get("ouvert") != false else null


func _le_griffon() -> void:
	print("\n-- Le Griffon --")
	var autel := func() -> Node: return _p.autel if _p.autel.allume else null
	await _ouvrir("air", [])
	await _un_seul_coup("en vol", _p.griffon.cible, autel)
	await _ouvrir("air", [])
	_p.griffon.cible.facteur = 0.0
	await _un_seul_coup("ailes refermées", _p.griffon.cible, autel)


func _le_kraken() -> void:
	print("\n-- Le Kraken --")
	await _ouvrir("eau", ["air"])
	await _un_seul_coup("avant tout silence", _p.kraken.cible, _autel_simple)
	await _ouvrir("eau", ["air"])
	_p.avales = _p.voulus
	_p._ouvrir_le_silence()
	await _un_seul_coup("pendant son silence, au-dessus de son palier", _p.kraken.cible, _autel_simple)


func _le_phenix() -> void:
	print("\n-- Le Phénix --")
	await _ouvrir("feu", ["air", "eau"])
	await _un_seul_coup("première vie, en vol", _p.cible, _autel_simple)
	await _ouvrir("feu", ["air", "eau"])
	_p.oiseaux[0].corps.sous_la_lave = true
	await _images(2)
	await _un_seul_coup("sous la lave", _p.cible, _autel_simple)
	await _ouvrir("feu", ["air", "eau"])
	_p._pieger()
	await _images(5)
	await _un_seul_coup("cloué au sol", _p.cible, _autel_simple)
	await _ouvrir("feu", ["air", "eau"])
	_p._devenir_un_oeuf()
	await _images(5)
	await _un_seul_coup("dans son œuf", _p.cible, _autel_simple)


func _le_ver() -> void:
	print("\n-- Le Ver --")
	var autel := func() -> Node:
		var la := _p.get_node_or_null("Autel")
		return la if la != null and la.get("ouvert") != false else null
	for rang in 3:
		await _ouvrir("terre", ["air", "eau", "feu"])
		if rang > 0:
			_p.phase.arreter()
			_p._phases[0].montrer_l_ile(false)
			_p._commencer_la_phase(rang)
			await _images(30)
		await _un_seul_coup(["caché dans le sable", "sur son dos", "dans son ventre"][rang], _p.ver, autel)
	await _ouvrir("terre", ["air", "eau", "feu"])
	_p._sur_phase_finie()
	await _images(5)
	await _un_seul_coup("pendant qu'on change d'endroit", _p.ver, autel)


func _l_elementaire() -> void:
	print("\n-- L'Élémentaire --")
	await _ouvrir("foudre", ["air", "eau", "feu", "terre"])
	await _un_seul_coup("à l'arrivée", _p.elementaire, _autel_simple)
	for rang in [1, 2, 3]:
		await _ouvrir("foudre", ["air", "eau", "feu", "terre"])
		_p.commencer_phase(rang)
		await _images(30)
		var cible: Node3D = _p.phase.morceaux[0] if rang == 2 else _p.elementaire
		await _un_seul_coup("phase %d%s" % [rang, ", un de ses morceaux" if rang == 2 else ""], cible, _autel_simple)
		_verifier(not _p.elementaire.est_vivant(), "phase %d : lui aussi est mort" % rang)


func _le_sorcier() -> void:
	print("\n-- Le Sorcier --")
	_p.arreter()
	_p.free()
	var combat: Node = CombatFinal.new()
	combat.mannequins = true
	_monde.add_child(combat)
	await _images(20)
	var fins := []
	combat.termine.connect(func(gagne: bool) -> void: fins.append(gagne))
	for phase in [1, 3, 6]:
		for barriere in [false, true]:
			if phase == 6 and barriere:
				continue
			fins.clear()
			combat.aller_a_la_phase(phase)
			await _images(30)
			if barriere:
				combat.sorcier.subir_degats(9999999)
				await _jusqu_a(func() -> bool: return combat.etape == Etape.BARRIERE, 3.0)
			var quand := "phase %d%s" % [phase, ", derrière sa barrière" if barriere else ""]
			_verifier(_kill(combat.sorcier) == "1 ennemi tué" and combat.etape == Etape.FIN, "%s : c'est la fin gagnée" % quand)
			_verifier(await _jusqu_a(func() -> bool: return combat.etape == Etape.DEHORS, 60.0), "%s : on ressort du Néant" % quand)
			_verifier(false not in fins and _joueur.get_node("CombatJoueur").est_vivant(), "%s : vivant, rien de perdu %s" % [quand, fins])
			await _images(60)
