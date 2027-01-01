extends SceneTree
## =============================================================================
## test_retenue_du_monde.gd — Pendant une scène d'histoire, l'horloge du monde attend
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_retenue_du_monde.gd
## Sur la vraie carte d'essai, pour chaque scène de data/essai/histoire/retenue.json : la
## quête reprise (/histoire N), ses étapes passées jusqu'à la scène ; l'horloge s'arrête et
## dit pourquoi, son temps ne passe plus ; la scène passée, elle repart d'où elle était,
## sans saut. Puis la borne : une scène trop longue ne retient plus. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const ActeUnA := preload("res://scripts/histoire/acte1a/acte1a.gd")

var _echecs := 0
var _lignes: Array[String] = []
var _histoire: Node
var _horloge: Node
var _retenue: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void:
		_lignes.append(t)
		if t.begins_with("[histoire] le monde"):
			print("    ", t))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(90)
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	root.get_node("/root/Joueur").personnage.definir_pv(999999)
	root.get_node("/root/Joueur").personnage.immortel = true
	_histoire = root.get_node_or_null("Histoire")
	var acte := current_scene.get_node_or_null("LieuxActe1b")
	_retenue = acte.get_node_or_null("RetenueDuMonde") if acte != null else null
	_horloge = Horloge.de(current_scene)
	_verifier(_histoire != null and _retenue != null and _horloge != null, "l'histoire, la retenue et l'horloge sont là")
	if _histoire == null or _retenue == null or _horloge == null:
		quit(1)
		return
	Horloge.imposee = 1  # sous un test, l'horloge s'arrête d'office : ici, seulement pour les scènes
	_histoire.deroulement.tout_jouer = true
	await _attendre(func() -> bool: return _horloge.pourquoi_arretee() == "", 5.0)
	_verifier(_horloge.pourquoi_arretee() == "", "hors scène, le temps passe (%s)" % _horloge.pourquoi_arretee())
	var scenes: Dictionary = _retenue.reglages["scenes"]
	_verifier(scenes.size() >= 8 and float(_retenue.max_s) > 0.0 and float(_retenue.max_s) <= 300.0,
		"%d quêtes ont des scènes, %d s au plus chacune" % [scenes.size(), roundi(_retenue.max_s)])
	for quete: String in scenes:
		for etape: String in scenes[quete]:
			await _une_scene(quete, etape)
	await _la_borne()
	print("\n=== %d échec(s) ===" % _echecs)
	Horloge.imposee = 0
	quit(1 if _echecs > 0 else 0)


# La quête reprise, ses étapes passées jusqu'à [param etape] : le monde attend, puis repart.
func _une_scene(quete: String, etape: String) -> void:
	var cle := "%s/%s" % [quete, etape]
	print("\n-- %s --" % cle)
	var numero := quete.left(2).to_int()
	_histoire._commande({"numero": numero})
	await _images(10)
	# Au village, être loin veut dire laisser l'enfant (village_vide.gd, « laisse_m ») : il faut y être.
	if cle == "03_le_village_vide/plancher":
		var village: Node3D = ActeUnA.ici(current_scene).village
		var heros := get_first_node_in_group("joueur") as Node3D
		heros.global_position = village.trappe.global_position + village.plancher.global_basis.z * 6.0 + Vector3.UP * 0.5
		await _images(10)
	for i in 12:
		if _cle() == cle or _cle() == "":
			break
		_histoire._commande_passer({})
		await _images(3)
	_verifier(_cle() == cle, "%s : jusqu'à la scène (%s)" % [cle, _cle()])
	if _cle() != cle:
		return
	var voulu := "scène d'histoire, " + cle
	await _attendre(func() -> bool: return _horloge.pourquoi_arretee() == voulu or _cle() != cle, 2.0)
	if _cle() != cle and _horloge.pourquoi_arretee() != voulu:
		print("    %s : sans joueur, la scène s'est finie d'elle-même (%s), rien à retenir" % [cle, _cle()])
		return
	_verifier(_horloge.pourquoi_arretee() == voulu, "%s : l'horloge attend, et dit pourquoi (%s)" % [cle, _horloge.pourquoi_arretee()])
	var avant := float(_horloge.memoire["temps_s"])
	await _images(90)
	if _cle() == cle:
		_verifier(is_equal_approx(float(_horloge.memoire["temps_s"]), avant), "%s : son temps ne passe plus (%.1f s → %.1f s)" % [cle, avant, float(_horloge.memoire["temps_s"])])
	else:
		print("    %s : sans joueur, la scène s'est finie d'elle-même pendant l'attente (%s)" % [cle, _cle()])
	if _cle() == cle:
		_histoire._commande_passer({})
	_verifier(await _attendre(func() -> bool: return _horloge.pourquoi_arretee() != voulu, 2.0), "%s : la scène passée, elle ne retient plus" % cle)
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] le monde reprend : %s" % cle)), "%s : au journal, le monde reprend" % cle)
	if _horloge.pourquoi_arretee() == "":
		var repart := float(_horloge.memoire["temps_s"])
		await _images(90)
		var pas := float(_horloge.memoire["temps_s"]) - repart
		_verifier(pas > 0.4 and pas < 2.5, "%s : elle repart d'où elle était, sans saut (%.1f s en 1,5 s)" % [cle, pas])


# Une scène qui dure trop : le monde reprend quand même.
func _la_borne() -> void:
	print("\n-- la borne --")
	var max_s: float = _retenue.max_s
	_retenue.max_s = 1.0
	_histoire._commande({"numero": 4})
	await _images(10)
	for i in 8:
		if _cle() == "04_le_phare/gardien":
			break
		_histoire._commande_passer({})
		await _images(3)
	_verifier(await _attendre(func() -> bool: return _horloge.pourquoi_arretee().begins_with("scène d'histoire"), 2.0), "le gardien : le monde attend")
	_verifier(await _attendre(func() -> bool: return not _horloge.pourquoi_arretee().begins_with("scène d'histoire"), 3.0),
		"plus de 1 s (la borne, réduite pour l'essai) : il reprend, la scène encore là (%s)" % _cle())
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("le monde reprend") and l.contains("plus de 1 s")), "au journal : il reprend quand même")
	await _images(60)
	_verifier(not _horloge.pourquoi_arretee().begins_with("scène d'histoire"), "et la même scène ne le retient plus")
	_retenue.max_s = max_s


func _cle() -> String:
	return _histoire.deroulement.cle_de_l_etape()


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return false
