extends SceneTree
## =============================================================================
## test_gardien_etoile.gd — Le gardien de l'étoile : ses coups, puis des combats au pilote
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardien_etoile.gd
##   ... -- seulement=combats     une seule partie (voir PARTIES)
## Un sol plat et le vrai héros, conduit par les vraies touches (pilote_etoile.gd).

const Pilote := preload("res://scripts/pilote_etoile.gd")
const Pluie := preload("res://scripts/pluie_d_etoiles.gd")
const Apparition := preload("res://scripts/apparition.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Butin := preload("res://scripts/butin.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const PARTIES := ["regle", "sortie", "taille", "fracas", "eclats", "enchainements", "mort_du_heros", "combats", "fonceur"]
const NIVEAU := 10
const COMBATS := 6
const LIMITE_S := 300.0
const VOULU_S := [90.0, 150.0]  # environ deux minutes
const PAS := 1.0 / 60.0
const AVANT_LUI := Vector3(0.0, 0.05, 3.0)

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _lui: CharacterBody3D
var _suites: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le gardien de l'étoile ===")
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("attaque_1_zone", false)
	Catalogue.obtenir_pnj(Pluie.ID)["niveaux_donnes"] = 0  # tous les combats au même niveau
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(200.0, 2.0, 200.0)
	sol.add_child(forme)
	sol.position.y = -1.0
	_monde.add_child(sol)
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_combat = _heros.get_node("CombatJoueur")
	_equiper()
	await _attendre(0.2)
	for partie: String in choix:
		print("--- ", partie)
		await call("_" + partie)
	Input.action_release("avancer")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _regle() -> void:
	for nom: String in ["taille", "fracas"]:
		var coup: Dictionary = Pluie.reglages()["gardien"]["coups"][nom]
		var voulue := RegleDegats.part_annoncee(coup["annonce_s"])
		_verifier(absf(coup["part"] - voulue) <= voulue * RegleDegats.reglage("marge"),
			"%s : %.1f %% de la vie (la règle donne %.1f %%)" % [nom, coup["part"] * 100.0, voulue * 100.0])
	var eclats: Dictionary = Pluie.reglages()["gardien"]["coups"]["eclats"]
	_verifier(eclats["part"] <= RegleDegats.part_annoncee(eclats["annonce_s"]), "éclats : pas plus que la règle")


func _sortie() -> void:
	await _neuf()
	_verifier(not _lui.est_sorti() and _lui.pourquoi_intouchable() != "", "il sort de terre")
	var pv: int = _lui.personnage.obtenir_pv()
	_lui.subir_degats(50)
	_verifier(_lui.personnage.obtenir_pv() == pv, "on ne le blesse pas encore")
	var temps := await _jusqu_a(func() -> bool: return _lui.est_sorti(), 5.0)
	_verifier(absf(temps - float(_lui.reglage["sortie_s"])) < 0.1 and _lui.modele_racine.position.y == _lui._pieds, "debout après %.1f s, les pieds au sol" % temps)
	_lui.subir_degats(50)
	_verifier(_lui.personnage.obtenir_pv() < pv and not _lui.repoussable(), "alors, si ; mais rien ne le repousse")


func _taille() -> void:
	await _face_a_face()
	await _un_coup("taille")
	var perte := _part_perdue()
	var voulue: float = RegleDegats.avant_armure(0.24, "rare") * (1.0 - _combat.reduction_armure())
	_verifier(_suites == ["touché"] and absf(perte - voulue) < 0.03, "non parée : %.0f %% de vie, %.0f attendus" % [perte * 100.0, voulue * 100.0])
	_verifier(Etourdissement.est_etourdi(_heros), "et elle étourdit, comme tout coup doré (coup_dore.gd)")
	await _face_a_face()
	await _un_coup("taille", 0.3)
	_verifier(_suites == ["paré"] and _part_perdue() < 0.001, "le bouclier l'arrête %s" % [_suites])
	_verifier(not Etourdissement.est_etourdi(_heros), "parée, elle n'étourdit pas")
	_verifier(_lui.fragilite > 1.0 and _lui._ouvert > 1.0, "et il reste ouvert")
	_verifier(_lui.signe_vulnerable.allume, "ouvert, ça se voit : le signe « frappe maintenant » est allumé")
	await _attendre(float(_lui.reglage["contre_s"]) + 0.1)
	_verifier(_lui.fragilite == 1.0, "puis se reprend")
	await _face_a_face()
	_lui._annoncer("taille", _heros.global_position - _lui.global_position)
	await _attendre(0.2)
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.05, -3.0)
	await _jusqu_a(func() -> bool: return _lui.coup.is_empty(), 3.0)
	_verifier(_suites == ["esquivé"] and _part_perdue() < 0.001, "derrière lui, elle passe à côté")


func _fracas() -> void:
	await _face_a_face()
	await _un_coup("fracas", 0.3)
	_verifier(_suites == ["touché"] and _part_perdue() > 0.2, "le bouclier n'y peut rien : %.0f %% de vie" % (_part_perdue() * 100.0))
	_verifier(not Etourdissement.est_etourdi(_heros), "pas doré : il n'étourdit pas")
	await _face_a_face()
	_lui._annoncer("fracas", _heros.global_position - _lui.global_position)
	await _attendre(0.2)
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.05, 8.0)
	await _jusqu_a(func() -> bool: return _lui.coup.is_empty(), 3.0)
	_verifier(_suites == ["esquivé"] and _part_perdue() < 0.001 and _lui.fragilite > 1.0, "sorti de la zone : rien, et il reste ouvert")


func _eclats() -> void:
	await _face_a_face(Vector3(0.0, 0.05, 9.0))
	_lui._annoncer("eclats", _heros.global_position - _lui.global_position)
	var vues := {}
	await _jusqu_a(func() -> bool:
		_lui._souffle = 10.0
		for noeud: Node in _monde.get_children():
			if noeud.has_method("dans_la_zone"):
				vues[noeud.get_instance_id()] = noeud.global_position
		return false, 5.0)
	_verifier(vues.size() == int(_lui.reglage["coups"]["eclats"]["nombre"]), "%d étoiles tombent" % vues.size())
	_verifier(_part_perdue() > 0.1, "rester sur place, c'est les prendre : %.0f %% de vie" % (_part_perdue() * 100.0))


func _enchainements() -> void:
	await _face_a_face()
	var avant: Array = []
	var pareils := 0
	for i in 60:
		var suite: Array = _lui._choisir()
		pareils += int(suite == avant)
		avant = suite
	_verifier(pareils == 0, "jamais deux fois de suite le même enchaînement")
	_lui.subir_degats(roundi(_lui.pv_max * 0.6))
	_verifier(_lui.furie and _lui._choisir() in _lui.reglage["enchainements_furie"], "sous la moitié de sa vie, il en change")


func _mort_du_heros() -> void:
	await _face_a_face()
	_lui.subir_degats(100)
	_lui._annoncer("fracas", _heros.global_position - _lui.global_position)
	await _attendre(0.2)
	_lui.oublier_joueur()
	_verifier(_lui.coup.is_empty() and _suites == ["annulé"], "le héros tombé, son coup s'arrête")
	_verifier(_lui.find_children("ZoneDuGardien*", "", false, false).all(func(z: Node) -> bool: return z.is_queued_for_deletion()), "et sa zone s'efface")


func _combats() -> void:
	var temps: Array[float] = []
	var gagnes := 0
	var pas_finis := 0
	var sans_se_battre := 0
	for graine in range(1, COMBATS + 1):
		var bilan := await _un_combat(graine, "applique", 0.05)
		gagnes += int(bilan["gagne"])
		pas_finis += int(not bilan["fini"])
		sans_se_battre += int(bilan["gagne"] and bilan["coups"] == 0)
		if bilan["gagne"]:
			temps.append(bilan["temps"])
	temps.sort()
	var milieu: float = temps[temps.size() / 2] if not temps.is_empty() else 0.0
	print("     gagnés : %d sur %d ; temps du milieu : %.0f s ; de %.0f à %.0f s" % [gagnes, COMBATS, milieu,
		temps[0] if not temps.is_empty() else 0.0, temps[-1] if not temps.is_empty() else 0.0])
	_verifier(gagnes >= COMBATS / 2, "un joueur appliqué gagne au moins une fois sur deux (%d sur %d)" % [gagnes, COMBATS])
	_verifier(pas_finis == 0, "chaque combat se finit avant %.0f s (%d pas fini)" % [LIMITE_S, pas_finis])
	_verifier(sans_se_battre == 0, "aucun gagné sans qu'il frappe (%d)" % sans_se_battre)
	# La durée est de l'équilibrage, remis à plus tard (tient_s ne bouge pas) : écrite, pas jugée.
	var duree := "combat gagné en %.0f s au milieu, cible de la fiche %.0f à %.0f s" % [milieu, VOULU_S[0], VOULU_S[1]]
	print("[NOTE]  ", duree)
	root.get_node("Debug").noter("étoile", "essai : " + duree)


func _fonceur() -> void:
	var gagnes := 0
	for graine in range(1, 4):
		gagnes += int((await _un_combat(graine, "fonce", 0.0))["gagne"])
	_verifier(gagnes == 0, "frapper sans regarder perd toujours (%d gagné sur 3)" % gagnes)


func _un_combat(graine: int, style: String, rate: float) -> Dictionary:
	seed(graine)
	load("res://scripts/ennemi.gd").tirage.seed = graine
	await _neuf(Vector3(0.0, 0.05, 12.0))
	await _jusqu_a(func() -> bool: return _lui.est_sorti(), 5.0)
	_suites.clear()
	var pilote := Pilote.new(_heros, _lui, style)
	pilote.hasard.seed = graine
	pilote.rate = rate
	var duree := await _jusqu_a(func() -> bool:
		pilote.jouer(PAS)
		return not _lui.est_vivant() or not _combat.est_vivant(), LIMITE_S)
	pilote.lacher_tout()
	var bilan := {"gagne": not _lui.est_vivant(), "temps": duree, "fini": not _lui.est_vivant() or not _combat.est_vivant(),
		"coups": _suites.size()}
	print("     combat %d (%s) : %s en %.0f s, reste %.0f %% de vie, à lui %.0f %% ; %s" % [graine, style,
		"gagné" if bilan["gagne"] else "perdu", duree, (1.0 - _part_perdue()) * 100.0,
		100.0 * _lui.personnage.obtenir_pv() / _lui.pv_max,
		", ".join(["touché", "paré", "esquivé"].map(func(s: String) -> String: return "%s %d" % [s, _suites.count(s)]))])
	return bilan


# --- Aides ------------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


func _jusqu_a(condition: Callable, limite: float) -> float:
	var temps := 0.0
	while not condition.call() and temps < limite:
		await physics_frame
		temps += PAS
	return temps


# Le héros pour lequel il est réglé : à son niveau, équipé de la rareté de référence.
func _equiper() -> void:
	var joueur := root.get_node("Joueur")
	joueur.personnage.gagner_niveaux(NIVEAU - 1)
	var rarete := RegleDegats.rarete_de_reference(Pluie.ID, "miniboss")
	for id: String in ["epee", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
			"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit"]:
		var objet: String = Butin.cle(id, rarete, NIVEAU)
		joueur.inventaire.ajouter(objet, 1)
		if not joueur.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet):
			print("     pas équipé : ", id)


## Un gardien neuf au milieu, qui sort de terre, et le héros en pleine forme à [param ou].
func _neuf(ou := AVANT_LUI) -> void:
	Input.action_release("avancer")
	for noeud: Node in _monde.get_children():
		if noeud == _lui or noeud.has_method("dans_la_zone"):
			noeud.free()
	_combat.interrompre()
	_combat._recharges.clear()
	for nom in ["Etourdissement", "Bousculade"]:
		var etat := _heros.get_node_or_null(nom)
		if etat != null:
			etat.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_heros.velocity = Vector3.ZERO
	_heros.global_position = ou
	_heros.cap = PI
	await _attendre(0.2)
	_lui = Apparition.creer(Pluie.ID)
	_lui.set_meta("poste_bulle", true)
	_monde.add_child(_lui)
	_suites.clear()
	_lui.coup_fini.connect(func(suite: String) -> void: _suites.append(suite))
	_lui.sortir()


## Debout devant lui, et lui ne décide rien.
func _face_a_face(ou := AVANT_LUI) -> void:
	await _neuf(ou)
	await _jusqu_a(func() -> bool: return _lui.est_sorti(), 5.0)
	_lui._souffle = 1000.0
	await _jusqu_a(func() -> bool: return _lui.etat == _lui.Etat.ATTAQUE, 2.0)
	_lui._suite = ["eclats"]  # il en a le droit de loin : il ne s'approche pas
	_lui._souffle = 1000.0
	_heros.global_position = _lui.global_position + ou
	root.get_node("Joueur").personnage.restaurer_tout()
	await physics_frame
	_suites.clear()


## [param leve_avant_s] : le héros lève son bouclier ce temps avant que le coup tombe.
func _un_coup(nom: String, leve_avant_s := 0.0) -> void:
	_lui._annoncer(nom, _heros.global_position - _lui.global_position)
	if leve_avant_s > 0.0:
		await _jusqu_a(func() -> bool: return _lui._annonce <= leve_avant_s, 3.0)
		_combat.lancer("blocage")
	await _jusqu_a(func() -> bool: return _lui.coup.is_empty(), 3.0)


# Part de la vie du héros nu (pv_max_sans_equipement) : comme les coups de tous les ennemis et
# test_boss_final_eau ; la vie que porte l'équipement (caracteristiques) n'en change pas la part.
func _part_perdue() -> float:
	var p: Personnage = root.get_node("Joueur").personnage
	return float(p.obtenir_pv_max() - p.obtenir_pv()) / p.pv_max_sans_equipement()
