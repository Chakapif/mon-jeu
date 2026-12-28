extends Node
## =============================================================================
## arme_neant.gd — L'ombre des armes du Néant : elle refait chaque coup après nous
## =============================================================================
## Posé par combat_final.gd et toujours là, combat ou pas. Tant qu'un joueur tient une
## des six armes, chacun de ses coups revient 2,5 s plus tard à la moitié des dégâts,
## et l'on voit son ombre frapper d'où il était. L'ombre n'en laisse pas d'autre.

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Projectile := preload("res://scripts/projectile.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const OMBRE := Color(0.08, 0.0, 0.16, 0.8)

var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")["recompense"]
var _suivis := {}  # joueur -> vrai


func _physics_process(_delta: float) -> void:
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if not _suivis.has(joueur):
			_suivis[joueur] = true
			joueur.tree_exited.connect(func() -> void: _suivis.erase(joueur))
			OutilsJoueur.combat(joueur).coup_porte.connect(_sur_coup.bind(joueur))


## Vrai si l'arme en main est une arme du Néant.
func tenue() -> bool:
	var cle: String = get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	return cle.get_slice(":", 0) in _reglages["armes"]


func _sur_coup(cible: Node3D, degats: int, joueur: Node3D) -> void:
	if not tenue() or not is_instance_valid(cible):
		return
	var ombre := _silhouette(joueur)
	await get_tree().create_timer(float(_reglages["ombre_delai_s"]), false, true).timeout
	if is_instance_valid(ombre):
		_montrer(ombre)
	if is_instance_valid(cible) and cible.is_inside_tree() and cible.est_vivant():
		get_node("/root/Debug").annoncer_coup("ombre_neant")
		var de_l_ombre := maxi(roundi(degats * float(_reglages["ombre_part"])), 1)
		CoupDonne.porter(cible, de_l_ombre, false)
		var ecart := joueur.global_position.distance_to(cible.global_position) if is_instance_valid(joueur) else 0.0
		Projectile.journaliser(get_tree(), "ombre_neant", cible, [[cible, de_l_ombre, ecart]])


# Le chevalier tel qu'il est à cet instant, en noir ; cachée jusqu'à son tour.
func _silhouette(joueur: Node3D) -> Node3D:
	if DisplayServer.get_name() == "headless":
		return null
	var copie := joueur.knight.duplicate(0) as Node3D
	copie.visible = false
	var noir := StandardMaterial3D.new()
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	noir.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	noir.albedo_color = OMBRE
	for maille: MeshInstance3D in copie.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = noir
	joueur.get_parent().add_child(copie)
	copie.global_transform = joueur.knight.global_transform
	return copie


func _montrer(ombre: Node3D) -> void:
	ombre.visible = true
	var duree := float(_reglages["ombre_visible_s"])
	var elan := ombre.create_tween()
	elan.tween_property(ombre, "global_position",
		ombre.global_position + ombre.global_basis.z.normalized() * 0.8, duree)
	elan.tween_callback(ombre.queue_free)
