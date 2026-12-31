extends "res://outils/pilote_alpha.gd"
## essai_trajets.gd — Les longs trajets de l'histoire, un par un, au chronomètre. ESSAI CIBLÉ.
##   godot --headless --path . -s res://outils/pilote_combats_essai/essai_trajets.gd -- traversee=arbalete partie=res://<partie d'un pilote> reprise=essai
## Déclaré : le héros est posé au départ de chaque trajet et soigné entre deux par le code. Ensuite
## _aller_au_point, comme en traversée. Vert : arrivé à moins de 4 m, en moins de trois fois le temps d'une
## ligne droite à 10 m/s, plus 15 s (les combats en route comptent).

const TRAJETS := [["coffre du château", [84, -24], "orée", [-35, -28]], ["orée", [-35, -28], "marché", [68, -10]],
	["marché", [68, -10], "phare", [-112, -150]], ["grève", [-126, -98], "marché", [75, -14]], ["marché", [75, -14], "église", [58, -150]],
	["marché", [75, -14], "village", [67, 146]], ["réveil", [-20, 184], "orée", [-35, -28]], ["marché", [68, -10], "nuage", [-90, 60]],
	["marché", [68, -10], "ruines", [-140, 0]], ["donjon", [107, -4], "statue", [88, 23]]]


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | dix longs trajets, héros posé au départ et soigné entre deux (déclaré) | NE PROUVE PAS UNE QUÊTE")
	_cle_en_cours = _histoire.deroulement.cle_de_l_etape()
	var bons := 0
	for i in TRAJETS.size():
		var t: Array = TRAJETS[i]
		_personnage().restaurer_tout()
		_joueur.global_position = _au_sol(Vector3(t[1][0], 1.0, t[1][1])) + Vector3.UP * 0.3
		_joueur.velocity = Vector3.ZERO
		await _attendre(0.5)
		var but := _au_sol(Vector3(t[3][0], 1.0, t[3][1]))
		var droit := Vector2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z).length()
		var depuis := _temps
		var combats := _combats
		var blocages := _blocages
		await _aller_au_point(but, 2.0)
		if not _heros_la():
			print("TRAJET %d | ROUGE | héros mort" % [i + 1])
			break
		var reste := Vector2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z).length()
		var bon := reste < 4.0 and _temps - depuis < droit / 10.0 * 3.0 + 15.0
		bons += 1 if bon else 0
		print("TRAJET %d | %s | %s → %s | %.0f m en %d s, à %.1f m du but, %d combat(s), %d blocage(s), héros en %s" % [i + 1, "VERT" if bon else "ROUGE",
			t[0], t[2], droit, roundi(_temps - depuis), reste, _combats - combats, _blocages - blocages, _arrondi(_joueur.global_position)])
	print("TRAJET | %d sur %d" % [bons, TRAJETS.size()])
	quit(0 if bons == TRAJETS.size() else 1)
