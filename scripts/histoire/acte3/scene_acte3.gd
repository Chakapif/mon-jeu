extends Node3D
## =============================================================================
## scene_acte3.gd — Ce que partagent les scènes de l'acte 3 (quêtes 12 à 15)
## =============================================================================
## Une étape « script » d'une fiche (scripts/bdd/data/essai/histoire/1N_*.json) crée l'un
## de ces nœuds sous /root/Histoire ; histoire.gd appelle commencer(deroulement, etape).
## Ici : les réglages (data/essai/histoire/acte3/scenes.json), les phrases dites l'une après
## l'autre (les sous-titres ne s'écrasent pas), le héros, le sol, et tout au journal.
## Le système « histoire » n'est pas changé : on se sert de ses signaux.

const SCENES := "res://scripts/bdd/data/essai/histoire/acte3/scenes.json"
const HAUT_M := 40.0

## Le nom de la scène dans scenes.json (« visiteur », « lac »...).
var nom_scene := ""
var deroulement  # deroulement.gd
var etape := {}
var reglages := {}
var _a_dire: Array = []   # [{"qui", "texte", "voix", "apres_s"}]
var _prochaine := 0.0
var _finie := false


static func lire(nom: String) -> Dictionary:
	var tout: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCENES))
	return tout.get(nom, {}) if tout is Dictionary else {}


func commencer(le_deroulement, l_etape: Dictionary) -> void:
	deroulement = le_deroulement
	etape = l_etape
	reglages = lire(nom_scene)
	name = "Acte3_" + nom_scene.capitalize().replace(" ", "")
	noter("scène %s : commence (étape %s)" % [nom_scene, etape.get("id", "?")])
	_debuter()


## À redéfinir : la scène commence.
func _debuter() -> void:
	pass


## Une ligne au journal de partie, catégorie « histoire ».
func noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("histoire", message)


## Dit [param phrases] l'une après l'autre, [param ecart_s] entre deux.
func dire(phrases: Array, ecart_s := 4.5) -> void:
	for phrase: Variant in phrases:
		if phrase is Dictionary:
			var une: Dictionary = phrase.duplicate()
			une["apres_s"] = ecart_s
			_a_dire.append(une)


func encore_a_dire() -> bool:
	return not _a_dire.is_empty()


## L'étape est faite, puis le nœud s'en va : histoire.gd ne relance pas une scène dont le nœud
## existe encore, et un autre héros de la même partie doit pouvoir la rejouer. Ce qui doit
## durer (les portails, le livre) est rangé à côté avant, dans _avant_de_partir().
func finir() -> void:
	if _finie:
		return
	_finie = true
	noter("scène %s : finie" % nom_scene)
	if deroulement != null and not etape.is_empty():
		deroulement.finir_etape(str(etape.get("id", "")))
	_avant_de_partir()
	if not etape.is_empty():
		queue_free()


## À redéfinir : ranger ce qui doit rester quand la scène s'en va.
func _avant_de_partir() -> void:
	pass


func est_finie() -> bool:
	return _finie


func heros() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D if is_inside_tree() else null


func carte() -> String:
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	return str(sauvegarde.carte) if sauvegarde != null else ""


## La hauteur du sol sous [param point] (le point tel quel s'il n'y en a pas).
func au_sol(point: Vector3) -> Vector3:
	var espace := get_world_3d().direct_space_state if is_inside_tree() else null
	if espace == null:
		return point
	var rayon := PhysicsRayQueryParameters3D.create(point + Vector3.UP * HAUT_M, point + Vector3.DOWN * HAUT_M)
	var corps := heros()
	if corps is CollisionObject3D:
		rayon.exclude = [(corps as CollisionObject3D).get_rid()]
	var touche := espace.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else point


## Devant la vue du héros, à plat, à [param distance] mètres.
func devant(distance: float) -> Vector3:
	var corps := heros()
	if corps == null:
		return global_position
	var camera := get_viewport().get_camera_3d()
	var vers := -camera.global_transform.basis.z if camera != null else -corps.global_transform.basis.z
	vers.y = 0.0
	if vers.length() < 0.01:
		vers = Vector3.FORWARD
	return au_sol(corps.global_position + vers.normalized() * distance)


func _process(delta: float) -> void:
	var ici := carte() in ["", "essai"]
	if visible != ici:
		visible = ici  # le nœud vit sous /root/Histoire : rien de lui ne se voit sur une autre carte
		noter("%s %s (carte %s)" % [name, "de nouveau là" if ici else "caché", carte()])
	_prochaine -= delta
	if _prochaine <= 0.0 and not _a_dire.is_empty():
		var phrase: Dictionary = _a_dire.pop_front()
		_prochaine = float(phrase["apres_s"])
		var texte := str(phrase.get("texte", ""))
		noter("dit : %s : %s" % [phrase.get("qui", ""), texte])
		if deroulement != null:
			deroulement.dit.emit(str(phrase.get("qui", "")), texte, str(phrase.get("voix", "")))
	_vivre(delta)


## À redéfinir : chaque image.
func _vivre(_delta: float) -> void:
	pass
