extends SceneTree
## La plateforme de la terre : le Ver géant, joué par le vrai héros.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_terre.gd
## Une partie seulement : ajouter « -- modele », « sol », « dos », « ventre », « fantome »,
## « passif », « combat » ou « branchement ». Code de sortie 1 si un test échoue.

const SCENE := "res://scenes/boss_final/terre/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/terre/fantome.tscn"
const PhaseSol := preload("res://scripts/boss_final/terre/phase_sol.gd")
const PhaseVentre := preload("res://scripts/boss_final/terre/phase_ventre.gd")
const Butin := preload("res://scripts/butin.gd")
const ButinJoueur := preload("res://scripts/butin_joueur.gd")
const NoeudRacines := preload("res://scripts/boss_final/terre/noeud_racines.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const IMAGE := 1.0 / 60.0
const LIEU := Vector3(0.0, 600.0, 0.0)
const ACQUIS := ["air", "eau", "feu"]
const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const E := PhaseSol.Etape

var _monde: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _plateforme: Node3D
var _punitions: Array = []  # "esprit.erreur" dans l'ordre
var _instants: Array = []   # quand chacune a commencé
var _conseils: Array = []
var _temps := 0.0
var _appui := 0.0           # quand la touche de saut a été enfoncée
var _echecs := 0
var _journal := false


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	seed(_graine())
	var choix := OS.get_cmdline_user_args()
	var parties := {"modele": _tester_le_modele, "sol": _tester_le_sol, "dos": _tester_le_dos, "ventre": _tester_le_ventre,
		"fantome": _tester_le_fantome, "passif": _tester_sans_rien_faire, "combat": _tester_le_combat,
		"branchement": _tester_le_branchement}
	var tout := not parties.keys().any(func(nom: String) -> bool: return nom in choix)
	for nom: String in parties:
		if tout or nom in choix:
			print("=== ", nom, " ===")
			await parties[nom].call()
	_lacher()
	_monde.free()
	await _images(5)
	print("Terminé : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Le sable tombe au hasard : « graine=3 » rejoue un autre tirage.
func _graine() -> int:
	for mot in OS.get_cmdline_user_args():
		if mot.begins_with("graine="):
			return int(mot.trim_prefix("graine="))
	return 1


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


# --- Outils ------------------------------------------------------------------------

func _monter(rang := 0, avec_plateforme := true) -> void:
	_lacher()
	if _monde != null:
		_monde.free()
	var modele = root.get_node("Joueur")
	modele.reinitialiser()
	var arme := Butin.cle("epee", ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS), modele.personnage.obtenir_niveau())
	modele.personnage.equipement.equiper_objet("arme", arme)
	modele.personnage.restaurer_tout()
	_monde = Node3D.new()
	root.add_child(_monde)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	_combat = _joueur.get_node("CombatJoueur")
	# La vraie fouille du jeu : à chaque image, elle lit tous les ennemis morts.
	var fouille := ButinJoueur.new()
	fouille._joueur = _joueur
	_monde.add_child(fouille)
	_joueur.vitesse = 10.0
	_punitions = []
	_instants = []
	_conseils = []
	if not avec_plateforme:
		return
	_plateforme = load(SCENE).instantiate()
	_plateforme.position = LIEU
	_monde.add_child(_plateforme)
	_joueur.global_position = _plateforme.arrivee().origin
	_joueur.reset_physics_interpolation()
	await _images(3)
	_plateforme.demarrer([_joueur], ACQUIS)
	_noter(_plateforme.punitions)
	_plateforme.conseil_donne.connect(func(erreur: String) -> void: _conseils.append(erreur))
	if rang > 0:
		_plateforme.phase.arreter()
		_plateforme._phases[0].montrer_l_ile(false)
		_plateforme._commencer_la_phase(rang)


func _noter(punitions: Punitions) -> void:
	punitions.commencee.connect(func(_j, esprit: String, erreur: String, majeure: bool) -> void:
		_punitions.append(esprit + "." + erreur)
		_instants.append(_temps)
		if _journal:
			print("    %.1f s : %s.%s%s" % [_temps, esprit, erreur, " (majeure)" if majeure else ""]))


func _images(n: int) -> void:
	for i in n:
		_temps += IMAGE
		await physics_frame
		if _temps - _appui > 0.04:
			Input.action_release("sauter")


## Attend que [param condition] soit vraie, au plus [param limite] secondes.
## [param agir] est appelée à chaque image.
func _attendre(condition: Callable, limite: float, agir := Callable()) -> bool:
	var fin := _temps + limite
	while _temps < fin:
		if condition.call():
			return true
		if agir.is_valid():
			agir.call()
		await _images(1)
	return condition.call()


func _vie() -> float:
	return float(_combat.stats.pv_courants) / _combat.stats.pv_max


func _soigner() -> void:
	root.get_node("Joueur").personnage.restaurer_tout()


## Plus de punition ni de protection, et la vie pleine.
func _repartir_propre() -> void:
	await _attendre(func() -> bool: return not _plateforme.punitions.en_cours(_joueur) \
		and not _plateforme.punitions.protege(_joueur) and not _plateforme.porte(_joueur), 12.0, _sans_faute)
	_soigner()
	_combat._recharges.clear()
	_punitions.clear()
	_instants.clear()


func _lacher() -> void:
	for touche in ["avancer", "sauter"]:
		Input.action_release(touche)


func _courir_vers(point: Vector3) -> void:
	var vers := point - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	Input.action_press("avancer")


# Un appui ne compte qu'à l'image suivante : la touche reste enfoncée un instant,
# et c'est _images() qui la relâche.
func _sauter() -> void:
	if _joueur.is_on_floor() and not Input.is_action_pressed("sauter"):
		Input.action_press("sauter")
		_appui = _temps


# Tourner en rond, sans s'éloigner : ce que demande le grondement.
func _pietiner() -> void:
	_joueur.cap += 0.12
	Input.action_press("avancer")


# --- Sous nos pieds ---------------------------------------------------------------------

func _sol() -> Node3D:
	return _plateforme.phase


## Mène à l'étape voulue sans faute : on court quand il gronde, on se fige après.
func _jusqu_a(etape: int, attaque := "") -> bool:
	return await _attendre(func() -> bool:
		return _sol().etape == etape and (attaque == "" or _sol()._attaque == attaque), 40.0,
		_sans_faute)


# Obéir au Ver : courir quand il gronde, se figer quand il écoute, fuir le rond.
func _sans_faute() -> void:
	if _plateforme.rang != 0:
		_lacher()
		return
	match _sol().etape:
		E.GRONDE:
			if _sol()._attaque == "queue" and _sol()._temps > 1.6:
				_combat.lancer("blocage")
			_courir_sans_risque()
		E.TRAQUE:
			_courir_vers(LIEU if _joueur.global_position.distance_to(LIEU) > 8.0 else LIEU + Vector3.BACK * 14.0)
			if _sol()._fige:
				_combat._recharges.clear()
				_combat.lancer("dash")
		_:
			_lacher()


# Au milieu de l'île, loin des colonnes, des trous et du sable.
func _courir_sans_risque() -> void:
	if _joueur.global_position.distance_to(LIEU) > 6.0:
		_courir_en_evitant(LIEU)
	else:
		_courir_en_evitant(_joueur.global_position + _joueur.devant().rotated(Vector3.UP, 0.12) * 3.0)


# Vers [param but], par la direction la plus proche qui ne traverse ni trou ni sable.
func _courir_en_evitant(but: Vector3) -> void:
	var ici := _joueur.global_position
	var vers := but - ici
	vers.y = 0.0
	vers = vers.normalized()
	for i in 17:
		var essai := vers.rotated(Vector3.UP, ceilf(i / 2.0) * (1.0 if i % 2 == 0 else -1.0) * TAU / 16.0)
		if [1.0, 2.0, 3.0].all(func(pas: float) -> bool: return _danger_en(ici + essai * pas).is_empty()):
			_courir_vers(ici + essai * 3.0)
			return
	# Dedans : au plus court.
	var danger := _danger_en(ici)
	var loin: Vector3 = ici - danger.get("centre", ici - vers)
	loin.y = 0.0
	_courir_vers(ici + (loin.normalized() if loin.length() > 0.1 else vers) * 3.0)


# Une île neuve : les trous des essais d'avant ne comptent pas.
func _reboucher_tout() -> void:
	for ancien in _sol().trous.duplicate():
		_sol()._reboucher(ancien)


# Le trou ou le sable à cet endroit, ou {}. Le sable compte un peu avant de tomber.
func _danger_en(point: Vector3) -> Dictionary:
	for trou: Dictionary in _sol().trous:
		if _sol().a_plat(point, trou["centre"]) < float(_sol().reglages["trou_rayon"]) + 0.4:
			return trou
	for flaque: Dictionary in _sol().flaques:
		if flaque["reste"] < float(_sol().reglages["sable_reste_s"]) + 0.9 \
				and _sol().a_plat(point, flaque["centre"]) < float(_sol().reglages["sable_rayon"]) + 0.5:
			return flaque
	return {}


## Les modèles de « terre.json » prennent la taille des formes simples ; le dos où
## l'on court reste une forme simple.
func _tester_le_modele() -> void:
	await _monter(0, false)
	var fiche: Dictionary = ReglagesBossFinal.lire("terre")["ver"]
	for nom in ["modele_tete", "modele_anneau"]:
		_verifier(ResourceLoader.exists(str(fiche[nom])), "%s : %s" % [nom, fiche[nom]])
	var anneau := _boite(Formes.anneau(2.0, 3.0))
	_verifier(absf(anneau.size.z - 3.0) < 0.6 and anneau.size.x > 3.6 and anneau.size.x < 5.2,
		"un anneau de 2 m de rayon et 3 m de long (%v)" % anneau.size)
	_verifier(absf(anneau.get_center().z) < 0.3, "centré sur son milieu")
	var tete := _boite(Formes.tete(2.0))
	_verifier(tete.size.x > 3.6 and tete.size.x < 6.0, "une tête de 2 m de rayon (%v)" % tete.size)
	_verifier(tete.end.z > -tete.position.z, "la gueule vers +Z")
	var dos := Formes.anneau(2.0, 3.0, 1.0)
	_verifier(dos.find_children("*", "MeshInstance3D", true, false).all(
		func(m: MeshInstance3D) -> bool: return m.mesh is PrimitiveMesh), "son dos, où l'on court, garde la forme simple")
	dos.free()


# L'encombrement de [param piece], qui est libérée.
func _boite(piece: Node3D) -> AABB:
	_monde.add_child(piece)
	var boite := AABB()
	var premiere := true
	for maille: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		var ici := maille.global_transform * maille.get_aabb()
		boite = ici if premiere else boite.merge(ici)
		premiere = false
	piece.free()
	return boite


func _tester_le_sol() -> void:
	await _monter()
	var entendus := []
	var jaillis := []
	_sol().bruit_entendu.connect(func(_j) -> void: entendus.append(_temps))
	_sol().jailli.connect(func(p) -> void: jaillis.append(p))

	# Le silence respecté, puis un sort incanté pendant l'écoute.
	await _jusqu_a(E.ECOUTE)
	_lacher()
	_verifier(_plateforme.ver.touchable, "il écoute : sa tête sort, on peut le frapper")
	var vie_avant: int = _plateforme.ver.personnage.obtenir_pv()
	var incante := [false]
	var suite := await _attendre(func() -> bool: return _sol().etape != E.ECOUTE, 4.0, func() -> void:
		if not incante[0]:
			incante[0] = _combat.lancer("foudre"))
	_verifier(suite and _sol().etape == E.GRONDE and entendus.is_empty(), "sans un pas, il n'entend rien et repart")
	_verifier(incante[0], "un sort a été incanté pendant l'écoute sans faire de bruit")
	await _images(5)
	_verifier(_plateforme.ver.personnage.obtenir_pv() <= vie_avant, "les coups pendant l'écoute comptent (%d -> %d)" \
		% [vie_avant, _plateforme.ver.personnage.obtenir_pv()])
	_verifier(_punitions.is_empty(), "aucune punition jusqu'ici (%s)" % [_punitions])

	# Bouger pendant l'écoute, puis s'écarter au dash. Un tour sans attaque : un héros
	# déjà puni par le sable ne s'entend pas.
	await _jusqu_a(E.GRONDE, "rien")
	await _attendre(func() -> bool: return not _plateforme.punitions.en_cours(_joueur), 3.0, _sans_faute)
	await _jusqu_a(E.ECOUTE)
	# Loin des colonnes, et de l'autre côté du Ver.
	var loin: Vector3 = LIEU - _plateforme.ver.global_position
	loin.y = 0.0
	_plateforme.poser(_joueur, LIEU + (loin.normalized() if loin.length() > 0.1 else Vector3.RIGHT) * 4.0)
	_punitions.clear()
	entendus.clear()
	jaillis.clear()
	var bruit := await _attendre(func() -> bool: return not entendus.is_empty(), 3.0, _pietiner)
	_verifier(bruit, "bouger pendant l'écoute : il entend")
	var debut := _temps
	await _attendre(func() -> bool: return _sol()._fige, 5.0, _pietiner)
	_combat._recharges.clear()
	_combat.lancer("dash")
	await _attendre(func() -> bool: return not jaillis.is_empty(), 3.0)
	_verifier(absf(_temps - debut - 2.5) < 0.1, "il jaillit 2,5 s après le bruit (%.2f s)" % (_temps - debut))
	_verifier(not "air.jaillissement" in _punitions, "au dash, on lui échappe")
	_verifier(_sol().trous.size() == 1, "sa sortie laisse un trou")

	# Bouger et rester dessus.
	await _repartir_propre()
	await _jusqu_a(E.ECOUTE)
	jaillis.clear()
	var haut := [0.0]
	await _attendre(func() -> bool: return not jaillis.is_empty(), 6.0, func() -> void:
		if _sol().etape == E.ECOUTE:
			_pietiner()
		else:
			_lacher())
	var pv := _vie()
	await _attendre(func() -> bool: return haut[0] > 1.0 and _joueur.is_on_floor(), 4.0, func() -> void:
		haut[0] = maxf(haut[0], _joueur.global_position.y - LIEU.y)
		if haut[0] > 3.0:
			_courir_vers(_sol()._point + Vector3(8.0, 0.0, 0.0)))
	_verifier(_punitions == ["air.jaillissement"], "resté dessus : le vent (%s)" % [_punitions])
	_verifier(absf(1.0 - pv - 0.15) < 0.02, "mineure : 15 %% de vie (%d %%)" % roundi((1.0 - pv) * 100.0))
	_verifier(haut[0] > 6.0, "il est lancé en l'air (%.1f m)" % haut[0])
	_verifier(not _sol()._tombes.has(_joueur) and _joueur.global_position.y > LIEU.y - 0.5,
		"il a choisi où retomber, à côté du trou")

	# Le même, qui ne fait rien en l'air : jamais dans le trou d'où il vient.
	await _repartir_propre()
	await _jusqu_a(E.GRONDE, "rien")
	await _jusqu_a(E.ECOUTE)
	_reboucher_tout()
	jaillis.clear()
	await _attendre(func() -> bool: return not jaillis.is_empty(), 6.0, func() -> void:
		if _sol().etape == E.ECOUTE:
			_pietiner()
		else:
			_lacher())
	_lacher()
	await _images(30)
	await _attendre(func() -> bool: return _joueur.is_on_floor(), 4.0)
	await _images(20)
	_verifier(_punitions == ["air.jaillissement"] and absf(_joueur.global_position.y - LIEU.y) < 0.2,
		"projeté sans rien faire : le trou est rebouché sous lui (%s, %.2f m)" % [_punitions, _joueur.global_position.y - LIEU.y])

	# Rester sur place pendant le grondement.
	await _repartir_propre()
	await _jusqu_a(E.GRONDE, "rien")
	_lacher()
	await _attendre(func() -> bool: return not _punitions.is_empty(), 2.4)
	_verifier(_punitions == ["feu.racines"], "immobile pendant le grondement : les racines (%s)" % [_punitions])

	# Le sable.
	await _repartir_propre()
	await _jusqu_a(E.GRONDE, "sable")
	await _attendre(func() -> bool: return not _punitions.is_empty(), 5.0, func() -> void:
		var flaque: Dictionary = _sol().flaques[0] if not _sol().flaques.is_empty() else {}
		if flaque.is_empty():
			return
		var autour: Vector3 = _joueur.global_position - flaque["centre"]
		if autour.length() > 1.5:
			_courir_vers(flaque["centre"])
		else:
			_pietiner())
	_verifier(_punitions == ["eau.sable"], "dans le sable : l'Esprit de l'eau (%s)" % [_punitions])
	_verifier(_plateforme.gestes.etourdi(_joueur), "englué : 2 s étourdi")

	# La queue, parée puis non.
	await _repartir_propre()
	await _jusqu_a(E.GRONDE, "queue")
	await _attendre(func() -> bool: return _sol().etape == E.ECOUTE, 4.0, func() -> void:
		_courir_sans_risque()
		if _sol()._temps > 1.6:
			_combat.lancer("blocage"))
	_verifier(_punitions.is_empty(), "la queue, bouclier levé : rien")
	_lacher()
	await _repartir_propre()
	await _jusqu_a(E.GRONDE, "queue")
	await _attendre(func() -> bool: return _sol().etape == E.ECOUTE, 4.0, _courir_sans_risque)
	_verifier(_punitions == ["air.queue"], "la queue, sans parer (%s)" % [_punitions])

	# Tomber dans un trou.
	await _repartir_propre()
	await _jusqu_a(E.GRONDE, "rien")
	_reboucher_tout()
	_sol()._creuser(_sol()._au_sol(LIEU + Vector3(0.0, 0.0, -6.0)))
	var trou: Dictionary = _sol().trous[-1]
	await _attendre(func() -> bool: return not _punitions.is_empty(), 5.0, func() -> void:
		_courir_vers(trou["centre"]))
	_lacher()
	_verifier(_punitions == ["terre.trou"], "tombé dans un trou : l'Esprit de la terre (%s)" % [_punitions])
	_verifier(absf(1.0 - _vie() - 0.25) < 0.02, "majeure : 25 %% de vie (%d %%)" % roundi((1.0 - _vie()) * 100.0))
	await _images(100)
	_verifier(absf(_joueur.global_position.y - LIEU.y) < 0.2 and _joueur.is_on_floor(),
		"une colonne l'a remonté (%.2f m)" % (_joueur.global_position.y - LIEU.y))
	_verifier(_sol().trous.is_empty(), "et le trou est rebouché")
	await _attendre(func() -> bool: return not _plateforme.punitions.en_cours(_joueur), 6.0)
	_verifier(_punitions.size() == 1, "une seule punition pour une chute (%s)" % [_punitions])

	# Le piège de la colonne : racines, puis examen.
	await _repartir_propre()
	var assommes := []
	_sol().assomme.connect(func(n: int) -> void: assommes.append(n))
	await _attendre(func() -> bool: return _sol().etape == E.ASSOMME, 40.0, _bien_jouer_le_sol)
	_verifier(assommes == [3], "il fonce dans la colonne et s'assomme (%s)" % [assommes])
	_verifier(get_nodes_in_group("ennemis").size() == 4, "trois nœuds de racines autour de lui")
	await _attendre(func() -> bool: return _sol().etape != E.ASSOMME, 12.0, _bien_jouer_le_sol)
	_verifier(_sol()._manche == 1, "les racines brûlées avec n'importe quelle attaque")
	await _attendre(func() -> bool: return _sol().etape == E.EXAMEN, 60.0, _bien_jouer_le_sol)
	_verifier(assommes == [3, 3, 0] and _plateforme.examen.ouvert(), "assommé encore deux fois : l'examen des dégâts (%s)" % [assommes])
	# Raté, puis réussi.
	_lacher()
	_conseils.clear()
	await _attendre(func() -> bool: return _sol().etape != E.EXAMEN, 9.0)
	_verifier(_sol().etape == E.GRONDE and _plateforme.rang == 0, "examen raté : il repart, rien n'est rendu")
	_verifier(_conseils == ["examen"], "l'Esprit de la terre explique, sans punir (%s)" % [_conseils])
	await _attendre(func() -> bool: return _plateforme.examen.ouvert(), 60.0, _bien_jouer_le_sol)
	_plateforme.ver.subir_degats(100000)
	await _attendre(func() -> bool: return _plateforme.rang == 1, 3.0)
	_verifier(_plateforme.rang == 1, "examen réussi : il nous emporte sur son dos")
	_verifier(_plateforme.ver.personnage.obtenir_pv() == _plateforme.vie_par_phase * 2, "un tiers de sa vie est parti")

	# Tout est rendu en partant.
	_plateforme.arreter()
	_verifier(_joueur.collision_mask == 7 and is_equal_approx(_joueur.floor_snap_length, 0.1) \
		and _joueur.is_physics_processing(), "arreter() : le héros est rendu comme il est venu")


# Bien jouer : courir près d'une colonne, faire du bruit, s'écarter à temps.
func _bien_jouer_le_sol() -> void:
	var sol := _sol()
	var ici := _joueur.global_position
	match sol.etape:
		E.GRONDE, E.REPOS, E.ENTREE:
			if sol._attaque == "queue" and sol._temps > 1.7 and sol.etape == E.GRONDE:
				_combat.lancer("blocage")
			_rejoindre_la_colonne()
		E.ECOUTE:
			var colonne := _colonne_proche()
			if sol.a_plat(ici, colonne) < 5.0 and _combat.recharge_restante("dash") <= 2.0:
				_rejoindre_la_colonne()
			else:
				_lacher()
				_attaquer(_plateforme.ver)
		E.TRAQUE:
			if not sol._fige:
				_rejoindre_la_colonne()
			else:
				var loin: Vector3 = ici - _colonne_proche()
				loin.y = 0.0
				_courir_vers(ici + loin.normalized() * 5.0)
				_combat.lancer("dash")
		E.ASSOMME:
			var noeud: Node3D = null
			for n in get_nodes_in_group("ennemis"):
				if n != _plateforme.ver and n.est_vivant() \
						and (noeud == null or n.global_position.distance_to(ici) < noeud.global_position.distance_to(ici)):
					noeud = n
			if noeud != null:
				_approcher_et_attaquer(noeud)
		E.EXAMEN:
			_approcher_et_attaquer(_plateforme.ver)


func _colonne_proche() -> Vector3:
	var meilleure := Vector3.INF
	for colonne in _sol().colonnes:
		var place: Vector3 = _sol().to_global(colonne["place"])
		if colonne["debout"] and place.distance_to(_joueur.global_position) < meilleure.distance_to(_joueur.global_position):
			meilleure = place
	return meilleure


# Tourner autour, à 3 m, sans marcher dans un trou ni dans le sable.
func _rejoindre_la_colonne() -> void:
	var ici := _joueur.global_position
	var centre := _colonne_proche()
	var ecart := ici - centre
	ecart.y = 0.0
	_courir_en_evitant(centre + ecart.normalized().rotated(Vector3.UP, 0.5) * 3.0)


func _approcher_et_attaquer(cible: Node3D) -> void:
	if cible.distance_bord(_joueur.global_position) > 2.0:
		_courir_vers(cible.global_position)
	else:
		_lacher()
		var vers := cible.global_position - _joueur.global_position
		_joueur.cap = atan2(vers.x, vers.z)
	_attaquer(cible)


func _attaquer(cible: Node3D) -> void:
	var ciblage := _joueur.get_node("Ciblage")
	if ciblage.cible_actuelle() != cible:
		ciblage.attaquer(cible)
	elif not _combat.get_node("CoupAutomatique").engagee:
		ciblage.attaquer(cible)
	for id in ["coup_puissant", "foudre", "boule_de_feu", "lancer_poignards"]:
		if _combat.en_action():
			return
		_combat.lancer(id)


# --- Sur son dos ------------------------------------------------------------------------------

func _tester_le_dos() -> void:
	for vitesse: float in [10.0, 12.0]:
		await _monter(1)
		_joueur.vitesse = vitesse
		var dos: Node3D = _plateforme.phase
		var suivi := {"max": -1, "sol": 0, "images": 0}
		var arrive := await _attendre(func() -> bool: return dos.a_la_tete, 60.0, func() -> void:
			_bien_jouer_le_dos()
			suivi["images"] += 1
			suivi["sol"] += 1 if _joueur.is_on_floor() else 0)
		_verifier(arrive, "à %d m/s, la tête est atteinte (%.1f s de course)" % [vitesse, dos.horloge])
		_verifier(_punitions.is_empty(), "sans une seule punition (%s)" % [_punitions])
		_lacher()
		# Debout sur le cou pendant 3 s de houle : il ne glisse ni ne traverse.
		await _images(30)
		var avant: Vector3 = dos.anneaux[-1]["corps"].to_local(_joueur.global_position)
		var au_sol := 0
		for i in 180:
			await _images(1)
			au_sol += 1 if _joueur.is_on_floor() else 0
		var apres: Vector3 = dos.anneaux[-1]["corps"].to_local(_joueur.global_position)
		_verifier(avant.distance_to(apres) < 0.15 and au_sol > 170,
			"immobile sur son dos, il ne glisse pas (%.2f m en 3 s, au sol %d %%)" % [avant.distance_to(apres), au_sol * 100 / 180])

	# Ne rien faire : l'anneau s'enfonce, une colonne remonte, et on a le temps de repartir.
	await _monter(1)
	var dos: Node3D = _plateforme.phase
	await _attendre(func() -> bool: return not _punitions.is_empty(), 12.0)
	_verifier(_punitions == ["terre.dos"], "resté sur l'anneau de queue : tombé (%s)" % [_punitions])
	await _attendre(func() -> bool: return not _plateforme.occupe(_joueur), 8.0)
	var pose := _temps
	_verifier(dos.enfoncement(dos.rang_de(_joueur.global_position)) < 0.05, "reposé sur un anneau sorti")
	_soigner()
	await _attendre(func() -> bool: return _joueur.global_position.y < LIEU.y + 1.0, 8.0)
	_verifier(_temps - pose >= 2.4, "avec %.1f s devant lui avant qu'il s'enfonce" % (_temps - pose))

	# Les épines et les racines.
	await _monter(1)
	dos = _plateforme.phase
	await _attendre(func() -> bool: return not _punitions.is_empty(), 12.0, func() -> void:
		var rang: int = dos.rang_de(_joueur.global_position)
		if rang >= 0 and dos.enfoncement(rang + 1) < 0.05:
			_courir_vers(dos.to_global(dos.repere_a((rang + 1.5) * 12.0).origin))
		else:
			_lacher())
	_verifier(_punitions == ["air.epines"], "sans sauter : les épines (%s)" % [_punitions])
	await _repartir_propre()
	await _monter(1)
	dos = _plateforme.phase
	await _attendre(func() -> bool: return not _punitions.is_empty(), 12.0, _bien_jouer_le_dos.bind(false))
	_verifier(_punitions == ["feu.racines"], "sans frapper : les racines agrippent (%s)" % [_punitions])
	await _images(70)
	_verifier(_joueur.global_position.y > LIEU.y + 3.0, "et il n'est pas tombé pour autant")
	_lacher()

	# L'examen raté : renvoyé en arrière.
	await _monter(1)
	dos = _plateforme.phase
	await _attendre(func() -> bool: return dos.a_la_tete, 60.0, _bien_jouer_le_dos)
	_lacher()
	await _attendre(func() -> bool: return not dos.a_la_tete, 9.0)
	_verifier(_plateforme.rang == 1 and dos._premier == dos.anneaux.size() - 5, "examen raté : renvoyé quatre anneaux en arrière")
	_verifier(await _attendre(func() -> bool: return dos.a_la_tete, 30.0, _bien_jouer_le_dos), "et la tête se rejoint de nouveau")
	_plateforme.ver.subir_degats(100000)
	await _attendre(func() -> bool: return _plateforme.rang == 2, 3.0)
	_verifier(_plateforme.rang == 2, "examen réussi : il nous avale")


func _bien_jouer_le_dos(frapper := true) -> void:
	var dos: Node3D = _plateforme.phase
	if _plateforme.occupe(_joueur):
		return
	var rang: int = dos.rang_de(_joueur.global_position)
	if rang < 0:
		return
	var ici: Vector3 = dos.anneaux[rang]["corps"].to_local(_joueur.global_position)
	for r in [rang, rang + 1]:
		if r >= dos.anneaux.size() or dos.enfoncement(r) > 0.05:
			continue
		for noeud in dos.anneaux[r]["noeuds"]:
			if frapper and is_instance_valid(noeud["noeud"]) and noeud["noeud"].est_vivant():
				_combat.lancer("lancer_poignards")
				if r == rang and noeud["z"] - ici.z < 3.0 and noeud["z"] > ici.z:
					_lacher()
					return
	for z in dos.anneaux[rang]["epines"]:
		if z - ici.z > 0.0 and z - ici.z < _joueur.vitesse * 0.3:
			_sauter()
	if rang + 1 < dos.anneaux.size() and dos.enfoncement(rang + 1) < 0.05:
		_courir_vers(dos.to_global(dos.repere_a((rang + 1.5) * 12.0).origin))
	elif ici.z < 4.0:
		_courir_vers(dos.anneaux[rang]["corps"].to_global(Vector3(0.0, 0.0, 6.0)))
	else:
		_lacher()


# --- Dans son ventre -----------------------------------------------------------------------------

func _tester_le_ventre() -> void:
	# Les couleurs : jamais plus vite que les recharges.
	await _monter(2)
	var ventre: Node3D = _plateforme.phase
	var battues := []
	ventre.battement.connect(func(couleur: String) -> void: battues.append(couleur))
	var marge := [INF]
	var debut := _temps
	var monte := await _attendre(func() -> bool: return ventre.au_coeur, 60.0, func() -> void:
		_bien_jouer_le_ventre()
		if ventre._entree <= 0.0 and _temps - debut > 4.0:
			marge[0] = minf(marge[0], ventre.to_local(_joueur.global_position).y - ventre.acide))
	_verifier(monte, "le cœur est atteint en %.1f s, ondes %s" % [_temps - debut, battues])
	_verifier(_punitions.is_empty(), "sans une seule punition (%s)" % [_punitions])
	_verifier(marge[0] > 2.0, "l'acide laisse le temps de grimper (au plus près : %.1f m)" % marge[0])
	_verifier(battues.size() > 2 and battues[0] == "rouge" and battues[1] == "jaune", "rouge puis jaune")
	var jaunes := []
	for i in battues.size():
		if battues[i] == "jaune":
			jaunes.append(i * 2.5)
	for i in range(1, jaunes.size()):
		_verifier(jaunes[i] - jaunes[i - 1] >= 7.0, "%.1f s entre deux jaunes : le bouclier est prêt" % (jaunes[i] - jaunes[i - 1]))
	# Un joueur moyen : il s'arrête une demi-seconde sur chaque côte.
	await _monter(2)
	ventre = _plateforme.phase
	debut = _temps
	marge[0] = INF
	var derniere := [-1, 0.0]
	var arrive := await _attendre(func() -> bool: return ventre.au_coeur, 90.0, func() -> void:
		var cote: int = ventre.cote_de(_joueur)
		if cote != derniere[0]:
			derniere[0] = cote
			derniere[1] = _temps
		_bien_jouer_le_ventre(_temps - derniere[1] > 0.3)
		if _temps - debut > 4.0:
			marge[0] = minf(marge[0], ventre.to_local(_joueur.global_position).y - ventre.acide))
	_verifier(arrive and not "terre.acide" in _punitions, "même en hésitant à chaque côte (%.1f s, marge %.1f m, %s)" \
		% [_temps - debut, marge[0], _punitions])

	# Sans dash ni bouclier.
	await _monter(2)
	ventre = _plateforme.phase
	await _attendre(func() -> bool: return _punitions.size() >= 1, 6.0, _grimper)
	_verifier(_punitions == ["feu.onde"], "l'onde rouge sans dash : le feu (%s)" % [_punitions])
	await _repartir_propre()
	await _monter(2)
	ventre = _plateforme.phase
	await _attendre(func() -> bool: return not _punitions.is_empty(), 9.0, func() -> void:
		_grimper()
		if ventre.onde == "rouge" and ventre._depuis_battement > 2.4:
			_combat.lancer("dash"))
	_verifier(_punitions == ["eau.onde"], "l'onde jaune sans bouclier : l'eau (%s)" % [_punitions])

	# Ne pas grimper : l'acide, une seule punition, et une vraie avance ensuite.
	await _monter(2)
	ventre = _plateforme.phase
	var pris := await _attendre(func() -> bool: return "terre.acide" in _punitions, 20.0,
		_bien_jouer_le_ventre.bind(false))
	_verifier(pris, "resté en bas : pris par l'acide (%s)" % [_punitions])
	await _attendre(func() -> bool: return not _plateforme.occupe(_joueur), 8.0)
	var repris := _temps
	_soigner()
	_punitions.clear()
	await _attendre(func() -> bool: return "terre.acide" in _punitions \
		or ventre.to_local(_joueur.global_position).y < ventre.acide, 12.0, _bien_jouer_le_ventre.bind(false))
	_verifier(_temps - repris >= 2.5, "remonté avec %.1f s d'avance sur l'acide" % (_temps - repris))

	# Le cœur : raté, puis réussi, et la sortie.
	await _monter(2)
	ventre = _plateforme.phase
	_plateforme.poser(_joueur, ventre.place_sur(ventre.sommet()))
	await _attendre(func() -> bool: return ventre.au_coeur, 5.0)
	await _attendre(func() -> bool: return _plateforme.ver.distance_bord(_joueur.global_position) <= 2.0, 2.0,
		func() -> void: _courir_vers(_plateforme.ver.global_position))
	_lacher()
	_verifier(_plateforme.ver.distance_bord(_joueur.global_position) <= 2.0, "le cœur est à portée d'épée du palier (%.1f m)" \
		% _plateforme.ver.distance_bord(_joueur.global_position))
	_verifier(await _attendre(func() -> bool: return not ventre.au_coeur, 9.0), "examen raté : le cœur bat de nouveau")
	_verifier(await _attendre(func() -> bool: return ventre.au_coeur, 9.0, _bien_jouer_le_ventre), "puis il se découvre encore")
	var vaincu := []
	var touche := []
	_plateforme.miniboss_vaincu.connect(func() -> void: vaincu.append(true))
	_plateforme.autel_touche.connect(func(e: String) -> void: touche.append(e))
	_plateforme.ver.subir_degats(100000)
	await _attendre(func() -> bool: return _plateforme.has_node("Autel"), 6.0)
	_verifier(vaincu == [true], "le Ver est mort, une seule fois")
	_verifier(_joueur.global_position.y > LIEU.y - 0.5, "le héros est recraché sur l'île")
	await _images(70)
	await _attendre(func() -> bool: return _joueur.global_position.distance_to(LIEU) < 3.0, 6.0, _courir_vers.bind(LIEU))
	_lacher()
	_appuyer_sur_f()
	await _attendre(func() -> bool: return not touche.is_empty(), 2.0)
	_verifier(touche == ["terre"], "F devant l'autel : l'élément est pris (%s)" % [touche])


# La vraie touche : autel.gd écoute le clavier, pas les actions fabriquées.
func _appuyer_sur_f() -> void:
	for enfoncee: bool in [true, false]:
		var f: InputEventKey = InputMap.action_get_events("fouiller")[0].duplicate()
		f.pressed = enfoncee
		Input.parse_input_event(f)


func _grimper() -> void:
	var ventre: Node3D = _plateforme.phase
	var cote: int = ventre.cote_de(_joueur)
	if cote < 0 or _plateforme.occupe(_joueur):
		_lacher()
		return
	if cote >= ventre.sommet():
		_lacher()
		return
	var ici: Vector3 = ventre.to_local(_joueur.global_position)
	var angle := atan2(ici.x, ici.z) + 0.45  # un peu plus loin sur l'escalier
	_courir_vers(ventre.to_global(Vector3(sin(angle), 0.0, cos(angle)) * 6.0))
	_sauter()


func _bien_jouer_le_ventre(avancer := true) -> void:
	var ventre: Node3D = _plateforme.phase
	if avancer:
		_grimper()
	else:
		_lacher()
	if ventre.onde == "rouge" and ventre._depuis_battement > 2.35:
		_combat.lancer("dash")
	elif ventre.onde == "jaune" and ventre._depuis_battement > 1.5:
		_combat.lancer("blocage")


# --- Le fantôme --------------------------------------------------------------------------------------

func _tester_le_fantome() -> void:
	for cas: String in ["immobile", "bouge", "dash"]:
		await _monter(0, false)
		var sol := StaticBody3D.new()
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = Vector3(80.0, 2.0, 80.0)
		forme.position.y = -1.0
		sol.add_child(forme)
		_monde.add_child(sol)
		var punitions := Punitions.new()
		_monde.add_child(punitions)
		punitions.acquis = ["air", "eau", "feu", "terre"]
		_noter(punitions)
		var fantome: Node3D = load(FANTOME).instantiate()
		_monde.add_child(fantome)
		await _images(10)
		var finies := []
		var cris := []
		var bruits := []
		fantome.finie.connect(func() -> void: finies.append(_temps))
		fantome.crie.connect(func() -> void: cris.append(_temps))
		fantome.bruit_entendu.connect(func(_j) -> void: bruits.append(_temps))
		var debut := _temps
		fantome.attaquer(_joueur)
		await _attendre(func() -> bool: return _temps - debut > 2.4, 4.0, _pietiner)
		await _attendre(func() -> bool: return not finies.is_empty(), 6.0, func() -> void:
			if cas == "immobile":
				_lacher()
			elif cas == "bouge" or bruits.is_empty():
				_pietiner()
			elif _temps - bruits[0] > 0.45:
				_combat.lancer("dash"))
		_lacher()
		_verifier(cris.size() == 1 and finies.size() == 1, "fantôme, %s : un cri, une attaque, c'est fini" % cas)
		match cas:
			"immobile":
				_verifier(bruits.is_empty() and _punitions.is_empty(), "il ne trouve pas celui qui ne bouge plus")
			"bouge":
				_verifier(_punitions == ["terre.bruit"], "il jaillit sous celui qui bouge (%s)" % [_punitions])
			"dash":
				_verifier(bruits.size() == 1 and _punitions.is_empty(), "le dash rattrape l'erreur (%s)" % [_punitions])
		_verifier(not fantome.visible, "et il disparaît")


# --- Ne rien faire du tout ---------------------------------------------------------------------------------

# Le pire joueur : puni souvent, mais toujours avec un vrai temps pour réagir.
func _tester_sans_rien_faire() -> void:
	for rang in 3:
		await _monter(rang)
		var fins := []
		_plateforme.punitions.terminee.connect(func(_j) -> void: fins.append(_temps))
		await _attendre(func() -> bool: return false, 40.0, _soigner)
		var repit := INF
		for i in range(1, _instants.size()):
			repit = minf(repit, _instants[i] - fins[i - 1])
		_verifier(_punitions.size() >= 2 and repit >= 2.5,
			"phase %d, immobile 40 s : au moins %.1f s de répit après chaque punition (%s)" % [rang + 1, repit, _punitions])
		if rang == 0:
			_verifier("colonne" in _conseils, "longtemps sans l'assommer : on lui parle de la colonne (%s)" % [_conseils])


# --- Le combat entier ------------------------------------------------------------------------------------

func _tester_le_combat() -> void:
	_journal = true
	await _monter()
	var debut := _temps
	var phases := []
	_plateforme.phase_commencee.connect(func(rang: int) -> void: phases.append([rang, _temps - debut]))
	var vaincu := []
	_plateforme.miniboss_vaincu.connect(func() -> void: vaincu.append(_temps - debut))
	var examens := []
	_plateforme.examen.fini.connect(func(reussi: bool) -> void:
		examens.append(reussi)
		print("    %.1f s : examen %s (%d %%)" % [_temps - debut, "réussi" if reussi else "raté",
			roundi(_plateforme.examen.avance() * 100.0)]))
	await _attendre(func() -> bool: return not vaincu.is_empty(), 240.0, _bien_jouer)
	_lacher()
	print("    phases : ", phases)
	print("    vie du héros : %d %%, mana %d / %d" % [roundi(_vie() * 100.0), _combat.stats.mana_courante, _combat.stats.mana_max])
	_verifier(not vaincu.is_empty(), "un combat bien joué tue le Ver")
	if vaincu.is_empty():
		return
	_verifier(vaincu[0] >= 90.0 and vaincu[0] <= 150.0, "en %.0f s (visé : 2 min 15, 3 min au plus)" % vaincu[0])
	_verifier(not false in examens, "les trois examens du premier coup (%s)" % [examens])
	_verifier(_punitions.is_empty(), "sans une faute (%s)" % [_punitions])
	_journal = false
	var racines := NoeudRacines.new()
	_monde.add_child(racines)
	racines.bruler()
	for corps: Node in [_plateforme.ver, racines]:
		_verifier(not corps.est_vivant() and "butin" in corps and corps.butin.is_empty(),
			"%s : mort, et la fouille n'y trouve rien" % corps.personnage.obtenir_nom())
	await _images(5)


func _bien_jouer() -> void:
	if _plateforme._change:
		_lacher()
	elif _plateforme.rang == 0:
		_bien_jouer_le_sol()
	elif _plateforme.examen.ouvert():
		_approcher_et_attaquer(_plateforme.ver)
	elif _plateforme.rang == 1:
		_bien_jouer_le_dos()
	else:
		_bien_jouer_le_ventre()


# --- Dans le vrai combat final --------------------------------------------------------------------------

# L'ossature crée la plateforme, y pose le héros, et reprend la main à l'autel.
func _tester_le_branchement() -> void:
	Catalogue.forcer_systeme("boss_final", true)
	await _monter(0, false)
	current_scene = _monde
	var sol := PhaseSol.boite(Vector3(60.0, 1.0, 60.0))
	sol.position.y = -0.5
	_monde.add_child(sol)
	var boss := CombatFinal.new()
	_monde.add_child(boss)
	await _images(20)
	for abandon: bool in [true, false]:
		boss.aller_a_la_plateforme("terre")
		await _images(5)
		_plateforme = boss.plateforme
		_verifier(_plateforme != null and _plateforme.scene_file_path == SCENE and _plateforme.en_cours,
			"le combat final ouvre la plateforme du Ver")
		if _plateforme == null:
			return
		_verifier(_joueur.global_position.distance_to(_plateforme.global_position) < 20.0 \
			and _plateforme.acquis == ACQUIS, "le héros y est, avec %s" % [_plateforme.acquis])
		if abandon:
			await _images(200)
			_plateforme.renvoyer()
			_verifier(_joueur.collision_mask == 7 and _joueur.is_physics_processing(), "temps écoulé : le héros est rendu intact")
			continue
		for rang in 3:
			await _attendre(func() -> bool: return _plateforme.rang == rang and not _plateforme._change, 5.0, _soigner)
			await _images(30)
			_plateforme.phase.finie.emit()
		await _attendre(func() -> bool: return _plateforme.has_node("Autel") and _plateforme.get_node("Autel").ouvert,
			8.0, _soigner)
		await _attendre(func() -> bool: return _joueur.global_position.distance_to(_plateforme.global_position) < 3.0, 6.0,
			func() -> void: _courir_vers(_plateforme.global_position))
		_lacher()
		_appuyer_sur_f()
		await _attendre(func() -> bool: return "terre" in boss.regles.poses, 30.0, _soigner)
		_verifier("terre" in boss.regles.poses, "l'autel touché : la terre est posée dans le Néant (%s)" % [boss.regles.poses])
		_verifier(_joueur.collision_mask == 7 and is_equal_approx(_joueur.floor_snap_length, 0.1), "et le héros est rendu intact")
	Catalogue.forcer_systeme("boss_final", false)
