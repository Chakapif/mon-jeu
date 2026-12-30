extends SceneTree
## =============================================================================
## test_tir_des_remparts.gd — Du chemin de ronde, on voit et on touche le pied du mur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tir_des_remparts.gd
## À chaque endroit du chemin de ronde, des deux murs et des deux côtés, le héros debout contre le
## parapet vise un ennemi à dix, vingt et trente mètres au pied du mur : ni les merlons ni le
## parapet ne bouchent (Calques.CRENEAUX). Le mur plein, lui, arrête toujours, et le journal dit ce
## qui bouche. On ne passe pas à travers un créneau. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Calques := preload("res://scripts/calques.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Projectile := preload("res://scripts/projectile.gd")

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.set_physics_process(false)  # l'heure est arrêtée
	var combat: Node = _heros.get_node("CombatJoueur")
	var cible: CharacterBody3D = _nuit.creer_un_soldat(Vector3(0, 0.1, 20), "un essai")
	cible.set_physics_process(false)
	cible.set_process(false)
	# Les murs : [nom, z du milieu du chemin de ronde, sa hauteur, le sens vers la cible].
	var murs := [["le grand mur, vers l'armée", 0.0, 9.0, -1.0], ["le grand mur, vers la cour basse", 0.0, 9.0, 1.0],
		["le second mur, vers la cour basse", 46.0, 8.0, -1.0]]
	var vus := 0
	var essais := 0
	for mur: Array in murs:
		var rates: Array[String] = []
		var sens: float = mur[3]
		for x in range(-40, 41, 4):
			var sol := _sol(Vector3(x, mur[2] + 3.0, mur[1]), mur[2] - 2.0)
			if sol == Vector3.INF or absf(sol.y - mur[2]) > 0.35:
				continue  # une tour, un escalier : pas de chemin de ronde ici
			# Contre le parapet (ou au bord, s'il n'y en a pas de ce côté).
			var bord: float = mur[1] + sens * 1.6
			var espace: PhysicsDirectSpaceState3D = _heros.get_world_3d().direct_space_state
			var devant := espace.intersect_ray(PhysicsRayQueryParameters3D.create(sol + Vector3.UP * 0.4,
				sol + Vector3(0, 0.4, sens * 6.0), Calques.CRENEAUX))
			if not devant.is_empty():
				bord = devant["position"].z - sens * 0.4
			# Un escalier, une falaise, une tour juste devant : pas un endroit d'où tirer au pied du mur.
			var devant_le_bord := _sol(Vector3(x, mur[2] + 3.0, bord + sens * 1.2), -20.0)
			if devant_le_bord != Vector3.INF and devant_le_bord.y > mur[2] - 2.0:
				print("x %d, %s : %s devant, pas de vide" % [x, mur[0], _nom_dessous(Vector3(x, mur[2] + 3.0, bord + sens * 1.2))])
				continue
			_heros.global_position = Vector3(x, sol.y + 0.05, bord)
			for d: float in [10.0, 20.0, 30.0]:
				var z: float = bord + sens * (d + 1.0)
				var pied := _sol(Vector3(x, 40.0, z), -20.0)
				if pied == Vector3.INF:
					continue
				cible.global_position = pied + Vector3.UP * 0.05
				await physics_frame
				essais += 1
				var refus: String = combat._refus_de_visee(cible, {"portee": 45.0, "a_distance": true})
				# La flèche part d'où il regarde, et ne s'arrête que sur le décor ou un corps.
				var depart: Vector3 = combat._oeil(cible.global_position)
				var vol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(depart,
					cible.global_position + Vector3.UP, Projectile.MASQUE_JOUEUR, [_heros.get_rid()]))
				var touchee: bool = not vol.is_empty() and vol["collider"] == cible
				if refus == "" and touchee:
					vus += 1
				elif not vol.is_empty() and vol["position"].y < 0.6:
					# Le sol bouche : la cible est dans un creux, derrière une bosse. Ni mur ni créneau.
					print("x %d à %d m : le relief cache la cible (%s en %s)" % [x, d, vol["collider"].name, vol["position"]])
				else:
					rates.append("x %d à %d m : « %s », flèche sur %s" % [x, d, refus,
						"rien" if vol.is_empty() else "%s en %s" % [vol["collider"].name, vol["position"]]])
		_verifier(rates.is_empty(), "%s : il voit et touche le pied du mur partout %s" % [mur[0], rates])
	_verifier(essais >= 60, "%d endroits essayés, %d vus" % [essais, vus])

	print("-- Le mur plein arrête toujours --")
	_lignes.clear()
	_heros.global_position = _sol(Vector3(-20, 40, 10), -20.0) + Vector3.UP * 0.05  # dans la cour basse
	cible.global_position = _sol(Vector3(-20, 40, -14), -20.0) + Vector3.UP * 0.05
	await physics_frame
	var refus: String = combat._refus_de_visee(cible, {"portee": 45.0, "a_distance": true})
	_verifier(refus == "Pas de vue", "de la cour, l'armée derrière le mur : « %s »" % refus)
	var dit := _lignes.filter(func(l: String) -> bool: return "pas de vue sur" in l and "bouche" in l)
	_verifier(not dit.is_empty(), "le journal dit ce qui bouche : %s" % [dit])

	print("-- On ne passe pas au travers --")
	var espace: PhysicsDirectSpaceState3D = _heros.get_world_3d().direct_space_state
	var bloque := 0
	for x in [-24.0, -12.0, 24.0]:
		var rayon := PhysicsRayQueryParameters3D.create(Vector3(x, 9.5, -1.0), Vector3(x, 9.5, -3.0), _heros.collision_mask)
		if not espace.intersect_ray(rayon).is_empty():
			bloque += 1
	_verifier(bloque == 3 and _heros.collision_mask & Calques.CRENEAUX != 0, "le parapet arrête le corps du héros (%d sur 3)" % bloque)
	print("TIR DES REMPARTS : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Le premier sol (décor ou terrain) sous [param haut], jusqu'à la hauteur [param bas] ; INF sinon.
func _sol(haut: Vector3, bas: float) -> Vector3:
	var espace: PhysicsDirectSpaceState3D = _heros.get_world_3d().direct_space_state
	var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut, Vector3(haut.x, bas, haut.z), Calques.DECOR))
	return Vector3.INF if touche.is_empty() else touche["position"]


func _nom_dessous(haut: Vector3) -> String:
	var espace: PhysicsDirectSpaceState3D = _heros.get_world_3d().direct_space_state
	var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 30.0, Calques.DECOR))
	return "rien" if touche.is_empty() else String(touche["collider"].name)
