extends SceneTree
## Les coups du joueur sur la carte d'essai : « 1 » sans cible, coups en
## mouvement, dégâts, sorts à 40 m.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coups_essai.gd
## Avec « -- mesure », seulement les mesures. Code de sortie 1 si un test échoue.

const Calques := preload("res://scripts/calques.gd")
const ESSAI := "res://scenes/essai.tscn"
const JEU := "res://scenes/main.tscn"
const PLAINE := Vector3(30, 0, -20)

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ciblage: Node
var _pivot: Node3D
var _ennemi: CharacterBody3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mesure_seule := "mesure" in OS.get_cmdline_user_args()
	if not mesure_seule:
		await _tester_barre()
		await _tester_sans_cible()
		await _tester_degats()
		await _tester_portee()
		await _tester_explosion()
		await _tester_incantation(4, "boule_de_feu", 1.5)
		await _tester_incantation(5, "foudre", 2.0)
		await _tester_recharges()
		await _tester_gros_ennemi()
		await _tester_carte_jeu()
	await _mesurer_endurance()
	await _enchainer_les_dashs()
	await _mesurer_melee()
	await _mesurer_tirs(not mesure_seule)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _charger(chemin: String) -> void:
	if _scene != null:
		_scene.free()
	# L'arbre de talents a sa propre barre de départ (test_arbre_talents.gd).
	if Catalogue.choisir_reglages("essai" if chemin == ESSAI else ""):
		Catalogue.forcer_systeme("arbre_talents", false)
		root.get_node("Joueur").relire_donnees()
	root.get_node("Joueur").personnage.restaurer_tout()
	# Les squelettes de la carte dorment sous terre dans les champs des morts : on ne les vise
	# pas, et le héros proche les relève et les fait marcher. Ici la cible doit rester là.
	Catalogue.forcer_systeme("lieu_champs_des_morts", false)
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_ciblage = _joueur.get_node("Ciblage")
	# L'arme qui frappe seule a son propre test : ici elle fausserait les comptes.
	var automatique := _combat.get_node_or_null("CoupAutomatique")
	if automatique != null:
		automatique.free()
	_pivot = _joueur.get_node("CameraPivot")
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	_ennemi = _scene.get_node("Ennemis").get_child(0)
	_cible_solide()
	# La carte d'essai s'ouvre presque vide : il faut un voisinage à la cible.
	var groupe := _scene.get_node("Ennemis")
	while groupe.get_child_count() < 5:
		var autre: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		autre.id_pnj = _ennemi.id_pnj
		autre.position = Vector3(90, 0, 90 + groupe.get_child_count() * 3)
		autre.set_meta("poste_bulle", true)
		groupe.add_child(autre)
		autre.set_physics_process(false)
	# Un tronc sur la course d'une cible arrête le tir, à raison (test_sorts_joueur
	# s'en charge) : ici on mesure la visée, sans les arbres.
	for corps in _scene.find_children("*", "CollisionObject3D", true, false):
		corps.collision_layer &= ~Calques.ARBRES
	await _placer_joueur(PLAINE)


# La cible des essais ne meurt pas sous les coups doublés. À refaire quand le niveau du héros
# change : la vie des ennemis le suit (ennemi.gd, accorder_sa_vie) et reprend sa vraie valeur.
func _cible_solide() -> void:
	_ennemi.personnage.definir_pv_max(100000)
	_ennemi.personnage.definir_pv(100000)


func _placer_joueur(lieu: Vector3) -> void:
	_joueur.global_position = _sol(lieu) + Vector3(0, 0.1, 0)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await _images(20)


func _rayon_sol(lieu: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(lieu.x, 60, lieu.z), Vector3(lieu.x, -30, lieu.z), 1)
	if _joueur != null:
		q.exclude = [_joueur.get_rid()]
	return root.world_3d.direct_space_state.intersect_ray(q)


func _sol(lieu: Vector3) -> Vector3:
	var h := _rayon_sol(lieu)
	return lieu if h.is_empty() else h.position


func _poser(e: Node3D, lieu: Vector3) -> void:
	e.global_position = _sol(lieu)
	e.reset_physics_interpolation()


## Remet tout à neuf entre deux essais.
func _neuf() -> void:
	_combat.interrompre()
	_combat._recharges.clear()
	var p = _ennemi.personnage
	p.modifier_pv(p.obtenir_pv_max() - p.obtenir_pv())
	root.get_node("Joueur").personnage.restaurer_tout()
	call_group("projectiles_joueur", "queue_free")


func _pv() -> int:
	return _ennemi.personnage.obtenir_pv()


## Le coup rapide disparaît de la carte d'essai, le coup puissant passe en 1.
func _tester_barre() -> void:
	print("-- La barre --")
	var voulue := ["coup_puissant", "blocage", "dash", "lancer_poignards", "boule_de_feu", "foudre"]
	var joueur := root.get_node("Joueur")
	await _charger(JEU)
	joueur.reinitialiser()
	var ancienne: Dictionary = joueur.personnage.vers_dictionnaire()
	_verifier(ancienne["sorts"]["barre"][0] == "coup_rapide" and ancienne["sorts"]["barre"][1] == "coup_puissant",
		"carte de jeu : le coup rapide reste en 1 %s" % [ancienne["sorts"]["barre"]])
	await _charger(ESSAI)
	for fois in 2:
		joueur.personnage.charger_dictionnaire(ancienne)
		var sorts = joueur.personnage.sorts
		_verifier(sorts.obtenir_barre() == voulue and not sorts.connait("coup_rapide"),
			"ancienne partie, lecture %d : %s" % [fois + 1, sorts.obtenir_barre()])
		ancienne = joueur.personnage.vers_dictionnaire()
	# Un détour par la carte de jeu, sans relire sa partie : « 1 » reste en 1.
	await _charger(JEU)
	joueur.personnage.charger_dictionnaire(joueur.personnage.vers_dictionnaire())
	await _charger(ESSAI)
	joueur.personnage.charger_dictionnaire(joueur.personnage.vers_dictionnaire())
	_verifier(joueur.personnage.sorts.obtenir_barre() == voulue,
		"aller-retour par la carte de jeu : %s" % [joueur.personnage.sorts.obtenir_barre()])
	joueur.reinitialiser()
	_verifier(joueur.personnage.sorts.obtenir_barre() == voulue,
		"partie neuve : %s" % [joueur.personnage.sorts.obtenir_barre()])
	await _charger(ESSAI)
	var mana: int = _combat.stats.mana_courante
	_poser(_ennemi, _joueur.global_position + Vector3(0, 0, -1.8))
	await _images(5)
	_ciblage.choisir(_ennemi)
	var pv := _pv()
	await _touche(KEY_1)
	await _images(70)
	_verifier(_pv() == pv - _force("coup_puissant"), "la touche 1 donne le coup puissant (PV %d -> %d, attendu -%d)" % [pv, _pv(), _force("coup_puissant")])


func _tester_sans_cible() -> void:
	print("-- « 1 » sans cible --")
	await _charger(ESSAI)
	_poser(_ennemi, _joueur.global_position + Vector3(0, 0, -1.8))
	await _images(5)
	var mana: int = _combat.stats.mana_courante
	var pv := _pv()
	var parti: bool = _combat.lancer_case(0)
	await _images(60)
	_verifier(not parti and _combat.recharge_restante("coup_puissant") == 0.0 and not _combat.en_action()
		and _combat.stats.mana_courante == mana and _pv() == pv,
		"ennemi à 1,8 m mais pas de cible : ni geste, ni recharge, ni mana, ni dégâts")
	# Cible trop loin, un autre ennemi à portée : pas de report.
	var loin: Node3D = _scene.get_node("Ennemis").get_child(1)
	_poser(loin, _joueur.global_position + Vector3(0, 0, -12))
	await _images(5)
	_ciblage.choisir(loin)
	parti = _combat.lancer_case(0)
	await _images(60)
	_verifier(not parti and _pv() == pv and _combat.recharge_restante("coup_puissant") == 0.0,
		"cible à 12 m, autre ennemi à 1,8 m : « Trop loin », aucun report")
	_ciblage.choisir(_ennemi)
	parti = _combat.lancer_case(0)
	await _images(70)
	_verifier(parti and _pv() == pv - _force("coup_puissant"), "cible à portée : le coup part (PV %d -> %d, attendu -%d)" % [pv, _pv(), _force("coup_puissant")])


func _tester_degats() -> void:
	print("-- Dégâts --")
	await _charger(ESSAI)
	var dragon := float(JSON.parse_string(FileAccess.get_file_as_string(
		"res://scripts/bdd/data/dragon_combat.json"))["points_de_vie"]) / 3.0
	var squelette: int = Catalogue.obtenir_pnj("squelette_guerrier")["points_de_vie"]
	var boss: int = Catalogue.obtenir_pnj("dragon_boss")["points_de_vie"]
	for essai in [["coup_puissant", 80], ["lancer_poignards", 30]]:
		var d: int = Catalogue.obtenir_capacite(essai[0])["degats"]
		_verifier(d == essai[1], "%s : %d dégâts ; squelette (%d PV) %d coups, palier du dragon (%.0f) %d, boss (%d) %d" % [
			essai[0], d, squelette, ceili(float(squelette) / d), dragon, ceili(dragon / d), boss, ceili(float(boss) / d)])


## Tourne la caméra et le héros dans une direction d'où l'on voit l'ennemi posé
## à [param distance] m.
func _degager(distance: float) -> bool:
	for i in 36:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 36.0)
		_poser(_ennemi, _joueur.global_position + direction * distance)
		_pivot.rotation.y = atan2(-direction.x, -direction.z)
		_pivot.aligner_le_heros()
		await _images(8)
		if _combat._en_vue(_ennemi):
			return true
	return false


func _tester_portee() -> void:
	print("-- Portées --")
	await _charger(ESSAI)
	for essai in [["lancer_poignards", 20.0], ["boule_de_feu", 40.0], ["foudre", 40.0]]:
		_verifier(Catalogue.obtenir_capacite(essai[0])["portee"] == essai[1], "%s : portée %.0f m" % essai)
	_verifier(_ciblage._portee_de_perte() > 40.0 and _ciblage._portee_tab() > 40.0,
		"cible perdue au-delà de %.0f m, Tab jusqu'à %.0f m" % [_ciblage._portee_de_perte(), _ciblage._portee_tab()])
	_verifier(await _degager(39.5), "une ligne dégagée de 39,5 m")
	var camera := root.get_camera_3d()
	_verifier(_ciblage.ennemi_sous(camera.unproject_position(_ennemi.global_position + Vector3.UP)) == _ennemi,
		"le clic choisit un ennemi à 39,5 m")
	_ciblage.changer_de_cible()
	_verifier(_ciblage.cible_actuelle() != null, "Tab prend une cible à cette distance")
	# De part et d'autre de chaque portée.
	for essai in [[3, "lancer_poignards", 19.0, 21.0], [4, "boule_de_feu", 39.0, 41.0], [5, "foudre", 39.0, 41.0]]:
		for distance in [essai[2], essai[3]]:
			_neuf()
			await _placer_joueur(PLAINE)
			_verifier(await _degager(distance), "vue dégagée à %.0f m" % distance)
			_ciblage.choisir(_ennemi)
			var mana: int = _combat.stats.mana_courante
			var parti: bool = _combat.lancer_case(essai[0])
			if distance == essai[2]:
				_verifier(parti, "case %d à %.0f m : lancée" % [essai[0] + 1, distance])
			else:
				_verifier(not parti and _combat.stats.mana_courante == mana
					and _combat.recharge_restante(essai[1]) == 0.0,
					"case %d à %.0f m : « Trop loin », ni mana ni recharge" % [essai[0] + 1, distance])
	# Sans cible : la visée automatique garde 20 m.
	_ciblage.perdre()
	await _placer_joueur(PLAINE)
	await _degager(30.0)
	_ciblage.perdre()
	for case in [3, 4, 5]:
		_neuf()
		await _images(8)
		var pv := _pv()
		_combat.lancer_case(case)
		await _images(240)
		_verifier(_pv() == pv, "case %d sans cible : un ennemi à 30 m n'est pas touché" % (case + 1))


func _tester_carte_jeu() -> void:
	print("-- Carte de jeu --")
	# Une partie neuve, créée avec les données de la carte de jeu.
	await _charger(JEU)
	root.get_node("Joueur").reinitialiser()
	await _charger(JEU)
	_verifier(Catalogue.obtenir_capacite("coup_rapide")["degats"] == 25
		and Catalogue.obtenir_capacite("boule_de_feu")["portee"] == 14.0
		and Catalogue.obtenir_capacite("boule_de_feu")["rayon_explosion"] == 2.5
		and _ciblage._portee_de_perte() == 40.0 and _ciblage._portee_tab() == 30.0,
		"dégâts, portées, perte de cible et Tab inchangés")
	_poser(_ennemi, _joueur.global_position + Vector3(0, 0, -1.8))
	await _images(5)
	var pv := _pv()
	_combat.lancer_case(0)
	await _images(60)
	_verifier(_pv() == pv - 25, "« 1 » sans cible frappe toujours (PV %d -> %d)" % [pv, _pv()])


func _touche(code: Key) -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.pressed = appuye
		Input.parse_input_event(touche)
		await process_frame


## La touche 5 sur une cible entourée de squelettes à 1, 2, 2,4 et 3,5 m.
func _tester_explosion() -> void:
	print("-- Boule de feu : la zone --")
	await _charger(ESSAI)
	_verifier(Catalogue.obtenir_capacite("boule_de_feu")["rayon_explosion"] == 5.0, "rayon de 5 m")
	var niveau := float(Catalogue.obtenir_pnj("dragon_boss").get("reglages", {}).get("niveau_eau", -0.55))
	var ennemis := _scene.get_node("Ennemis").get_children()
	for terrain in ["à plat", "en pente au bord du lac"]:
		var centre := PLAINE if terrain == "à plat" else _un_endroit_en_pente(niveau)
		print("     %s : %s" % [terrain, centre])
		for tour in 4:
			_neuf()
			await _placer_joueur(centre)
			if not await _degager(8.0):
				_verifier(false, "%s : pas de vue sur la cible" % terrain)
				continue
			var voisins := {}
			var distances := [1.0, 2.4, 3.5, 4.5]
			for i in 4:
				var voisin: Node3D = ennemis[i + 1]
				# Assez de vie pour encaisser les quatre tours.
				voisin.personnage.definir_pv_max(1000)
				voisin.personnage.modifier_pv(voisin.personnage.obtenir_pv_max() - voisin.personnage.obtenir_pv())
				var angle: float = TAU * (i + tour) / 4.0 + 0.4
				_poser(voisin, _ennemi.global_position + Vector3(sin(angle), 0, cos(angle)) * distances[i])
				voisins[voisin] = distances[i]
			await _images(5)
			_ciblage.choisir(_ennemi)
			var avant := _pv()
			await _touche(KEY_5)
			await _images(160)
			var pris: Array = voisins.keys().map(func(v): return v.personnage.obtenir_pv_max() - v.personnage.obtenir_pv())
			var boule := _force("boule_de_feu")
			_verifier(avant - _pv() == boule and pris.all(func(d): return d == boule),
				"%s : cible %d (attendu %d, sans la zone en plus), voisins %s" % [terrain, avant - _pv(), boule, pris])
			var oublies: Array = []
			for voisin in voisins:
				if voisin.personnage.obtenir_pv() == voisin.personnage.obtenir_pv_max():
					oublies.append("%.1f m (dénivelé %.1f)" % [voisins[voisin],
						voisin.global_position.y - _ennemi.global_position.y])
			_verifier(oublies.is_empty(), "%s, tour %d : les quatre voisins sont blessés %s" % [terrain, tour + 1, oublies])
			for voisin in voisins:
				_poser(voisin, centre + Vector3(60, 0, 60))


## Un gros ennemi compte par le bord de son corps, pas par son centre.
func _tester_gros_ennemi() -> void:
	await _charger(ESSAI)
	root.get_node("Joueur").personnage.perdre_les_niveaux()  # gagnés plus haut : ils changent les dégâts
	_cible_solide()  # morte, elle ferait monter le héros, et la boule suivante viserait le gros
	var gros: Node3D = _scene.get_node("Ennemis").get_child(1)
	gros.rayon_corps = 2.5
	gros.personnage.definir_pv_max(1000)
	for essai in [[6.8, _force("boule_de_feu")], [8.5, 0]]:
		await _viser_de_pres()
		gros.personnage.definir_pv(1000)
		var travers := (_ennemi.global_position - _joueur.global_position).cross(Vector3.UP).normalized()
		_poser(gros, _ennemi.global_position + travers * essai[0])
		await _images(5)
		_combat.lancer_case(4)
		await _images(160)
		var pris: int = 1000 - gros.personnage.obtenir_pv()
		_verifier(pris == essai[1], "centre à %.1f m, bord à %.1f m : %d dégâts (attendu %d)" % [essai[0], essai[0] - 2.5, pris, essai[1]])


## Vise l'ennemi à 8 m, prêt à lancer. Renvoie la mana.
func _viser_de_pres() -> int:
	_combat.interrompre()
	Input.action_release("avancer")
	_neuf()
	await _placer_joueur(PLAINE)
	await _degager(8.0)
	_ciblage.choisir(_ennemi)
	return _combat.stats.mana_courante


## Ni sort, ni mana dépensée, ni recharge, ni barre.
func _rien_parti(mana: int, pv: int, id := "foudre") -> bool:
	return _combat.stats.mana_courante >= mana and _pv() == pv and not _combat.incante() \
		and _combat.recharge_restante(id) == 0.0 and not _combat._barre_incantation.barre.visible


## [param case] : 4 (boule de feu) ou 5 (foudre).
func _tester_incantation(case: int, id: String, duree: float) -> void:
	print("-- %s : incantation de %.1f s --" % [id, duree])
	var images := int(duree * 60)
	await _charger(ESSAI)
	var pv_max: int = _ennemi.personnage.obtenir_pv_max()
	var barre: Control = _combat._barre_incantation.barre
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")

	var mana := await _viser_de_pres()
	_verifier(_combat.lancer_case(case) and _combat.incante() and barre.visible, "le sort se prépare, barre à l'écran")
	await _images(images / 2)
	_verifier(_pv() == pv_max and _combat.stats.mana_courante == mana and barre.value > 0.4 and barre.value < 0.6,
		"à mi-temps : rien n'est parti ni payé, barre à %.0f %%" % (barre.value * 100))
	_verifier(not _combat.lancer_case(0), "aucune autre attaque pendant l'incantation")
	await _images(images / 2 + 3)
	_verifier(not barre.visible and _combat.recharge_restante(id) > 2.5 and _combat.stats.mana_courante < mana,
		"à %.1f s : le sort part, mana prise, la recharge commence (%.2f s)" % [duree, _combat.recharge_restante(id)])
	await _images(images + 60)
	_verifier(_pv() < pv_max, "et touche (PV %d -> %d)" % [pv_max, _pv()])

	# La cible a bougé pendant la préparation : le sort part vers elle.
	mana = await _viser_de_pres()
	_combat.lancer_case(case)
	await _images(20)
	var travers := (_ennemi.global_position - _joueur.global_position).cross(Vector3.UP).normalized()
	_poser(_ennemi, _ennemi.global_position + travers * 5.0)
	var avant := _pv()
	await _images(images + 90)
	_verifier(_pv() < avant, "cible décalée de 5 m pendant l'incantation : touchée (PV %d -> %d)" % [avant, _pv()])

	for action in ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter"]:
		mana = await _viser_de_pres()
		_combat.lancer_case(case)
		await _images(images / 3)
		Input.action_press(action)
		await _images(3)
		var tout_de_suite: bool = not barre.visible and lecteur.current_animation != "combat/Spellcast_Raise"
		Input.action_release(action)
		await _images(images)
		_verifier(tout_de_suite and _rien_parti(mana, pv_max, id), "« %s » pendant l'incantation : annulée aussitôt, ni mana ni recharge" % action)

	mana = await _viser_de_pres()
	Input.action_press("avancer")
	await _images(3)
	var refus: bool = not _combat.lancer_case(case)
	Input.action_release("avancer")
	_verifier(refus and _rien_parti(mana, pv_max, id), "touche de déplacement déjà tenue : l'incantation ne démarre pas")

	mana = await _viser_de_pres()
	_combat.lancer_case(case)
	await _images(images / 3)
	var esquive: bool = _combat.lancer_case(2)
	await _images(images)
	_verifier(esquive and _pv() == pv_max and _combat.recharge_restante(id) == 0.0 and not barre.visible,
		"esquive pendant l'incantation : annulée, l'esquive part")

	mana = await _viser_de_pres()
	_combat.lancer_case(case)
	await _images(images / 3)
	_joueur.tourner(PI / 2.0)
	_pivot.rotation.y += PI / 2.0
	await _images(images)
	_verifier(_combat.recharge_restante(id) > 0.0, "tourner sur place n'annule pas")

	mana = await _viser_de_pres()
	_combat.lancer_case(case)
	await _images(images / 3)
	_poser(_ennemi, _joueur.global_position + (_ennemi.global_position - _joueur.global_position).normalized() * 45.0)
	await _images(images)
	_verifier(_rien_parti(mana, pv_max, id), "cible partie à 45 m : rien ne part, mana gardée")

	mana = await _viser_de_pres()
	_combat.lancer_case(case)
	await _images(images / 3)
	_ennemi.subir_degats(pv_max)
	await _images(images)
	_verifier(_rien_parti(mana, 0, id), "cible morte avant la fin : rien ne part, mana gardée")

	await _charger(ESSAI)
	barre = _combat._barre_incantation.barre
	mana = await _viser_de_pres()
	_combat.lancer_case(case)
	await _images(images / 3)
	_combat.Etourdissement.appliquer(_joueur, 0.5)
	await _images(images + 10)
	_verifier(_rien_parti(mana, pv_max, id), "étourdi : incantation annulée")

	mana = await _viser_de_pres()
	_combat.lancer_case(case)
	await _images(images / 3)
	_combat.tuer()
	await _images(images + 10)
	var retour := _joueur.get_node_or_null("RetourAuSpawn")
	while retour != null and retour.en_cours():
		await process_frame
	# La mort rend le niveau 1 au héros : la vie de l'ennemi suit, mais reste entière.
	_verifier(not _combat.incante() and _pv() == _ennemi.personnage.obtenir_pv_max() and not barre.visible,
		"mort : incantation annulée (PV %d sur %d)" % [_pv(), _ennemi.personnage.obtenir_pv_max()])

	# En vol de combat : la dérive n'annule pas, les touches si.
	await _charger(ESSAI)
	barre = _combat._barre_incantation.barre
	var vol := _joueur.get_node("VolPlane")
	_joueur.global_position = PLAINE + Vector3(0, 25, 0)
	_joueur.reset_physics_interpolation()
	vol.decoller({}, true)
	await _images(120)
	_verifier(vol.en_vol_de_combat(), "en vol de combat")
	for action in ["", "avancer", "descendre"]:
		_neuf()
		_poser(_ennemi, Vector3(_joueur.global_position.x, 0, _joueur.global_position.z - 15))
		await _images(2)
		_ciblage.choisir(_ennemi)
		mana = _combat.stats.mana_courante
		var hauteur := _joueur.global_position.y
		var parti: bool = _combat.lancer_case(case)
		await _images(images / 3)
		if action != "":
			Input.action_press(action)
			await _images(3)
			Input.action_release(action)
		await _images(images + (150 if action == "" else 60))
		if action == "":
			print("MESURE vol %s sans toucher les touches : hauteur %+.2f m, toujours en vol : %s" % [
				id, _joueur.global_position.y - hauteur, vol.en_vol_de_combat()])
			_verifier(parti and _pv() < pv_max, "en vol sans rien toucher : le sort part (PV %d -> %d)" % [pv_max, _pv()])
		else:
			_verifier(parti and _rien_parti(mana, pv_max, id), "en vol, « %s » : annulée" % action)


func _tester_recharges() -> void:
	print("-- Recharges --")
	await _charger(ESSAI)
	var cases: Array = _scene.get_node("Hud").emplacements_sorts
	# Ce que dit le jeu, talents et force des sorts compris : les sorts sont plus rares depuis #1617.
	var voulues: Array = root.get_node("Joueur").personnage.sorts.obtenir_barre().map(func(id: String) -> float:
		return float(root.get_node("Joueur").capacite(id).get("delai_recharge", 0.0)))
	for case in [0, 2, 3, 4, 5]:
		await _viser_de_pres()
		_poser(_ennemi, _joueur.global_position + _joueur.devant() * 1.8)
		await _images(5)
		_ciblage.choisir(_ennemi)
		var id: String = root.get_node("Joueur").personnage.sorts.obtenir_barre()[case]
		var parti: bool = _combat.lancer_case(case)
		if case >= 4:
			await _images(93 if case == 4 else 123)  # la recharge part avec le sort
		var reste: float = _combat.recharge_restante(id)
		var texte: String = cases[case].etiquette_recharge.text
		_verifier(parti and absf(reste - voulues[case]) < 0.1 and texte == "%ds" % ceili(reste),
			"case %d : recharge de %.1f s (reste %.2f, icône « %s »)" % [case + 1, voulues[case], reste, texte])
		await _images(int(voulues[case] * 60) + 5)
		_verifier(_combat.recharge_restante(id) == 0.0 and cases[case].etiquette_recharge.text == "",
			"case %d : prête à nouveau, plus de compte sur l'icône" % (case + 1))


## Secondes tenues en enchaînant tout ce qui est prêt, jusqu'au premier refus
## faute de mana. L'ennemi reste devant ; la mana remonte comme en combat.
func _mesurer_endurance() -> void:
	print("-- Endurance --")
	await _charger(ESSAI)
	var manque := [false]
	_combat.mana_insuffisant.connect(func(_c): manque[0] = true)
	var lancers := [0, 0, 0, 0, 0, 0]
	var images := 0
	var depart: int = _combat.stats.mana_courante
	while not manque[0] and images < 60 * 180:
		if not _combat.en_action():
			_poser(_ennemi, _joueur.global_position + _joueur.devant() * 1.8)
			_ciblage.choisir(_ennemi)
			for case in [5, 4, 3, 0, 2]:
				if _combat.lancer_case(case):
					lancers[case] += 1
					break
		await physics_frame
		images += 1
	print("MESURE endurance : %s après %.0f s (mana %d -> %d), lancers 1 à 6 : %s" % [
		"à court de mana" if manque[0] else "encore de la mana", images / 60.0,
		depart, _combat.stats.mana_courante, lancers])


## Un dash dès qu'il est prêt, pendant une minute, au niveau 1 : la mana suit, avec
## la seule remontée du combat.
func _enchainer_les_dashs() -> void:
	print("-- Dashs enchaînés --")
	await _charger(ESSAI)
	var stats: Node = _combat.stats
	var regeneration: Node = _joueur.get_node("Regeneration")
	root.get_node("Joueur").personnage.modifier_mana(-500)
	var depart: int = stats.mana_courante
	var dashs := 0
	var fin := Engine.get_physics_frames() + 60 * Engine.physics_ticks_per_second
	while Engine.get_physics_frames() < fin:  # replacer le héros prend aussi du temps
		regeneration._temps_calme = 0.0  # toujours en combat
		if _combat.recharge_restante("dash") <= 0.0 and _combat.lancer("dash"):
			dashs += 1
			await _placer_joueur(PLAINE)
		await physics_frame
	var bilan: float = (stats.mana_courante - depart) / 60.0
	# La mana compte (mana_des_sorts.json) : le dash garde un petit prix fixe, se sauver ne
	# coûte presque rien. Une minute de dashs prend au plus 15 % de la barre.
	_verifier(dashs >= 28 and depart - stats.mana_courante <= 0.15 * stats.mana_max,
		"%d dashs en une minute : mana %d -> %d sur %d (%+.1f par seconde, au plus 15 %% de la barre)" % [
		dashs, depart, stats.mana_courante, stats.mana_max, bilan])


## Pente du sol en [param lieu], en degrés.
func _pente(lieu: Vector3) -> float:
	var h := _rayon_sol(lieu)
	return 90.0 if h.is_empty() else rad_to_deg(h.normal.angle_to(Vector3.UP))


## [param eau] : au plus 4 m au-dessus de ce niveau (bord du lac).
func _un_endroit_en_pente(eau := INF) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 60000:
		var p := Vector3(rng.randf_range(-200, 200), 0, rng.randf_range(-200, 200))
		var h := _sol(p).y
		var ok := h > 0.5 if eau == INF else h > eau + 0.3 and h < eau + 4.0
		for d in [Vector3.ZERO, Vector3(4, 0, 0), Vector3(-4, 0, 0), Vector3(0, 0, 4), Vector3(0, 0, -4)]:
			var pente := _pente(p + d)
			ok = ok and pente > (18.0 if eau == INF else 12.0) and pente < 38.0
		if ok:
			return p
	return PLAINE


## Joueur à 10 m/s et squelette à 7 m/s pendant le geste.
func _mesurer_melee() -> void:
	print("-- Coups en mouvement --")
	await _charger(ESSAI)
	for terrain in ["à plat", "en pente"]:
		var centre := PLAINE if terrain == "à plat" else _un_endroit_en_pente()
		print("     %s : %s" % [terrain, centre])
		for case in [0]:
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			var lances := 0
			var touches := 0
			for essai in 32:
				_neuf()
				await _placer_joueur(centre)
				var angle := rng.randf() * TAU
				var vers := Vector3(sin(angle), 0, cos(angle))
				_poser(_ennemi, _joueur.global_position + vers * rng.randf_range(1.0, 2.3))
				# Le joueur passe à côté, recule, fonce ou s'éloigne au hasard.
				_pivot.rotation.y = angle + rng.randf() * TAU
				_pivot.aligner_le_heros()
				Input.action_press("avancer")
				await _images(2)
				_ciblage.choisir(_ennemi)
				var pv := _pv()
				if _combat.lancer_case(case):
					lances += 1
					for i in 66:
						await physics_frame
						var ecart := _joueur.global_position - _ennemi.global_position
						ecart.y = 0.0
						if ecart.length() > 1.5:
							_poser(_ennemi, _ennemi.global_position + ecart.normalized() * 7.0 / 60.0)
					await process_frame
					touches += int(_pv() < pv)
				Input.action_release("avancer")
			print("MESURE mêlée case %d %s : %d touchés sur %d lancés" % [case + 1, terrain, touches, lances])


## Vingt tirs près de la portée (18 m pour les poignards, 38 m sinon) sur un
## squelette qui court à 7 m/s.
func _mesurer_tirs(exiger: bool) -> void:
	print("-- Tirs en bout de portée --")
	await _charger(ESSAI)
	for case in [3, 4, 5]:
		var id: String = root.get_node("Joueur").personnage.sorts.obtenir_barre()[case]
		var lances := 0
		var partis := 0
		var touches := 0
		var distance := 18.0 if case == 3 else 38.0
		for essai in 20:
			_neuf()
			await _placer_joueur(PLAINE)
			if not await _degager(distance):
				break
			var vers := _ennemi.global_position - _joueur.global_position
			vers.y = 0.0
			# En travers, à droite ou à gauche, en biais vers le joueur ou à l'opposé.
			var course := vers.normalized().rotated(Vector3.UP,
				[PI / 2, -PI / 2, PI * 0.75, -PI * 0.75, PI / 4][essai % 5])
			_ciblage.choisir(_ennemi)
			var pv := _pv()
			if _combat.lancer_case(case):
				lances += 1
				var parti := false
				for i in 400:
					await physics_frame
					parti = parti or _combat.recharge_restante(id) > 0.0
					if _pv() < pv:
						break
					_poser(_ennemi, _ennemi.global_position + course * 7.0 / 60.0)
				await process_frame
				partis += int(parti)
				touches += int(_pv() < pv)
		print("MESURE tir case %d à %.0f m : %d touchés, %d partis, %d lancés (20 essais)" % [case + 1, distance, touches, partis, lances])
		if exiger:
			# Un sort à incanter ne part pas si la cible a dépassé la portée
			# pendant la préparation : on juge sur ceux qui sont partis.
			_verifier(lances == 20 and partis >= 8 and touches >= ceili(partis * 0.9),
				"case %d à %.0f m, cible en mouvement : %d touchés sur %d partis" % [case + 1, distance, touches, partis])


## Ce que retire ce sort du héros, tel que le jeu le calcule : sur la carte d'essai, une part
## de son attaque automatique (force_des_sorts.json), et non plus un nombre écrit ici.
func _force(id: String) -> int:
	var joueur: Node = root.get_node("Joueur")
	var c: Dictionary = joueur.capacite(id)
	return joueur.degats_du_sort(int(c["degats"]), c, joueur.personnage.bonus_de_degats())
