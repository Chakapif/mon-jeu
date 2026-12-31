extends SceneTree
## =============================================================================
## test_flot_du_siege.gd — Ils entrent en flot ; les plus proches du héros sont de vrais ennemis
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_flot_du_siege.gd
## Le débit de la brèche, de la porte et des échelles ; personne ne reste coincé ; qui est vrai et
## qui est simple ; les archers ; et ce que coûte la foule. « -- cout » : la mesure seule.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Archer := preload("res://scripts/grand_siege/archer.gd")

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


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


func _compter(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return "[siege]" in l and morceau in l).size()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	banc.avec_image = false
	banc.nuit_prete.connect(func(n: Node3D) -> void: n.reglages["graine"] = 5)
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	if not "cout" in OS.get_cmdline_user_args():
		await _la_breche()
		await _la_porte()
		await _les_echelles()
		await _les_archers()
		await _contre_le_heros()
	await _le_cout()
	print("FLOT DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Beaucoup de vrais autour de lui, mais cinq au plus s'en prennent à lui ; les autres vont à la salle.
func _contre_le_heros() -> void:
	print("-- Contre le héros --")
	_nuit.aller_au_moment(PackedStringArray(["breche"]))
	while not _nuit.suite.mur_tombe:
		await _images(10)
	var depuis := _lignes.size()
	var ici := Vector3(0, 7.1, 72)
	var pire := 0
	var vrais := 0
	for i in 60 * 70:
		_heros.global_position = ici
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()
		_tenir_les_portes()
		var contre := 0
		for e: CharacterBody3D in _nuit.vivants():
			if e.is_physics_processing() and (e.marche == null or e.marche.has_method("en_poursuite") and e.marche.en_poursuite()):
				contre += 1
		pire = maxi(pire, contre)
		vrais = maxi(vrais, _nuit.vivants().size())
	var au_plus := int(_nuit.reglages["contre_le_heros_max"])
	# Un coup reçu du héros en retourne un de plus ; ici le héros ne frappe pas.
	_verifier(pire <= au_plus, "jamais plus de %d contre le héros à la fois (%d au pire, sur %d vrais)" % [au_plus, pire, vrais])
	var laissent := _lignes.slice(depuis).filter(func(l: String) -> bool: return "laisse le héros aux autres" in l).size()
	print("   %d ont laissé le héros aux autres" % laissent)


func _tenir_les_portes() -> void:
	_nuit.suite.cible_salle.pv = _nuit.suite.cible_salle.pv_max


func _la_breche() -> void:
	print("-- La brèche --")
	# Personne ne se bat, les nôtres non plus : ce qu'ils abattent se mesure dans test_soldats_du_siege.gd.
	var regles: Dictionary = _nuit.reglages["defenseurs"]
	var frappe: float = regles["frappe_part"]
	var arc: float = regles["arc"]["part"]
	regles["frappe_part"] = 0.0
	regles["arc"]["part"] = 0.0
	_nuit.aller_au_moment(PackedStringArray(["breche"]))
	_heros.global_position = Vector3(26, 7.1, 72)
	while not _nuit.suite.mur_tombe:
		await _images(10)
	var debut: float = _nuit.heure
	var premier := -1.0
	var devant := 0
	for i in 6 * 60:
		await _images(10)
		if premier < 0.0 and _nuit.flot.entres > 0:
			premier = _nuit.heure - debut
			debut = _nuit.heure
		if premier >= 0.0 and _nuit.heure - debut < 30.0:
			devant = _nuit.flot.entres
	_verifier(devant >= 12, "%d entrés en trente secondes, là où il en venait 5 ; le premier %.0f s après la chute" % [devant, premier])
	_verifier(_nuit.flot.au_plus >= 20, "%d dans la place à la fois" % _nuit.flot.au_plus)
	_verifier(_nuit.vivants().size() <= int(_nuit.reglages["debout_max"]), "dont %d vrais" % _nuit.vivants().size())
	var au_fond: int = _nuit.flot.debout().filter(func(s: RefCounted) -> bool: return s.ou.z > 40.0).size() + _nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.z > 40.0).size()
	_verifier(au_fond >= 12, "ils avancent : %d sont au second mur ou au-delà, une minute après" % au_fond)
	var par_dizaine := {}
	for s: RefCounted in _nuit.flot.debout():
		var cle := "z %d, %s" % [int(s.ou.z / 10.0) * 10, "marche" if s.point < s.route.size() else ("frappe " + String(s.but.name) if s.but != null else "cherche")]
		par_dizaine[cle] = par_dizaine.get(cle, 0) + 1
	print("   les simples : %s ; les vrais : %s ; la salle à %d sur %d" % [par_dizaine, _nuit.vivants().map(func(e: Node3D) -> int: return int(e.global_position.z)), _nuit.suite.cible_salle.pv, _nuit.suite.cible_salle.pv_max])
	if au_fond < 12:  # de quoi comprendre ceux qui n'avancent pas
		var avant := {}
		for s: RefCounted in _nuit.flot.debout().slice(0, 4):
			avant[s] = s.ou
		await _images(60)
		for s: RefCounted in avant:
			print("   un simple : de %s à %s en une seconde, point %d sur %d (%s), vers %s, au sol %.2f" % [avant[s], s.ou, s.point, s.route.size(), s.route.slice(maxi(s.point - 1, 0), s.point + 2), String(s.but.name) if s.but != null else "rien", _nuit.hauteur(s.ou.x, s.ou.z)])
	var immobiles: int = _nuit.flot.debout().filter(func(s: RefCounted) -> bool: return s.perdu).size()
	_verifier(immobiles == 0, "aucun sans chemin (%d)" % immobiles)
	# Les vrais sont les plus proches.
	var loin_des_vrais := 0.0
	for e: Node3D in _nuit.vivants():
		if _nuit.est_un_soldat(e):
			loin_des_vrais = maxf(loin_des_vrais, e.global_position.distance_to(_heros.global_position))
	var plus_pres: Variant = _nuit.flot.le_plus_pres(_heros.global_position, INF)
	_verifier(plus_pres == null or plus_pres.ou.distance_to(_heros.global_position) > loin_des_vrais - 14.0, "les vrais sont autour du héros (le plus loin à %.0f m)" % loin_des_vrais)
	# Jusqu'à l'aube, pas plus : la herse les retient plus longtemps depuis qu'elle est épaissie (#1570).
	while _nuit.en_cours() and _nuit.heure < _nuit.suite.aube_s():
		await _images(10)
	_verifier(not _nuit.en_cours() and _nuit.heure < _nuit.suite.aube_s(), "personne ne se bat : la grande salle tombe à %d:%02d" % [int(_nuit.heure) / 60, int(_nuit.heure) % 60])
	regles["frappe_part"] = frappe
	regles["arc"]["part"] = arc
	# La foule simple n'a pas de nœud : chacun de ses gestes a quand même sa ligne au journal.
	var un: Variant = _nuit.flot.le_plus_pres(Vector3(0, 7, 70), INF)
	if un != null:
		_nuit.flot.blesser(un, 1.0, "l'essai", "un coup")
	for morceau in ["entre par la brèche", "devient un vrai ennemi", "frappe la porte de la grande salle", "blesse le soldat", "tombe sous", "tire sur"]:
		_verifier(_compter(morceau) > 0, "au journal : « %s » (%d lignes)" % [morceau, _compter(morceau)])


func _la_porte() -> void:
	print("-- La grande porte --")
	_nuit.aller_au_moment(PackedStringArray(["belier"]))
	_heros.global_position = Vector3(26, 7.1, 72)
	while not _nuit.porte.est_tombee():
		_nuit.porte.encaisser()
	await _images(60 * 25)
	_verifier(_nuit.flot.entres >= 9, "tombée, il en passe %d en vingt-cinq secondes" % _nuit.flot.entres)


func _les_echelles() -> void:
	print("-- Une échelle --")
	_nuit.aller_au_moment(PackedStringArray(["echelles"]))
	_heros.global_position = Vector3(26, 7.1, 72)
	_lignes.clear()
	var debut := -1.0
	for i in 6 * 60:
		await _images(10)
		if debut < 0.0 and _compter("échelle posée") > 0:
			debut = _nuit.heure
		if debut >= 0.0 and _nuit.heure > debut + 20.0:
			break
	_verifier(_compter("prend pied") >= 5, "%d montés en vingt secondes, là où il en venait 3" % _compter("prend pied"))


func _les_archers() -> void:
	print("-- Nos archers --")
	_nuit.aller_au_moment(PackedStringArray(["echelles"]))
	_heros.global_position = Vector3(26, 7.1, 72)
	var archers: Array = _nuit.defenseurs.filter(func(h: Node3D) -> bool: return h is Archer)
	var regles_d: Dictionary = _nuit.reglages["defenseurs"]
	var en_tout: int = (regles_d["places"].size() + regles_d["archers"].size()) * _nuit.postes.size() + regles_d["porte"].size() + regles_d["reserve"].size()
	_verifier(archers.size() == regles_d["archers"].size() * _nuit.postes.size() and _nuit.defenseurs.size() == en_tout, "%d archers, %d des nôtres en tout" % [archers.size(), _nuit.defenseurs.size()])
	var volees := 0
	for i in 60 * 40:
		await _images(1)
		volees = maxi(volees, _nuit.fleches._vols.size())
	_verifier(volees >= 3, "ils tirent : %d flèches en l'air à la fois" % volees)
	_nuit.aller_au_moment(PackedStringArray(["breche"]))
	_heros.global_position = Vector3(26, 7.1, 72)
	await _images(60 * 32)
	archers = _nuit.defenseurs.filter(func(h: Node3D) -> bool: return h is Archer)
	var en_haut: int = archers.filter(func(h: Node3D) -> bool: return h.global_position.z > 44.0 and h.etat == h.Etat.DEBOUT).size()
	_verifier(en_haut >= 5, "le mur tombé, %d ont repris place au second rempart" % en_haut)


# Le temps de calcul d'un pas, selon ce qu'il y a dans la place. Sur le serveur : à comparer entre eux.
func _le_cout() -> void:
	print("-- Ce que coûte la foule --")
	var temps := {}
	for cas: Array in [["personne", 0, 0], ["5 vrais (avant)", 5, 5], ["12 vrais et 24 simples (maintenant)", 36, 12], ["36 vrais", 36, 36]]:
		_nuit.reglages["debout_max"] = cas[2]
		_nuit.reglages["flot"]["gardees"] = 0
		_nuit.reglages["flot"]["dedans_max"] = 0
		_nuit.aller_au_moment(PackedStringArray(["breche"]))
		_heros.global_position = Vector3(26, 7.1, 72)
		await _images(60 * 12)
		for i in cas[1]:
			_nuit.flot.ajouter(PackedVector3Array([Vector3(-20 + (i % 12) * 3.0, 0.1, 12.0 + (i / 12) * 3.0)]))
		await _images(60 * 7)
		# Sans attendre l'écran, la boucle va aussi vite qu'elle peut : l'horloge dit le coût de tout.
		var pire := 0
		var debut := Time.get_ticks_usec()
		for i in 600:
			var avant := Time.get_ticks_usec()
			await physics_frame
			pire = maxi(pire, Time.get_ticks_usec() - avant)
			_tenir_les_portes()
			root.get_node("Joueur").personnage.restaurer_tout()
		temps[cas[0]] = (Time.get_ticks_usec() - debut) / 600000.0
		print("   %s : %.2f ms par pas, %.1f au pire (%d vrais, %d simples)" % [cas[0], temps[cas[0]], pire / 1000.0, _nuit.vivants().size(), _nuit.flot.debout().size()])
	var vide: float = temps["personne"]
	# Le serveur est partagé : d'un essai à l'autre, la mesure bouge d'un quart. Sans rien pour les
	# simples, on serait au tiers.
	var part: float = (temps["12 vrais et 24 simples (maintenant)"] - vide) / maxf(temps["36 vrais"] - vide, 0.01)
	_verifier(part < 0.75, "la foule simple coûte bien moins que de vrais ennemis (%d %% de 36 vrais)" % roundi(100 * part))
