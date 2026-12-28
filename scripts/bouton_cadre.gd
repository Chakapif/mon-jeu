extends RefCounted
## =============================================================================
## bouton_cadre.gd — De vrais boutons dans les fenêtres, sur la carte d'essai
## =============================================================================
## Système "boutons_cadres" : fond, bord et coins du thème commun
## (assets/interface/themes/commun.tres). Éteint, un bouton garde l'aspect de Godot.

const SYSTEME := "boutons_cadres"


static func habiller(boutons: Array[Button]) -> void:
	if not Catalogue.systeme_actif(SYSTEME):
		return
	for bouton in boutons:
		bouton.theme_type_variation = &"BoutonCadre"
