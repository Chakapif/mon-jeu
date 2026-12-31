extends SceneTree
## =============================================================================
## test_rouvrir_en_haut.gd — La partie rouverte en haut du phare y remet le héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rouvrir_en_haut.gd
## À l'ouverture, les lieux se posent un par un, après le héros (etalement.gd). Une partie écrite sur l'un
## d'eux le trouvait donc sans sol sous les pieds, et le renvoyait dans la cour des marchands, à 244 m.
## Ici : la même partie, écrite en haut du phare allumé, puis au pied, avec et sans lieux étalés.
## N'écrit que dans un fichier à lui, effacé à la fin. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Etalement := preload("res://scripts/etalement.gd")
const FICHIER := "user://test_rouvrir_en_haut.json"
const EN_HAUT := Vector3(-120.4, 14.92, -165.0)

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_rouvrir_en_haut"):
			DirAccess.remove_absolute("user://" + fichier)


func _lancer() -> void:
	var auto := root.get_node("Sauvegarde")
	auto.chemin_carnet = "user://test_rouvrir_en_haut_manches.cfg"
	auto._automatique = true  # comme en jeu, dans ce fichier
	auto._autre_chemin = FICHIER
	for etale: bool in [false, true]:
		Etalement.meme_sans_fenetre = etale
		_nettoyer()
		await _ouvrir()  # une partie neuve
		var joueur := root.get_node("Joueur")
		joueur.histoire.faits["fait:04_le_phare"] = true
		joueur.histoire.faits["fait:phare_ouvert"] = true
		joueur.histoire.faits["fait:phare_allume"] = true
		joueur.histoire.faits["mort:gardien_phare"] = true
		_verifier(auto.sauvegarder(EN_HAUT, joueur), "la partie s'écrit en haut du phare")
		auto.actif = false  # sans réécrire en sortant
		Cartes.aller(self, Cartes.ACCUEIL)
		for i in 10:
			await process_frame
		await _ouvrir()
		var heros := current_scene.get_node("Player") as CharacterBody3D
		var loin := heros.global_position.distance_to(EN_HAUT)
		_verifier(loin < 1.0, "rouverte, %s : le héros est à %.1f m de sa place, en %s" % [
			"les lieux posés un par un" if etale else "les lieux posés d'un coup", loin, heros.global_position.snappedf(0.1)])
		auto.actif = false
		Cartes.aller(self, Cartes.ACCUEIL)
		for i in 10:
			await process_frame
	Etalement.meme_sans_fenetre = false
	_nettoyer()
	print("--- %d echec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir() -> void:
	var scene: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(scene)
	for i in 3600:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	for i in 1200:
		await physics_frame
		if i > 60 and Etalement.en_attente() == 0:
			break
	for i in 60:
		await physics_frame
