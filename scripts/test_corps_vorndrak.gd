extends SceneTree
## =============================================================================
## test_corps_vorndrak.gd — Le corps réaliste de Vorndrak, sur la carte d'essai seulement
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_corps_vorndrak.gd
## Ses gestes suivent le vol, le piqué, le crachat et la mort. La carte de jeu et Jeanzantest
## gardent l'ancien corps.

const Dragon := preload("res://scripts/dragon.gd")
const CORPS := "res://assets/dragons/vorndrak/dragon.glb"
const TROP_LONG_MS := 180000

var _echecs := 0
var _fini_avant := 0
var _dragon: Node3D
var _lecteur: AnimationPlayer


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + TROP_LONG_MS
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé")
		quit(1)


func _lancer() -> void:
	print("=== Le corps de Vorndrak ===")
	await _autres_cartes()
	await _ouvrir("essai", "res://scenes/essai.tscn")
	_verifier(_dragon.modele == "vorndrak", "carte d'essai : le nouveau corps")
	_modele()
	await _gestes()
	await _mort()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# La même scène de dragon, avec les réglages des autres cartes : l'ancien corps, les anciens gestes.
func _autres_cartes() -> void:
	for carte: String in ["", "jeanzantest", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		_verifier(not Catalogue.systeme_actif(Dragon.SYSTEME_CORPS), "carte « %s » : corps_vorndrak éteint" % carte)
		var dragon: Node3D = Dragon.new()
		dragon._construire_dragon()
		var lecteur: AnimationPlayer = dragon._animation
		_verifier(dragon.modele == "na3ee1", "carte « %s » : l'ancien corps" % carte)
		_verifier(dragon.gueule_locale().is_equal_approx(Vector3(0, 0, dragon.envergure * 0.25)), "carte « %s » : le feu part du même endroit qu'avant" % carte)
		dragon.battre()
		dragon.souffler()
		_verifier(lecteur.current_animation == "vol", "carte « %s » : pas de geste en plus" % carte)
		dragon._suiveur.free()
		dragon.free()
		await process_frame
	_verifier(not ResourceLoader.has_cached(CORPS), "les autres cartes ne chargent pas le nouveau modèle")


func _ouvrir(reglages: String, scene: String) -> void:
	Catalogue.choisir_reglages(reglages)
	var carte: Node3D = load(scene).instantiate()
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := carte.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(carte)
	current_scene = carte
	for i in 30:
		await physics_frame
	_dragon = get_first_node_in_group("dragon_attaques").get_parent()
	_dragon.process_mode = Node.PROCESS_MODE_ALWAYS
	_lecteur = _dragon._animation


func _modele() -> void:
	var fiche: Dictionary = Dragon.MODELES["vorndrak"]
	for geste: String in ["battement", "plane", "sol", "souffle", "mort"]:
		_verifier(_lecteur.has_animation(fiche[geste]), "geste « %s »" % fiche[geste])
	_verifier(is_equal_approx(_lecteur.get_animation("vol").length, _lecteur.get_animation("souffle").length), "vol et souffle : même durée")
	_verifier(_lecteur.get_animation("mort").length > float(fiche["mort_choc_s"]) + 0.5, "mort : il s'affaisse après le choc")
	var os: Skeleton3D = _dragon.find_children("*", "Skeleton3D", true, false)[0]
	for nom: String in ["SkullControl", "Jaw.002", "Tail.007", "Finger1.L.003", "Finger1.R.003", _dragon.get_node("Combat").reglages["vol"]["os_tete"]]:
		_verifier(os.find_bone(nom) >= 0, "os « %s »" % nom)
	# Les deux ailes font le même geste, et l'envergure annoncée est la vraie.
	var large := 0.0
	var ecart := 0.0
	_lecteur.play("plane")
	for i in 5:
		_lecteur.seek(i * 0.7, true)
		var g := os.get_bone_global_pose(os.find_bone("Finger1.L.003")) * _bout(os, "L")
		var d := os.get_bone_global_pose(os.find_bone("Finger1.R.003")) * _bout(os, "R")
		large = maxf(large, g.x - d.x)
		ecart = maxf(ecart, (g * Vector3(-1, 1, 1)).distance_to(d))
	_verifier(ecart < 0.05, "ailes en miroir (écart %.3f)" % ecart)
	_verifier(absf(large - float(fiche["envergure"])) < 0.15, "envergure : %.2f, annoncée %.2f" % [large, fiche["envergure"]])
	_dragon.battre()


# Le bout du premier doigt, au repos, dans le repère de son os.
func _bout(os: Skeleton3D, cote: String) -> Vector3:
	var vise := Vector3(0.32 if cote == "L" else -0.32, -0.07, 0.0)
	return os.get_bone_global_rest(os.find_bone("Finger1.%s.003" % cote)).affine_inverse() * vise


func _gestes() -> void:
	_dragon.battre()
	await _images(5)
	_lecteur.seek(1.3)
	_dragon.souffler()
	_verifier(_lecteur.current_animation == "souffle" and absf(_lecteur.current_animation_position - 1.3) < 0.1, "souffle : les ailes continuent leur battement")
	_dragon.battre()
	_verifier(_lecteur.current_animation == "vol" and absf(_lecteur.current_animation_position - 1.3) < 0.1, "puis il referme la gueule sans accroc")
	var attaques: Node = _dragon.get_node("Attaques")
	attaques._pose = Transform3D(Basis.IDENTITY, Vector3(0, 20, 0))
	_dragon.planer()
	_verifier(_lecteur.current_animation == "pique", "piqué : ailes en arrière")
	_dragon.se_poser()
	_verifier(_lecteur.current_animation == "sol", "après le piqué : debout")
	_dragon.battre()
	_verifier(_lecteur.current_animation == "vol", "puis il repart")
	var gueule: Vector3 = _dragon.gueule_locale()
	_verifier(gueule.z > 2.0 and absf(gueule.x) < 0.01, "la gueule est devant lui, à %.1f m" % gueule.z)


func _mort() -> void:
	var combat: Node = _dragon.get_node("Combat")
	combat._mourir()
	_verifier(_lecteur.current_animation == "mort", "mort : il tombe")
	combat.finir_la_chute()
	_verifier(_lecteur.current_animation == "mort" and _lecteur.current_animation_position >= 4.0, "au sol : il s'affaisse, il ne se fige pas en l'air")
	await _images(150)
	_verifier(combat.situation == combat.Situation.CADAVRE and _dragon.visible, "son corps reste, à fouiller")
	combat._revenir()
	_verifier(_lecteur.current_animation == "vol", "il revient : il vole")


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
