extends Node
## Fait surgir un décor du dessous (de l'eau, du sol). La cible est posée à sa
## place définitive dans la scène ; preparer() la cache en profondeur, lancer()
## la fait monter, poser() la met en place d'un coup.

signal terminee

@export var cible: NodePath
@export var profondeur := 60.0
@export var duree := 5.0

var _hauteur := INF


func preparer() -> void:
	var noeud := _cible()
	if noeud == null:
		return
	noeud.position.y = _hauteur - profondeur
	noeud.visible = false
	# Désactivé : ni collision ni script tant que le décor n'est pas là.
	noeud.process_mode = Node.PROCESS_MODE_DISABLED


func lancer() -> void:
	var noeud := _cible()
	if noeud == null:
		terminee.emit()
		return
	noeud.visible = true
	var animation := create_tween()
	animation.tween_property(noeud, "position:y", _hauteur, duree) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	animation.tween_callback(poser)


func poser() -> void:
	var noeud := _cible()
	if noeud != null:
		noeud.position.y = _hauteur
		noeud.visible = true
		noeud.process_mode = Node.PROCESS_MODE_INHERIT
	terminee.emit()


func _cible() -> Node3D:
	var noeud := get_node_or_null(cible) as Node3D
	if noeud != null and _hauteur == INF:
		_hauteur = noeud.position.y
	return noeud
