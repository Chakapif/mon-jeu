extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## melusine_part.gd — Quête 14 : le ciel s'ouvre, Mélusine relit la pierre et s'en va
## =============================================================================
## Étape « ciel » de 14_vorndrak.json. Le héros revient près d'elle ou de son lutrin (le
## journal le dit : au marché, à son lutrin) : elle dit ce qu'elle a mal lu, sans qu'on la
## clique. Tant qu'elle attend, une ligne au journal dit où elle est et où est le héros. Puis elle
## pose son livre par terre et marche seule vers la grande porte, le chemin du portail noir, sans se
## retourner, jusqu'à ne plus se voir. Le livre reste là où elle
## était. On ne la reverra pas (la fiche note « mort:melusine » : sa place reste vide).
## Sans elle sur la carte (enchantements éteints), ses phrases sont dites quand même.
## Réglages : « melusine », data/essai/histoire/acte3/scenes.json. Tout est au journal.

const MELUSINE := "pnj_enchanteresse"

enum Temps { ATTEND, PARLE, POSE, MARCHE, PARTIE }

var melusine: Node3D
var livre: MeshInstance3D
var temps := Temps.ATTEND
var _depuis := 0.0
var _depart := Vector3.ZERO
var _but := Vector3.ZERO
var _cherche_s := 0.0
var _guet_s := 0.0


func _init() -> void:
	nom_scene = "melusine"


func _debuter() -> void:
	_chercher()
	noter("Mélusine %s" % ("attend près de son lutrin, %s" % melusine.global_position.snappedf(0.1) if melusine != null else "n'est pas sur la carte : ses phrases seront dites"))


# La plus proche du héros, s'il y en a plusieurs (une copie montrée ailleurs, une autre carte).
func _chercher() -> void:
	melusine = null
	var corps := heros()
	var mieux := INF
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == MELUSINE and pnj is Node3D and (pnj as Node3D).is_visible_in_tree():
			var loin := _a_plat(corps.global_position, (pnj as Node3D).global_position) if corps != null else 0.0
			if loin < mieux:
				mieux = loin
				melusine = pnj


func _la() -> bool:
	return melusine != null and is_instance_valid(melusine)


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## À plat (un escalier, un pupitre ne comptent pas) ; 0 sans héros ou sans elle.
func _distance() -> float:
	var corps := heros()
	if corps == null or not _la():
		return 0.0
	return _a_plat(corps.global_position, melusine.global_position)


## À plat, du héros à son lutrin (« lutrin » : [x, z]) ; INF sans héros.
func _au_lutrin() -> float:
	var corps := heros()
	var lutrin: Array = reglages.get("lutrin", [70.0, -14.4])
	return _a_plat(corps.global_position, Vector3(float(lutrin[0]), 0.0, float(lutrin[1]))) if corps != null else INF


func _vivre(delta: float) -> void:
	_depuis += delta
	if carte() not in ["", "essai"]:
		return
	match temps:
		Temps.ATTEND:
			_cherche_s -= delta
			if _cherche_s <= 0.0:
				_cherche_s = 1.0
				_chercher()  # la carte a été rouverte, ou une autre Mélusine est plus près
			if not _la() and _depuis < float(reglages.get("sans_elle_s", 5.0)):
				return
			var parle_m := float(reglages.get("parle_m", 10.0))
			var pourquoi := ""
			if not _la():
				pourquoi = "pas de Mélusine sur la carte"
			elif _distance() <= parle_m:
				pourquoi = "héros à %.0f m d'elle" % _distance()
			elif _au_lutrin() <= parle_m:
				pourquoi = "héros à %.0f m de son lutrin (elle à %.0f m)" % [_au_lutrin(), _distance()]
			if pourquoi != "":
				_chercher()  # celle qui parle et s'en va : la plus proche, à cet instant
				noter("Mélusine parle : %s" % pourquoi)
				dire(reglages.get("phrases", []), float(reglages.get("entre_phrases_s", 4.5)))
				_passer(Temps.PARLE)
				return
			_guet_s -= delta
			if _guet_s <= 0.0:
				_guet_s = float(reglages.get("guet_s", 15.0))
				var corps := heros()
				noter("Mélusine attend le héros à %.0f m : elle %s, lui %s, son lutrin à %.0f m" % [parle_m,
					melusine.global_position.snappedf(0.1), corps.global_position.snappedf(0.1) if corps != null else "absent", _au_lutrin()])
		Temps.PARLE:
			if not encore_a_dire() and _depuis >= float(reglages.get("entre_phrases_s", 4.5)):
				_poser_le_livre()
				_passer(Temps.POSE)
		Temps.POSE:
			if _depuis >= float(reglages.get("pose_s", 2.0)):
				_partir()
				_passer(Temps.MARCHE)
		Temps.MARCHE:
			var duree := float(reglages.get("marche_s", 20.0))
			var part := clampf(_depuis / maxf(duree, 0.01), 0.0, 1.0)
			if _la():
				melusine.global_position = _depart.lerp(_but, part)
			if part >= 1.0:
				_disparaitre()
				_passer(Temps.PARTIE)
		Temps.PARTIE:
			if not encore_a_dire():
				noter("passage : Mélusine partie")
				finir()


func _passer(suivant: Temps) -> void:
	temps = suivant
	_depuis = 0.0


func _poser_le_livre() -> void:
	var place := melusine.global_position if _la() else (heros().global_position if heros() != null else global_position)
	livre = MeshInstance3D.new()
	livre.name = "LivreDeMelusine"
	var forme := BoxMesh.new()
	forme.size = Vector3(0.32, 0.07, 0.42)
	livre.mesh = forme
	var cuir := StandardMaterial3D.new()
	cuir.albedo_color = Color(0.22, 0.08, 0.07)
	cuir.roughness = 0.85
	livre.material_override = cuir
	add_child(livre)
	var devant := melusine.global_transform.basis.z if _la() else Vector3.FORWARD
	devant.y = 0.0
	livre.global_position = au_sol(place + devant.normalized() * 0.6, place.y) + Vector3.UP * 0.035
	livre.rotation.y = 0.4
	noter("Mélusine pose son livre par terre, %s" % livre.global_position.snappedf(0.1))
	dire(reglages.get("pose", []))


func _partir() -> void:
	if not _la():
		return
	_depart = melusine.global_position
	var vers: Array = reglages.get("vers", [48.0, -10.0])
	var direction := Vector3(float(vers[0]), _depart.y, float(vers[1])) - _depart
	direction.y = 0.0
	direction = direction.normalized() if direction.length() > 0.1 else Vector3.FORWARD
	_but = au_sol(_depart + direction * float(reglages.get("marche_m", 28.0)), _depart.y)
	if melusine.has_method("tourner_vers"):
		melusine.tourner_vers(_but)
	if melusine.has_method("courir"):
		melusine.courir(true, float(reglages.get("allure_m_s", 1.4)))
	noter("Mélusine marche seule vers la grande porte, de %s à %s" % [_depart.snappedf(0.1), _but.snappedf(0.1)])


func _disparaitre() -> void:
	if _la():
		if melusine.has_method("courir"):
			melusine.courir(false)
		melusine.visible = false
	noter("Mélusine ne se voit plus")
	dire(reglages.get("partie", []))


# Le livre reste par terre quand la scène s'en va.
func _avant_de_partir() -> void:
	if livre != null and is_instance_valid(livre) and get_parent() != null:
		var ou := livre.global_transform
		remove_child(livre)
		get_parent().add_child(livre)
		livre.global_transform = ou
		noter("le livre de Mélusine reste là, %s" % livre.global_position.snappedf(0.1))
