extends StaticBody3D
## =============================================================================
## catapulte.gd — La catapulte de la cour basse : c'est elle qui lance les pierres sur le bélier
## =============================================================================
## Les pierres montées au-dessus de la porte (preparatifs.gd) partent d'ici : même coup, même
## règle des trois pierres. Son geste : le bras armé se relève d'un coup, la pierre vole par-dessus le mur, puis on
## la remonte (le geste « tir » du modèle). Modèle « Medival Catapult » de Daniel Patyk,
## CC-BY-NC 4.0 (assets/grand_siege/SOURCES.md). Réglages : nuit.json, « preparatifs.catapulte »
## (choix d'essai, à revoir).

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Calques := preload("res://scripts/calques.gd")

var nuit: Node3D
var tirs := 0  # pierres parties, pour les essais

var _regles: Dictionary
var _bras: Node3D
var _repos: Transform3D  # le bras du modèle, relevé : la pose après le coup
var _arme := 0.0  # l'angle du bras armé, couché vers l'arrière
var _lecteur: AnimationPlayer


func _ready() -> void:
	name = "Catapulte"
	_regles = nuit.reglages["preparatifs"]["catapulte"]
	collision_layer = Calques.DECOR
	collision_mask = 0
	var modele := Forteresse.vue("catapulte")
	add_child(modele)
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	var taille: Array = _regles["taille"]
	boite.size = Vector3(taille[0], taille[1], taille[2])
	forme.shape = boite
	forme.position.y = boite.size.y / 2.0
	add_child(forme)
	for n: Node in modele.find_children("*", "Node3D", true, false):
		if "ffel" in String(n.name):  # « Löffel » : la cuillère, au bout du bras
			_bras = n
			break
	if _bras != null:
		_repos = _bras.global_transform
		_arme = deg_to_rad(float(_regles["bras_deg"]))
		_coucher(_arme)
	var lecteurs := modele.find_children("*", "AnimationPlayer", true, false)
	_lecteur = lecteurs[0] if not lecteurs.is_empty() else null


## Le bras tourné de [param a] autour de son axe, en travers de la catapulte (0 : relevé).
func _coucher(a: float) -> void:
	_bras.global_transform = Transform3D(Basis(global_basis.x.normalized(), a) * _repos.basis, _repos.origin)


## La pierre part sur [param but] ; [param touche] est appelé quand elle tombe dessus.
func tirer(but: Node3D, touche: Callable) -> void:
	tirs += 1
	var arrivee := but.global_position + Vector3.UP * 2.5
	nuit.noter("la catapulte de la cour lance une pierre sur le bélier, de (%.1f, %.1f, %.1f) à %.0f m" % [
		global_position.x, global_position.y, global_position.z, global_position.distance_to(arrivee)])
	nuit.son("catapulte", global_position)
	if _bras != null:  # le bras armé se relève contre la traverse, puis on le recouche
		var geste := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		geste.tween_method(_coucher, _arme, 0.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		geste.tween_interval(0.6)
		geste.tween_method(_coucher, 0.0, _arme, 1.6)
	if _lecteur != null and _lecteur.has_animation("tir"):  # on la remonte
		get_tree().create_timer(0.85, false, true).timeout.connect(func() -> void: _lecteur.play("tir"))
	var pierre := Forteresse.vue("bloc")
	pierre.scale = Vector3.ONE * float(_regles["pierre_echelle"])
	nuit.add_child(pierre)
	var depart := global_position + global_basis * Vector3(0, float(_regles["depart_m"][1]), float(_regles["depart_m"][2]))
	pierre.global_position = depart
	var haut := float(_regles["hauteur_m"])
	var vol := pierre.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	vol.tween_interval(0.2)
	vol.tween_method(func(t: float) -> void:
		pierre.global_position = depart.lerp(arrivee, t) + Vector3.UP * haut * 4.0 * t * (1.0 - t)
		pierre.rotation.x = -t * 6.0, 0.0, 1.0, float(_regles["vol_s"]))
	vol.tween_callback(touche)
	vol.tween_property(pierre, "position:y", arrivee.y - 4.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	vol.tween_callback(pierre.queue_free)
