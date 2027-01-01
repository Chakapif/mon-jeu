extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## os_des_morts.gd — Quête 2 : dépecer un des morts tombés devant la porte
## =============================================================================
## Le métier est celui du jeu (equarrisseur.gd). Les morts de la vague s'en vont au bout de cinq
## minutes, ou avec la carte : s'il n'en reste aucun à moins de « corps_m » de la porte, un autre y est.
## Aucun combat : il est déjà mort, et l'histoire ne le compte pas.

const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const DEPECE := &"depece"
const SANS_CORPS_S := 3.0

var _sans := 0.0
var _equarrisseur: Node  # cherché une fois par carte


func _suivre() -> void:
	if not is_instance_valid(_equarrisseur):
		_equarrisseur = get_tree().current_scene.find_child("Equarrisseur", true, false)
		if _equarrisseur == null:
			return  # la carte se pose
	var corps := _corps(_equarrisseur)
	if corps.is_empty():
		_sans += VEILLE_S
		if _sans >= SANS_CORPS_S and sur_place():
			_sans = 0.0
			_en_poser_un()
		return
	_sans = 0.0
	corps.sort_custom(func(a: Node3D, b: Node3D) -> bool: return distance_a(a.global_position) < distance_a(b.global_position))
	montrer(corps[0].global_position)


func _corps(equarrisseur: Node) -> Array:
	var porte := vecteur(etape["lieu"])
	return get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and e.has_method("est_vivant") and not e.est_vivant() and not e.has_meta(DEPECE) \
			and e.get("donnees") is Dictionary and equarrisseur.se_voit(e) \
			and e.donnees.get("famille", "") == "squelette" \
			and Vector2(e.global_position.x - porte.x, e.global_position.z - porte.z).length() <= float(_regle.get("corps_m", 60.0)))


func _en_poser_un() -> void:
	var place: Array = _regle["corps_ou"]
	var mort := Apparition.creer(str(_regle.get("corps", "squelette_guerrier")))
	mort.set_meta("rejoue_par_le_bouton", true)  # ecoute_du_jeu.gd : sa mort ne compte pour rien
	mort.set_meta("poste_bulle", true)            # il ne revient pas
	# Là où l'on marche : ni un toit, ni le haut d'une tour.
	var ou: Vector3 = Navigation.pour(self).point_praticable(Vector3(place[0], 0.0, place[1]))
	mort.position = ou + Vector3.UP * 0.1
	mort.add_to_group(&"de_l_histoire")
	get_tree().current_scene.add_child(mort)
	mort.reapparition = 0.0
	mort.sans_recompense = true
	mort.personnage.definir_pv(0)
	if mort.est_vivant():
		mort._mourir()
	noter("étape %s : plus aucun mort devant la porte, un autre y est, en %s" % [id_etape, ou.snappedf(0.1)])
