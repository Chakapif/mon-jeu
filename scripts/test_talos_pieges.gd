extends SceneTree
## =============================================================================
## test_talos_pieges.gd — Les pièges du labyrinthe et la boule de pierre, de bout en bout
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_talos_pieges.gd
## Après « -- » : pose, signes, geste, sans_armer, talos, heros, neufs. Sans rien : tout.
## Le nouveau combat de Talos est en chantier : l'essai le choisit lui-même (/talos chasse).

const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Chasse := preload("res://scripts/mondes/talos/chasse.gd")
const Piege := preload("res://scripts/mondes/labyrinthe/piege.gd")

var _echecs := 0
var _heros: CharacterBody3D
var _lieu: Node3D
var _murs: Node3D
var _talos: Chasse
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les pièges du labyrinthe ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var recus := OS.get_cmdline_user_args()
	var parties := {"pose": _pose, "signes": _signes, "geste": _geste, "sans_armer": _sans_armer, "talos": _sous_talos, "heros": _sous_le_heros, "neufs": _neufs}
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn":
		await process_frame
	await _pas(10)
	_heros = current_scene.get_node("Player")
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde labyrinthe")
	await _attendre(func() -> bool: return passage.ailleurs() and not passage._en_route, 40.0)
	_lieu = passage.monde
	if _lieu != null:
		Commandes.executer("/talos chasse")
		_talos = _lieu.combat as Chasse
	if _talos == null:
		_verifier(false, "/monde labyrinthe puis /talos chasse posent le nouveau combat")
		quit(1)
		return
	_murs = _lieu.murs
	# Talos ne frappe ni ne lance rien pendant l'essai, et les murs ne bougent que quand l'essai
	# les fait mugir : un coup reçu interrompt un geste, et c'est la chaîne du piège qu'on regarde
	# ici (ses coups ont leur essai, test_talos_chasse).
	physics_frame.connect(func() -> void:
		if is_instance_valid(_talos):
			_talos._avant_coup = 9999.0
			_lieu._avant = 9999.0)
	for partie: String in parties:
		if partie in recus or not parties.keys().any(func(p: String) -> bool: return p in recus):
			await parties[partie].call()
	_personnage().immortel = false
	Commandes.executer("/monde")
	_verifier(await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 15.0), "/monde ramène sur la carte")
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _pas(combien: int) -> void:
	for i in combien:
		await physics_frame


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _placer(ou: Vector3) -> void:
	_heros.global_position = ou + Vector3.UP * 0.1
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()


func _journal(texte: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return texte in l)


# Le combat à neuf, les murs immobiles, cinq pièges posés ; Talos ne frappe pas de lui-même.
func _recommencer() -> void:
	_personnage().immortel = true
	_personnage().restaurer_tout()
	_placer(_lieu.to_global(Vector3(0.0, _lieu.hauteur(0.0, -70.0), -70.0)))
	_lieu.rythme_des_murs = 9999.0
	_lieu._avant = 9999.0
	await _attendre(func() -> bool: return not _murs.en_mouvement(), 10.0)
	_lignes.clear()
	_talos.recommencer()
	_lieu.rythme_des_murs = 9999.0
	_lieu._avant = 9999.0
	await _attendre(func() -> bool: return not _talos.pieges.pieges.is_empty(), 5.0)
	await _pas(3)


func _mugir() -> void:
	_murs.mugir()
	await _attendre(func() -> bool: return _murs.en_mouvement(), 2.0)
	await _attendre(func() -> bool: return not _murs.en_mouvement(), 12.0)
	await _pas(5)


func _a_la_cale(piege: Piege) -> Vector3:
	return piege.geste.global_position + piege.sens() * 0.9


func _armer(piege: Piege) -> bool:
	_placer(_a_la_cale(piege))
	await _pas(3)
	var parti: bool = piege.geste.clic_droit()
	var fait := parti and await _attendre(func() -> bool: return piege.etat == Piege.Etat.ARME, float(piege.commun["geste_s"]) + 1.0)
	if not fait:
		print("    geste %s ; le héros à %.1f m du geste, %d PV sur %d ; Talos %s à %.0f m ; derniers mots du journal :" % [
			"commencé mais pas fini" if parti else "refusé", _heros.global_position.distance_to(piege.geste.global_position),
			_personnage().obtenir_pv(), _personnage().obtenir_pv_max(), Chasse.Etat.keys()[_talos.etat],
			_lieu.to_local(_heros.global_position).distance_to(Vector3(_talos.ici().x, 0.0, _talos.ici().y))])
		for ligne in _lignes.slice(-8):
			print("      " + ligne.left(160))
	return fait


# La case d'où Talos arrive : celle d'après la dalle, de l'autre côté de l'impasse.
func _au_dela(piege: Piege) -> Vector2:
	for case: int in _murs.voisines(piege.place[1]):
		if case != piege.place[0]:
			return _murs.milieu(case)
	return _murs.milieu(piege.place[1])


# --- Cinq pièges pour commencer, dans des couloirs qui ne bougent plus --------------------

func _pose() -> void:
	print("-- La pose")
	await _recommencer()
	var pieges: Array = _talos.pieges.pieges
	_verifier(pieges.size() == int(_talos.pieges.reglages["nombre"]) and _talos.pieges.neufs().size() == pieges.size(),
		"le combat commence avec %d pièges neufs" % pieges.size())
	_verifier(_journal("[piege] la boule de pierre se dévoile"), "au journal : chaque piège qui se dévoile")
	_verifier(_journal("à l'écran : " + str(_talos.pieges.reglages["textes"]["debut"])), "l'écran dit quoi chercher : « %s »" % _talos.pieges.reglages["textes"]["debut"])
	var impasses := pieges.all(func(p: Piege) -> bool: return _murs.voisines(p.place[0]) == [p.place[1]] and _murs.salle(p.place[0]) == "" and _murs.salle(p.place[1]) == "")
	_verifier(impasses, "chacun a son mécanisme au fond d'une impasse de couloir, sa dalle dans la case d'après")
	var ici := _lieu.to_local(_heros.global_position)
	_verifier(pieges.all(func(p: Piege) -> bool: return p.position.distance_to(ici) >= float(p.commun["loin_du_heros_m"])), "aucun ne sort de terre près du héros")
	var gelees: Dictionary = _lieu._cases_du_fil()
	_verifier(pieges.all(func(p: Piege) -> bool: return gelees.has(p.place[0]) and gelees.has(p.place[1])),
		"leurs %d cases sont gelées : les murs les lisent, avec la route de Talos (%d en tout)" % [pieges.size() * 2, gelees.size()])
	var avant: Array = _murs.passages.map(func(p: RefCounted) -> bool: return p.ouvert)
	for k in 4:
		await _mugir()
	var apres: Array = _murs.passages.map(func(p: RefCounted) -> bool: return p.ouvert)
	var changes := 0
	for i in avant.size():
		changes += 1 if avant[i] != apres[i] else 0
	_verifier(changes > 20, "quatre mugissements : %d murs ont changé ailleurs" % changes)
	_verifier(pieges.all(func(p: Piege) -> bool: return is_instance_valid(p) and _murs.voisines(p.place[0], true) == [p.place[1]]),
		"le couloir d'un piège neuf n'a pas bougé : toujours une impasse ouverte sur sa dalle")


# --- Trois états qui se lisent de loin, et la dalle au sol -------------------------------

func _signes() -> void:
	print("-- Les signes")
	await _recommencer()
	var piege: Piege = _talos.pieges.pieges[0]
	var signe: Dictionary = piege.commun["signe"]
	var haut: float = (piege._mat.mesh as CylinderMesh).height
	_verifier(haut > _murs.haut + 2.0, "le mât dépasse les murs : %.1f m contre %.1f" % [haut, _murs.haut])
	_verifier(piege._disque.visible and piege._metal.emission == Color.BLACK and piege._lampe.light_energy == 0.0, "à armer : le disque de bronze nu, rien ne luit")
	var dalle: Vector3 = piege.get_node("Dalle").global_position
	_verifier(piege.sur_la_dalle(dalle) and not piege.sur_la_dalle(dalle + piege.global_basis.x * 3.0) and piege._dalle.visible,
		"la dalle se voit au sol, au milieu du couloir ; on passe à côté, le long du mur")
	piege._sur_geste_fait()
	var lueur: Color = piege._metal.emission
	_verifier(lueur.g > lueur.r * 2.0 and lueur.b > lueur.r * 2.0 and piege._lampe.light_energy > 0.0 and piege._cadre.emission == lueur,
		"armé : le disque et le cadre de la dalle luisent, turquoise (%s)" % lueur)
	piege.finir()
	_verifier(not piege._disque.visible and is_equal_approx((piege._mat.mesh as CylinderMesh).height, float(signe["brise_m"])) and piege._metal.emission == Color.BLACK,
		"usé : le mât brisé, sans disque, éteint")
	_verifier(piege.raison_du_refus() == piege.texte("use"), "un clic sur un piège usé dit pourquoi rien ne se passe : « %s »" % piege.raison_du_refus())


# --- Le geste de deux secondes, à la main --------------------------------------------------

func _geste() -> void:
	print("-- Le geste")
	await _recommencer()
	var piege: Piege = _talos.pieges.pieges[0]
	_placer(_a_la_cale(piege) + piege.sens() * 12.0)
	await _pas(3)
	_verifier(not piege.geste.clic_droit() and piege.etat == Piege.Etat.A_ARMER, "de loin, rien : il faut être au contact")
	_placer(_a_la_cale(piege))
	await _pas(3)
	_verifier(piege.geste.clic_droit() and piege.geste.en_cours, "au contact, clic droit : le héros s'y met")
	await _pas(40)
	_personnage().immortel = false
	_personnage().modifier_pv(-5)
	await _pas(3)
	_personnage().immortel = true
	_verifier(not piege.geste.en_cours and piege.etat == Piege.Etat.A_ARMER, "un coup reçu interrompt le geste : le piège n'est pas armé")
	_verifier(_journal("[refus]") and _journal(piege.texte("frappe").left(20).to_lower()), "et l'écran dit pourquoi : « %s »" % piege.texte("frappe"))
	var debut := 0
	_verifier(piege.geste.clic_droit(), "il recommence")
	while piege.etat != Piege.Etat.ARME and debut < 600:
		await physics_frame
		debut += 1
	_verifier(piege.etat == Piege.Etat.ARME and debut < 130, "le geste tenu jusqu'au bout arme le piège (%.1f s de plus)" % (debut / 60.0))
	_verifier(_journal("[piege] la boule de pierre est armé"), "au journal : le piège est armé")
	_verifier(not piege.geste.clic_droit() and piege.geste.raison_du_refus() == piege.texte("deja_arme"), "un clic de plus dit qu'il est armé : « %s »" % piege.geste.raison_du_refus())
	_verifier(_talos.etat != Chasse.Etat.GENOU and piege.etat == Piege.Etat.ARME, "rien ne part tant que personne ne marche sur la dalle")


# --- Pas armé, il ne fait rien ---------------------------------------------------------------

func _sans_armer() -> void:
	print("-- Sans l'armer")
	await _recommencer()
	var piege: Piege = _talos.pieges.pieges[0]
	_placer(_a_la_cale(piege))
	_talos.poser_en(_au_dela(piege), 0.0)
	var dalle: Vector3 = piege.get_node("Dalle").global_position
	var dessus := [false]
	await _attendre(func() -> bool:
		dessus[0] = dessus[0] or _talos.pieds_poses().any(func(p: Vector3) -> bool: return piege.sur_la_dalle(p, 0.6))
		return _lieu.to_local(dalle).distance_to(Vector3(_talos.ici().x, _lieu.to_local(dalle).y, _talos.ici().y)) < 1.0, 30.0)
	await _pas(120)
	_verifier(dessus[0], "Talos, attiré par le héros au fond de l'impasse, pose le pied sur la dalle")
	_verifier(piege.etat == Piege.Etat.A_ARMER and _talos.etat != Chasse.Etat.GENOU, "le piège n'est pas armé : rien ne part")


# --- Armé : Talos marche dessus, la boule part, il tombe à genoux ---------------------------

func _sous_talos() -> void:
	print("-- Sous Talos")
	await _recommencer()
	var piege: Piege = _talos.pieges.pieges[0]
	_verifier(await _armer(piege), "le héros retire la cale : le piège est armé")
	_verifier(_journal("à l'écran : Piège armé") and _journal(str(piege.fiche["conseil"])), "l'écran dit quoi faire ensuite : attirer Talos, et s'écarter de la boule")
	# Il s'écarte : contre le mur, à côté de la boule, toujours au fond de l'impasse.
	_placer(piege.to_global(Vector3(-2.7, 0.0, 0.0)))
	_talos.poser_en(_au_dela(piege), 0.0)
	var pv: Callable = func() -> int: return _talos.cible.personnage.obtenir_pv()
	_verifier(await _attendre(func() -> bool: return piege.etat != Piege.Etat.ARME, 30.0) and piege.parti_sous == "Talos",
		"le héros au fond de l'impasse, Talos vient à lui et marche sur la dalle : le piège part (%s)" % piege.parti_sous)
	_verifier(await _attendre(func() -> bool: return _talos.etat == Chasse.Etat.GENOU, 6.0), "la boule dévale le couloir et lui fauche les jambes : il tombe à genoux")
	_verifier(_journal("[piege] la boule de pierre part sous Talos") and _journal("[piege] la boule de pierre a pris Talos")
		and _journal("[talos] la boule de pierre : il tombe à genoux"), "au journal : le piège part, il prend Talos, Talos tombe à genoux")
	await _pas(5)
	_verifier(piege.etat == Piege.Etat.USE and not is_instance_valid(piege.boule) and _journal("[piege] la boule de pierre est usé"), "le piège est usé : il ne sert qu'une fois")
	_verifier(piege.cases.is_empty() and not _talos.pieges.cases_gelees().has(piege.place[0]), "il ne gèle plus ses cases : ses murs bougeront de nouveau")
	_verifier(_talos.signe.allume and _talos.vulnerable(), "le signe blanc « frappe maintenant » est allumé")
	var avant: int = pv.call()
	_talos.cible.subir_degats(500)
	_verifier(avant - pv.call() == 500, "à genoux, un coup de 500 en vaut %d : dégâts pleins" % (avant - pv.call()))
	_verifier(await _attendre(func() -> bool: return _talos.etat == Chasse.Etat.MARCHE, float(_talos.chasse["genoux_s"]) + 1.0) and _talos.releves == 1,
		"après %.0f s il se relève" % float(_talos.chasse["genoux_s"]))
	_verifier(_journal("la boule lui fauche les jambes") and _personnage().obtenir_pv() == _personnage().obtenir_pv_max(), "le héros, écarté contre le mur à côté de la boule, n'a rien reçu")


# --- Armé : c'est le héros qui marche dessus --------------------------------------------------

func _sous_le_heros() -> void:
	print("-- Sous le héros")
	await _recommencer()
	var piege: Piege = _talos.pieges.pieges[0]
	_verifier(await _armer(piege), "le piège est armé")
	_personnage().immortel = false
	_personnage().restaurer_tout()
	var dalle: Vector3 = piege.get_node("Dalle").global_position
	_placer(dalle + piege.global_basis.x * 2.9)
	await _pas(20)
	_verifier(piege.etat == Piege.Etat.ARME, "le long du mur, à côté de la dalle, le héros passe sans rien déclencher")
	_placer(dalle)
	_verifier(await _attendre(func() -> bool: return piege.etat != Piege.Etat.ARME, 3.0) and piege.parti_sous == "le héros", "sur la dalle, le piège part aussi sous le héros")
	_verifier(await _attendre(func() -> bool: return piege.etat == Piege.Etat.USE, 45.0), "la boule finit sa course et le piège est usé")
	var part := 1.0 - float(_personnage().obtenir_pv()) / _personnage().obtenir_pv_max()
	_personnage().immortel = true
	_verifier(part > 0.1 and part < 0.3 and _personnage().obtenir_pv() > 0, "resté sur la dalle, le héros est écrasé : %.0f %% de sa vie (le rocher du jeu)" % (part * 100.0))
	_verifier(_talos.etat != Chasse.Etat.GENOU and not piege.a_pris_talos and int(_talos.compte.get("genoux", 0)) == 0, "Talos n'est pas tombé : le piège est perdu")
	_verifier(_journal("[piege] la boule de pierre part sous le héros") and _journal("est usé, sans avoir pris Talos"), "au journal : parti sous le héros, usé sans avoir pris Talos")


# --- Jamais à court ----------------------------------------------------------------------------

func _neufs() -> void:
	print("-- Des neufs quand les murs bougent")
	await _recommencer()
	var tous: Array = _talos.pieges.pieges.duplicate()
	for piege: Piege in tous.slice(0, tous.size() - 1):
		if piege.has_method("_eclater"):
			piege.call("_eclater")
		else:
			piege.finir()
		piege.use_depuis = 999.0
	_verifier(_talos.pieges.neufs().size() == 1, "quatre pièges usés : il en reste un neuf")
	_lignes.clear()
	await _mugir()
	_verifier(_talos.pieges.neufs().size() >= int(_talos.pieges.reglages["neufs_au_moins"]), "les murs ont bougé : il y en a de nouveau %d neufs" % _talos.pieges.neufs().size())
	_verifier(_journal("[piege] la boule de pierre se dévoile"), "au journal : un piège neuf se dévoile")
	_verifier(tous.slice(0, tous.size() - 1).all(func(p: Variant) -> bool: return not is_instance_valid(p) or p.is_queued_for_deletion()), "les pièges usés sont rentrés sous terre")
	for k in 4:
		await _mugir()
	_verifier(_talos.pieges.neufs().size() <= int(_talos.pieges.reglages["nombre"]) and _talos.pieges.neufs().size() >= 3,
		"de mouvement en mouvement, il en revient, jamais plus de %d : %d neufs" % [int(_talos.pieges.reglages["nombre"]), _talos.pieges.neufs().size()])
