extends SceneTree
## =============================================================================
## test_herse_retient.gd — Soulevée par la brute, la herse retient encore tout le monde
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_herse_retient.gd
## La herse baissée, des vrais ennemis et des soldats simples devant elle. La brute la soulève :
## personne ne passe dessous, simples compris, tant qu'elle n'a pas cédé (choix provisoire du
## 31/12 : une seule règle pour tous). Le journal le dit. Code 1 si échec.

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


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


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
	print(_nuit.aller_au_moment(PackedStringArray(["herse"])))
	_heros.global_position = Vector3(-9.0, 7.1, 52.5)  # derrière, en haut : il ne s'en mêle pas
	var herse: Node3D = _nuit.suite.herse
	var seuil: float = herse.cible.global_position.z
	for i in 8:
		_nuit.flot.ajouter(PackedVector3Array([Vector3(-15.0 + (i % 4) * 2.0, 0.1, 36.0 + (i / 4) * 2.0)]))
	for i in 60 * 60:
		await _images(1)
		if herse.soulevee():
			break
	_verifier(herse.soulevee(), "la brute soulève la herse (%.0f s après le moment)" % (_nuit.heure - 430.0))
	if not herse.soulevee():
		quit(1)
		return
	# Ceux qui sont devant elle quand elle se lève.
	var devant_vrais: Array = _nuit.vivants().filter(func(e: Node3D) -> bool: return e != herse.brute and e.global_position.z < seuil)
	var devant_simples: Array = _nuit.flot.debout().filter(func(s: RefCounted) -> bool: return s.ou.z < seuil)
	var simples := 0
	var plus_loin := -INF
	var tenue := 0.0
	while herse.soulevee() and tenue < 20.0:
		await _images(6)
		tenue += 0.1
		for ennemi: Node3D in devant_vrais:
			if is_instance_valid(ennemi) and ennemi.est_vivant():
				plus_loin = maxf(plus_loin, ennemi.global_position.z)
		for s: RefCounted in devant_simples:
			if s.mort < 0.0:
				plus_loin = maxf(plus_loin, s.ou.z)
		simples = maxi(simples, _nuit.flot.pres_de(Vector3(herse.cible.global_position.x, 0, seuil - 3.0), 6.0))
	_verifier(tenue >= 10.0, "elle reste soulevée un moment : %.0f s" % tenue)
	_verifier(simples >= 3, "des ennemis attendent devant elle : %d à moins de 6 m" % simples)
	_verifier(plus_loin < seuil, "personne ne passe dessous, simples compris (%d vrais, %d simples devant) : le plus avancé à z %.1f, la herse à z %.1f" % [devant_vrais.size(), devant_simples.size(), plus_loin, seuil])
	_verifier(_lignes.any(func(l: String) -> bool: return "elle les retient jusqu'à ce qu'elle cède" in l), "le journal dit qu'elle les retient")
	print("HERSE QUI RETIENT : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)
