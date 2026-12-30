extends SceneTree
## =============================================================================
## test_mines_partie.gd — Une partie des mines, du réveil à la mort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mines_partie.gd
## Les quatre morceaux ensemble (lieu, ennemis, manches, démon) : le réveil, le nain, les trois
## gobelins, la récompense, la manche 1, le saut à la dixième (/vague 10), les derniers qui
## s'enfuient, le démon, sa mort, la onzième auprès du nain, puis la mort du héros.
## Un faux joueur invincible tue de loin : ce test dit que la partie s'enchaîne, pas qu'elle
## est bien réglée.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const PREMIERE := "quete_premiers_os"
const FICHIER := "user://test_mines_partie.json"
const TEMOIN := "la partie d'une autre carte"

var _echecs := 0
var _auto: Node
var _joueur: Node
var _heros: CharacterBody3D
var _vagues: Node3D
var _manches: Node3D
var _demon: Node3D
var _nain: Node3D
var _dialogue: Node
var _choix: Node


func _init() -> void:
	await process_frame
	_nettoyer()
	_auto = root.get_node("Sauvegarde")
	_auto.chemin_carnet = "user://test_mines_partie_carnet.cfg"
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
	_demon = current_scene.demon
	_nain = current_scene.get_node("Pnjs/Nain")
	_dialogue = current_scene.get_node("Dialogue")
	_choix = current_scene.get_node("EcranChoix")
	_verifier(Catalogue.lister_erreurs().is_empty(), "aucune faute dans les données : %s" % [Catalogue.lister_erreurs()])
	await _le_debut()
	await _la_premiere()
	await _la_dixieme()
	await _le_demon()
	await _la_onzieme()
	await _la_mort()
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
	await _secondes(0.6)
	_dialogue._ouvrir(_nain)
	await process_frame


# Rend la manche finie, puis accepte la suivante, comme avec les boutons.
func _rendre_et_repartir() -> void:
	await _parler()
	if _dialogue.bouton_rendre.visible:
		_dialogue.bouton_rendre.pressed.emit()
		await _secondes(0.6)
		await _parler()
	print("  le nain : « %s »" % _dialogue.texte.text)
	_dialogue._sourd_jusqu_a = 0
	_verifier(_dialogue.bouton_accepter.visible, "il propose la manche %d" % _joueur.assaut.prochaine)
	_dialogue.bouton_accepter.pressed.emit()
	_dialogue.fermer()
	await _secondes(1.0)


# Le héros en tue [param par_s] par seconde, les plus proches de la porte d'abord, tant qu'il en reste plus de [param jusqu_a].
func _abattre(par_s: float, jusqu_a: int, limite_s: float) -> float:
	var du := 0.0
	var temps := 0.0
	while temps < limite_s and _vagues.en_cours() and _vagues.restants() > jusqu_a:
		await _secondes(0.25)
		temps += 0.25
		du += par_s * 0.25
		var vivants: Array = _vagues.ennemis_vivants()
		vivants.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.length() < b.global_position.length())
		while du >= 1.0 and not vivants.is_empty() and _vagues.restants() > jusqu_a:
			du -= 1.0
			var cible: Node3D = vivants.pop_front()
			if cible.global_position.length() < 70.0:
				cible.subir_degats(cible.personnage.obtenir_pv())
		du = minf(du, 3.0)
	return temps


func _le_debut() -> void:
	print("\n-- Le réveil, le nain, trois gobelins --")
	_verifier(current_scene.has_node("Reveil"), "on se réveille dans le noir")
	await _secondes(6.0)
	_verifier(not current_scene.has_node("Reveil") and Assaut.dans_la_cour(_heros.global_position), "puis la lueur des torches, dans le tombeau")
	await _parler()
	print("  le nain : « %s »" % _dialogue.texte.text)
	_dialogue.bouton_accepter.pressed.emit()
	_dialogue.fermer()
	_verifier(_manches.get_child_count() == 3, "trois gobelins derrière la porte")
	for gobelin in _manches.get_children():
		gobelin.subir_degats(gobelin.personnage.obtenir_pv())
	await _secondes(0.5)
	await _parler()
	_dialogue.bouton_rendre.pressed.emit()
	await process_frame
	await process_frame
	_verifier(_choix.est_ouvert() and _joueur.quetes.situation(PREMIERE) == "terminee", "il donne la récompense (%s)" % _joueur.quetes.situation(PREMIERE))
	for i in 70:
		await process_frame
	_choix.choisir(0)
	await _secondes(0.5)


func _la_premiere() -> void:
	print("\n-- La manche 1 --")
	await _rendre_et_repartir()
	_verifier(_vagues.numero == 1 and _manches.tambours_battent(), "la manche 1 part, les tambours battent")
	var duree := await _abattre(1.5, 0, 150.0)
	await _secondes(1.0)
	_verifier(not _vagues.en_cours() and _joueur.assaut.prochaine == 2, "repoussée en %d s, tombeau à %d %%" % [duree, roundi(_joueur.assaut.vie * 100.0)])
	_verifier(_joueur.quetes.situation(Assaut.QUETE) == "a_rendre", "sa récompense attend chez le nain")


func _la_dixieme() -> void:
	print("\n-- La manche 10 --")
	print("  /vague 10 : ", _vagues.commande(PackedStringArray(["10"])))
	await _secondes(1.0)
	_verifier(_vagues.numero == 10 and _vagues._total >= 165, "la manche 10 part, %d ennemis" % _vagues._total)
	_heros.global_position = Lieu.place("coffre") + Vector3(4, 0.1, 8)
	var au_plus := 0
	var sortes := {}
	var duree := 0.0
	while duree < 420.0 and _demon.etape == _demon.Etape.ATTEND and _vagues.en_cours():
		duree += maxf(await _abattre(2.5, 12, 2.0), 0.25)
		await _secondes(0.25)
		_joueur.assaut.vie = maxf(_joueur.assaut.vie, 0.5)
		au_plus = maxi(au_plus, _vagues.ennemis_vivants().size())
		for ennemi: Node3D in _vagues.ennemis_vivants():
			sortes[ennemi.get_meta("sorte")] = true
	print("  %d s, %d vivants au plus, sortes : %s" % [duree, au_plus, sortes.keys()])
	_verifier(sortes.size() == 6, "les six sortes d'ennemis sont venues")
	_verifier(_demon.etape == _demon.Etape.NOIR and _vagues.en_cours(), "les derniers sont là : le noir se fait")
	_verifier(_vagues.restants() == 0 and not _vagues._fuyards.is_empty(), "%d gobelins s'enfuient" % _vagues._fuyards.size())
	await _secondes(1.0)
	_verifier(not _manches.tambours_battent(), "les tambours se taisent")


func _le_demon() -> void:
	print("\n-- Le démon --")
	_heros.global_position = Lieu.place("salle") + Vector3(0, 0.1, 12)
	await _secondes(13.0)
	var lieu: Lieu = current_scene.lieu
	_verifier(lieu.torches.all(func(t: Node3D) -> bool: return not t.visible), "toutes les torches de la salle sont éteintes")
	_verifier(_vagues._fuyards.is_empty(), "il ne reste aucun gobelin")
	var corps: Node3D = _demon.corps
	_verifier(corps != null and corps.est_sorti() and corps.barre.visible, "il est sorti, avec sa barre de vie")
	if corps == null:
		return
	var attaques := {}
	corps.prepare.connect(func(nom: String) -> void: attaques[nom] = true)
	for i in 120:
		await _secondes(1.0)
		_heros.global_position = corps.global_position + Vector3(sin(i), 0.0, cos(i)) * (4.0 if i % 2 == 0 else 9.0) + Vector3.UP * 0.1
		if i == 20:
			corps.subir_degats(ceili(corps.pv_max * 0.5))
		if i > 20 and attaques.size() == 4:
			break  # il les tire au hasard
	_verifier(attaques.size() == 4, "ses attaques : %s" % [attaques.keys()])
	corps.subir_degats(corps.pv_max)
	await _secondes(6.0)
	_verifier(not _vagues.en_cours() and _joueur.assaut.prochaine == 11, "mort, la manche 10 est repoussée")
	_verifier(lieu.torches.all(func(t: Node3D) -> bool: return t.visible), "les torches se rallument")


func _la_onzieme() -> void:
	print("\n-- La manche 11 --")
	await _rendre_et_repartir()
	_verifier(_vagues.numero == 11 and _vagues._total > 165 and _manches.tambours_battent(), "la 11 part, %d ennemis, les tambours reviennent" % _vagues._total)
	await _abattre(2.5, _vagues._total - 40, 60.0)
	_verifier(_vagues.dedans() + _vagues._abattus >= 40 and _demon.etape == _demon.Etape.ATTEND, "ils viennent, sans le démon")


func _la_mort() -> void:
	print("\n-- La mort --")
	var ancienne := current_scene
	_heros.get_node("CombatJoueur").tuer(true, "Gobelin des mines")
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
	_verifier("Démon d'en bas éteint" in ecran.texte(), "il compte le démon")
	ecran._fermer()
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene != ancienne and current_scene.is_node_ready():
			break
	for i in 30:
		await process_frame
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _joueur.quetes.situation(PREMIERE) == "a_donner" and current_scene.has_node("Reveil"),
		"on se réveille au début, tout est perdu")
	_verifier(Cartes.CARTES.keys().all(func(carte: String) -> bool:
		return carte == "mines" or FileAccess.get_file_as_string(_auto.chemin_de(carte)) == TEMOIN), "les parties des autres cartes n'ont pas bougé")


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_mines_partie"):
			DirAccess.remove_absolute("user://" + fichier)
