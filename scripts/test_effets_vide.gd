extends SceneTree
## =============================================================================
## test_effets_vide.gd — Les dessins à choisir du Trait du Vide et de la Malédiction
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_effets_vide.gd
## Sur la plateforme de banc_combat.gd : la version « aujourdhui » ne dessine rien de neuf ;
## chaque autre version prépare, vole, frappe et reste, l'écrit au journal, et ne laisse
## rien derrière elle quand la malédiction finit ou que le style est rendu.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")
const EffetsVide := preload("res://scripts/effets_vide.gd")

var _echecs := 0
var _banc := BancCombat.new()
var _traces: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Effets du Vide ===")
	root.add_child(_banc)
	root.get_node("Debug").ligne_notee.connect(_traces.append)
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").relire_donnees()
	await _banc.ouvrir("essai")
	var facons: Node = _banc.scene.get_node("FaconsDeJouer")
	var t: Node = facons.get_node("Tisseombre")
	t.explique = true
	t.talents.tout_su = true
	await _banc.vider("baton")
	var p: Personnage = root.get_node("Joueur").personnage
	p.immortel = true
	p.repit = false
	var ennemi: Node3D = _banc.poser(Vector3(0.0, 0.0, 8.0))
	_banc.choisir(ennemi)
	_verifier(facons.prendre("tisseombre") == "", "le style se prend")
	await _banc.images(5)
	var effets: Node = t.get_node("Signes").effets
	var donnees := EffetsVide.donnees()
	_verifier(str(donnees["choisies"]["trait_du_vide"]) == EffetsVide.AUJOURDHUI
		and str(donnees["choisies"]["malediction"]) == EffetsVide.AUJOURDHUI,
		"rien n'est choisi : les deux sorts gardent leur dessin d'aujourd'hui")
	_verifier(not effets.neuve(Tisseombre.TRAIT) and effets.garde_le_fil(), "aujourd'hui : rien de neuf, le fil reste")

	var avant := _nuees()
	_banc.combat._recharges.clear()
	_banc.combat.lancer(Tisseombre.TRAIT)
	await _banc.secondes(1.6)
	_verifier(_nuees() == avant, "un trait d'aujourd'hui ne pose aucune nuée neuve")

	for v: String in donnees["versions"]["trait_du_vide"]:
		await _un_trait(effets, ennemi, p, v)
	for v: String in donnees["versions"]["malediction"]:
		await _une_malediction(t, effets, ennemi, p, v)

	for v: String in donnees["versions"]["dernier_mot"]:
		print("\n-- Dernier mot : %s --" % v)
		effets.forcer(Tisseombre.DERNIER_MOT, v)
		var lignes := _traces.size()
		var nuees := _nuees()
		t.frappe_du_dernier_mot.emit(ennemi)
		await _banc.images(2)
		_verifier(_nuees() > nuees, "sa fumée d'impact part")
		_verifier(_traces.slice(lignes).any(func(l: String) -> bool:
			return "dernier mot « %s » : impact sur %s" % [v, ennemi.name] in l), "le journal dit l'impact, la cible et l'endroit")
		await _banc.secondes(1.2)
		_verifier(_nuees() == nuees, "elle est courte : partie en 1,2 s")

	facons.rendre()
	await _banc.secondes(2.5)
	_verifier(_nuees() == avant, "le style rendu, il ne reste aucune nuée (%d, %d avant)" % [_nuees(), avant])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _un_trait(effets: Node, ennemi: Node3D, p: Personnage, version: String) -> void:
	print("\n-- Trait du Vide : %s --" % version)
	effets.forcer(Tisseombre.TRAIT, version)
	_banc.combat._recharges.clear()
	p.restaurer_tout()
	var lignes := _traces.size()
	_verifier(_banc.combat.lancer(Tisseombre.TRAIT), "il part")
	await _banc.secondes(0.5)
	var prepare := _nuees()
	await _banc.secondes(1.0)
	var dit := _traces.slice(lignes)
	_verifier(prepare > 0, "la fumée se ramasse dans sa main pendant la préparation (%d nuées)" % prepare)
	_verifier(dit.any(func(l: String) -> bool: return "trait du Vide « %s » : préparation" % version in l),
		"le journal dit la préparation")
	_verifier(dit.any(func(l: String) -> bool: return "trait du Vide « %s » : impact" % version in l and str(ennemi.name) in l),
		"le journal dit l'impact, l'endroit et la cible : %s" % [dit.filter(func(l: String) -> bool: return "impact" in l).slice(0, 1)])
	await _banc.secondes(2.0)


func _une_malediction(t: Node, effets: Node, ennemi: Node3D, p: Personnage, version: String) -> void:
	print("\n-- Malédiction : %s --" % version)
	effets.forcer(Tisseombre.MALEDICTION, version)
	t._maudits.clear()
	await _banc.secondes(0.2)
	_banc.combat._recharges.clear()
	p.restaurer_tout()
	var lignes := _traces.size()
	_verifier(_banc.combat.lancer(Tisseombre.MALEDICTION), "elle part")
	await _banc.secondes(1.5)
	var dit := _traces.slice(lignes)
	_verifier(t.est_maudit(ennemi), "il est maudit")
	_verifier(dit.any(func(l: String) -> bool: return "malédiction « %s » : posée sur %s" % [version, ennemi.name] in l),
		"le journal dit la malédiction posée, la cible et l'endroit")
	var sur_lui := ennemi.find_children("*", "CPUParticles3D", false, false).size()
	_verifier(sur_lui == 1, "une seule nuée reste sur lui, un seul dessin (%d)" % sur_lui)
	if float(EffetsVide.donnees()["versions"]["malediction"][version].get("corps", 0.0)) > 0.0:
		_verifier(_ronge(ennemi), "son corps est rongé")
	t._maudits.clear()
	await _banc.secondes(2.5)
	_verifier(ennemi.find_children("*", "CPUParticles3D", false, false).is_empty(), "la malédiction finie, rien ne reste sur lui")
	_verifier(not _ronge(ennemi), "son corps est rendu")


func _ronge(e: Node3D) -> bool:
	return e.find_children("*", "MeshInstance3D", true, false).any(func(m: MeshInstance3D) -> bool:
		return m.material_overlay is ShaderMaterial and m.material_overlay.shader == EffetsVide.CORPS)


func _nuees() -> int:
	return _banc.scene.find_children("*", "CPUParticles3D", true, false).filter(func(n: CPUParticles3D) -> bool:
		return n.mesh is PrimitiveMesh and n.mesh.material is ShaderMaterial and n.mesh.material.shader == EffetsVide.MATIERE).size()
