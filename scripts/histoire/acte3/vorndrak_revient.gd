extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## vorndrak_revient.gd — Quête 14 : Vorndrak est toujours là quand le héros revient au lac
## =============================================================================
## Étape « vorndrak » de 14_vorndrak.json, finie par sa mort (« quand » : dragon_tue, et
## « trace » de la fiche), jamais par elle-même. Le combat ne change pas. Si les dragons
## repartent avant (le héros meurt pendant le combat, la carte est quittée), ils sont
## rappelés dès que le héros revient au lac : la quête n'attend pas l'heure de l'horloge.
## L'étape passée, le nœud s'en va. Réglages : « vorndrak », data/essai/histoire/acte3/scenes.json.

var _au_lac := false


func _init() -> void:
	nom_scene = "vorndrak"


func _debuter() -> void:
	noter("Vorndrak : la scène garde les dragons au lac (à %.0f m du milieu)" % float(reglages.get("pres_m", 75.0)))


func _vivre(delta: float) -> void:
	if deroulement != null and not etape.is_empty() \
			and str(deroulement.etape_en_cours().get("id", "")) != str(etape.get("id", "")):
		if not est_finie():
			noter("Vorndrak : l'étape %s est finie" % etape.get("id", "?"))
			_finie = true
			queue_free()
		return
	if heros() == null or carte() not in ["", "essai"]:
		return
	var loin := loin_du_lac()
	var pres := loin <= float(reglages.get("pres_m", 75.0))
	if pres != _au_lac:
		_au_lac = pres
		noter("passage : %s, héros à %.0f m du milieu du lac" % ["lac" if pres else "loin du lac", loin])
	if pres:
		garder_les_dragons(delta)
