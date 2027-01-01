extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## os_des_morts.gd — Quête 2 : ramasser les os d'un des morts tombés devant la porte
## =============================================================================
## Un mort ne se dépèce pas : ses os sont dans son butin (equarrisseur.gd), et l'étape est faite
## quand le héros les ramasse en le fouillant. Les morts de la vague s'en vont au bout de cinq
## minutes, ou avec la carte : s'il n'en reste aucun qui ait ses os à moins de « corps_m » de la
## porte, un autre y est. Aucun combat : il est déjà mort, et l'histoire ne le compte pas.
## Des os déjà dans le sac (ramassés pendant la nuit, ou une partie d'avant, du temps où l'on
## dépeçait les morts) : l'étape est faite aussi, une fois ses phrases dites.

const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const SANS_CORPS_S := 3.0
## La ligne qui finit l'étape quand le héros a déjà des os (« trace » de la fiche).
const DEJA_DES_OS := "passage : des os déjà dans le sac"

var _sans := 0.0
var _dit := false  # la ligne ci-dessus, une seule fois
var _equarrisseur: Node  # cherché une fois par carte


func _suivre() -> void:
	if not is_instance_valid(_equarrisseur):
		_equarrisseur = get_tree().current_scene.find_child("Equarrisseur", true, false)
		if _equarrisseur == null:
			return  # la carte se pose
	if not _dit and _a_des_os(_equarrisseur):
		_dit = true
		noter(DEJA_DES_OS)
		return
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


# Un os, un crâne ou de la moelle dans le sac : ce que les morts laissent (« os_des_morts »).
func _a_des_os(equarrisseur: Node) -> bool:
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	return equarrisseur.reglages["os_des_morts"].keys().any(func(id: String) -> bool: return sac.compter(id) > 0)


# Les morts devant la porte dont les os sont encore à ramasser.
func _corps(equarrisseur: Node) -> Array:
	var porte := vecteur(etape["lieu"])
	return get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and e.has_method("est_vivant") and not e.est_vivant() and equarrisseur.os_a_prendre(e) \
			and e.get("donnees") is Dictionary and e.donnees.get("famille", "") == "squelette" \
			and Vector2(e.global_position.x - porte.x, e.global_position.z - porte.z).length() <= float(_regle.get("corps_m", 60.0)))


func _en_poser_un() -> void:
	var place: Array = _regle["corps_ou"]
	var mort := Apparition.creer(str(_regle.get("corps", "squelette_guerrier")))
	mort.set_meta("rejoue_par_le_bouton", true)  # ecoute_du_jeu.gd : sa mort ne compte pour rien
	mort.set_meta("poste_bulle", true)            # il ne revient pas
	# Là où l'on marche : ni un toit, ni le haut d'une tour.
	var ou: Vector3 = Navigation.pour(self).point_praticable(Vector3(place[0], 0.0, place[1]))
	mort.position = ou + Vector3.UP * 0.1
	get_tree().current_scene.add_child(mort)
	mort.reapparition = 0.0
	mort.personnage.definir_pv(0)
	if mort.est_vivant():
		mort._mourir()
	noter("étape %s : plus aucun mort devant la porte, un autre y est, en %s" % [id_etape, ou.snappedf(0.1)])
