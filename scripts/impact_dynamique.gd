extends Node
## =============================================================================
## impact_dynamique.gd — Chaque coup du héros se sent (affichage seulement)
## =============================================================================
## Posé par impact_joueur.gd (système « combats_dynamiques »), qui lui passe chaque
## ennemi touché : arrêt sur image, secousse, ennemi qui bascule dans le sens du
## coup. Léger pour un coup simple, fort pour un gros. Rien pendant un combat de
## boss, ni sur ce que rien n'ébranle : impact_joueur.gd garde alors son affichage.

const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const Arret := preload("res://scripts/arret_sur_coup.gd")
const CoupsGroupes := preload("res://scripts/coups_groupes.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const A_LA_MAIN := 6.0         # mètres : le héros se fige aussi, son arme est dedans
const ENTRE_DEUX_LIGNES := 10000  # ms, dans le fichier de partie

var secousse: Node

var _impact: Node              # impact_joueur.gd
var _joueur: CharacterBody3D
var _sorts := {}               # ennemi touché à cette image -> le sort
var _image := -1
var _prochaine_ligne := 0
var _pv := 0


func _ready() -> void:
	_impact = get_parent()
	_joueur = _impact.get_parent()
	secousse = SecousseCamera.new()
	secousse.name = "Secousse"
	add_child(secousse)
	var joueur := get_node("/root/Joueur")
	joueur.coup_donne.connect(_retenir_le_sort)
	_pv = joueur.personnage.obtenir_pv()
	joueur.personnage.pv_change.connect(_sur_pv)


func _retenir_le_sort(cible: Node3D, sort: String, _voulu: int, pris: int, _evite: String, _critique: bool) -> void:
	if _image != Engine.get_physics_frames():
		_image = Engine.get_physics_frames()
		_sorts.clear()
	if cible.get("encaisse_debout") == true:  # une balle dans une rafale : ni arrêt, ni secousse
		return
	_sorts[cible] = sort
	if pris > 0 and not CombatsDynamiques.combat_de_boss(get_tree()):
		Arret.retenir(cible)


## Montre le coup que [param ennemi] vient de recevoir. Faux : pas ici.
func montrer(ennemi: Node3D) -> bool:
	var sort: String = _sorts.get(ennemi, "") if Engine.get_physics_frames() - _image <= 1 else ""
	if sort == "" or not "gestes" in ennemi or not ennemi.repoussable() \
			or CombatsDynamiques.combat_de_boss(get_tree()):
		return false
	var reglages := CombatsDynamiques.reglages()
	var fort: bool = sort in reglages["forts"]
	var genre := "fort" if fort else "leger"
	var vers := ennemi.global_position - _joueur.global_position
	vers.y = 0.0
	var arret: float = reglages["arret"][genre + "_s"]
	Arret.figer(ennemi, arret)
	if vers.length() < A_LA_MAIN and CombatsDynamiques.en_melee(self, sort):
		_figer_le_heros(arret)
	_secouer(float(reglages["secousse"][genre + "_m"]) * _de_loin(vers.length()))
	_basculer(ennemi, vers.normalized(), genre, arret)
	_impact.eclater(ennemi, vers.normalized(), fort)
	_noter(sort, genre, arret)
	return true


# La pose seule : ses touches, sa course et son esquive ne s'arrêtent pas.
func _figer_le_heros(secondes: float) -> void:
	var arbre := _joueur.get_node_or_null("ArbreAnimation")
	if arbre != null and arbre.active:
		arbre.gel = maxf(arbre.gel, secondes)


func _de_loin(distance: float) -> float:
	return clampf(1.0 - distance / maxf(float(CombatsDynamiques.reglages()["secousse"]["portee_m"]), 0.1), 0.0, 1.0)


# Une zone annoncée au sol doit rester lisible : on ne secoue pas.
func _secouer(metres: float) -> void:
	if metres > 0.0 and not _impact._attaque_annoncee():
		SecousseCamera.secouer(get_tree(), metres)


## Une balle : le corps touché bascule un peu, sans arrêt sur image ni secousse, qui
## deviendraient continus dans une rafale.
func fremir(ennemi: Node3D, sens: Vector3) -> void:
	if "gestes" in ennemi and ennemi.repoussable():
		_basculer(ennemi, Vector3(sens.x, 0.0, sens.z).normalized(), "leger", 0.0)


# Le modèle seul bascule, le corps ne bouge pas. Projeté ou étourdi, il a déjà son
# inclinaison (signes_controles.gd).
func _basculer(ennemi: Node3D, sens: Vector3, genre: String, arret: float) -> void:
	var corps: Node3D = ennemi.modele_racine
	if corps.has_meta("bascule") and is_instance_valid(corps.get_meta("bascule")):
		corps.get_meta("bascule").kill()
	var fiche: Dictionary = CombatsDynamiques.reglages()["reaction"]
	var angle := deg_to_rad(float(fiche[genre + "_degres"]))
	var controles := ennemi.get_node_or_null("Controles")
	if angle <= 0.0 or sens == Vector3.ZERO or not ennemi.est_vivant() or controles != null and controles.tient():
		return
	var ici := sens.rotated(Vector3.UP, -corps.global_rotation.y)
	var geste := corps.create_tween()
	corps.set_meta("bascule", geste)
	geste.tween_property(corps, "rotation:x", angle * ici.z, 0.03)
	geste.parallel().tween_property(corps, "rotation:z", -angle * ici.x, 0.03)
	geste.tween_interval(arret)
	geste.tween_property(corps, "rotation:x", 0.0, float(fiche["duree_s"])).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	geste.parallel().tween_property(corps, "rotation:z", 0.0, float(fiche["duree_s"])).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


# Le héros encaisse : l'écran bouge un peu, même loin de tout regard.
func _sur_pv(pv: int, _pv_max: int) -> void:
	var touche: bool = pv < _pv and pv > 0 and not get_node("/root/Joueur").personnage.change_d_equipement
	_pv = pv
	if touche and not CombatsDynamiques.combat_de_boss(get_tree()) and CoupsGroupes.laisse("secousse"):
		_secouer(CombatsDynamiques.reglages()["secousse"]["heros_touche_m"])


# Dans le fichier de partie, une ligne toutes les 10 s au plus :
#   [combat] impact : coup_puissant fort, arrêt 0.09 s, secousse x1.0
func _noter(sort: String, genre: String, arret: float) -> void:
	if Time.get_ticks_msec() < _prochaine_ligne:
		return
	_prochaine_ligne = Time.get_ticks_msec() + ENTRE_DEUX_LIGNES
	get_node("/root/Debug").noter("combat", "impact : %s %s, arrêt %.2f s, secousse x%.1f" % [
		sort, genre, arret, SecousseCamera.force_choisie])
