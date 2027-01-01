extends Node3D
## =============================================================================
## nid_de_l_oeuf.gd — Le nid de Vorndrak, au sommet des îles volantes
## =============================================================================
## Système « oeuf_dragon » (carte d'essai). Créé par oeuf_de_la_carte.gd quand « nid » est dans
## data/oeuf_dragon.json ; c'est lui qui y pose l'œuf. Ici, le monticule seulement : il se pose
## sur l'île la plus haute dès que les îles sont là, et l'on marche dessus.
## De près, le modèle entier ; au-delà de « loin_m », sa version allégée, sans ombre. Ce que l'on
## touche est la forme de la version allégée : une pente sans les petites bosses.
## Sans îles sur la carte, il ne se pose jamais (« pret » reste faux) : l'œuf est alors laissé
## là où le dragon s'écrase, comme avant.
## Le modèle : assets/dragons/nid (non commercial, License.txt), fait par outils/nid/fabriquer.py.

const GROUPE := "nid_de_l_oeuf"

## Vrai une fois posé sur son île.
var pret := false

var _regle: Dictionary


func _init(regle: Dictionary) -> void:
	_regle = regle
	top_level = true


func _ready() -> void:
	name = "NidDeLOeuf"
	add_to_group(GROUPE)


func _process(_delta: float) -> void:
	var iles := get_tree().get_first_node_in_group("iles_volantes") as Node3D
	if iles == null or not iles.presentes:
		return
	set_process(false)
	_poser(iles)


func _echelle() -> Vector3:
	return Vector3(_regle["echelle"][0], _regle["echelle"][1], _regle["echelle"][2])


func _poser(iles: Node3D) -> void:
	var sommet: int = iles.positions.size() - 1
	var ecart := Vector3(_regle["decale_m"][0], 0.0, _regle["decale_m"][1])
	global_transform = iles.global_transform * Transform3D(
		Basis(Vector3.UP, deg_to_rad(float(_regle.get("tourne_degres", 0.0)))), iles.centre(sommet) + ecart)
	var loin_m := float(_regle["loin_m"])
	var pres := _maillage(_regle["modele"], "Pres")
	pres.visibility_range_end = loin_m
	var loin := _maillage(_regle["modele_loin"], "Loin")
	loin.visibility_range_begin = loin_m
	loin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Un corps fixe ne se met pas à l'échelle : ce sont ses points qui le sont.
	var faces := loin.mesh.get_faces()
	for k in faces.size():
		faces[k] *= _echelle()
	var forme := ConcavePolygonShape3D.new()
	forme.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = forme
	var corps := StaticBody3D.new()
	corps.name = "Corps"
	corps.add_child(collision)
	add_child(corps)
	pret = true
	get_node("/root/Debug").noter("œuf de dragon", "nid posé au sommet des îles, en %s ; la place de l'œuf : %s" % [
		global_position.snappedf(0.1), oeuf_ou().snappedf(0.1)])


func _maillage(chemin: String, nom: String) -> MeshInstance3D:
	var modele: Node = (load(chemin) as PackedScene).instantiate()
	var noeud := MeshInstance3D.new()
	noeud.name = nom
	noeud.mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	noeud.scale = _echelle()
	modele.free()
	add_child(noeud)
	return noeud


## Où l'œuf se pose, dans le monde : au fond de la cuvette.
func oeuf_ou() -> Vector3:
	var place := Vector3(_regle["oeuf_m"][0], _regle["oeuf_m"][1], _regle["oeuf_m"][2]) * _echelle()
	return global_transform * (place + Vector3.DOWN * float(_regle.get("oeuf_enfonce_m", 0.0)))


## Le rayon de son pied (m), à l'échelle du jeu.
func rayon() -> float:
	return float(_regle["rayon_pied_m"]) * maxf(_echelle().x, _echelle().z)
