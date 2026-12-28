extends SceneTree
## =============================================================================
## test_boss_final_eau.gd — La plateforme du Kraken (boss final) et son fantôme
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_eau.gd

const SCENE := "res://scenes/boss_final/eau/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/eau/fantome.tscn"
const JOUEUR := "res://scenes/player.tscn"
const Labyrinthe := preload("res://scripts/boss_final/eau/labyrinthe.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Pilote := preload("res://scripts/boss_final/eau/pilote_kraken.gd")
const Butin := preload("res://scripts/butin.gd")
const LIEU := Vector3(0.0, 600.0, 0.0)

var _monde: Node3D
var _joueur: CharacterBody3D
var _p: PlateformeElement
var _echecs := 0
var _punitions: Array = []   # [esprit, erreur, majeure]
var _vaincu := 0
var _autels: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_monde = Node3D.new()
	root.add_child(_monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	_monde.add_child(sol)
	_joueur = load(JOUEUR).instantiate()
	_joueur.position = Vector3(0.0, 1.0, 0.0)
	_monde.add_child(_joueur)
	await _images(30)
	await _modele()
	await _arrivee()
	await _oursins()
	await _erreurs()
	await _coups()
	await _silence()
	await _jamais_a_court()
	await _encre()
	await _tourbillon()
	await _fin()
	await _combats()
	await _rend_tout()
	await _quitter_en_route()
	await _fantome()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, secondes: float) -> float:
	var images := 0
	while not condition.call() and images < secondes * 60.0:
		await physics_frame
		images += 1
	return images / 60.0


## [param calme] : ni coup, ni courant dévié.
func _ouvrir(calme := true, phase := 0) -> void:
	_fermer()
	_joueur.get_node("StatsVitales").soigner(100000)
	OutilsJoueur.relever(_joueur)
	_p = load(SCENE).instantiate()
	_p.position = LIEU
	_monde.add_child(_p)
	if calme:
		_p.fiche = _p.fiche.duplicate(true)
		for reglage in _p.fiche["phases"]:
			reglage["rouge_toutes_les_s"] = 0.0
			reglage["jaune_toutes_les_s"] = 0.0
			reglage["un_carrefour_sur"] = 0
		_p.fiche["traine_s"] = 10000.0
	_punitions = []
	_vaincu = 0
	_autels = []
	_p.miniboss_vaincu.connect(func() -> void: _vaincu += 1)
	_p.autel_touche.connect(func(e: String) -> void: _autels.append(e))
	_joueur.global_position = _p.arrivee().origin
	_p.phase = phase
	_p.demarrer([_joueur], ["air"])
	_p.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		print("    (punition %s/%s, courant %d)" % [esprit, erreur, _c().branche])
		_punitions.append([esprit, erreur, majeure]))
	await _jusqu_a(func() -> bool: return _p.conduit(_c()), 3.0)


func _fermer() -> void:
	for action in ["pas_gauche", "pas_droite", "avancer"]:
		Input.action_release(action)
	if is_instance_valid(_p):
		_p.arreter()
		_p.free()


func _c() -> Node3D:
	return _p.conduites.get_child(0)


func _pv() -> int:
	return _p.kraken.cible.personnage.obtenir_pv()


func _part() -> float:
	return float(_pv()) / _p.kraken.cible.personnage.obtenir_pv_max()


func _but() -> int:
	for i in _p.reseau.branches.size():
		if _p.reseau.branches[i].sorte == "but":
			return i
	return -1


# Un oursin, déjà au bout du chemin, entre dans la gueule ouverte.
func _donner_un_oursin() -> void:
	_p.kraken.ouvrir_gueule(true)
	_p._sur_oursin_arrive(0)


## Chaque morceau a les animations que kraken.gd lui demande, et la bonne taille.
func _modele() -> void:
	print("\n-- Le modèle --")
	await _ouvrir()
	var kraken = _p.kraken
	var manque := []
	for clip in ["Flying_Idle", "HitReact", "Headbutt", "Death"]:
		if not Array(kraken._lecteur.get_animation_list()).any(func(nom: String) -> bool: return clip in nom):
			manque.append(clip)
	for clip in ["Idle", "Attack"]:
		if not Array(kraken._lecteurs[0].get_animation_list()).any(func(nom: String) -> bool: return clip in nom):
			manque.append(clip)
	_verifier(manque.is_empty(), "toutes ses animations sont là %s" % [manque])
	_verifier(kraken._tentacules.size() == 8, "huit tentacules")
	var haut := 0.0
	for maille: MeshInstance3D in kraken._corps.get_child(0).find_children("*", "MeshInstance3D", true, false):
		haut = maxf(haut, maille.mesh.get_aabb().size.y * maille.global_basis.get_scale().y)
	_verifier(absf(haut - float(_p.kraken.fiche["hauteur_m"])) < 2.0, "sa tête fait %.1f m de haut" % haut)
	_p.set_physics_process(false)  # sinon, c'est elle qui ouvre et ferme la gueule
	kraken.ouvrir_gueule(false)
	await _images(60)
	var fermee: Vector3 = kraken._bouche.scale
	kraken.ouvrir_gueule(true)
	await _images(60)
	_verifier(kraken._bouche.scale.y > 5.0 * fermee.y, "la gueule s'ouvre grand (%.2f → %.2f)" % [fermee.y, kraken._bouche.scale.y])


func _arrivee() -> void:
	print("\n-- Arrivée --")
	await _ouvrir()
	var seuil := ExamenDegats.seuil_pour(_p, 8.0)
	_verifier(absf(_p.kraken.cible.personnage.obtenir_pv_max() * 0.1 / 3.0 - seuil) <= 1.0,
		"chaque silence vaut un examen (%d dégâts sur %d de vie)" % [seuil, _pv()])
	_verifier(_c().branche == 0 and _c().elan.length() > 20.0, "le joueur part dans un courant")
	_p.kraken.cible.subir_degats(100)
	_verifier(_part() == 1.0, "intouchable tant qu'on conduit")
	_verifier(_p.oursins.presents() == 5, "cinq oursins roulent, il en faut trois")
	await _images(60 * 20)
	_verifier(_punitions.is_empty() and _c().branche >= 0, "20 s sans rien toucher : porté, jamais puni")


func _oursins() -> void:
	print("\n-- Les oursins --")
	await _ouvrir()
	_p._gueule = 0.0
	_p.oursins.poser(0, _but(), 4.0)
	_p.oursins.pousser(0, _p.reseau.tangente(_but(), 4.0))
	await _images(60)
	_verifier(_part() == 1.0 and _p.avales == 0, "gueule fermée : l'oursin explose à côté")
	await _images(60 * 3)
	_verifier(_p.oursins.presents() == 5 and _p.reseau.suivantes(_p.oursins.liste[0].branche).any(
		func(i: int) -> bool: return _p.reseau.branches[i].sorte == "but"), "et il en revient un, là où l'on peut le pousser")
	_p._gueule = 0.0
	await _jusqu_a(func() -> bool: return not _p.kraken.yeux_allumes, 1.0)
	await _jusqu_a(func() -> bool: return _p.kraken.yeux_allumes, 12.0)
	var t := await _jusqu_a(func() -> bool: return _p.kraken.gueule_ouverte, 12.0)
	_verifier(absf(t - 2.5) < 0.1, "ses yeux s'allument 2,5 s avant (%.2f s)" % t)
	_p.oursins.poser(0, _but(), 4.0)
	_p.oursins.pousser(0, _p.reseau.tangente(_but(), 4.0))
	await _images(60)
	_verifier(absf(_part() - 0.9) < 0.001 and _p.avales == 1, "gueule ouverte : 10 %% de vie (%.1f %%)" % (_part() * 100.0))
	_verifier(_p.oursins.presents() == 4, "un oursin avalé ne revient pas")
	# Pour de vrai : il fonce tout droit, et tourne vers la gueule juste avant de le heurter.
	for rang in [2, 3, 4]:
		_p.oursins.retirer(rang)
	var but := _but()
	var avant := -1
	for i in _p.reseau.branches.size():
		if avant < 0 and _p.reseau.branches[i].vers == _p.reseau.branches[but].de:
			avant = i
	var fin: float = _p.reseau.longueur(avant)
	_p._gueule = float(_p.fiche["gueule"]["fermee_s"]) + float(_p.fiche["gueule"]["yeux_s"])
	_p.oursins.poser(1, avant, fin - 6.0)
	_c().placer(avant, fin - 18.0)
	var route: Vector3 = _p.reseau.tangente(avant, fin)
	var gueule: Vector3 = _p.reseau.point(but, 18.0) - _p.reseau.point(but, 0.0)
	var cote := "pivoter_gauche" if route.cross(gueule).y > 0.0 else "pivoter_droite"
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_verifier(_joueur.get_node("CombatJoueur").lancer("dash"), "le dash part")
	await _jusqu_a(func() -> bool:
		return _p.oursins.liste[1].noeud.global_position.distance_to(_joueur.global_position) < 6.0, 1.0)
	Input.action_press(cote)
	await _images(20)
	Input.action_release(cote)
	await _jusqu_a(func() -> bool: return _p.avales == 2, 3.0)
	_verifier(_p.avales == 2, "poussé au dash au carrefour, il part dans la gueule (courant %d, gueule %d, venu de %d)" % [
		_p.oursins.liste[1].branche, but, avant])


func _erreurs() -> void:
	print("\n-- Les erreurs --")
	await _ouvrir()
	var stats := _joueur.get_node("StatsVitales")
	var pv: int = stats.pv_courants
	_p.reseau.devier(2)
	_c().placer(2, 2.0)
	await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 6.0)
	_verifier(_punitions == [["eau", "courant_devie", true]], "courant dévié : l'eau punit, au prix fort %s" % [_punitions])
	_verifier(absf(float(pv - stats.pv_courants) / stats.pv_max - 0.25) < 0.02, "25 % de vie")
	var t := await _jusqu_a(func() -> bool: return _p.conduit(_c()), 8.0)
	_verifier(absf(t - 5.0) < 0.3 and _c().branche == 0, "ramené au départ en 5 s (%.1f s)" % t)
	await _ouvrir()
	_c().placer(_but(), 2.0)
	await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 6.0)
	_verifier(_punitions == [["eau", "avale", true]], "entrer dans la gueule : avalé, recraché")


func _coups() -> void:
	print("\n-- Les coups --")
	await _ouvrir()
	_p.coups.balayer(_c())
	var t := await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 5.0)
	_verifier(_punitions == [["air", "tentacule", false]] and absf(t - 2.5) < 0.1,
		"rouge, sans rien changer : touché après %.2f s, petite erreur" % t)
	_verifier(_p.conduit(_c()), "et on reste dans la boule")
	await _ouvrir()
	_p.coups.balayer(_c())
	await _images(60)
	Input.action_press("pas_droite")
	await _images(60 * 3)
	Input.action_release("pas_droite")
	_verifier(_punitions.is_empty(), "rouge : changer de route l'évite")
	await _ouvrir()
	_p.coups.balayer(_c())
	await _jusqu_a(func() -> bool: return _p.coups.en_cours[0].restant < 0.3, 5.0)
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_joueur.get_node("CombatJoueur").lancer("dash")
	await _images(60)
	_verifier(_punitions.is_empty(), "rouge : dasher au travers aussi")
	await _ouvrir()
	_p.coups.etreindre(_c())
	await _images(60 * 3)
	_verifier(_punitions == [["air", "etreinte", false]], "jaune, sans bouclier : attrapé")
	await _ouvrir()
	_p.coups.etreindre(_c())
	await _jusqu_a(func() -> bool: return _p.coups.en_cours[0].restant < 0.4, 5.0)
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_verifier(_joueur.get_node("CombatJoueur").lancer("blocage"), "le bouclier se lève")
	await _images(40)
	_verifier(_punitions.is_empty(), "jaune : le bouclier l'arrête")
	# Le vrai rythme, joueur passif, dans la première et la dernière phase.
	for phase in [0, 2]:
		await _ouvrir(false, phase)
		_p.punitions.commencee.connect(func(_j, _e, _r, _m) -> void: _joueur.get_node("StatsVitales").soigner(100000))
		var jaunes: Array = []
		var rouges := 0
		var connus := []
		for i in 60 * 40:
			await physics_frame
			for coup in _p.coups.en_cours:
				if not coup in connus:
					connus.append(coup)
					if coup.sorte == "etreinte":
						jaunes.append(i / 60.0)
					else:
						rouges += 1
		var ecart := INF
		for n in range(1, jaunes.size()):
			ecart = minf(ecart, jaunes[n] - jaunes[n - 1])
		print("  MESURE phase %d, 40 s passif : %d rouges, %d jaunes, %d punitions %s" % [
			phase, rouges, jaunes.size(), _punitions.size(), _punitions])
		_verifier(rouges >= 2 and jaunes.size() >= 1 and ecart >= 5.0, "jamais deux jaunes à moins de 5 s (%.1f s)" % ecart)


func _silence() -> void:
	print("\n-- Le silence --")
	await _ouvrir()
	for n in 3:
		_donner_un_oursin()
	_verifier(_p.etat == _p.Etat.SILENCE and absf(_part() - 0.7) < 0.001, "trois oursins : silence, 70 % de vie")
	_verifier(_p.kraken.cible.touchable, "on peut le frapper")
	_verifier(_p._barre.visible, "sa barre de vie se voit")
	_joueur.get_node("Ciblage").choisir(_p.kraken.cible)
	await _images(2)
	_verifier(not _p._barre.visible, "et s'efface quand le cadre de cible la montre déjà")
	_joueur.get_node("Ciblage").choisir(null)
	Input.action_press("avancer")
	_joueur.cap = atan2(-_joueur.global_position.x, -_joueur.global_position.z)
	var t := await _jusqu_a(func() -> bool:
		return _p.kraken.cible.distance_bord(_joueur.global_position) < 2.5, 8.0)
	Input.action_release("avancer")
	print("  MESURE : %.1f s de nage du grand anneau jusqu'à lui" % t)
	_verifier(t < 5.0, "on a le temps d'y aller")
	var avant := _pv()
	_p.kraken.cible.subir_degats(10)
	_verifier(_pv() == avant - 10, "les coups portent")
	t = await _jusqu_a(func() -> bool: return _p.etat != _p.Etat.SILENCE, 12.0)
	_verifier(_p.phase == 0 and _p.voulus == 1 and _pv() == avant - 10,
		"raté : même phase, un seul oursin à donner, rien n'est rendu")
	_donner_un_oursin()
	await _images(60)  # le temps d'être reposé dans un courant
	_verifier(_p.etat == _p.Etat.SILENCE and _pv() == avant - 10, "il rouvre le silence sans enlever de vie")
	_p.kraken.cible.subir_degats(1000000)
	await _images(2)
	_verifier(_p.phase == 1 and absf(_part() - 2.0 / 3.0) < 0.001, "réussi : phase suivante, à 67 %")
	_verifier(not _p.kraken.cible.touchable, "de nouveau intouchable")
	await _ouvrir()
	_p._punir_et_sortir(_c(), "avale")
	for n in 3:
		_donner_un_oursin()
	_verifier(_p.etat == _p.Etat.CONDUITE, "il ne se tait pas pendant qu'on tombe")
	await _jusqu_a(func() -> bool: return _p.etat == _p.Etat.SILENCE, 8.0)
	_verifier(_p.etat == _p.Etat.SILENCE and _p.conduit(_c()), "mais dès qu'on est revenu")


# On fait tout avaler, le plus vite possible, et on rate chaque silence : il reste
# toujours un oursin à pousser, et le combat avance.
func _jamais_a_court() -> void:
	print("\n-- Jamais à court d'oursins --")
	for phase in 3:
		await _ouvrir(true, phase)
		_joueur.get_node("StatsVitales").soigner(100000)
		var bilan := []
		for essai in 4:
			var de_trop := [_en_jeu() - _p.voulus]  # oursins de plus que ce qui manque
			var prochain := [0]
			var t := await _jusqu_a(func() -> bool:
				prochain[0] -= 1
				if prochain[0] <= 0 and _p.etat == _p.Etat.CONDUITE:
					prochain[0] = 30
					_en_pousser_un()
				if _p.avales < _p.voulus:
					de_trop[0] = mini(de_trop[0], _en_jeu() + _p.avales - _p.voulus)
				return _p.etat == _p.Etat.SILENCE, 60.0)
			bilan.append([de_trop[0], snappedf(t, 0.1)])
			if _p.etat != _p.Etat.SILENCE:
				break
			await _jusqu_a(func() -> bool: return _p.etat != _p.Etat.SILENCE, 12.0)
			_joueur.get_node("StatsVitales").soigner(100000)
		_verifier(bilan.size() == 4 and bilan.all(func(b: Array) -> bool: return b[0] >= 0 and b[1] < 60.0),
			"phase %d, quatre silences ratés, toujours assez d'oursins pour finir : [en trop, secondes] %s" % [phase + 1, bilan])
	# Le pire : ils partent tous dans la gueule pendant qu'on tombe.
	await _ouvrir()
	_p._punir_et_sortir(_c(), "avale")
	for rang in _p.oursins.liste.size():
		_p.oursins.retirer(rang)
		_p.kraken.ouvrir_gueule(true)
		_p._sur_oursin_arrive(rang)
	_verifier(_en_jeu() == 0 and _p.etat == _p.Etat.CONDUITE, "tous avalés pendant une chute")
	await _jusqu_a(func() -> bool: return _p.etat == _p.Etat.SILENCE, 8.0)
	_verifier(_p.etat == _p.Etat.SILENCE, "le silence s'ouvre quand même au retour")
	await _jusqu_a(func() -> bool: return _p.etat != _p.Etat.SILENCE, 12.0)
	_verifier(_en_jeu() == 5 and _p.voulus == 1, "raté : les cinq oursins sont revenus")


# Ceux qui roulent, volent vers la gueule ou vont revenir.
func _en_jeu() -> int:
	return _p.oursins.liste.filter(func(o: Object) -> bool:
		return o.branche >= 0 or o.vol > 0.0 or o.retour >= 0.0).size()


func _en_pousser_un() -> void:
	for rang in _p.oursins.liste.size():
		var o = _p.oursins.liste[rang]
		if o.branche < 0 or _p.reseau.branches[o.branche].sorte == "but":
			continue
		for but in _p.reseau.branches.size():
			if _p.reseau.branches[but].sorte == "but" and not _p.reseau.branches[but].est_deviee:
				_p.oursins.poser(rang, but, 4.0)
				_p.oursins.pousser(rang, _p.reseau.tangente(but, 4.0))
				return


func _encre() -> void:
	print("\n-- L'encre --")
	for essai in 200:
		var pieges: Array = Labyrinthe.tirer(_p.reseau, 4, _p.hasard, 0)
		if pieges.size() != 4 or not Labyrinthe.tout_mene_au_but(_p.reseau, pieges):
			_verifier(false, "un labyrinthe sans issue : %s" % [pieges])
			break
		if pieges.any(func(i: int) -> bool: return Labyrinthe._dans_la_boucle(_p.reseau, i)):
			_verifier(false, "la boucle du milieu est coupée : %s" % [pieges])
			break
	_verifier(true, "200 labyrinthes : toujours un chemin sûr jusqu'à la gueule, et la boucle des oursins entière")
	await _ouvrir(true, 1)
	_verifier(_p.pieges.size() == 4 and _p.pieges.all(func(i: int) -> bool: return _p.reseau.branches[i].est_deviee),
		"quatre courants trahissent, déjà visibles")
	await _images(60 * 3)
	_verifier(_p.encre.noir < 0.1, "on voit encore clair pour retenir")
	await _jusqu_a(func() -> bool: return _p.encre.noir >= 1.0, 6.0)
	_verifier(_p.encre.noir >= 1.0, "puis le noir")
	await _images(60 * 12)
	_verifier(_p.pieges.all(func(i: int) -> bool: return _p.reseau.branches[i].est_deviee),
		"les courants ne changent plus")
	_verifier(_p.encre._lueurs.size() > 3, "le joueur laisse une traînée de plancton")
	var loin := func() -> bool:
		for o in _p.oursins.liste:
			if o.branche >= 0 and o.noeud.visible and o.noeud.position.distance_to(
					_p.reseau.to_local(_joueur.global_position)) > 26.0:
				return false
		return true
	_verifier(loin.call(), "un oursin ne se voit qu'à 25 m")
	_p.encre.eclairer(1.0)
	await _images(5)
	_verifier(_p.encre.noir == 0.0, "la foudre éclaire tout")
	await _jusqu_a(func() -> bool: return _p.encre.noir >= 1.0, 4.0)
	_verifier(_p.encre.noir >= 1.0, "puis le noir revient")
	_punitions = []
	_joueur.get_node("StatsVitales").soigner(100000)
	await _jusqu_a(func() -> bool:
		return _p.conduit(_c()) and not _p.punitions.en_cours(_joueur) and not _p.punitions.protege(_joueur), 20.0)
	_punitions = []
	_c().placer(_p.pieges[0], 2.0)
	await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 6.0)
	_verifier(_punitions == [["eau", "encre", true]], "mauvais courant dans le noir : éjecté")


func _tourbillon() -> void:
	print("\n-- Le tourbillon --")
	await _ouvrir(true, 2)
	await _images(100)
	# Bousculé par un oursin, on peut changer de courant : ici, l'eau seule.
	for rang in _p.oursins.liste.size():
		_p.oursins.retirer(rang)
	var suivis := [_c().branche]
	_c().courant_pris.connect(func(i: int) -> void: suivis.append(i))
	var haut: float = _joueur.global_position.y
	var t := await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 30.0)
	_verifier(_punitions == [["eau", "avale", true]], "sans rien faire on glisse jusqu'à la gueule : avalé (%.1f s, courants %s)" % [t, suivis])
	print("  MESURE : du bord (y = %.0f) à la gueule en %.1f s" % [haut - LIEU.y, t])
	await _ouvrir(true, 2)
	await _images(100)
	var descend := -1
	for i in _p.reseau.branches.size():
		if _p.reseau.branches[i].sorte == "descend" and _p.reseau.point(i, 0.0).y < 0.0:
			descend = i
	var avant := _part()
	_p.oursins.poser(0, descend, 26.0)
	_c().placer(descend, 14.0)
	var bas: float = _joueur.global_position.y
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_verifier(_joueur.get_node("CombatJoueur").lancer("dash"), "le dash part")
	await _images(110)
	_verifier(_p.avales == 1 and absf(avant - _part() - 0.1) < 0.001, "un oursin poussé est toujours avalé")
	_verifier(_joueur.global_position.y > bas + 5.0, "et on remonte d'un cran (+%.0f m)" % (_joueur.global_position.y - bas))
	_verifier(_c().reglages["vitesse_courant"] > 27.5, "les courants accélèrent")


func _fin() -> void:
	print("\n-- La fin --")
	await _ouvrir(true, 2)
	_p.kraken.perdre(0.667)
	for n in 3:
		_donner_un_oursin()
	_verifier(_p.etat == _p.Etat.SILENCE and _pv() > 0, "le dernier silence : c'est le joueur qui l'achève")
	_p.kraken.cible.subir_degats(1000000)
	await _images(5)
	_verifier(_vaincu == 1 and is_instance_valid(_p.autel), "vaincu : l'autel se découvre")
	_joueur.global_position = _p.autel.global_position + Vector3(20.0, 0.0, 0.0)
	await _images(60)
	_verifier(not _p.autel.toucher(_joueur) and _autels.is_empty(), "l'autel ne se touche pas de loin")
	_joueur.global_position = _p.autel.global_position + Vector3(1.5, 0.0, 0.0)
	_c().elan = Vector3.ZERO
	await _images(20)
	_verifier(_joueur.global_position.distance_to(_p.autel.global_position) < 3.0,
		"son corps ne repousse plus loin de l'autel (%.1f m)" % _joueur.global_position.distance_to(_p.autel.global_position))
	_p.autel.toucher(_joueur)
	await _images(10)
	_verifier(_autels == ["eau"], "touché : l'eau est acquise")


# Un joueur appliqué, à l'arc, joue avec les touches du début à l'autel.
func _combats() -> void:
	print("\n-- Des combats entiers, au pilote --")
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.gagner_niveaux(60 - personnage.obtenir_niveau())  # le portail n'ouvre qu'au niveau 60
	var arc := Butin.cle("arc", ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS), personnage.obtenir_niveau())
	personnage.equipement.equiper_objet("arme", arc)
	var force := personnage.bonus_de_degats()
	var durees := []
	for graine in [11, 12, 13]:
		seed(graine)
		personnage.restaurer_tout()
		_joueur.get_node("CombatJoueur")._recharges.clear()
		await _ouvrir(false)
		_p.hasard.seed = graine
		_p.oursins.hasard.seed = graine
		var silences := [0]
		_p.silence_ouvert.connect(func() -> void: silences[0] += 1)
		# La mort relève le héros et peut lui prendre ses affaires : une victoire ne compte que sans elle.
		var au_plus_bas := [1.0]
		var suivre := func(pv: int, pv_max: int) -> void: au_plus_bas[0] = minf(au_plus_bas[0], float(pv) / pv_max)
		personnage.pv_change.connect(suivre)
		var pilote := Pilote.new(_joueur, _p)
		var duree := await _jusqu_a(func() -> bool:
			pilote.jouer(1.0 / 60.0)
			return not _autels.is_empty() or not _joueur.get_node("CombatJoueur").est_vivant(), 300.0)
		Pilote.tout_relacher()
		personnage.pv_change.disconnect(suivre)
		durees.append(duree)
		_verifier(au_plus_bas[0] > 0.0 and personnage.equipement.obtenir("arme") == arc
			and personnage.bonus_de_degats() == force,
			"combat %d : jamais mort, même arme, mêmes dégâts (vie au plus bas : %d %%)" % [graine, 100 * au_plus_bas[0]])
		_verifier(_autels == ["eau"], "combat %d : gagné en %.0f s, %d silences, vie %d %%, erreurs %s" % [graine, duree,
			silences[0], 100 * personnage.obtenir_pv() / personnage.obtenir_pv_max(),
			_punitions.map(func(e: Array) -> String: return e[1])])
	print("  MESURE : %.0f s en moyenne" % (durees.reduce(func(a: float, b: float) -> float: return a + b) / durees.size()))
	_verifier(durees.max() <= 180.0, "toujours moins de 3 minutes, le temps d'un passage")
	personnage.equipement.equiper_objet("arme", "epee")


# Au millième près : le bras de la caméra est rendu par soustraction.
func _pareil(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] is float and absf(a[i] - b[i]) > 0.001 or not a[i] is float and a[i] != b[i]:
			return false
	return true


func _rend_tout() -> void:
	print("\n-- Tout est rendu --")
	_fermer()
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	await _images(60)
	var rig := _joueur.get_node("CameraPivot")
	var camera: Camera3D = rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	var lire := func() -> Array: return [rig.vitesse_pivot_clavier, rig.vitesse_retour, camera.fov,
		camera.environment, _joueur.is_physics_processing(), rig.get_node("PitchPivot").position.y,
		rig.recul_ajoute, rig.get_node("PitchPivot/SpringArm3D").spring_length]
	var avant: Array = lire.call()
	await _ouvrir(false)
	await _images(60 * 3)
	_p.renvoyer()
	_verifier(_pareil(lire.call(), avant), "renvoyer() rend la marche et la caméra %s" % [[avant, lire.call()]])
	await _ouvrir(false)
	await _images(60 * 3)
	rig._zoomer(-1.0)
	_p.renvoyer()
	_verifier(absf(rig.get_node("PitchPivot/SpringArm3D").spring_length - (avant[-1] - 1.0)) < 0.001,
		"un cran de molette en conduisant reste un cran après")
	rig._zoomer(1.0)
	await _ouvrir(false, 1)
	await _images(60 * 3)
	_p.free()  # supprimée d'un coup
	await _images(2)
	_verifier(_pareil(lire.call(), avant), "la plateforme supprimée aussi")
	await _ouvrir(false)
	var stats := _joueur.get_node("StatsVitales")
	stats.blesser(ceili(stats.pv_max * 0.8))
	_p._punir_et_sortir(_c(), "courant_devie")
	await _images(3)
	_verifier(not _joueur.get_node("CombatJoueur").est_vivant(), "20 % de vie, une erreur à 25 % : l'eau ne sauve pas")
	_verifier(_joueur.is_physics_processing() and _p._suivis.is_empty(), "mort : le joueur est rendu au jeu")
	_fermer()
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	await _jusqu_a(func() -> bool: return _joueur.get_node("CombatJoueur").est_vivant(), 20.0)


# Dans le vrai combat, on part pendant la conduite. « physics_frame » vient juste
# avant que la plateforme avance : c'est là que le jeu s'arrêtait net.
func _quitter_en_route() -> void:
	print("\n-- Partir en pleine conduite --")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	var boss := CombatFinal.new()
	_monde.add_child(boss)
	await _images(5)
	boss.entrer()
	await _images(5)
	for vers in ["phase", "eau", "feu"]:
		await _conduire_dans(boss)
		await physics_frame
		var avant: PlateformeElement = boss.plateforme
		if vers == "phase":
			boss.aller_a_la_phase(3)
		else:
			boss.aller_a_la_plateforme(vers)
		var arretee: bool = not avant.en_cours and avant._suivis.is_empty()
		await _images(5)
		_verifier(arretee and not is_instance_valid(avant), "vers « %s » : le Kraken s'arrête tout de suite" % vers)
		if vers == "phase":
			_verifier(_joueur.is_physics_processing(), "revenu sur la dalle : on marche")
		elif vers == "eau":
			_verifier(not _joueur.is_physics_processing(), "revenu au Kraken : on conduit encore")
	await _conduire_dans(boss)
	await physics_frame
	_joueur.get_node("CombatJoueur").tuer(true)
	_verifier(boss.plateforme._suivis.is_empty(), "mort en conduisant : le joueur est rendu au jeu")
	await _jusqu_a(func() -> bool: return not boss.en_cours(), 20.0)
	await _jusqu_a(func() -> bool: return _joueur.get_node("CombatJoueur").est_vivant(), 20.0)
	_verifier(not boss.en_cours() and _joueur.is_physics_processing(), "le combat est fini, il marche")
	boss.entrer()
	await _conduire_dans(boss)
	await physics_frame
	boss.free()  # la carte se ferme : retour au menu, ou partie rechargée
	await _images(5)
	_verifier(_joueur.is_physics_processing(), "la carte se ferme en pleine conduite : rien ne casse")
	Catalogue.forcer_systeme("boss_final", false)


func _conduire_dans(boss: Node) -> void:
	root.get_node("Joueur").personnage.restaurer_tout()
	boss.aller_a_la_plateforme("eau")
	_p = boss.plateforme
	await _jusqu_a(func() -> bool: return _p.conduit(_c()), 5.0)
	await _images(60)


func _fantome() -> void:
	print("\n-- Le fantôme --")
	_joueur.get_node("StatsVitales").soigner(100000)
	_joueur.global_position = Vector3(0.0, 0.1, 0.0)
	await _images(30)
	var fantome: Fantome = load(FANTOME).instantiate()
	fantome.position = Vector3(0.0, 0.0, 20.0)
	_monde.add_child(fantome)
	var punitions := Punitions.pour(fantome)
	punitions.acquis = ["air", "eau"]
	var recues: Array = []
	punitions.commencee.connect(func(_j, esprit, erreur, majeure) -> void: recues.append([esprit, erreur, majeure]))
	fantome.attaquer(_joueur)
	var t := await _jusqu_a(func() -> bool: return not recues.is_empty(), 5.0)
	_verifier(recues == [["eau", "fantome_kraken", false]] and absf(t - 2.5) < 0.1,
		"la tentacule tombe 2,5 s après le cri (%.2f s) %s" % [t, recues])
	await _jusqu_a(func() -> bool: return not fantome.en_attaque(), 3.0)
	_verifier(not fantome.visible, "puis il disparaît")
	punitions.tout_lever()
	recues.clear()
	fantome.attaquer(_joueur)
	await _images(114)  # 1,9 s : la bande est fixée
	_joueur.global_position += Vector3(4.0, 0.0, 0.0)
	await _images(90)
	_verifier(recues.is_empty(), "un pas de côté l'évite")
	fantome.free()
