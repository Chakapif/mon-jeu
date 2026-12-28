extends "res://scripts/boss_final/foudre/elementaire.gd"
## =============================================================================
## gardien.gd — Le gardien d'une plateforme du circuit
## =============================================================================
## Tant qu'il est debout, le passage suivant reste fermé (phase_circuit.gd). Il ne
## quitte pas son morceau d'arène : il vient au contact du joueur et frappe. Sa vie
## tient « duree_s » secondes face à l'équipement de référence des miniboss.
## Réglages : « gardiens » dans foudre.json.

signal vaincu

const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const FRAPPE := "Punch"
const MORT := "Death"

var arene: Node3D
var morceau := 0
var joueurs: Array = []
## Rend vrai pour un joueur déjà puni : il ne le frappe pas.
var epargne := Callable()

var _avant_le_coup := 0.0
var _elan := -1.0  # secondes avant que le coup porte ; -1 : il ne frappe pas


func _init(la_couleur: String, pv: int) -> void:
	super(la_couleur, pv, "gardiens")
	touchable = true
	_avant_le_coup = float(_r["coup_chaque_s"]) / 2.0


func subir_degats(montant: int) -> void:
	super(montant)
	if est_vivant() and personnage.obtenir_pv() <= 0:
		_mourir()


func _mourir() -> void:
	etat = Etat.MORT
	touchable = false
	(get_node("Forme") as CollisionShape3D).set_deferred("disabled", true)
	set_physics_process(false)
	jouer(MORT)
	Formes.son(self, "eteint", global_position)
	Formes.eclair(self, global_position + Vector3.UP * taille, global_position)
	var fin := create_tween()
	fin.tween_interval(0.6)
	fin.tween_method(rapetisser, 1.0, 0.0, 0.6)
	fin.tween_callback(hide)
	vaincu.emit()


func _physics_process(delta: float) -> void:
	_avant_le_coup -= delta
	var proie := _proie()
	if _elan >= 0.0:
		_elan -= delta
		if _elan < 0.0:
			_porter_le_coup(proie)
		return
	if proie == null:
		return
	regarder(proie.global_position)
	var vers := proie.global_position - global_position
	vers.y = 0.0
	var portee := float(_r["portee_m"])
	if vers.length() > portee * 0.8:
		global_position = _chez_lui(global_position + vers.normalized() * float(_r["vitesse_ms"]) * delta)
	if vers.length() <= portee and _avant_le_coup <= 0.0:
		_avant_le_coup = float(_r["coup_chaque_s"])
		_elan = float(_r["elan_s"])
		jouer(FRAPPE)


# Le joueur le plus proche, s'il est sur son morceau.
func _proie() -> Node3D:
	var choisi: Node3D = null
	for joueur: Node3D in joueurs.filter(Conduite.vivant):
		if arene.morceau_sous(joueur.global_position) == morceau and (choisi == null
				or global_position.distance_to(joueur.global_position) < global_position.distance_to(choisi.global_position)):
			choisi = joueur
	return choisi


func _chez_lui(point: Vector3) -> Vector3:
	return point if arene.morceau_sous(point) == morceau else global_position


# Un coup ordinaire : le bouclier l'arrête, reculer l'évite.
func _porter_le_coup(proie: Node3D) -> void:
	jouer(REPOS)
	if proie == null or Formes.a_plat(global_position, proie.global_position) > float(_r["portee_m"]) + 0.4 \
			or proie.global_position.y - global_position.y > taille \
			or epargne.is_valid() and epargne.call(proie):
		return
	Punitions.annoncer(self, "coup du gardien")
	var pv_max: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	proie.get_node("CombatJoueur").recevoir_degats(ceili(pv_max * float(_r["part_vie"])))
