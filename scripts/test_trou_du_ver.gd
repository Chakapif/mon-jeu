extends SceneTree
## Les trous du Ver (combat final, plateforme de la terre) : on ne voit jamais le vide sous
## l'île au travers. Tout regard qui entre par l'ouverture, de près, de biais ou d'aplomb,
## finit sur la paroi ou le fond de l'entonnoir.
##   godot --headless --path . -s res://scripts/test_trou_du_ver.gd

const Trou := preload("res://scripts/boss_final/terre/monde/trou.gd")

var _echecs := 0


func _initialize() -> void:
	for rayon: float in [float(ReglagesBossFinal.lire("terre")["sol"]["trou_rayon"]), 4.5]:
		_regarder_dedans(rayon)
	print("Terminé : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _regarder_dedans(rayon: float) -> void:
	var forme: TriangleMesh = Trou._forme(rayon).generate_triangle_mesh()
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	var fuites := []
	var regards := 0
	# Des yeux tout autour, du ras du sol (héros au bord, caméra basse) à la verticale, et
	# jusque dans le trou ; chacun vise un point de l'ouverture.
	for oeil_haut: float in [-1.5, 0.2, 0.6, 1.5, 3.0, 6.0, 10.0]:
		for oeil_loin: float in [0.0, 1.0, 2.5, 4.0, 8.0, 15.0]:
			for n in 24:
				var angle := TAU * n / 24.0
				var oeil := Vector3(sin(angle) * oeil_loin, oeil_haut, cos(angle) * oeil_loin)
				if oeil_haut < 0.0 and oeil_loin > rayon * 0.5:
					continue  # sous le sable, hors du trou : pas d'œil là
				for k in 6:
					var vise := _au_hasard_dans(hasard, rayon * 0.98)
					var sens := (vise - oeil).normalized()
					if sens.y > -0.02:
						continue
					regards += 1
					var touche: Dictionary = forme.intersect_ray(oeil, sens)
					if touche.is_empty():
						fuites.append([oeil, vise])
	_verifier(fuites.is_empty(), "trou de %.1f m : %d regards dans l'ouverture, aucun ne passe au travers (%s)" % [rayon, regards, fuites.slice(0, 3)])


func _au_hasard_dans(hasard: RandomNumberGenerator, rayon: float) -> Vector3:
	var angle := hasard.randf() * TAU
	var r := rayon * sqrt(hasard.randf())
	return Vector3(sin(angle) * r, 0.0, cos(angle) * r)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
