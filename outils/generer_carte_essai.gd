extends SceneTree
## Récrit CARTE_D_ESSAI.md d'après les fiches :
##   godot --headless --path . -s res://outils/generer_carte_essai.gd

const Fiches := preload("res://scripts/fiches_essais.gd")


func _initialize() -> void:
	var fichier := FileAccess.open("res://CARTE_D_ESSAI.md", FileAccess.WRITE)
	fichier.store_string(Fiches.document())
	fichier.close()
	print("CARTE_D_ESSAI.md récrit.")
	quit()
