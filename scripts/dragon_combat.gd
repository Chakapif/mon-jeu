extends Node
## =============================================================================
## dragon_combat.gd — Combattre le dragon volant
## =============================================================================
## Enfant "Combat" de scenes/dragon_volant.tscn ; valeurs dans
## bdd/data/dragon_combat.json.
##
## Il se frappe pendant le vol de combat du joueur (il vient alors tourner à sa
## hauteur) et pendant ses piqués. Sa vie reste entamée d'une fois sur l'autre.
## Paliers : au sol, on ne descend pas sa vie sous 2/3 avant le premier vol, ni
## sous 1/3 ensuite ; le dernier tiers se fait en vol.
##
## Système "dragon_toujours_ciblable" : il se cible tout le temps et les sorts à
## portée le blessent même haut dans le ciel, avec les mêmes paliers hors vol de
## combat. Personne ne le blesse pendant la scène du sorcier.

const Cible := preload("res://scripts/dragon_cible.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Butin := preload("res://scripts/butin.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
## Le dragon vient de mourir (il tombe). Il reviendra : voir revenu.
signal dragon_tue
signal revenu

const CHEMIN_REGLAGES := "res://scripts/bdd/data/dragon_combat.json"
const MESSAGE_AU_SOL := "Il faut l'attaquer en vol"

enum Situation { VIVANT, CHUTE, CADAVRE, DISPARU }

var reglages: Dictionary
var situation := Situation.VIVANT
var cible: CharacterBody3D
var tirage := RandomNumberGenerator.new()

var _dragon: Path3D
var _attaques: Node
var _joueur: CharacterBody3D
var _barre: CanvasLayer
var _ancre := Node3D.new()
var _angle := 0.0
var _poids := 0.0
var _pose := Transform3D.IDENTITY
var _sans_coup := 0.0
var _pv_vus := 0
var _temps := 0.0          ## depuis la mort
var _vols := 0             ## vols de combat terminés
var _volait := false
var _depart_chute := Transform3D.IDENTITY
## Tenu par un évènement : ni soin, ni retour après sa mort.
var sans_soin := false
var _sol_chute := Vector3.ZERO


func _ready() -> void:
	add_to_group("dragon_combat")
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	tirage.randomize()
	_dragon = get_parent() as Path3D
	_attaques = _dragon.get_node("Attaques")
	set_physics_process(false)
	await get_tree().process_frame
	_joueur = get_tree().get_first_node_in_group(_dragon.GROUPE_JOUEUR) as CharacterBody3D
	if _joueur == null:
		return
	_ancre.top_level = true
	add_child(_ancre)
	_barre = BarreBoss.new()
	add_child(_barre)
	_creer_la_cible()
	set_physics_process(true)


func _creer_la_cible() -> void:
	cible = Cible.new(reglages)
	cible.toujours_ciblable = Catalogue.systeme_actif("dragon_toujours_ciblable")
	cible.mort.connect(_mourir)
	cible.coup_dans_le_vide.connect(_dire_qu_il_faut_voler)
	add_child(cible)
	cible.add_collision_exception_with(_joueur)
	_joueur.add_collision_exception_with(cible)
	_pv_vus = cible.personnage.obtenir_pv()
	_barre.definir(cible.personnage.obtenir_nom(), _pv_vus)
	_suivre_le_corps()


func _vol() -> Node:
	return get_tree().get_first_node_in_group("vol_plane")


## Le joueur est en l'air après le tremplin de combat : vol, puis descente,
## jusqu'à ce qu'il touche le sol.
func en_vol_de_combat() -> bool:
	var vol := _vol()
	if vol == null:
		return false
	if vol.has_method("attaques_permises"):
		return vol.attaques_permises()
	return vol.has_method("en_vol_de_combat") and vol.en_vol_de_combat()


func _physics_process(delta: float) -> void:
	match situation:
		Situation.VIVANT:
			_combattre(delta)
		Situation.CHUTE:
			_chuter(delta)
		Situation.CADAVRE, Situation.DISPARU:
			_attendre(delta)


func _combattre(delta: float) -> void:
	var en_vol := en_vol_de_combat()
	cible.au_sol = _attaques.est_au_sol()
	if cible.toujours_ciblable:
		cible.touchable = not _scene_en_cours() and not Coulisses.y_est(_dragon)
	else:
		cible.touchable = en_vol or _attaques.est_au_sol()
	if _volait and not en_vol:
		_vols += 1
	_volait = en_vol
	var paliers: Array = reglages["paliers_au_sol"]
	cible.plancher = 0 if en_vol else int(ceil(cible.personnage.obtenir_pv_max()
			* float(paliers[mini(_vols, paliers.size() - 1)])))
	_venir_a_sa_hauteur(en_vol, delta)
	_suivre_le_corps()
	var pv: int = cible.personnage.obtenir_pv()
	if pv < _pv_vus:
		_sans_coup = 0.0
		_attaques.dragon_touche.emit(_pv_vus - pv, pv, cible.personnage.obtenir_pv_max())
	_pv_vus = pv
	var pv_max: int = cible.personnage.obtenir_pv_max()
	_sans_coup += delta
	if not sans_soin and pv < pv_max and _sans_coup >= reglages["soin_apres_s"]:
		cible.personnage.definir_pv(pv_max)
		_vols = 0
		_pv_vus = pv_max
		pv = pv_max
	_barre.actualiser(pv)
	var ciblage := _joueur.get_node_or_null("Ciblage")
	_barre.visible = cible.touchable if not cible.toujours_ciblable else en_vol \
			or _attaques.est_au_sol() or ciblage != null and ciblage.cible_actuelle() == cible


## Ce qu'il faut garder d'une partie à l'autre : [vie, vols de combat finis].
## Vide tant qu'il n'est pas là ou qu'il est mort.
func vie_gardee() -> Array:
	if situation != Situation.VIVANT or not is_instance_valid(cible):
		return []
	return [cible.personnage.obtenir_pv(), _vols]


## Lui rend la vie gardée ; [param pv] négatif : toute sa vie.
func reprendre_vie(pv := -1, vols := 0) -> void:
	if situation != Situation.VIVANT or not is_instance_valid(cible):
		return
	var pv_max: int = cible.personnage.obtenir_pv_max()
	_pv_vus = pv_max if pv < 0 else clampi(pv, 1, pv_max)
	cible.personnage.definir_pv(_pv_vus)
	_vols = vols
	_sans_coup = 0.0
	_barre.actualiser(_pv_vus)


# Pendant le vol de combat, il quitte son cercle pour tourner autour du joueur.
func _venir_a_sa_hauteur(en_vol: bool, delta: float) -> void:
	var fiche: Dictionary = reglages["vol"]
	if not en_vol and _poids <= 0.0:
		return
	var rayon: float = fiche["rayon_cercle_m"]
	if _poids <= 0.0:
		# Il arrive par le côté où il se trouve déjà.
		var ecart: Vector3 = _dragon.corps().global_position - _joueur.global_position
		_angle = atan2(ecart.z, ecart.x)
	_poids = move_toward(_poids, 1.0 if en_vol else 0.0, delta / float(fiche["rejoint_en_s"]))
	_angle += TAU * delta / float(fiche["duree_tour_s"])
	var avant := Vector3(-sin(_angle), 0.0, cos(_angle))
	_pose = Transform3D(Basis.looking_at(avant, Vector3.UP, true), _joueur.global_position
			+ Vector3(cos(_angle), 0.0, sin(_angle)) * rayon)
	_dragon.imposer(_pose, smoothstep(0.0, 1.0, _poids))


# L'origine de la cible est 1 m sous le corps ; quand il est descendu, elle est
# au sol, là où l'épée et les tirs la cherchent.
func _suivre_le_corps() -> void:
	var corps: Vector3 = _dragon.corps().global_position
	var sol: Vector3 = _attaques._sol(corps)
	var y: float = corps.y - 1.0
	if corps.y - sol.y < float(_dragon.hauteur_posee()) + 3.0:
		y = sol.y
	cible.global_position = Vector3(corps.x, y, corps.z)


func _scene_en_cours() -> bool:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	return evenement != null and evenement.scene_en_cours()


func _dire_qu_il_faut_voler() -> void:
	if cible.toujours_ciblable:
		if not cible.touchable:
			return
		# Au palier : le coup porte et s'entend, sans baisser la vie.
		_attaques._jouer_son("impact", cible.global_position)
	var ciblage := _joueur.get_node_or_null("Ciblage")
	if ciblage != null:
		ciblage.message(MESSAGE_AU_SOL)


# --- Mort ---------------------------------------------------------------------

func _mourir() -> void:
	situation = Situation.CHUTE
	_temps = 0.0
	_poids = 0.0
	_barre.visible = false
	_attaques.arreter()   # tout le feu s'éteint
	_attaques._journal("mort du dragon volant en %s" % _attaques._lieu(_dragon.corps().global_position))
	dragon_tue.emit()
	_attaques.dragon_mort.emit()
	_depart_chute = _dragon.corps().global_transform
	_sol_chute = _point_de_chute(_depart_chute.origin)


## Un endroit accessible à pied sous le dragon, jamais au fond du lac.
func _point_de_chute(depuis: Vector3) -> Vector3:
	var point: Vector3 = _attaques._sol(depuis)
	if _attaques._passe_par_le_lac(point, point):
		point = _attaques._sol(_attaques._bord_du_lac(point) + Vector3.UP * 30.0)
	var navigation := Navigation.pour(self)
	var chemin: PackedVector3Array = navigation.chemin(_attaques._sol(_joueur.global_position), point)
	return _attaques._sol(chemin[-1] + Vector3.UP) if not chemin.is_empty() else point


func _chuter(delta: float) -> void:
	_temps += delta
	var part := minf(_temps / float(reglages["chute_s"]), 1.0)
	var bas: Vector3 = _sol_chute + Vector3.UP * _dragon.hauteur_posee() * 0.6
	var ou := _depart_chute.origin.lerp(bas, part * part)
	ou += Vector3(sin(part * TAU * 2.0), 0.0, 1.0 - cos(part * TAU * 2.0)) * 5.0 * (1.0 - part)
	var basis := Basis(Vector3.UP, part * TAU * 3.0) * Basis(Vector3.RIGHT, 0.7 * (1.0 - part)) \
			* _depart_chute.basis.orthonormalized()
	_dragon.imposer(Transform3D(basis, ou), 1.0)
	_suivre_le_corps()
	if part >= 1.0:
		_s_ecraser()


func _s_ecraser() -> void:
	situation = Situation.CADAVRE
	_temps = 0.0
	_dragon.set_process(false)
	_lecteur().pause()
	_ancre.global_position = _sol_chute
	Effets.poussiere_ronde(_ancre, 2.0, 14.0, 6.0)
	_attaques._jouer_son("dragon_impact", _sol_chute)
	cible.global_position = _sol_chute
	var gains: Dictionary = reglages["butin"]
	cible.laisser(Butin.tirer(gains["objets"], tirage, gains["raretes"].duplicate()))
	var argent: Array = gains["argent"]
	var montant := tirage.randi_range(int(argent[0]), int(argent[1]))
	get_node("/root/Joueur").inventaire.gagner_pieces(montant)
	var messages := get_tree().root.find_child("ButinJoueur", true, false)
	if messages != null:
		messages.message("%s est vaincu ! + %s" % [cible.personnage.obtenir_nom(),
				Butin.texte_monnaie(montant)], Color(1.0, 0.85, 0.3))
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	if sauvegarde != null:
		sauvegarde.demander_sauvegarde()


func _attendre(delta: float) -> void:
	_temps += delta
	if situation == Situation.CADAVRE and _temps >= reglages["duree_cadavre_s"]:
		situation = Situation.DISPARU
		_dragon.visible = false
		cible.queue_free()
		cible = null
	if _temps >= reglages["retour_apres_s"] and not sans_soin:
		_revenir()


func _revenir() -> void:
	if is_instance_valid(cible):
		cible.queue_free()
		# Hors des groupes tout de suite : la nouvelle prend sa place.
		cible.remove_from_group("dragons_volants")
		cible.remove_from_group("ennemis")
	situation = Situation.VIVANT
	_sans_coup = 0.0
	_vols = 0
	_volait = false
	_dragon.visible = true
	_dragon.imposer(_pose, 0.0)
	_dragon.set_process(true)
	_lecteur().play()
	_creer_la_cible()
	_attaques.reprendre()
	revenu.emit()


func _lecteur() -> AnimationPlayer:
	return _dragon.find_children("*", "AnimationPlayer", true, false)[0]
