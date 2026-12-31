extends RefCounted
## =============================================================================
## mains_10_13.gd — Les mains d'un joueur pour les pilotes des quêtes 10 à 13
## =============================================================================
## Ce qu'un joueur fait avec son clavier et sa souris, rien d'autre : les touches des
## actions (celles de project.godot, ou celles que le joueur a changées), le clic droit
## sur un ennemi, les cases de la barre de sorts par leur touche. Rien n'est écrit dans
## le jeu : ni le cap, ni la position, ni la vie, ni la cible.
## Les touches et la souris passent par le pilote (outils/LISEZMOI.md, « Les combats des
## quêtes ») : pilote._touche(code, tenue) et pilote._souris(point, bouton, enfoncé).
##   var mains := Mains.new(pilote, heros)
##   à chaque image physique : mains.aller_vers(point) ; mains.tourner_vers(point) ;
##   mains.lancer("coup_puissant") ; mains.cibler(ennemi) ; puis mains.appliquer()
## aller_vers : la combinaison de W, S, Q et E (par rapport au cap du héros) la plus proche
## du chemin voulu, sans tourner ; tourner_vers : A ou D tenue (2,5 rad/s, camera_rig.gd).
## Chaque geste compte (gestes) et peut aller au journal par « noter » (un Callable).

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const MOUVEMENTS := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const ECART_RAD := 0.07   # en dessous, il ne tourne plus (comme pilote_alpha.gd, _orienter)
const CLIC_S := 0.6       # entre deux clics droits sur la même cible
const RETAPER_S := 0.25   # une case n'est pas retapée plus souvent (une main, pas une machine)

var arbre: SceneTree
var heros: CharacterBody3D
var noter := Callable()
var gestes := {}          # action -> combien de fois enfoncée
var _tenues := {}         # action -> vraie tant qu'elle est tenue
var _voulues := {}        # ce que cette image demande
var _a_lacher: Array[String] = []   # touches tapées à cette image
var _a_lacher_ensuite: Array[String] = []   # tapées à l'image d'avant : lâchées à celle-ci
var _clic_a := -100.0
var _tirs := {}           # ennemi (numéro) -> [sa vie, secondes de tir sans qu'elle baisse]
var _serre_jusqu_a := -100.0
var _sans_viser := {}     # ennemi (numéro) -> [depuis quand il le cherche, essais]
var _temps := 0.0
var _clics: Array = []    # [images à attendre, point de l'écran, enfoncé]
var _le_hud: Node = null
var _tapes_a := {}        # sort -> dernière fois tapé
var _route := PackedVector3Array()
var _route_vers := Vector3.INF
var _route_a := -100.0
var _repere := Vector3.INF
var _soigne := false
var _repere_a := -100.0


func _init(p_pilote: SceneTree, p_heros: CharacterBody3D) -> void:
	arbre = p_pilote
	heros = p_heros


## Une image qui passe, dans un appel qui attend (debut, fin) : les touches de l'image, puis
## le pilote attend lui-même (son heure avance, il voit la mort).
func image_suivante() -> void:
	appliquer(1.0 / 60.0)
	if arbre.has_method("_attendre"):
		await arbre._attendre(1.0 / 60.0)
	else:
		await arbre.physics_frame


## La carte des chemins de l'endroit où il est : celle de la carte, ou celle de l'autre monde.
func carte_des_chemins() -> Node:
	var passage: Node = PassageMonde.de(heros)
	if passage != null and passage.ailleurs():
		return passage.monde.get("navigation") as Node if is_instance_valid(passage.monde) else null
	return Navigation.pour(heros)


## Le cap du héros (lu) : W y mène.
func devant() -> Vector3:
	var cap: float = heros.get("cap")
	return Vector3(sin(cap), 0.0, cos(cap))


## Marcher vers [param point] cette image, par W, S, Q, E (les huit directions), sans tourner.
func aller_vers(point: Vector3) -> void:
	var vers := Vector3(point.x - heros.global_position.x, 0.0, point.z - heros.global_position.z)
	if vers.length() < 0.2:
		return
	vers = vers.normalized()
	var meilleur := -2.0
	var choix := Vector2.ZERO
	var avant := devant()
	var cote := avant.cross(Vector3.UP)  # pas_droite (player.gd, direction_demandee)
	for f: int in [-1, 0, 1]:
		for l: int in [-1, 0, 1]:
			if f == 0 and l == 0:
				continue
			var sens: Vector3 = (avant * float(f) + cote * float(l)).normalized()
			var note: float = sens.dot(vers) - (0.12 if f < 0 else 0.0)  # reculer est plus lent
			if note > meilleur:
				meilleur = note
				choix = Vector2(f, l)
	if choix.x > 0:
		_voulues["avancer"] = true
	elif choix.x < 0:
		_voulues["reculer"] = true
	if choix.y > 0:
		_voulues["pas_droite"] = true
	elif choix.y < 0:
		_voulues["pas_gauche"] = true


## Marcher tout droit devant (W), pour les longs trajets : on tourne d'abord.
func tout_droit() -> void:
	_voulues["avancer"] = true


## Tourner vers [param point] cette image : A ou D. Vrai s'il est déjà dans l'axe.
func tourner_vers(point: Vector3) -> bool:
	var vers := Vector3(point.x - heros.global_position.x, 0.0, point.z - heros.global_position.z)
	if vers.length() < 0.1:
		return true
	var ecart: float = angle_difference(float(heros.get("cap")), atan2(vers.x, vers.z))
	_voulues.erase("pivoter_gauche")  # le dernier appel de l'image décide
	_voulues.erase("pivoter_droite")
	if ecart > ECART_RAD:
		_voulues["pivoter_gauche"] = true
	elif ecart < -ECART_RAD:
		_voulues["pivoter_droite"] = true
	else:
		return true
	return false


## Une touche tenue cette image (en vol : « sauter » monte, « descendre » descend).
func tenir(action: String) -> void:
	_voulues[action] = true


## Un saut (Espace), tapé.
## Taper la touche de [param action] une fois (F : fouiller, prendre, poser).
func taper(action: String) -> void:
	_taper(action)


func sauter() -> void:
	_taper("sauter")


## La case de la barre qui porte [param id_sort] : sa touche (sort_1…), tapée. Faux si
## aucune case ne la porte, ou si elle recharge encore (ce que montre son voile).
func lancer(id_sort: String) -> bool:
	var case_ := case_de(id_sort)
	if case_ < 0 or not pret(id_sort) or _temps - float(_tapes_a.get(id_sort, -100.0)) < RETAPER_S:
		return false
	_tapes_a[id_sort] = _temps
	_taper("sort_%d" % (case_ + 1))
	return true


## Un sort qui se prépare sans bouger (la boule de feu : le plus gros coup de la barre à
## l'arbalète). À appeler à la place des déplacements de l'image. Vrai : il s'arrête, le lance
## ou le prépare, et il ne faut rien demander d'autre. Faux : pas dans la barre, ou pas prêt.
func incanter(id_sort: String) -> bool:
	var combat := heros.get_node_or_null("CombatJoueur")
	if combat == null:
		return false
	if combat.incante():
		return true
	if case_de(id_sort) < 0 or not pret(id_sort) or combat.en_action() or combat.bouclier_leve():
		return false
	for action: String in MOUVEMENTS:
		if bool(_tenues.get(action, false)):
			return true  # cette image lâche les touches, la suivante le lance
	lancer(id_sort)
	return true


## Le sort de soin, s'il l'a appris (talents du pilote), sous [param seuil] de sa vie : comme
## incanter(), sans bouger, une à deux secondes. À n'appeler que quand rien n'est annoncé sur lui.
func se_soigner(seuil := 0.55) -> bool:
	var combat := heros.get_node_or_null("CombatJoueur")
	var stats := heros.get_node_or_null("StatsVitales")
	if combat == null or stats == null or case_de("soin") < 0:
		return false
	if combat.incante():
		return _soigne
	_soigne = float(stats.pv_courants) < seuil * float(stats.pv_max) and incanter("soin")
	return _soigne


## La roulade arrière (un talent de l'elfe : 6 m en arrière, sans se retourner), si elle est
## dans la barre, prête, et que la place où il retombe est hors de [param zones]
## (coups_annonces) et praticable. Vrai si elle part : la sortie quand le coup vient de devant.
func bondir_en_arriere(zones: Array, loin := 6.0) -> bool:
	if case_de("roulade") < 0 or not pret("roulade"):
		return false
	var point := heros.global_position - devant() * loin
	if zones.any(func(z: Array) -> bool: return z[1].call(point)):
		return false
	var carte: Node = carte_des_chemins()
	if carte != null and carte.est_prete():
		var sol: Vector3 = carte.point_praticable(point)
		if Vector2(sol.x - point.x, sol.z - point.z).length() > 1.0 or absf(sol.y - heros.global_position.y) > 1.5:
			return false
	return lancer("roulade")


## Le rang de la case de la barre qui porte [param id_sort], -1 sinon (la barre, lue).
func case_de(id_sort: String) -> int:
	var hud := _hud()
	if hud == null:
		return -1
	var cases: Array = hud.get("emplacements_sorts")
	for i in mini(cases.size(), 9):
		if str(cases[i].sort_actuel.get("id", "")) == id_sort:
			return i
	return -1


## La capacité ne recharge pas (ce que montre la case).
func pret(id_sort: String) -> bool:
	var combat := heros.get_node_or_null("CombatJoueur")
	if combat == null:
		return false
	var recharges: Dictionary = combat.get("_recharges") if combat.get("_recharges") is Dictionary else {}
	return float(recharges.get(id_sort, 0.0)) <= 0.0


## Clic droit bref sur [param ennemi], s'il est à l'écran et n'est pas déjà la cible
## engagée ; au plus un clic toutes les CLIC_S secondes. Vrai si un clic est parti.
func cibler(ennemi: Node3D, hauteur := 1.5) -> bool:
	if not is_instance_valid(ennemi) or _temps - _clic_a < CLIC_S:
		return false
	if vise(ennemi):
		_sans_viser.erase(ennemi.get_instance_id())
		return false
	# Le clic prend ce qui est devant (un mannequin, un corps) : un essai sur deux, c'est Tab.
	var essais: Array = _sans_viser.get(ennemi.get_instance_id(), [_temps, 0])
	essais[1] += 1
	_sans_viser[ennemi.get_instance_id()] = essais
	if int(essais[1]) % 2 == 0:
		_clic_a = _temps
		_taper("cible_suivante")
		return true
	var camera := heros.get_viewport().get_camera_3d()
	if camera == null:
		return false
	var point := ennemi.global_position + Vector3.UP * hauteur
	if camera.is_position_behind(point):
		return false
	var ecran := camera.unproject_position(point)
	if not heros.get_viewport().get_visible_rect().has_point(ecran):
		return false
	_clic_a = _temps
	_souris(ecran)
	_clics.append([1, ecran, true])
	_clics.append([2, ecran, false])
	_compter("clic droit")
	return true


## La cible du héros est bien celui-là.
func vise(ennemi: Node3D) -> bool:
	var ciblage := heros.get_node_or_null("Ciblage")
	return ciblage != null and is_instance_valid(ennemi) and ciblage.cible_actuelle() == ennemi


## Secondes depuis qu'il cherche à le désigner sans y arriver ; 0 : il le vise.
func sans_viser(ennemi: Node3D) -> float:
	if vise(ennemi) or not _sans_viser.has(ennemi.get_instance_id()):
		return 0.0
	return _temps - float(_sans_viser[ennemi.get_instance_id()][0])


## Secondes passées à tirer sur cet ennemi sans que sa vie baisse (un bord de marche, un muret que
## son œil passe et pas ses flèches). À appeler à chaque image où il lui tire dessus.
func tire_pour_rien(ennemi: Node3D) -> float:
	var fiche: Variant = ennemi.get("personnage")
	var vie: int = fiche.obtenir_pv() if fiche is Object and fiche.has_method("obtenir_pv") else -1
	var suivi: Array = _tirs.get(ennemi.get_instance_id(), [vie, 0.0])  # sa vie, le temps perdu
	suivi[1] = 0.0 if suivi[0] != vie else float(suivi[1]) + 1.0 / 60.0
	suivi[0] = vie
	_tirs[ennemi.get_instance_id()] = suivi
	return suivi[1]


## Rien entre lui et l'ennemi (un mur, un sol) : un tir passerait.
func en_vue(ennemi: Node3D) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(heros.global_position + Vector3.UP * 1.4, ennemi.global_position + Vector3.UP * 1.0)
	rayon.exclude = [heros.get_rid()]
	var choc := heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	return choc.is_empty() or choc["collider"] == ennemi or choc["collider"] is CharacterBody3D


## Bloqué (un coin d'escalier, un rebord) : pendant deux secondes il suit le chemin point par
## point, sans couper les virages, et le chemin est refait.
func suivre_de_pres() -> void:
	_serre_jusqu_a = _temps + 2.0
	_route_a = -100.0


## Le prochain point où marcher vers [param vers] : la carte des chemins du jeu
## (navigation_ennemis.gd, lue), refaite chaque seconde ; tout droit si elle n'est pas prête.
func prochain_pas(vers: Vector3) -> Vector3:
	# Il va et vient au coin d'un mur : la route point par point (comme chemin.gd).
	var ici := heros.global_position
	if _temps - _repere_a > 3.0:
		_repere = ici  # une autre marche commence
		_repere_a = _temps
	elif _temps - _repere_a >= 2.0:
		if Vector2(ici.x - _repere.x, ici.z - _repere.z).length() < 3.0 and Vector2(vers.x - ici.x, vers.z - ici.z).length() > 4.0:
			_serre_jusqu_a = _temps + 5.0
			_route_a = -100.0
		_repere = ici
		_repere_a = _temps
	if _route_vers.distance_to(vers) > 1.0 or _temps - _route_a > 1.0:
		_route_a = _temps
		_route_vers = vers
		_route = PackedVector3Array()
		var carte: Node = carte_des_chemins()
		if carte != null and carte.est_prete():
			_route = carte.chemin(heros.global_position, vers)
	for point: Vector3 in _route:
		if Vector2(point.x - heros.global_position.x, point.z - heros.global_position.z).length() > (0.4 if _temps < _serre_jusqu_a else 1.2):
			return point
	return vers


## À pied jusqu'à [param rayon] m de [param point] (à plat), au plus [param limite_s] s de
## jeu, par la carte des chemins : il tourne (A/D), avance (W) quand il est à peu près dans
## l'axe du prochain pas, saute quand il n'avance plus. [param arreter] : un Callable sans argument, vrai pour s'arrêter avant.
## Rend "" arrivé, sinon pourquoi. [param secondes] : un Array [0.0], où il ajoute son temps.
func marcher(point: Vector3, rayon: float, limite_s: float, arreter: Callable, secondes: Array) -> String:
	var depart: float = secondes[0]
	var coince_ici := heros.global_position
	var coince_t: float = secondes[0]
	var sauts := 0
	var a_plat := func() -> float:
		return Vector2(heros.global_position.x - point.x, heros.global_position.z - point.z).length()
	if noter.is_valid():
		noter.call("à pied de %s vers %s (%.0f m)" % [heros.global_position.snappedf(0.1), point.snappedf(0.1), a_plat.call()])
	while true:
		if not is_instance_valid(heros) or not heros.is_inside_tree():
			_voulues.clear()  # la carte a changé en chemin : ce héros n'est plus là
			return "la carte a changé en chemin"
		if a_plat.call() <= rayon:
			break
		if float(secondes[0]) - depart > limite_s:
			lacher_tout()
			return "pas arrivé en %.0f s : à %.0f m, en %s, %d sauts" % [limite_s, a_plat.call(), heros.global_position.snappedf(0.1), sauts]
		if arreter.is_valid() and arreter.call():
			lacher_tout()
			return "arrêté en chemin"
		var pas := prochain_pas(point)
		var vers: Vector3 = pas - heros.global_position
		if tourner_vers(pas) or absf(angle_difference(float(heros.get("cap")), atan2(vers.x, vers.z))) < 0.6:
			tout_droit()
		if float(secondes[0]) - coince_t > 1.5:
			if heros.global_position.distance_to(coince_ici) < 0.8:
				sauts += 1
				sauter()
				_route_a = -100.0  # bloqué : le chemin est refait
				if sauts <= 3 or sauts % 10 == 0:
					if noter.is_valid():
						noter.call("bloqué en %s (%d fois) : un saut" % [heros.global_position.snappedf(0.1), sauts])
			coince_ici = heros.global_position
			coince_t = secondes[0]
		await image_suivante()
		secondes[0] = float(secondes[0]) + 1.0 / 60.0
	lacher_tout()
	if noter.is_valid():
		noter.call("arrivé à %.0f m de %s en %.0f s, %d sauts" % [a_plat.call(), point.snappedf(0.1), float(secondes[0]) - depart, sauts])
	return ""


## Les coups annoncés au sol autour de [param centre] (à [param rayon] m) : chacun
## [nom, Callable(point) -> bool dedans, secondes avant le coup]. Ce qu'on voit : la zone rouge
## de l'infernal (infernal.gd, « zone »), le cercle d'un gros coup ou d'un bond (le groupe
## « coups_annonces » : coup_annonce.gd, conduite_vive.gd), la bande
## ou le cône d'un garde (lieux/coup_de_garde.gd).
func coups_annonces(centre: Vector3, rayon: float) -> Array:
	var zones := []
	for e: Node in arbre.get_nodes_in_group("ennemis"):
		if not e is Node3D or not (e as Node3D).is_inside_tree() or (e as Node3D).global_position.distance_to(centre) > rayon:
			continue
		var zone: Variant = e.get("zone")
		if zone is Dictionary and not (zone as Dictionary).is_empty() and (zone as Dictionary).has("centre"):
			var c: Vector3 = zone["centre"]
			var r: float = float(zone.get("rayon", 3.0)) + 0.8
			zones.append(["%s zone" % e.name, func(p: Vector3) -> bool: return Vector2(p.x - c.x, p.z - c.z).length() < r,
				float(e.get("_impact_dans")) if e.get("_impact_dans") != null else 0.5])
		var garde := e.get_node_or_null("CoupDeGarde")
		if garde != null and garde.has_method("tombe_dans") and garde.tombe_dans() < INF:
			zones.append(["%s %s" % [e.name, garde.regles.get("nom", "coup")], func(p: Vector3) -> bool: return garde.touche(p), float(garde.tombe_dans())])
	# Tous ceux qui lèvent leur arme en ce moment (coup_annonce.gd, GROUPE) : le gros coup, et
	# le bond d'un squelette vif (conduite_vive.gd), son cercle là où il retombe.
	for geste: Node in arbre.get_nodes_in_group("coups_annonces"):
		var porteur := geste.get_parent() as Node3D
		if porteur == null or not porteur.is_inside_tree() or porteur.global_position.distance_to(centre) > rayon \
				or not geste.has_method("touche"):
			continue
		# La charge (charge_parable.gd) : sa ligne, de lui jusqu'au bout de sa course, tant qu'il
		# recule, gronde (le signe doré au sol) ou fonce.
		if geste.has_method("gronde") and geste.has_method("menace"):
			if geste.menace():
				var reste: float = float(geste.get("_reste"))
				var dans: float = reste if geste.gronde() else (0.05 if geste.fonce() else reste + float(geste.get("annonce_s")))
				zones.append(["%s charge" % porteur.name, func(p: Vector3) -> bool: return geste.touche(p), dans])
			continue
		if geste.get("annonce") == null or float(geste.get("annonce")) <= 0.0:
			continue
		zones.append(["%s %s" % [porteur.name, "bond" if geste.name == "ConduiteVive" else "gros coup"],
			func(p: Vector3) -> bool: return geste.touche(p), float(geste.get("annonce"))])
	return zones


## Une place sûre près du héros : hors de [param zones] (coups_annonces), loin de [param menaces]
## (des Node3D), où l'on marche (carte des chemins) et sans mur entre lui et elle ; plutôt vers
## [param prefere]. null : aucune.
func sortie(zones: Array, menaces: Array, prefere: Vector3, loin_max := 9.0) -> Variant:
	var ici := heros.global_position
	var carte: Node = carte_des_chemins()
	var espace := heros.get_world_3d().direct_space_state
	var choisie: Variant = null
	var meilleur := INF
	for i in 16:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		for pas in range(1, 5):
			var point: Vector3 = ici + sens * (loin_max * pas / 4.0)
			if carte != null and carte.est_prete():
				var sol: Vector3 = carte.point_praticable(point)
				if Vector2(sol.x - point.x, sol.z - point.z).length() > 0.8 or absf(sol.y - ici.y) > 1.5:
					continue
			if zones.any(func(z: Array) -> bool: return z[1].call(point)):
				continue
			var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 1.0, point + Vector3.UP * 1.0)
			rayon.exclude = [heros.get_rid()]
			var choc := espace.intersect_ray(rayon)
			if not choc.is_empty() and not choc["collider"] is CharacterBody3D:
				continue  # un mur entre les deux
			var pres := 30.0
			for m: Variant in menaces:
				if is_instance_valid(m):
					pres = minf(pres, Vector2(point.x - m.global_position.x, point.z - m.global_position.z).length())
			var cout: float = -pres * 1.5 + 0.1 * Vector2(point.x - prefere.x, point.z - prefere.z).length() + 0.2 * ici.distance_to(point)
			if cout < meilleur:
				meilleur = cout
				choisie = point
	return choisie


## Clic droit bref sur ce point du monde (une zone à cliquer, un objet), s'il est à l'écran.
## Vrai si le clic est parti. Ce qui est devant (un mur, un personnage) le prend : comme pour un joueur.
func clic_droit_sur(point: Vector3) -> bool:
	var camera := heros.get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(point):
		return false
	var ecran := camera.unproject_position(point)
	if not heros.get_viewport().get_visible_rect().has_point(ecran):
		return false
	_souris(ecran)
	_clics.append([1, ecran, true])
	_clics.append([2, ecran, false])
	_compter("clic droit")
	return true


## Un clic bref sur ce point de l'écran (une case du sac, une ligne de la boutique).
func clic_ecran(ecran: Vector2, bouton: MouseButton) -> void:
	_souris(ecran)
	_clics.append([1, ecran, true, bouton])
	_clics.append([2, ecran, false, bouton])
	_compter("clic gauche" if bouton == MOUSE_BUTTON_LEFT else "clic droit")


## Lâche tout, tout de suite.
func lacher_tout() -> void:
	_voulues.clear()
	for action: String in _tenues.keys():
		if _tenues[action]:
			_evenement(action, false)
	_tenues.clear()
	for action in _a_lacher + _a_lacher_ensuite:
		_evenement(action, false)
	_a_lacher.clear()
	_a_lacher_ensuite.clear()


## À la fin de chaque image : ce qui n'est plus voulu est lâché, ce qui l'est est enfoncé,
## et les touches tapées à l'image d'avant sont relâchées (une image enfoncées, comme
## _appuyer du pilote : enfoncée et lâchée dans la même image, le jeu ne la verrait pas).
func appliquer(delta: float) -> void:
	_temps += delta
	for action in _a_lacher_ensuite:
		_evenement(action, false)
	_a_lacher_ensuite = _a_lacher
	_a_lacher = []
	for action: String in MOUVEMENTS + ["pivoter_gauche", "pivoter_droite", "sauter", "descendre"]:
		var voulue := bool(_voulues.get(action, false))
		if voulue != bool(_tenues.get(action, false)):
			_evenement(action, voulue)
			_tenues[action] = voulue
			if voulue:
				_compter(action)
	_voulues.clear()
	for i in range(_clics.size() - 1, -1, -1):
		_clics[i][0] -= 1
		if _clics[i][0] <= 0:
			if _clics[i].size() > 3:
				arbre._souris(_clics[i][1], _clics[i][3], _clics[i][2])
			else:
				_bouton(_clics[i][1], _clics[i][2])
			_clics.remove_at(i)
	# Les touches arrivent au jeu maintenant : Godot les garde sinon jusqu'à l'image suivante,
	# plusieurs pas plus tard quand le jeu est accéléré.
	Input.flush_buffered_events()


func _taper(action: String) -> void:
	if action in _a_lacher or action in _a_lacher_ensuite:
		return
	_evenement(action, true)
	_a_lacher.append(action)
	_compter(action)


func _compter(geste: String) -> void:
	gestes[geste] = int(gestes.get(geste, 0)) + 1


# La première touche que le joueur a pour [param action] (celle qu'il a peut-être changée),
# tenue ou lâchée par le pilote.
## Par les mains du pilote (_touche, _souris) : le module n'envoie rien lui-même.
func _evenement(action: String, enfoncee: bool) -> void:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			arbre._touche((e as InputEventKey).physical_keycode, enfoncee)
			return
		if e is InputEventMouseButton:
			arbre._souris(arbre.root.get_mouse_position(), (e as InputEventMouseButton).button_index, enfoncee)
			return
	if noter.is_valid():
		noter.call("aucune touche pour « %s »" % action)


func _souris(ou: Vector2) -> void:
	arbre._souris(ou)


func _bouton(ou: Vector2, enfonce: bool) -> void:
	arbre._souris(ou, MOUSE_BUTTON_RIGHT, enfonce)


func _hud() -> Node:
	if is_instance_valid(_le_hud) and _le_hud.is_inside_tree():
		return _le_hud
	_le_hud = null
	var scene := arbre.current_scene
	if scene == null:
		return null
	for n: Node in scene.find_children("*", "", true, false):
		if n.get("emplacements_sorts") is Array:
			_le_hud = n
			break
	return _le_hud
