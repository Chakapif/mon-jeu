extends Node3D
## =============================================================================
## nid_de_l_oeuf.gd — Le nid de Vorndrak, au sommet des îles volantes
## =============================================================================
## Système « oeuf_dragon » (carte d'essai). Créé par oeuf_de_la_carte.gd quand « nid » est dans
## data/oeuf_dragon.json ; c'est lui qui y pose l'œuf. Ici, le monticule seulement : lu à
## l'ouverture de la carte, il se pose sur l'île la plus haute dès que les îles sont là, devient
## leur enfant (il monte avec elles), et l'on marche dessus. « decale_m » l'écarte du milieu de
## l'île : le portail noir et son coffre y sont (boss_final/ossature/place_du_portail.gd).
## De près, le modèle entier ; au-delà de « loin_m », sa version allégée, sans ombre. Ce que l'on
## touche est la forme de la version allégée : une pente sans les petites bosses.
## Sur la carte d'essai, les îles sont là dès l'ouverture, cachées sous la carte jusqu'à ce que
## l'évènement du lac les monte : le nid est caché et monte avec elles.
## Sans îles sur la carte, il ne se pose jamais (« pret » reste faux) : l'œuf est alors laissé
## là où le dragon s'écrase, comme avant.
## Le modèle : assets/dragons/nid (non commercial, License.txt), fait par outils/nid/fabriquer.py.

const GROUPE := "nid_de_l_oeuf"

## Vrai une fois posé sur son île.
var pret := false

var _regle: Dictionary


func _init(regle: Dictionary) -> void:
	_regle = regle


# Tout est lu et fabriqué à l'ouverture de la carte, caché : quand les îles arrivent, il n'y a plus
# qu'à le poser dessus.
func _ready() -> void:
	name = "NidDeLOeuf"
	add_to_group(GROUPE)
	visible = false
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
	collision.disabled = true
	var corps := StaticBody3D.new()
	corps.name = "Corps"
	corps.add_child(collision)
	add_child(corps)


func _process(_delta: float) -> void:
	var iles := get_tree().get_first_node_in_group("iles_volantes") as Node3D
	if iles == null or not iles.presentes:
		return
	set_process(false)
	_poser(iles)


func _echelle() -> Vector3:
	return Vector3(_regle["echelle"][0], _regle["echelle"][1], _regle["echelle"][2])


# Enfant des îles : il monte avec elles, et s'en va avec elles.
func _poser(iles: Node3D) -> void:
	var debut := Time.get_ticks_usec()
	var sommet: int = iles.positions.size() - 1
	var ecart := Vector3(_regle["decale_m"][0], 0.0, _regle["decale_m"][1])
	reparent(iles, false)
	transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(_regle.get("tourne_degres", 0.0)))), iles.centre(sommet) + ecart)
	(get_node("Corps").get_child(0) as CollisionShape3D).disabled = false
	visible = true
	pret = true
	get_node("/root/Debug").noter("œuf de dragon", "nid posé au sommet des îles, à %s du milieu de l'île %d, à %.1f m de haut, en %.1f ms" % [
		Vector2(ecart.x, ecart.z), sommet + 1, iles.centre(sommet).y, (Time.get_ticks_usec() - debut) / 1000.0])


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
