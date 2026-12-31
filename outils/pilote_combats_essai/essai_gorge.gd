extends "res://outils/pilote_alpha.gd"
## essai_gorge.gd — La nuit du grand siège, tout de suite : les étapes « defile », « gue » et « village » de la
## quête 11 sont PASSÉES D'OFFICE (deroulement.finir_etape) ; le jeu ouvre alors la gorge de lui-même, et le
## pilote joue la suite comme en traversée. ESSAI CIBLÉ, AVEC AIDE DÉCLARÉE, NE PROUVE PAS UNE QUÊTE.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | nuit de la gorge | trois étapes passées d'office | NE PROUVE PAS UNE QUÊTE")
	var der = _histoire.deroulement
	for id: String in ["defile", "gue", "village"]:
		if der.cle_de_l_etape() == "11_la_nuit_du_grand_siege/" + id:
			der.finir_etape(id)
			await _attendre(0.5)
	print("ESSAI CIBLÉ | étape %s" % der.cle_de_l_etape())
	await super._jouer_l_histoire()
