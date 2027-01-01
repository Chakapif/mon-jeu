extends "res://scripts/meteorite_vue.gd"
## =============================================================================
## rocher_de_feu_vue.gd — Ce qu'on voit du Rocher de feu qui tombe
## =============================================================================
## Enfant de rocher_de_feu.gd. Le rocher et les flammes des météorites (meteorite_vue.gd), en
## plus gros : il pend un instant, puis s'abat de plus en plus vite. Au choc, la même gerbe de
## terre et le même cratère, et une couronne de poussière. En plein vol, ni zone ni cratère.
## Affichage seulement.

const TAILLE := 2.2      # rayon du rocher, pour une zone de RAYON_DES_SCENES
const HAUT_M := 9.0      # où il pend pendant la préparation : on le voit même de près
const DU_CIEL_M := 18.0  # d'où il tombe sans préparation
const POIDS := 2.4       # plus c'est grand, plus la chute commence doucement et finit fort


## Le rocher et ses flammes, pour une zone de [param rayon] mètres.
func le_creer(rayon: float) -> Node3D:
	var chute: Node3D = CHUTE.instantiate()
	chute.top_level = true
	chute.scale = Vector3.ONE * rayon / RAYON_DES_SCENES
	chute.add_child(_creer_rocher(TAILLE))
	return chute


func _ready() -> void:
	super()
	_chute.free()
	_chute = le_creer(_rayon)
	_depart = _meteorite.depart if _meteorite.depart != Vector3.INF else global_position + Vector3.UP * DU_CIEL_M
	_chute.position = _depart
	add_child(_chute)
	if _meteorite.en_l_air:
		for marque in _marques:
			marque.free()
		_marques.clear()


func _physics_process(delta: float) -> void:
	if _meteorite.etape == _meteorite.Etape.ANNONCE:
		super(delta)
		# Il ne part qu'à la fin : avant, il pend (la carte qui aspire la foule).
		var chute_s := float(_meteorite.fiche["chute_s"])
		var part: float = (_meteorite.temps - float(_meteorite.reglages["annonce_s"]) + chute_s) / chute_s
		_chute.global_position = _depart.lerp(global_position, pow(clampf(part, 0.0, 1.0), POIDS))
	elif not _meteorite.en_l_air:
		super(delta)


func _sur_choc() -> void:
	super()
	if not _meteorite.en_l_air:
		Effets.poussiere_ronde(self, 1.0, _rayon * 1.3, 2.0)


func _creer_cratere() -> void:
	if not _meteorite.en_l_air:
		super()
