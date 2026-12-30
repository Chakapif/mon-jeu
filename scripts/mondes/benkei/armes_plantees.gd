extends Node3D
## =============================================================================
## armes_plantees.gd — Les sept armes de son dos, jetées puis plantées sur le pont
## =============================================================================
##     armes.semer(corps, depuis, heros)      elles volent, puis se plantent
##     armes.la_plus_proche(ici, familles)    son nom, "" s'il n'y en a plus
##     armes.prendre("tetsubo")               elle n'est plus là
##     armes.briser("lance")                  toute une famille vole en éclats ; "" : tout
## Où chacune se plante, et sa famille : « armes » dans benkei.json. Aucune n'arrête personne.

const ENFONCEE := 0.42   # m : le bas du manche est 0,6 m sous le poing

var plantees := {}       # nom -> {famille, ou, vue}

var _fiches: Dictionary
var _monde: Node3D


func _init(monde: Node3D, fiches: Dictionary) -> void:
	name = "ArmesDeBenkei"
	_monde = monde
	_fiches = fiches


## [param vol_s] : 0 pour les poser d'un coup. [param marge] : jamais si près du héros.
func semer(corps: Node3D, depuis: Vector3, heros: Vector2, vol_s: float, marge: float, sauf: Array = []) -> void:
	vider()
	var rang := 0
	for nom: String in _fiches:
		var fiche: Dictionary = _fiches[nom]
		if fiche["famille"] in sauf:
			continue
		var ou := Vector2(fiche["x"], fiche["z"])
		if ou.distance_to(heros) < marge:
			ou.x += (marge + 0.5) * (1.0 if ou.x >= heros.x else -1.0)
		var vue: MeshInstance3D = corps.copie(nom)
		add_child(vue)
		plantees[nom] = {"famille": fiche["famille"], "ou": ou, "vue": vue}
		var penche := Vector3(0.16, rang * 2.4, 0.12 * (1.0 if rang % 2 == 0 else -1.0))
		var fin := Vector3(ou.x, _monde.hauteur(ou.x, ou.y) + ENFONCEE, ou.y)
		if vol_s <= 0.0:
			vue.transform = Transform3D(Basis.from_euler(penche), fin)
		else:
			_faire_voler(vue, to_local(depuis), fin, penche, vol_s + rang * 0.06)
		rang += 1


func _faire_voler(vue: MeshInstance3D, de: Vector3, fin: Vector3, penche: Vector3, duree: float) -> void:
	vue.position = de
	var vol := vue.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	vol.tween_method(func(part: float) -> void:
		vue.position = de.lerp(fin, part) + Vector3.UP * 4.0 * 2.6 * part * (1.0 - part)
		vue.basis = Basis.from_euler(penche + Vector3((1.0 - part) * TAU * 1.5, 0.0, 0.0)), 0.0, 1.0, duree)
	vol.tween_callback(func() -> void: _monde.lames.son("coup_annonce_impact", vue.global_position))


## Parmi celles dont la famille n'est pas dans [param sauf].
func la_plus_proche(ici: Vector2, sauf: Array) -> String:
	var choisie := ""
	for nom: String in plantees:
		if not plantees[nom]["famille"] in sauf \
				and (choisie == "" or ou(nom).distance_to(ici) < ou(choisie).distance_to(ici)):
			choisie = nom
	return choisie


func ou(nom: String) -> Vector2:
	return plantees[nom]["ou"]


func famille(nom: String) -> String:
	return plantees[nom]["famille"]


func prendre(nom: String) -> void:
	plantees[nom]["vue"].queue_free()
	plantees.erase(nom)


## Combien se sont brisées. [param quelle] : une famille ; "" : toutes.
func briser(quelle: String) -> int:
	var brisees := 0
	for nom: String in plantees.keys():
		if quelle == "" or famille(nom) == quelle:
			_monde.lames.eclater(plantees[nom]["vue"].global_position + global_basis.y * 0.4)
			prendre(nom)
			brisees += 1
	return brisees


func vider() -> void:
	for nom: String in plantees.keys():
		prendre(nom)
