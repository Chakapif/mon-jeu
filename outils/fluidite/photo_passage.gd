extends Node
## photo_passage.gd — À chaque changement de carte : ce que la fenêtre montre pendant que l'image est arrêtée, et combien d'images ont dessiné le texte avant.
## Posé à la racine par un script d'essai, ou par override.cfg dans un jeu exporté (essayer_paquet.sh). Le dossier : variable PHOTOS.
var _n := 0
var _dessinees := 0
var _passage: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.frame_post_draw.connect(_dessinee)
	get_tree().root.child_entered_tree.connect(_guetter)


func _guetter(n: Node) -> void:
	if n.is_in_group("passage_de_carte"):
		_passage = n
		_dessinees = 0
		n.montre.connect(_montre)


func _dessinee() -> void:
	if is_instance_valid(_passage) and _passage.is_inside_tree():
		_dessinees += 1


# Le signal part juste avant la lecture : ce que la fenêtre montre ici, elle le montre pendant tout l'arrêt.
func _montre() -> void:
	_n += 1
	var texte: Label = _passage._texte
	get_tree().root.get_texture().get_image().save_png("%s/gel-%02d.png" % [OS.get_environment("PHOTOS"), _n])
	print("GEL %d : %d image(s) dessinée(s) avec le texte avant l'arrêt ; fenêtre %s ; %d ligne(s), %d visibles, place %s ; « %s »" % [
		_n, _dessinees, get_viewport().get_visible_rect().size, texte.get_line_count(), texte.get_visible_line_count(), texte.size, texte.text.replace("\n", " ")])
