extends SceneTree
## =============================================================================
## partie_au_debut.gd — Fabrique une partie d'essai au début d'une quête de l'histoire
## =============================================================================
##   godot --headless --path . -s res://outils/pilote_combats_essai/partie_au_debut.gd -- quete=4 [partie=user://pilote_combats_q04.json] [copie=res://pilote_combats_q04.json]
##
## Pour les essais ciblés des combats du pilote (outils/pilote_combats/, outils/LISEZMOI.md « Les combats des quêtes ») : ce n'est PAS
## une partie jouée. Ce qui est fabriqué, et comment, est écrit en tête du journal :
##   - une partie neuve de la carte d'essai, dans son propre fichier (la vraie n'est jamais touchée) ;
##   - la commande d'essai « /histoire N » : les quêtes d'avant faites par le chemin ordinaire, la
##     mémoire avec, le héros au niveau de la fiche (« niveau ») : c'est le niveau prévu par l'histoire ;
##   - avec base=<fichier>, la partie d'un pilote au lieu d'une neuve : son niveau, son sac et ses
##     talents restent (« /histoire N » ne baisse jamais un niveau) ;
##   - rien d'autre : aucun objet, soin ni niveau en plus. Les pièces des quêtes d'avant arrivent
##     d'elles-mêmes à la prochaine ouverture de la carte (pieces_des_quetes.gd, « rattraper »), au
##     niveau du héros : un peu mieux qu'un joueur qui les a eues plus tôt (dit au journal).
## Puis la partie est écrite et le programme s'arrête. Le pilote la reprend par « partie= ».

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")

var _quete := 4
var _passer := 0   # passer=16 : après « /histoire N », « /histoire_passer » étape après étape jusqu'à cette quête (la 16 ouvre un combat d'essai par /histoire, que le jeu n'enregistre pas)
var _partie := ""
var _copie := ""
var _base := ""   # base=<fichier> : la partie enregistrée par un pilote, au lieu d'une partie neuve : le héros réel


func _initialize() -> void:
	_lancer.call_deferred()


func _noter(texte: String) -> void:
	print("[partie_au_debut] %s" % texte)
	var debug := root.get_node_or_null("Debug")
	if debug != null and debug.has_method("noter"):
		debug.noter("pilote_combats", "partie au début : %s" % texte)


func _lancer() -> void:
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("passer="):
			_passer = int(mot.substr(7))
		elif mot.begins_with("quete="):
			_quete = int(mot.substr(6))
		elif mot.begins_with("partie="):
			_partie = mot.substr(7)
		elif mot.begins_with("copie="):
			_copie = mot.substr(6)
		elif mot.begins_with("base="):
			_base = mot.substr(5)
	if _partie == "":
		_partie = "user://pilote_combats_q%02d.json" % _quete
	var de_quoi := "la partie d'un pilote, %s" % _base.get_file() if _base != "" else "partie neuve de la carte d'essai"
	_noter("FABRIQUÉE, pas jouée : %s, puis « /histoire %d » (commande d'essai : les quêtes d'avant faites par le chemin ordinaire, le héros au niveau de la fiche au moins) ; fichier %s" % [
		de_quoi, _quete, _partie])
	for suffixe in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(_partie + suffixe):
			DirAccess.remove_absolute(_partie + suffixe)
	if _base != "":
		var f := FileAccess.open(_partie, FileAccess.WRITE)
		f.store_string(FileAccess.get_file_as_string(_base))
		f.close()
	var auto := root.get_node("Sauvegarde")
	auto.chemin_carnet = "user://pilote_combats_manches.cfg"
	auto._automatique = true
	auto._autre_chemin = _partie
	auto.chemin = _partie
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 3000:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and current_scene.has_node("Player") and i > 10:
			break
	for i in 60:
		await physics_frame
	var histoire := root.get_node_or_null("Histoire")
	if histoire == null or histoire.get("deroulement") == null:
		_noter("ÉCHEC : pas de système « histoire » sur la carte d'essai")
		quit(1)
		return
	var dit := Commandes.executer("/histoire %d" % _quete)
	_noter("/histoire %d -> %s" % [_quete, dit])
	for tour in 30:
		if _passer == 0 or int(str(histoire.deroulement.cle_de_l_etape()).left(2)) >= _passer:
			break
		for i in 60:
			await physics_frame
		_noter("/histoire_passer -> %s" % Commandes.executer("/histoire_passer"))
	for i in 120:
		await physics_frame
	var joueur := root.get_node("Joueur")
	var perso = joueur.personnage
	_noter("héros : niveau %d, vie %d sur %d, arme « %s » ; quête en cours : %s" % [perso.obtenir_niveau(), perso.obtenir_pv(),
		perso.obtenir_pv_max(), perso.equipement.obtenir("arme"), histoire.deroulement.cle_de_l_etape()])
	if not auto.ecrire_maintenant():
		_noter("ÉCHEC : la partie n'a pas pu être écrite dans %s" % _partie)
		quit(1)
		return
	var lu := FileAccess.get_file_as_string(_partie)
	_noter("partie écrite : %s (%d octets)" % [_partie, lu.length()])
	if _copie != "":
		# user:// ne survit pas d'un Godot à l'autre dans un essai du serveur : une copie dans le projet.
		var f := FileAccess.open(_copie, FileAccess.WRITE)
		if f == null:
			_noter("ÉCHEC : copie impossible dans %s" % _copie)
			quit(1)
			return
		f.store_string(lu)
		f.close()
		_noter("copiée dans %s (%d octets)" % [_copie, FileAccess.get_file_as_string(_copie).length()])
	quit(0)
