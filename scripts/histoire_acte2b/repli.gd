extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## repli.gd — Quête 10, fin : le château tombe, on se replie dans la gorge
## =============================================================================
## Étape « repli » de 10_les_dix_vagues.json. Le mur des noms reste derrière. Après
## « attente_s », il note « passage : repli » : la quête 10 finit, la 11 commence et
## emmène le héros au grand siège (partir.gd). Si l'ossature du siège (siege-deux-temps)
## note ce passage elle-même, il ne fait rien de plus.

var _reste := 0.0


func _commencer() -> void:
	_reste = float(reglages.get("attente_s", 8.0))


func _physics_process(delta: float) -> void:
	if _reste <= 0.0 or not en_cours(str(etape.get("id", ""))):
		return
	_reste -= delta
	if _reste <= 0.0:
		passage("repli")
