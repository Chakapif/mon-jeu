extends "res://outils/pilote_alpha.gd"
## essai_descente.gd — Le pilote redescend-il du phare par la rampe ? ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.
##   godot --headless --path . -s res://outils/pilote_combats_essai/essai_descente.gd -- traversee=arbalete partie=res://<partie d'après la quête 4> reprise=essai
## Rien n'est posé ni donné : la partie du pilote commence en haut du phare. Cinq descentes ; après la
## première, il est remis en haut (déclaré). Vert : chaque fois en bas, sans dégât de chute.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | descente du phare, cinq fois, héros remis en haut entre deux (déclaré) | NE PROUVE PAS UNE QUÊTE")
	var haut := _joueur.global_position
	_cle_en_cours = "05_trois_coups_de_cloche/cloche"
	var bonnes := 0
	for fois in 5:
		if fois > 0:
			_joueur.global_position = haut + Vector3.UP * 0.2
			_joueur.velocity = Vector3.ZERO
			await _attendre(1.0)
		var pv: int = _personnage().obtenir_pv()
		await _descendre_du_phare(haut + Vector3(40.0, -15.0, 0.0))
		await _attendre(1.0)
		var bon: bool = _joueur.global_position.y < 3.0 and _personnage().obtenir_pv() >= pv - 50
		bonnes += 1 if bon else 0
		print("DESCENTE %d | %s | vie %d → %d, héros en %s" % [fois + 1, "VERT" if bon else "ROUGE", pv, _personnage().obtenir_pv(), _joueur.global_position])
	print("DESCENTE | %d sur 5" % bonnes)
	quit(0 if bonnes == 5 else 1)
