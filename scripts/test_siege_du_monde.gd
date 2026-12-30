extends SceneTree
## =============================================================================
## test_siege_du_monde.gd — Le grand siège vient tout seul, avec ou sans le héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_du_monde.gd
## Le temps du monde est poussé à la main (avancer()). La partie passe par un vrai fichier, à lui,
## effacé à la fin. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const FICHIER := "user://test_siege_du_monde.json"
const ID := "grand_siege"
const ATTENDUS := 24  # vérifications : moins, c'est que le test s'est arrêté en route

var _nb := 0
var _echecs := 0
var _auto: Node
var _joueur: Node
var _horloge: Node
var _siege: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _pas(n: int) -> void:
	for i in n:
		await physics_frame


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_siege_du_monde"):
			DirAccess.remove_absolute("user://" + fichier)


func _attendre(carte: String) -> void:
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and current_scene.is_node_ready():
			break
	await _pas(90)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_horloge = get_first_node_in_group("horloge_du_monde")
	_siege = current_scene.get_node_or_null("SiegeDuMonde")


# Une partie neuve, [param feux] feux d'alarme allumés, et les signes qui commencent.
func _annoncer(feux: int) -> void:
	_auto.visite = {}
	change_scene_to_file(Cartes.ACCUEIL)
	await _pas(20)
	_nettoyer()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre("essai")
	_joueur.personnage.gagner_niveaux(6)
	_joueur.inventaire.gagner_pieces(123)
	_auto.lieux["feux"] = {"etape": "", "memoire": {"feux": range(7).map(func(i: int) -> float: return 1.0 if i < feux else 0.0)}}
	var dit: String = _horloge.appeler(ID)
	_verifier(dit == "" and _horloge.etat(ID) == Horloge.SIGNES and _siege.messager != null and _siege._cendre.amount_ratio < 0.3, "les signes commencent : un peu de cendre, un messager %s" % dit)


func _avancer(secondes: float) -> void:
	for i in roundi(secondes * 2.0):
		_horloge.avancer(0.5)
	await _pas(3)


func _suivre_le_messager() -> Node3D:
	_verifier(_siege.messager.get_node("ZoneACliquer").action.call(), "il le suit")
	await _attendre("grand_siege")
	_verifier(_auto.en_visite() and _joueur.personnage.obtenir_niveau() == 7 and _horloge == null, "au siège avec son héros ; l'horloge n'y tourne pas")
	return current_scene.nuit


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	Horloge.imposee = 1
	_auto.chemin_carnet = "user://test_siege_du_monde_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	var signes := 0.0
	var dure := 0.0

	for cas: Array in [[0, 12], [3, 6], [7, 0]]:
		print("\n-- La nuit sans lui, %d feu(x) --" % cas[0])
		await _annoncer(cas[0])
		signes = float(_horloge.reglages["evenements"][ID]["signes_s"])
		dure = float(_horloge.reglages["evenements"][ID]["reste_s"])
		var avant := ChateauFrappe.bilan(self)
		await _avancer(signes + 1.0)
		_verifier(_horloge.etat(ID) == Horloge.LA and _siege._cendre.amount_ratio == 1.0, "l'assaut commence sans attendre personne, sous une cendre épaisse")
		await _avancer(dure + 1.0)
		var coups := int(_horloge.garde(ID)["coups"])
		_verifier(coups == cas[1] and _horloge.etat(ID) == Horloge.ATTENTE, "la nuit finie : %d coup(s) au château" % coups)
		_verifier((ChateauFrappe.bilan(self) != avant or cas[1] == 0) and _siege.messager == null, "ce qui reste ouvert : %s, avant %s ; plus de messager" % [ChateauFrappe.bilan(self), avant])

	print("\n-- Il y va avant l'assaut, et tient la nuit --")
	await _annoncer(0)
	await _avancer(60.0)
	var nuit := await _suivre_le_messager()
	_verifier(nuit.attente() and nuit.heure < 5.0, "la nuit l'attend")
	nuit._voir_l_aube()
	await _pas(60 * (int(nuit.reglages["recompense"]["apres_s"]) + 2))
	var guide: Node = nuit.find_child("Guide", true, false)
	_verifier(guide != null and guide.get_node("ZoneACliquer").action.call(), "à l'aube, un des nôtres le ramène")
	await _attendre("essai")
	_verifier(_horloge.etat(ID) == Horloge.ATTENTE and int(_horloge.garde(ID).get("coups", 0)) == 0 and _joueur.inventaire.pieces == 123, "rentré : le château n'a rien, le siège est fini")

	print("\n-- Il arrive en retard, et le jeu s'arrête net --")
	await _annoncer(0)
	await _avancer(signes + 1.0)
	await _avancer(200.0)
	nuit = await _suivre_le_messager()
	_verifier(nuit.heure > 285.0 and nuit.acte == nuit.Acte.BELIER, "la nuit a commencé sans lui : %d:%02d, le bélier" % [int(nuit.heure) / 60, int(nuit.heure) % 60])
	await _pas(60)
	_auto._sauvegarder_partie()
	var net := FileAccess.get_file_as_string(FICHIER)
	change_scene_to_file(Cartes.ACCUEIL)
	await _pas(20)
	var fichier := FileAccess.open(FICHIER, FileAccess.WRITE)
	fichier.store_string(net)
	fichier.close()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre("essai")
	_verifier(_joueur.inventaire.pieces == 123 and _horloge.etat(ID) == Horloge.LA and _siege.messager != null, "rouvert : rien de perdu, la nuit continue, il peut y retourner")

	print("\n-- /stop --")
	_horloge.arreter()
	await _pas(5)
	_verifier(_horloge.etat(ID) == Horloge.ATTENTE and _siege.messager == null, "tout est rangé, sans un coup de plus")

	_nettoyer()
	_verifier(_nb >= ATTENDUS, "le test est allé au bout (%d vérifications)" % _nb)
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
