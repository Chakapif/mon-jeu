extends Node
## =============================================================================
## degats_de_chute.gd — Tomber de haut blesse le héros, et les ennemis si on veut
## =============================================================================
## Comptés du point le plus haut de la chute jusqu'au sol, sans armure. La règle est
## dans data/reglages.json, et chaque carte peut avoir la sienne :
##   chute_degats_par_m         points de vie par mètre ;
##   chute_pv_part_par_m        part de la vie maximale par mètre (0,08 : 8 %) ;
##   chute_sans_danger_m        rien en dessous (un saut normal monte à 1,56 m) ;
##   chute_sans_danger_comptee  au-delà, 1 : toute la chute compte ; 0 : seulement
##                              ce qui dépasse.
## Un objet porté peut en retirer une part : « chute_moins_pct » (data/objets.json).
##
## Le vol ne blesse JAMAIS (règle de l'utilisateur) : du décollage au sol, quelles
## que soient la vitesse et la façon de se poser. Le départ d'un tremplin ou d'un
## canon est déjà un vol. Si le vol s'arrête tout seul (mur, eau), la chute qui
## suit en fait partie ; si le joueur ferme sa voile en l'air, on compte de là. La
## longue-vue de MJ (vol_mj.gd) est aussi un vol, jusqu'au sol même rangée en l'air.
##
## Ne blessent pas non plus : tomber dans l'eau, descendre une pente ou un escalier
## en courant (jamais de vide sous les pieds), être déplacé d'un coup, ou porté : un
## courant d'air ou l'Esprit du vent coupent la physique du héros, on compte de là où
## ils le lâchent.
##
## Un geste qui rattrape une chute (double saut, charge) fait repartir le compte :
##   get_tree().call_group("degats_de_chute", "se_rattraper", joueur)
##
## Les ennemis : « chute_ennemis » (data/reglages.json, une valeur par carte) est la
## part de cette règle qui leur est appliquée. 0, partout par défaut : ils tombent
## sans mal. 1 : comme le héros. Tué ainsi, un ennemi compte comme tué par le joueur
## et laisse son butin là où il s'écrase. Jamais un boss.
##
## La vie passe par Personnage.modifier_pv() : bruit, geste et /immortel suivent.
## Système « degats_de_chute » (data/systemes.json). Posé par main.gd.

const Coulisses := preload("res://scripts/coulisses.gd")
const Ennemi := preload("res://scripts/ennemi.gd")
const VolMJ := preload("res://scripts/vol_mj.gd")

## En une image, personne ne tombe d'autant (m) : il a été déplacé.
const SAUT_DE_POSITION := 3.0
## Moins de vide que ça sous les pieds (m) : il descend une pente, il ne tombe pas.
const VIDE := 2.0


## Où en est la chute d'un corps.
class Suivi:
	var haut := 0.0      # le point le plus haut depuis le dernier appui
	var avant := Vector3.ZERO
	var vide := false    # il y a eu du vide sous lui (VIDE)
	var en_vol := false  # vol, ou chute qui le finit


var _suivis := {}  # héros -> Suivi


func _ready() -> void:
	add_to_group("degats_de_chute")


## Le compte repart de l'endroit où est [param joueur]. Rien à faire pour une
## téléportation : un déplacement d'un coup recommence déjà le compte.
func se_rattraper(joueur: CharacterBody3D) -> void:
	if _suivis.has(joueur) and not _suivis[joueur].en_vol:
		_recommencer(_suivis[joueur], joueur.global_position)


## Points de vie perdus en tombant de [param hauteur] mètres. [param moins] : part
## retirée par l'équipement (0 à 1).
static func degats(hauteur: float, pv_max: int, moins := 0.0) -> int:
	var sans_danger := Catalogue.reglage("chute_sans_danger_m")
	if hauteur <= sans_danger:
		return 0
	var metres := hauteur if Catalogue.reglage("chute_sans_danger_comptee") > 0.0 else hauteur - sans_danger
	var par_metre := Catalogue.reglage("chute_degats_par_m") + Catalogue.reglage("chute_pv_part_par_m") * pv_max
	return roundi(metres * par_metre * (1.0 - moins))


func _physics_process(_delta: float) -> void:
	for joueur: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		if not _suivis.has(joueur):
			_suivis[joueur] = Suivi.new()
			joueur.get_node("VolPlane").vol_change.connect(_sur_vol.bind(joueur))
		_suivre(joueur, _suivis[joueur])
	if Catalogue.reglage("chute_ennemis") > 0.0:
		_suivre_les_ennemis()


func _suivre(joueur: CharacterBody3D, suivi: Suivi) -> void:
	var vol: Node3D = joueur.get_node("VolPlane")
	if vol.actif() or VolMJ.en_vol(joueur):
		_recommencer(suivi, joueur.global_position)
		suivi.avant = joueur.global_position
		suivi.en_vol = true
		return
	if not joueur.is_physics_processing():  # porté
		_recommencer(suivi, joueur.global_position)
	var hauteur := _compter(joueur, suivi, vol._dans_l_eau())
	if hauteur > 0.0:
		_blesser(joueur, hauteur)


# La hauteur tombée, à l'image où il touche le sol ; 0 sinon.
func _compter(corps: CharacterBody3D, suivi: Suivi, dans_l_eau: bool) -> float:
	var ici := corps.global_position
	if suivi.avant.distance_to(ici) > SAUT_DE_POSITION or dans_l_eau:
		_recommencer(suivi, ici)
	suivi.avant = ici
	if dans_l_eau:
		return 0.0
	if corps.is_on_floor():
		var hauteur := suivi.haut - ici.y if suivi.vide and not suivi.en_vol else 0.0
		_recommencer(suivi, ici)
		return hauteur
	suivi.haut = maxf(suivi.haut, ici.y)
	suivi.vide = suivi.vide or _vide_sous(corps)
	return 0.0


# Leur suivi est gardé sur eux : il disparaît avec eux.
func _suivre_les_ennemis() -> void:
	var joueur := get_tree().get_first_node_in_group("joueur")
	var eau: float = joueur.get_node("VolPlane")._niveau_de_l_eau() if joueur != null else -INF
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if not ennemi is Ennemi or ennemi.is_in_group("boss") or not ennemi.est_vivant() or Coulisses.y_est(ennemi):
			continue
		if not ennemi.has_meta("chute"):
			ennemi.set_meta("chute", Suivi.new())
		var hauteur := _compter(ennemi, ennemi.get_meta("chute"), ennemi.global_position.y <= eau)
		if hauteur > 0.0:
			_blesser_l_ennemi(ennemi, hauteur)


func _recommencer(suivi: Suivi, ici: Vector3) -> void:
	suivi.haut = ici.y
	suivi.vide = false
	suivi.en_vol = false


# Fermée par le joueur (la touche de saut), la voile ne protège plus.
func _sur_vol(en_vol: bool, joueur: CharacterBody3D) -> void:
	if not en_vol and Input.is_action_just_pressed("sauter"):
		_recommencer(_suivis[joueur], joueur.global_position)


func _vide_sous(corps: CharacterBody3D) -> bool:
	var pieds := corps.global_position + Vector3.UP * 0.1
	var requete := PhysicsRayQueryParameters3D.create(pieds,
		pieds + Vector3.DOWN * (minf(VIDE, Catalogue.reglage("chute_sans_danger_m")) + 0.1),
		corps.collision_mask, [corps.get_rid()])
	return corps.get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


func _blesser(joueur: CharacterBody3D, hauteur: float) -> void:
	var stats: StatsVitales = joueur.get_node("StatsVitales")
	var personnage: Personnage = get_node("/root/Joueur").personnage
	var perte := degats(hauteur, personnage.obtenir_pv_max(), personnage.reduction_chute())
	if stats.est_mort() or perte <= 0:
		return
	var debug := get_node("/root/Debug")
	# Le journal de combat (PR 325) : d'où vient cette perte.
	if debug.has_method("annoncer_attaque"):
		debug.annoncer_attaque("chute", "chute")
	var avant := stats.pv_courants
	stats.blesser(perte)
	debug.noter("chute", "chute de %d m, %d points de vie, reste %d" % [
		roundi(hauteur), avant - stats.pv_courants, stats.pv_courants])


func _blesser_l_ennemi(ennemi: CharacterBody3D, hauteur: float) -> void:
	var perte := roundi(degats(hauteur, ennemi.personnage.obtenir_pv_max()) * Catalogue.reglage("chute_ennemis"))
	if perte <= 0:
		return
	var debug := get_node("/root/Debug")
	debug.annoncer_coup("chute")  # le journal de combat : tué par le joueur, d'une chute
	var avant: int = ennemi.personnage.obtenir_pv()
	ennemi.subir_degats(perte)
	var reste: int = ennemi.personnage.obtenir_pv()
	debug.noter("chute", "chute d'un ennemi : %s de %d m, %d points de vie, reste %d" % [
		debug.id_et_lieu(ennemi), roundi(hauteur), avant - reste, reste])
