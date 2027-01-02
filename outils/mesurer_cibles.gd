extends SceneTree
## =============================================================================
## mesurer_cibles.gd — Ce que coûtent trente ennemis, avec et sans allié qui les attire
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/mesurer_cibles.gd [-- allie]
## Temps de calcul par pas de physique, valeur du milieu de dix tranches. Sans « allie », il
## marche aussi sur une version d'avant cibles_des_ennemis.gd. À jouer plusieurs fois, en
## alternant les versions : une machine occupée compte double.

const BancCombat := preload("res://scripts/banc_combat.gd")
const GENRES := ["squelette_guerrier", "squelette_hache", "squelette_arbaletrier", "squelette_bretteur", "squelette_mage_feu", "squelette_hache_bouclier"]
const COMBIEN := 30
const TRANCHES := 10
const PAS := 120

var _banc := BancCombat.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.add_child(_banc)
	await _banc.ouvrir("essai")
	await _banc.vider()
	_banc.donnees.personnage.invulnerable = true
	seed(5)
	for i in COMBIEN:
		var e := _banc.poser(Vector3(8.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / COMBIEN), GENRES[i % GENRES.size()], true)
		e.distance_abandon = 0.0
	if "allie" in OS.get_cmdline_user_args():
		var allie: Node3D = load("res://scripts/allie_d_essai.gd").poser(_banc.scene, BancCombat.SOL + Vector3(6.0, 0.0, 6.0), {"solidite": 1000000.0})
		print("attirés : %d" % allie.moi.attirer("mesure", {"duree_s": 600.0, "rayon_m": 60.0, "lache_m": 100.0}))
	await _banc.secondes(3.0)
	var tranches: Array[float] = []
	for t in TRANCHES:
		var total := 0.0
		for i in PAS:
			await physics_frame
			total += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		tranches.append(1000.0 * total / PAS)
	tranches.sort()
	print("MESURE %d ennemis : %.3f ms par pas au milieu (de %.3f à %.3f)" % [COMBIEN, tranches[TRANCHES / 2], tranches[0], tranches[-1]])
	quit(0)
