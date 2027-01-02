extends SceneTree
## =============================================================================
## test_mines_manches.gd — Les mines : le nain, le début et les manches
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mines_manches.gd
## Le vrai dialogue, la vraie quête, la vraie foule : on se réveille, on tue trois gobelins,
## on lance une manche, on laisse la foule s'entasser sur le tombeau, puis elle s'enfuit.
## Enfin on meurt : la partie des mines repart de zéro, celles des autres cartes ne bougent pas.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const VaguesChateau := preload("res://scripts/vagues_chateau.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const PREMIERE := "quete_premiers_os"
const FICHIER := "user://test_mines_manches.json"
const TEMOIN := "la partie d'une autre carte"

var _echecs := 0
var _auto: Node
var _joueur: Node
var _heros: CharacterBody3D
var _vagues: Node3D
var _manches: Node3D
var _nain: Node3D
var _dialogue: Node
var _choix: Node


func _init() -> void:
	await process_frame
	_nettoyer()
	_auto = root.get_node("Sauvegarde")
	_auto.chemin_carnet = "user://test_mines_manches_carnet.cfg"
	_auto._automatique = true  # comme en jeu, dans ces fichiers
	_auto._autre_chemin = FICHIER
	for carte: String in Cartes.CARTES:
		if carte != "mines":
			FileAccess.open(_auto.chemin_de(carte), FileAccess.WRITE).store_string(TEMOIN)
	change_scene_to_file(Cartes.CARTES["mines"]["scene"])
	await process_frame
	await process_frame
	_joueur = root.get_node("Joueur")
	_heros = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_manches = current_scene.manches
	_nain = current_scene.get_node("Pnjs/Nain")
	_dialogue = current_scene.get_node("Dialogue")
	_choix = current_scene.get_node("EcranChoix")
	await _le_reveil()
	await _les_trois_premiers()
	await _la_boutique()
	_les_nombres()
	await _la_foule_s_entasse()
	await _elle_s_enfuit()
	await _mourir()
	_auto.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += int(not condition)


# Le héros ne meurt pas, et une carte de niveau est prise tout de suite.
func _secondes(duree: float) -> void:
	for i in roundi(duree * 60.0):
		_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		if _choix.est_ouvert():
			_choix._ouvert_depuis = 10.0
			_choix.choisir(0)
		await physics_frame


func _parler() -> void:
	_heros.global_position = _nain.global_position + Vector3(2.0, 0.1, 0.0)
	await _secondes(0.2)
	_dialogue._ouvrir(_nain)
	await process_frame


func _ecrit(noeud: Node) -> String:
	return "\n".join(noeud.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


func _le_reveil() -> void:
	print("\n-- Le réveil --")
	var reveil := current_scene.get_node_or_null("Reveil")
	_verifier(reveil != null and "«" in _ecrit(reveil), "une voix dans le noir : %s" % (_ecrit(reveil) if reveil != null else ""))
	await _secondes(6.0)
	_verifier(not current_scene.has_node("Reveil"), "la lueur des torches revient, et l'écran est libre")
	_verifier("Va voir le nain" in _ecrit(current_scene.get_node("SuiviQuetes")), "le suivi dit quoi faire")


func _les_trois_premiers() -> void:
	print("\n-- Trois gobelins --")
	await _parler()
	_verifier("Trois gobelins" in _dialogue.texte.text and _dialogue.bouton_accepter.visible, "le nain : « %s »" % _dialogue.texte.text)
	_verifier(_nain.lecteur.current_animation.ends_with("Parler"), "il parle avec les mains")
	_dialogue.bouton_accepter.pressed.emit()
	_dialogue.fermer()
	for gobelin in _manches.get_children():
		gobelin.subir_degats(gobelin.personnage.obtenir_pv())
	await _secondes(0.5)
	_verifier(_joueur.quetes.situation(PREMIERE) == "a_rendre", "les trois sont tombés, la quête est à rendre")
	await _parler()
	_dialogue.bouton_rendre.pressed.emit()
	await process_frame
	await process_frame
	_verifier(_choix.est_ouvert() and "Il t'a donné" in _ecrit(_choix) and "Un bisou barbu" in _ecrit(_choix), "sa récompense, au masculin")
	for i in 70:
		await process_frame
	_choix.choisir(0)
	await _secondes(0.5)
	_verifier(_joueur.quetes.quete_du_donneur("pnj_villageoise") == Assaut.QUETE, "il propose la première manche")


func _la_boutique() -> void:
	print("\n-- Le marchand --")
	var marchand: Node3D = current_scene.get_node("Pnjs/Marchand")
	_heros.global_position = marchand.global_position + Vector3(0.0, 0.1, 2.0)
	await _secondes(0.2)
	var boutique := current_scene.get_node("Boutique")
	boutique.ouvrir(marchand)
	await process_frame
	_verifier(boutique.est_ouvert() and not _joueur.marchand.stock.is_empty(), "%s ouvre, %d articles" % [boutique.titre.text, _joueur.marchand.stock.size()])
	boutique.fermer()
	await _secondes(0.2)


func _les_nombres() -> void:
	print("\n-- Les manches --")
	var combien := func(numero: int) -> int:
		return Assaut.composition(numero, 7).reduce(func(somme: int, g: Dictionary) -> int:
			return somme + g["ennemis"].values().reduce(func(s: int, k: int) -> int: return s + k, 0), 0)
	var suite := range(1, 13).map(combien)
	_verifier(suite == [10, 25, 45, 62, 75, 90, 107, 129, 155, 165, 167, 169], "peu au début, puis la foule : %s" % [suite])
	_verifier(range(1, 12).all(func(i: int) -> bool: return suite[i] > suite[i - 1]), "toujours plus nombreux")
	# Ce que rapportaient 36, 43 et 52 ennemis, avant qu'ils soient moins nombreux.
	var gains := range(1, 11).map(func(numero: int) -> int: return combien.call(numero) * roundi(50.0 * Assaut.part_de_recompense(numero)))
	_verifier(absi(gains[0] - 288) <= 15 and absi(gains[1] - 387) <= 15 and absi(gains[2] - 572) <= 15
		and range(3, 10).all(func(i: int) -> bool: return gains[i] == suite[i] * roundi(50.0 * float(Assaut.reglages()["renfort"]["part_de_recompense"][mini(i, 8)]))),
		"chaque manche rapporte autant qu'avant : %s" % [gains])
	_verifier(["coup_brutal", "charge", "lancer_hache", "blocage"].all(func(id: String) -> bool: return Styles.niveau_du_sort(id) == 1)
		and Styles.niveau_du_sort("geant") == 10, "cinq sorts dès le réveil, le coup ultime au niveau 10")
	_verifier(VaguesChateau.genre_de_la_cause("Le démon d'en bas", 0) == "demon" and Assaut.phrase("moqueries.demon") != "",
		"tué par le démon, le nain a son mot à dire")


func _la_foule_s_entasse() -> void:
	print("\n-- La foule sur le tombeau --")
	await _parler()
	await _secondes(0.6)
	_dialogue._afficher()
	print("  le nain : « %s »" % _dialogue.texte.text)
	_dialogue._sourd_jusqu_a = 0
	_dialogue.bouton_accepter.pressed.emit()
	_dialogue.fermer()
	_heros.global_position = Lieu.place("coffre") + Vector3(4, 0.1, 8)
	await _secondes(1.0)
	_verifier(_vagues.numero == 1 and _manches.tambours_battent(), "la manche 1 part, les tambours battent")
	var au_plus := 0
	for i in 75:
		await _secondes(1.0)
		var tapent := _frappeurs()
		au_plus = maxi(au_plus, tapent)
		if i % 5 == 0:
			print("  %d s : %d dedans, %d tapent, tombeau %.0f %%" % [i, _vagues.dedans(), tapent, _joueur.assaut.vie * 100.0])
		if tapent >= 9 or _joueur.assaut.vie < 0.2:
			break
	var centre := Lieu.place("tombeau")
	var loin: float = _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return e.marche.arrive()) \
		.reduce(func(m: float, e: Node3D) -> float: return maxf(m, e.global_position.distance_to(centre)), 0.0)
	_verifier(au_plus >= 9, "%d gobelins tapent dessus ensemble, à %.1f m au plus (%d places)" % [au_plus, loin, _manches._places.combien()])
	_verifier(_joueur.assaut.vie < 1.0, "le tombeau souffre : %.0f %%" % (_joueur.assaut.vie * 100.0))
	_verifier(not _joueur.assaut.atteinte and _manches._nain_couche, "le nain fait le mort, sa récompense n'est pas perdue")
	_verifier(_nain.lecteur.assigned_animation.ends_with("Death"), "couché pour de vrai")


func _frappeurs() -> int:
	return _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool:
		return not e.marche.en_poursuite() and e.marche.arrive()).size()


func _elle_s_enfuit() -> void:
	print("\n-- La fuite --")
	_vagues.retenir_fin(&"test")
	var vie: float = _joueur.assaut.vie
	var gobelins: Array = _vagues.ennemis_vivants()
	var avant := gobelins.map(func(e: Node3D) -> Vector3: return e.global_position)
	_vagues.faire_fuir()
	_verifier(_vagues.restants() == 0 and _vagues._abattus == _vagues._total, "plus personne à abattre, tout de suite")
	await _secondes(4.0)
	# Collé au flanc du tombeau, un gobelin hésite parfois deux secondes avant de partir.
	var partis := range(gobelins.size()).filter(func(i: int) -> bool:
		return is_instance_valid(gobelins[i]) and gobelins[i].global_position.distance_to(avant[i]) > 12.0 and gobelins[i].global_position.z < avant[i].z).size()
	_verifier(partis * 2 > gobelins.size(), "ils courent vers les galeries, %d sur %d déjà loin" % [partis, gobelins.size()])
	_verifier(_joueur.assaut.vie == vie and not _manches.tambours_battent(), "ils ne tapent plus, les tambours se taisent")
	_verifier(_vagues.en_cours(), "la manche attend le démon")
	await _secondes(8.0)
	_verifier(_vagues._fuyards.is_empty() and not gobelins.any(is_instance_valid), "ils ont disparu")
	_vagues.liberer_fin(&"test")
	await _secondes(0.5)
	_verifier(not _vagues.en_cours() and _joueur.assaut.prochaine == 2 and not _manches._nain_couche, "la manche finit, la suivante attend, le nain se relève")
	_verifier(_joueur.quetes.situation(Assaut.QUETE) == "a_rendre", "la récompense est à prendre")


func _mourir() -> void:
	print("\n-- La mort --")
	var ancienne := current_scene
	_heros.get_node("CombatJoueur").tuer(true, "Le démon d'en bas")
	var ecran: Node = null
	for i in 900:
		await physics_frame
		ecran = _vagues._ecran
		if ecran != null and ecran.est_ouvert():
			break
	_verifier(ecran != null, "l'écran de fin s'ouvre")
	if ecran == null:
		return
	print("  " + ecran.texte().replace("\n", "\n  "))
	_verifier("MANCHE 1" in ecran.texte() and "Nouveau record" in ecran.texte(), "il compte en manches, et garde le record")
	ecran._fermer()
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene != ancienne and current_scene.is_node_ready():
			break
	for i in 30:
		await process_frame
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _joueur.quetes.situation(PREMIERE) == "a_donner" and current_scene.has_node("Reveil"),
		"on se réveille au début, tout est perdu")
	_verifier(int(_auto.compte["record_vagues"]["vague"]) == 1, "sauf le record")
	_verifier(Cartes.CARTES.keys().all(func(carte: String) -> bool:
		return carte == "mines" or FileAccess.get_file_as_string(_auto.chemin_de(carte)) == TEMOIN), "les parties des autres cartes n'ont pas bougé")


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_mines_manches"):
			DirAccess.remove_absolute("user://" + fichier)
