extends "res://scripts/grand_siege/defenseur.gd"
## =============================================================================
## crieur.gd — Celui des nôtres qui commande le repli, au-dessus de la porte du second mur
## =============================================================================
## Debout au bord du second mur, sa torche levée : on le voit de toute la cour basse. Il annonce le
## repli, puis crie « Baissez la herse ! ». Ce qu'il crie s'écrit au-dessus de lui (repli.gd met la même
## phrase en sous-titre). Personne ne le vise, il ne compte pas parmi ceux qui tiennent la salle.
## La herse enfoncée, il court à la salle.

var _paroles := Label3D.new()
var _parle_encore := 0.0


func _ready() -> void:
	super()
	_paroles.name = "Paroles"
	_paroles.position.y = 2.35
	_paroles.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_paroles.no_depth_test = true
	_paroles.fixed_size = true        # la même taille de près et de l'autre bout de la cour
	_paroles.pixel_size = 0.0011
	_paroles.font_size = 34
	_paroles.outline_size = 12
	_paroles.modulate = Color(1.0, 0.93, 0.78)
	_paroles.outline_modulate = Color(0, 0, 0, 0.9)
	_paroles.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_paroles.visible = false
	add_child(_paroles)


func _physics_process(delta: float) -> void:
	super(delta)
	_parle_encore = maxf(_parle_encore - delta, 0.0)
	_paroles.visible = _parle_encore > 0.0


## Il lève sa torche vers la cour basse et crie [param phrase], écrite pendant [param duree] secondes.
func crier(phrase: String, duree: float) -> void:
	_paroles.text = phrase
	_parle_encore = duree
	alerter(global_position + Vector3(0, 0, -20))
	_alerte = duree


func dit() -> String:
	return _paroles.text if _parle_encore > 0.0 else ""


## La herse est enfoncée : il ne reste pas seul au bord du mur.
func rentrer() -> void:
	if etat == Etat.DEBOUT:
		_courir_a(a_la_salle, Etat.DEBOUT)


func _peut_se_relever() -> bool:
	return false
