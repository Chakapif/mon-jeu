extends SceneTree
## =============================================================================
## test_cethiel_au_reveil.gd — Une partie neuve ne reprend pas le combat d'avant
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cethiel_au_reveil.gd
## Jeanzantest, par les vrais fichiers : la partie d'un côté, la mémoire du combat du
## lac de l'autre. Quitter en plein combat le reprend ; y mourir l'oublie.

const Cartes := preload("res://scripts/cartes.gd")
const FICHIER := "user://test_cethiel.json"
const MEMOIRE := "user://test_cethiel_jeanzantest_evenements.json"
## Le fichier trouvé chez la personne le 30/12/2026, sauf « releves » à 0 : déjà battue une fois,
## Cethiel est maintenant vaincue pour de bon, et ne serait plus là (test_dragon_ile.gd).
const COMBAT := '{"acquis":{"iles":true},"etat":{"etape":2.0,"lieu_boss":[62.7087783813477,20.2459125518799,-66.1883926391602],"morts":[],"phase":"combat","releves":0.0,"vie_dragon":[7100,1]},"manche":10}'

var _echecs := 0
var _joueur: Node
var _auto: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_cethiel"):
			DirAccess.remove_absolute("user://" + fichier)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ecrire_le_combat() -> void:
	var fichier := FileAccess.open(MEMOIRE, FileAccess.WRITE)
	fichier.store_string(COMBAT)
	fichier.close()


func _ouvrir() -> void:
	var scene: String = Cartes.CARTES["jeanzantest"]["scene"]
	change_scene_to_file(scene)
	while current_scene == null or current_scene.scene_file_path != scene or not current_scene.is_node_ready():
		await process_frame
	await _calmer()


# Seul Cethiel compte : les ennemis de la carte ne bougent pas.
func _calmer() -> void:
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		if "id_pnj" in ennemi and ennemi.id_pnj.begins_with("squelette"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(30)


# La croix de la fenêtre, puis le jeu relancé.
func _fermer_et_relancer() -> void:
	_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	change_scene_to_file(Cartes.ACCUEIL)
	while current_scene == null or current_scene.scene_file_path != Cartes.ACCUEIL:
		await process_frame
	await _images(5)
	await _ouvrir()


func _evenement() -> Node:
	return current_scene.get_node("Essais/EvenementManche")


func _pas_de_cethiel(quand: String) -> void:
	var ev := _evenement()
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _joueur.assaut.prochaine == 1
		and not current_scene.get_node("Vagues").en_cours(), "%s : partie neuve, aucune vague" % quand)
	_verifier(not ev.est_la_manche() and not ev._acteur("boss").visible, "%s : Cethiel n'est pas là" % quand)
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MEMOIRE))
	_verifier(lu["etat"].is_empty() and int(lu["manche"]) != 10, "%s : le combat est oublié dans le fichier" % quand)
	_verifier(lu["acquis"].get("iles", false) and ev.memoire.acquis.get("iles", false), "%s : les îles restent acquises" % quand)


func _cethiel_attend(quand: String) -> void:
	var ev := _evenement()
	_verifier(current_scene.get_node("Vagues").numero == 10 and ev.est_la_manche(), "%s : la vague 10 continue" % quand)
	_verifier(int(ev.memoire.etat.get("etape", 0)) == 2 and int(ev.memoire.etat.get("releves", 0)) == 0,
		"%s : le combat en est au même point" % quand)
	_verifier(ev._acteur("boss").visible and ev._corps_du_boss().est_vivant(), "%s : Cethiel est debout" % quand)


# Une vague 10 commencée, le combat déjà entamé, puis le jeu fermé et relancé.
func _en_plein_combat() -> void:
	_joueur.personnage.definir_niveau(14)
	_joueur.assaut.prochaine = 10
	_joueur.quetes.accepter("quete_vagues")
	await _images(30)
	_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	change_scene_to_file(Cartes.ACCUEIL)
	while current_scene == null or current_scene.scene_file_path != Cartes.ACCUEIL:
		await process_frame
	_ecrire_le_combat()
	await _ouvrir()


# Il meurt, l'écran de bilan s'ouvre.
func _mourir() -> void:
	_joueur.personnage.invulnerable = false
	_joueur.personnage.definir_pv(0)
	var vagues: Node = current_scene.get_node("Vagues")
	for i in 900:
		await physics_frame
		if vagues._ecran != null:
			break
	_verifier(vagues._ecran != null, "il meurt, l'écran de bilan est là")


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin_carnet = "user://test_cethiel_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ces fichiers-là
	_auto._autre_chemin = FICHIER

	print("\n-- Le jeu déjà touché : partie neuve, combat resté en mémoire --")
	_ecrire_le_combat()
	await _ouvrir()
	_pas_de_cethiel("au lancement")

	print("\n-- Quitter en plein combat, sans mourir --")
	await _en_plein_combat()
	_cethiel_attend("relancé")
	await _fermer_et_relancer()
	_cethiel_attend("relancé encore")

	print("\n-- Mourir, puis fermer le jeu devant l'écran de bilan --")
	await _mourir()
	await _fermer_et_relancer()
	_pas_de_cethiel("relancé après la mort")

	print("\n-- Mourir, puis continuer sans fermer le jeu --")
	await _en_plein_combat()
	_cethiel_attend("relancé")
	await _mourir()
	var ancienne := current_scene.get_instance_id()
	current_scene.get_node("Vagues")._ecran._fermer()
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != ancienne and current_scene.is_node_ready():
			break
	_verifier(current_scene.get_instance_id() != ancienne, "la carte se recharge")
	await _calmer()
	_pas_de_cethiel("carte rechargée")

	_auto.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
