extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## melusine_part.gd — Quête 14 : le ciel s'ouvre, Mélusine relit la pierre et s'en va
## =============================================================================
## Étape « ciel » de 14_vorndrak.json. Le héros revient près d'elle : elle dit ce qu'elle a
## mal lu, sans qu'on la clique. Puis elle pose son livre par terre et marche seule vers le
## portail noir, sans se retourner, jusqu'à ne plus se voir. Le livre reste là où elle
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


func _init() -> void:
	nom_scene = "melusine"


func _debuter() -> void:
	_chercher()
	noter("Mélusine %s" % ("attend près de son lutrin, %s" % melusine.global_position.snappedf(0.1) if melusine != null else "n'est pas sur la carte : ses phrases seront dites"))


func _chercher() -> void:
	melusine = null
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == MELUSINE and pnj is Node3D:
			melusine = pnj


func _la() -> bool:
	return melusine != null and is_instance_valid(melusine)


func _distance() -> float:
	var corps := heros()
	if corps == null or not _la():
		return 0.0
	return corps.global_position.distance_to(melusine.global_position)


func _vivre(delta: float) -> void:
	_depuis += delta
	if carte() not in ["", "essai"]:
		return
	match temps:
		Temps.ATTEND:
			if not _la():
				_chercher()  # la carte a été rouverte
			if not _la() and _depuis < float(reglages.get("sans_elle_s", 5.0)):
				return
			if not _la() or _distance() <= float(reglages.get("parle_m", 8.0)):
				noter("Mélusine parle, héros à %.0f m" % _distance())
				dire(reglages.get("phrases", []), float(reglages.get("entre_phrases_s", 4.5)))
				_passer(Temps.PARLE)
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
	var vers: Array = reglages.get("vers", [-8.0, 118.0])
	var direction := Vector3(float(vers[0]), _depart.y, float(vers[1])) - _depart
	direction.y = 0.0
	direction = direction.normalized() if direction.length() > 0.1 else Vector3.FORWARD
	_but = au_sol(_depart + direction * float(reglages.get("marche_m", 28.0)), _depart.y)
	if melusine.has_method("tourner_vers"):
		melusine.tourner_vers(_but)
	if melusine.has_method("courir"):
		melusine.courir(true, float(reglages.get("allure_m_s", 1.4)))
	noter("Mélusine marche seule vers le portail noir, de %s à %s" % [_depart.snappedf(0.1), _but.snappedf(0.1)])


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
