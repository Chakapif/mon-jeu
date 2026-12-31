extends SceneTree
## =============================================================================
## test_foule_mortelle.gd — Seul au milieu de l'armée, le héros meurt d'un coup
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_foule_mortelle.gd
## Au pied du mur et sur la chaussée du bélier, il sort et revient. Au milieu des rangs, les morts
## se referment et frappent : immortel, il reste debout ; sinon il meurt. Le journal dit l'entrée,
## combien autour, la mort et sa cause. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _dit(morceau: String) -> Array[String]:
	return _lignes.filter(func(l: String) -> bool: return morceau in l)


func _personnage() -> RefCounted:
	return root.get_node("Joueur").personnage


# Le héros là, [param s] secondes : vrai s'il est encore debout.
# [param soigner] : les vrais ennemis venus se battre ne comptent pas, seule la foule.
func _rester(ou: Vector2, s: float, soigner := true) -> bool:
	var p := Vector3(ou.x, _nuit.hauteur(ou.x, ou.y) + 0.05, ou.y)
	for i in roundi(s * 60.0):
		_heros.global_position = p
		await physics_frame
		if soigner and _personnage().est_vivant():
			_personnage().restaurer_tout()
	return _personnage().est_vivant()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	print(_nuit.aller_au_moment(PackedStringArray(["belier"])))
	for i in 60 * 6:  # la foule s'ouvre devant le bélier
		await physics_frame
	var front: float = _nuit.armee.front
	print("le premier rang est à %.0f m du mur" % front)
	_lignes.clear()

	print("-- On sort et on revient --")
	_verifier(await _rester(Vector2(-20, -4), 2.0), "au pied du mur, dehors : debout")
	_verifier(await _rester(Vector2(-20, -(front - 2.0)), 2.0), "devant le premier rang : debout")
	var trou: Vector3 = _nuit.armee.trou()
	_verifier(trou.z > 2.0 and Vector2(trou.x + 20.0, trou.y + front - 2.0).length() < 0.5, "à portée du premier rang, la foule s'ouvre autour de lui (%s)" % trou)
	var lisiere := _dit("arrive au premier rang de l'armée")
	_verifier(lisiere.size() == 1 and "en sortent pour se battre" in lisiere[0], "le journal le dit : %s" % [lisiere])
	var sortis: Array = _nuit.vivants().filter(func(e: Node3D) -> bool: return e.get_meta("origine", "").contains("premier rang"))
	_verifier(not sortis.is_empty(), "de vrais morts en sortent, qu'on peut tuer (%d)" % sortis.size())
	for e: CharacterBody3D in sortis:
		e.queue_free()
	_verifier(await _rester(Vector2(12, -(front + 10.0)), 2.0), "sur la chaussée du bélier, dans l'armée : debout")
	_verifier(_dit("entre seul dans la foule").is_empty(), "le journal n'a vu personne entrer")

	print("-- Immortel, au milieu --")
	_personnage().immortel = true
	var milieu := Vector2(-20, -(front + 15.0))
	var debout := await _rester(milieu, 0.4)
	var autour: Array = _nuit.get_node("Vif/FouleMortelle")._autour
	var pres := autour.filter(func(m: Variant) -> bool: return is_instance_valid(m) and m.global_position.distance_to(_heros.global_position) < 3.0)
	_verifier(pres.size() >= 4, "les morts se referment sur lui : %d à moins de 3 m" % pres.size())
	debout = await _rester(milieu, 1.5) and debout
	_verifier(debout and _personnage().obtenir_pv() >= 1, "immortel, il reste debout (%d PV)" % _personnage().obtenir_pv())
	var entre := _dit("entre seul dans la foule")
	_verifier(entre.size() == 1 and "morts à moins de" in entre[0], "le journal dit l'entrée et combien autour : %s" % [entre])
	_verifier(not _dit("les morts frappent le héros tous ensemble").is_empty(), "le journal dit leur coup")
	_verifier(await _rester(Vector2(-20, -4), 0.5) and _dit("sort de la foule").size() == 1, "il ressort")

	print("-- Sans /immortel --")
	_personnage().immortel = false
	_personnage().restaurer_tout()
	var vivant := await _rester(milieu, 1.5, false)
	_verifier(not vivant, "au milieu de la foule, il meurt d'un coup")
	var mort := _dit("le héros meurt au milieu de la foule")
	_verifier(mort.size() == 1 and "cause" in mort[0] and "morts autour" in mort[0], "le journal dit la mort et sa cause : %s" % [mort])
	print("FOULE MORTELLE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)
