extends Area3D
## =========================================================================
## tremplin.gd — Souffle d'air qui lance le vol plané (scenes/tremplin.tscn)
## =========================================================================
## À poser au niveau du sol (origine au sol). Quand le joueur y entre,
## vol_plane.gd le projette en l'air. Hauteur et vitesses : bdd/data/vol.json.

const Decor := preload("res://scripts/tremplin_decor.gd")

## Quelqu'un entre dans l'anneau éteint : celui qui l'a éteint dit pourquoi.
signal refuse(corps: Node3D)

## Lequel, dans le fichier de partie : « toit du donjon ».
@export var nom := ""
## Vol de combat (10 s libres, attaques permises) avant le vol plané.
@export var vol_de_combat := false
## Valeurs de vol.json remplacées pour ce tremplin seulement, par exemple
## {"duree_combat": 15.0, "hauteur_saut": 20.0}.
@export var reglages_propres: Dictionary = {}
## Éteint : il ne lance plus, et cela se voit. Rallumé, il lance aussi qui
## attend déjà dans l'anneau.
@export var eteint := false:
	set(valeur):
		if valeur == eteint:
			return
		eteint = valeur
		if not is_node_ready():
			return
		_montrer()
		if not eteint and monitoring:
			for corps in get_overlapping_bodies():
				_sur_entree(corps)
## L'anneau quand il est éteint.
@export var matiere_eteinte: Material

@onready var _matiere_allumee: Material = $Anneau.material_override
var _decor: Decor  # le dessin réaliste, ou null : l'anneau


func _ready() -> void:
	add_to_group("tremplin")
	if Catalogue.systeme_actif("iles_realistes"):
		_decor = Decor.new()
		_decor.name = "Decor"
		add_child(_decor)
		$Anneau.visible = false
		$Souffle.visible = false
	body_entered.connect(_sur_entree)
	_montrer()


func _sur_entree(corps: Node3D) -> void:
	var vol := corps.get_node_or_null("VolPlane")
	if vol == null:
		return
	if eteint:
		get_node("/root/Debug").noter("tremplin", "éteint, il ne lance pas : " + _lequel())
		refuse.emit(corps)
	else:
		vol.decoller(reglages_propres, vol_de_combat, "tremplin, " + _lequel())
		if _decor != null:
			_decor.lancer()


func _lequel() -> String:
	return nom if nom != "" else String(get_path())


func _montrer() -> void:
	$Anneau.material_override = matiere_eteinte if eteint else _matiere_allumee
	$Souffle.emitting = not eteint
	if _decor != null:
		_decor.montrer(not eteint)
