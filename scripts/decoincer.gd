extends Node
## =============================================================================
## decoincer.gd — Un filet : le héros coincé dans une forme est remis un peu en arrière
## =============================================================================
## Système « decoincer », carte d'essai, PROVISOIRE ; ses nombres dans data/decoincer.json.
## Il demande à bouger, au sol, et reste sur place (moins de « bouge_m ») pendant « coince_s » : il
## est remis à la dernière place libre de son propre chemin, à moins de « rayon_m ». Jamais
## ailleurs : une place qu'il n'a pas foulée lui-même pourrait être de l'autre côté d'un mur.
## Sur place ne veut pas dire immobile : pris sous une forme trop basse (la rampe du phare, 31/12),
## le moteur le fait glisser d'un centimètre par seconde. Et on essaie en tapotant : le temps où il
## demande s'ajoute, tant qu'il n'a pas quitté l'endroit.
## Une seule exception au chemin : il n'en a pas par ici (la partie rouverte alors qu'il était déjà
## coincé, ou posé là par le jeu).
## Alors la place libre la plus proche, au même niveau, où une boule de « boule_m » va tout droit
## depuis lui, aux pieds, à la taille et à la tête : ni mur, ni porte, ni barreaux de herse entre eux.
## Et jamais une place qu'il ne voit pas d'où il est (pieds, taille, tête) : une porte ou une
## herse refermée derrière lui reste fermée. Il n'agit que si le héros ne peut aller dans aucun
## des huit sens : adossé à un mur ou le poussant exprès, rien. En combat (un coup donné ou reçu
## il y a peu, un ennemi vivant à moins de « ennemi_m »), rien.
## Même en combat, s'il pousse depuis « malgre_ennemi_s » sans avoir bougé et que le décor seul le tient
## des huit côtés, il est remis : pris ainsi, il ne peut plus esquiver. Des ennemis qui l'encerclent
## ne sont pas du décor ; étourdi, cloué par son propre geste ou en selle, il ne pousse pas.
## Enfoncé dans le sol (vu une fois devant Talos à genoux, 31/12, cause pas prouvée), il est remonté
## dessus, touche tenue ou non, en combat ou non : de là, il ne pourrait plus rien faire.
## Au journal, « [heros] » : coincé, où, contre quelles formes, et où il est remis.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const REGLAGES := "res://scripts/bdd/data/decoincer.json"
const LEVES_M := [0.25, 0.05]  # remis un peu au-dessus de sa place : il retombe dessus ; moins haut sous un plafond bas
const HAUTEURS_M := [0.3, 0.9, 1.6]  # les rayons vers la place : pieds, taille, tête
const SENS := 8
const ESSAI_M := 0.05  # le pas tenté dans chacun des huit sens
const SOUS_LE_SOL_S := 0.4  # suspendu sans tomber, le sol au-dessus de ses pieds, depuis ce temps
const ENCORE_S := 0.5  # entre deux regards, une fois « malgre_ennemi_s » passé
const PERSONNAGES := 2  # couche « personnages » : un ennemi n'est pas un mur

var reglages: Dictionary
var _heros: CharacterBody3D
var _chemin: Array[Vector3] = []   # ses places libres, de la plus vieille à la plus neuve
var _depuis_la_derniere := 0.0
var _ancre := Vector3.INF
var _immobile := 0.0
var _pousse := 0.0                 # tout le temps où il l'a demandé sans quitter _ancre_du_combat
var _ancre_du_combat := Vector3.INF
var _avant := Vector3.INF
var _suspendu := 0.0               # ni au sol, ni en train de tomber ou de monter
var _gene := ""                    # ce qui occupait la dernière place essayée


func _init() -> void:
	name = "Decoincer"
	reglages = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	process_physics_priority = 100  # après player.gd : il lit où le pas l'a mené


func _ready() -> void:
	_heros = get_parent() as CharacterBody3D


func _physics_process(delta: float) -> void:
	if _heros == null or not _heros.is_inside_tree():
		return
	if not _heros.is_physics_processing():  # en selle, assis, dans une scène : un autre script le mène
		_immobile = 0.0
		_pousse = 0.0
		return
	var ici := _heros.global_position
	var demande: bool = _heros.get("en_deplacement") == true and _heros.has_method("direction_demandee") \
		and _heros.direction_demandee() != Vector3.ZERO
	var vol := _heros.get_node_or_null("VolPlane")
	if _ancre == Vector3.INF or ici.distance_to(_ancre) >= float(reglages["bouge_m"]) or vol != null and vol.actif():
		_immobile = 0.0
		_ancre = ici
	elif demande and _libre_de_ses_gestes():
		_immobile += delta
	# Sous une forme trop basse, il glisse d'un rien en poussant : ce n'est pas avoir bougé.
	if _ancre_du_combat == Vector3.INF or ici.distance_to(_ancre_du_combat) >= float(reglages["malgre_ennemi_m"]) or vol != null and vol.actif():
		_pousse = 0.0
		_ancre_du_combat = ici
	elif demande and _libre_de_ses_gestes():
		_pousse += delta
	_retenir(ici, delta)
	_suspendu = _suspendu + delta if not _heros.is_on_floor() and ici.distance_to(_avant) < 0.02 and (vol == null or not vol.actif()) else 0.0
	_avant = ici
	if _suspendu >= SOUS_LE_SOL_S:
		_suspendu = 0.0
		_remonter_du_sol(ici)
	if not demande:
		return
	if _immobile >= float(reglages["coince_s"]):
		_immobile = 0.0
		if not _en_combat() and _pris_de_tous_cotes():
			_remettre(ici)
			return
	if _pousse >= float(reglages["malgre_ennemi_s"]):
		_pousse -= ENCORE_S
		if _pris_par_le_decor():
			_remettre(ici, ", malgré le combat" if _en_combat() else "")


# Le sol du monde (« Sol » : terrain des cartes et des mondes) au-dessus de ses pieds : il est dedans.
func _remonter_du_sol(ici: Vector3) -> void:
	var espace := _heros.get_world_3d().direct_space_state
	for sens: Array in [[0.05, 4.0], [4.0, 0.05]]:  # une carte de hauteurs se lit d'en dessous, un maillage aussi d'en dessus
		var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * sens[0], ici + Vector3.UP * sens[1],
			_heros.collision_mask & ~(1 << (PERSONNAGES - 1)), _siens())
		var touche := espace.intersect_ray(rayon)
		if touche.is_empty() or not touche["collider"] is Node or (touche["collider"] as Node).name != &"Sol":
			continue
		var dessus: Vector3 = touche["position"]
		_poser(dessus, LEVES_M[1])
		_noter("enfoncé de %.1f m dans le sol en %s : remonté" % [dessus.y - ici.y, _ou(ici)])
		return


func _en_combat() -> bool:
	var regeneration := _heros.get_node_or_null("Regeneration")
	if regeneration != null and regeneration.has_method("vient_de_combattre") and regeneration.vient_de_combattre():
		return true
	var loin := float(reglages["ennemi_m"])
	for ennemi in _heros.get_tree().get_nodes_in_group("ennemis"):
		if ennemi.has_method("est_vivant") and not ennemi.est_vivant():
			continue  # son corps reste là un moment : il ne se bat plus
		if ennemi is Node3D and (ennemi as Node3D).global_position.distance_to(_heros.global_position) < loin:
			return true
	return false


# Pris : un petit pas, dans chacun des huit sens à plat, est refusé. De là où il est, ou d'un rien plus
# haut : au dos d'une face, il ne peut rien faire d'ici, et tout paraît libre deux centimètres au-dessus.
func _pris_de_tous_cotes() -> bool:
	var depart := _heros.global_transform.translated(Vector3.UP * 0.02)
	for i in SENS:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / SENS) * ESSAI_M
		if not _heros.test_move(depart, sens) and not _heros.test_move(_heros.global_transform, sens):
			return false
	return true


# Le même petit pas, les corps des ennemis et des personnages ôtés : ce qui reste est le décor. Une forme
# d'ennemi rangée avec le décor compte encore comme un corps.
func _pris_par_le_decor() -> bool:
	var masque := _heros.collision_mask
	_heros.collision_mask = masque & ~(1 << (PERSONNAGES - 1))
	var pris := true
	var depart := _heros.global_transform.translated(Vector3.UP * 0.02)
	for i in SENS:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / SENS) * ESSAI_M
		if not _bute_sur_le_decor(depart, sens) and not _bute_sur_le_decor(_heros.global_transform, sens):
			pris = false
			break
	_heros.collision_mask = masque
	return pris


func _bute_sur_le_decor(depart: Transform3D, sens: Vector3) -> bool:
	var choc := KinematicCollision3D.new()
	if not _heros.test_move(depart, sens, choc):
		return false
	for k in choc.get_collision_count():
		var noeud := choc.get_collider(k) as Node
		while noeud != null:
			if noeud.is_in_group("ennemis") or noeud.is_in_group("pnj_amicaux"):
				return false
			noeud = noeud.get_parent()
	return true


# Faux s'il est étourdi, ou si son propre geste le cloue sur place : la touche ne dit alors rien.
func _libre_de_ses_gestes() -> bool:
	var combat := _heros.get_node_or_null("CombatJoueur")
	return not Etourdissement.est_etourdi(_heros) \
		and (combat == null or not combat.has_method("facteur_vitesse") or float(combat.facteur_vitesse()) > 0.0)


# Une place tous les « pas_s », au sol et libre, au bout de son chemin.
func _retenir(ici: Vector3, delta: float) -> void:
	_depuis_la_derniere += delta
	if _depuis_la_derniere < float(reglages["pas_s"]) or not _heros.is_on_floor():
		return
	if not _chemin.is_empty() and _chemin[-1].distance_to(ici) < float(reglages["ecart_m"]):
		return
	_depuis_la_derniere = 0.0
	_chemin.append(ici)
	if _chemin.size() > int(reglages["places"]):
		_chemin.pop_front()


func _remettre(ici: Vector3, en_plus := "") -> void:
	var formes := _formes_touchees()
	var depuis := _pousse
	var essayees := 0
	_gene = ""
	for leve: float in LEVES_M:  # d'abord une place où il tient à l'aise, même un peu plus loin
		essayees = 0
		for i in range(_chemin.size() - 1, -1, -1):
			var place: Vector3 = _chemin[i]
			var loin := place.distance_to(ici)
			if loin > float(reglages["rayon_m"]):
				break
			if loin < float(reglages["ecart_m"]):
				continue
			essayees += 1
			if not _en_vue(ici, place) or not _tient(place, leve):
				continue
			_poser(place, leve)
			_chemin.resize(i + 1)
			_noter("coincé %.0f s en %s, contre %s%s : remis %.1f m en arrière, en %s" % [
				depuis, _ou(ici), formes, en_plus, loin, _ou(place)])
			return
	if essayees == 0:  # aucun pas à lui par ici : il n'y est pas venu à pied
		var place := _place_a_cote(ici)
		if place != Vector3.INF:
			_poser(place, LEVES_M[0])
			_noter("coincé %.0f s en %s, contre %s, sans chemin gardé par ici : remis %.1f m à côté, en %s" % [
				float(reglages["coince_s"]), _ou(ici), formes, place.distance_to(ici), _ou(place)])
			return
	_noter("coincé %.0f s en %s, contre %s : aucune place libre de son chemin à moins de %.0f m (%d retenues, %d essayées%s)" % [
		float(reglages["coince_s"]), _ou(ici), formes, float(reglages["rayon_m"]), _chemin.size(), essayees,
		", gênées par " + _gene if _gene != "" else ""])


func _poser(place: Vector3, leve: float) -> void:
	_pousse = 0.0  # remis : il a de nouveau bougé
	_heros.velocity = Vector3.ZERO
	_heros.global_position = place + Vector3.UP * leve
	_heros.reset_physics_interpolation()


# Sans chemin : autour de lui, du plus près au plus loin, au même niveau. Vector3.INF si rien.
func _place_a_cote(ici: Vector3) -> Vector3:
	var loin := float(reglages["ecart_m"]) * 2.0
	while loin <= float(reglages["rayon_m"]) + 0.001:
		for i in SENS * 2:
			var place := ici + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / (SENS * 2)) * loin
			var sol := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 0.6, place + Vector3.DOWN * 0.6,
				_heros.collision_mask & ~(1 << (PERSONNAGES - 1)), _siens())
			var touche := _heros.get_world_3d().direct_space_state.intersect_ray(sol)
			if touche.is_empty() or (touche["normal"] as Vector3).y < 0.7:
				continue
			place.y = (touche["position"] as Vector3).y
			if _tient(place, LEVES_M[0]) and _boule_passe(ici, place):
				return place
		loin += float(reglages["ecart_m"])
	return Vector3.INF


# Une boule va de lui à la place sans rien toucher, à chaque hauteur : plus large que l'écart de
# deux barreaux, elle ne passe pas une herse, là où un rayon passerait.
func _boule_passe(ici: Vector3, place: Vector3) -> bool:
	var boule := SphereShape3D.new()
	boule.radius = float(reglages["boule_m"])
	for haut: float in [0.3, 0.9, 1.7 - boule.radius - 0.05]:
		var question := PhysicsShapeQueryParameters3D.new()
		question.shape = boule
		question.transform = Transform3D(Basis.IDENTITY, ici + Vector3.UP * haut)
		question.motion = place - ici
		question.collision_mask = _heros.collision_mask & ~(1 << (PERSONNAGES - 1))
		question.exclude = _siens()
		if _heros.get_world_3d().direct_space_state.cast_motion(question)[0] < 1.0:
			_gene = "quelque chose entre lui et elle"
			return false
	return true


func _formes_touchees() -> String:
	var noms: Array[String] = []
	for i in _heros.get_slide_collision_count():
		var autre := _heros.get_slide_collision(i).get_collider()
		var nom := str((autre as Node).name) if autre is Node else "?"
		if nom not in noms:
			noms.append(nom)
	return ", ".join(noms) if not noms.is_empty() else "rien de touché"


# Rien du décor entre lui et la place, aux pieds, à la taille, à la tête.
func _en_vue(ici: Vector3, place: Vector3) -> bool:
	var espace := _heros.get_world_3d().direct_space_state
	for haut: float in HAUTEURS_M:
		var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * haut, place + Vector3.UP * haut,
			_heros.collision_mask & ~(1 << (PERSONNAGES - 1)), _siens())
		var touche := espace.intersect_ray(rayon)
		if not touche.is_empty():
			var autre: Object = touche["collider"]
			_gene = (str((autre as Node).name) if autre is Node else "?") + " entre lui et elle"
			return false
	return true


func _siens() -> Array[RID]:
	var siens: Array[RID] = [_heros.get_rid()]
	for corps in _heros.find_children("*", "CollisionObject3D", true, false):
		siens.append((corps as CollisionObject3D).get_rid())
	return siens


# La forme du héros, posée là un peu au-dessus du sol, ne mord dans rien (ni lui, ni ce qu'il
# porte).
func _tient(place: Vector3, leve: float) -> bool:
	var siens := _siens()
	for enfant in _heros.get_children():
		if enfant is CollisionShape3D and not enfant.disabled:
			var question := PhysicsShapeQueryParameters3D.new()
			question.shape = enfant.shape
			question.transform = Transform3D(enfant.global_basis, place + Vector3.UP * leve + (enfant.global_position - _heros.global_position))
			question.collision_mask = _heros.collision_mask
			question.exclude = siens
			var touche := _heros.get_world_3d().direct_space_state.intersect_shape(question, 1)
			if not touche.is_empty():
				var autre: Object = touche[0]["collider"]
				_gene = str((autre as Node).name) if autre is Node else "?"
				return false
	return true


func _ou(p: Vector3) -> String:
	return "(%.2f ; %.2f ; %.2f)" % [p.x, p.y, p.z]


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("heros", quoi)
