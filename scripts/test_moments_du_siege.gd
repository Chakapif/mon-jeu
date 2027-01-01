extends SceneTree
## =============================================================================
## test_moments_du_siege.gd — L'heure de la nuit se lit, l'aube s'annonce, chaque moment arrive vite
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_moments_du_siege.gd
## Règle : du bouton à ce qu'il y a à voir, moins de trente secondes. Ce qu'il y a à voir est écrit
## dans nuit.json (« moments », « voir ») et cherché au journal. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Heure := preload("res://scripts/grand_siege/heure_de_la_nuit.gd")
const AU_PLUS_S := 30.0

var _echecs := 0
var _nuit: Node3D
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


func _a_dit(morceau: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return "[siege]" in l and morceau in l)


## Secondes avant que le journal le dise, ou -1.
func _attendre(morceau: String, au_plus_s: float) -> float:
	for i in roundi(au_plus_s * 6.0):
		if _a_dit(morceau):
			return i / 6.0
		await _images(10)
	return -1.0


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	banc.heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_verifier(Heure.en_clair(612.0) == "L'aube dans 11 min" and Heure.en_clair(45.2) == "L'aube dans 46 s" and Heure.en_clair(0.0) == "L'aube est là", "le temps qui reste se lit en minutes, puis en secondes")
	await _chaque_moment()
	await _les_annonces()
	await _une_minute()
	await _la_herse()
	print("MOMENTS DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _chaque_moment() -> void:
	print("-- Du bouton à ce qu'il y a à voir --")
	var moments: Dictionary = _nuit.reglages["moments"]
	var derniere: Node3D = load("res://scripts/grand_siege/derniere_charge.gd").new()  # la vraie carte la pose (carte.gd)
	_nuit.add_child(derniere)
	for nom: String in moments:
		_lignes.clear()
		_nuit.aller_au_moment(PackedStringArray([nom]))
		var mis := await _attendre(moments[nom]["voir"], AU_PLUS_S)
		_verifier(mis >= 0.0, "%s : « %s » après %.0f s" % [nom, moments[nom]["voir"], mis])
		_verifier(not _nuit.vraie_mort(), "   et cet essai ne coûte rien")
	_nuit.recommencer()
	derniere.queue_free()


func _les_annonces() -> void:
	print("-- L'aube s'annonce --")
	var annonces: Array = _nuit.reglages["heure"]["annonces"]
	_lignes.clear()
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	var heros: CharacterBody3D = _nuit.heros()
	heros.global_position = Vector3(30, 9.1, 0.8)
	_nuit.heure = _nuit.suite.aube_s() - 185.0
	_nuit._annonces = 0
	var vues := []
	for i in 60 * 200 / 10:
		await _images(10)
		_nuit.suite.cible_salle.pv = _nuit.suite.cible_salle.pv_max  # la porte tient
		var dite := _lignes.filter(func(l: String) -> bool: return "annonce : " in l).size()
		if dite > vues.size():
			vues.append(roundi(_nuit.suite.aube_s() - _nuit.heure))
	# La troisième n'est dite que si la charge n'a pas déjà gagné la nuit.
	var gagnee_avant := _lignes.filter(func(l: String) -> bool: return "annonce : " in l).size() < annonces.size()
	_verifier(vues.size() >= annonces.size() - 1 and absf(vues[0] - 180) < 2 and absf(vues[1] - 60) < 2 and (vues.size() == 2 or absf(vues[2]) < 2),
		"les phrases, à %s s de l'aube%s" % [vues, " (la charge avait déjà gagné)" if gagnee_avant else ""])
	_verifier(_nuit.charge.a_choque and _nuit.acte == _nuit.Acte.AUBE and _nuit.horloge.texte() == "L'aube est là", "la grande charge vient sans feux d'alarme, et gagne la nuit ; l'écran le dit")


func _abattre(qui: CharacterBody3D) -> void:
	preload("res://scripts/mission.gd").blesser(qui, 100000000, "essai", "essai")


func _une_minute() -> void:
	print("-- « /nuit 11 » --")
	var dit: String = _nuit.aller_au_moment(PackedStringArray(["11"]))
	await _images(10)
	_verifier(absf(_nuit.heure - 660.0) < 1.0 and _nuit.suite.mur_tombe, "la onzième minute, le mur est tombé (%s)" % dit)
	_verifier(_nuit.horloge.texte() == "L'aube dans 60 s" or _nuit.horloge.texte() == "L'aube dans 1 min", "l'heure la montre : %s" % _nuit.horloge.texte())
	_nuit.aller_au_moment(PackedStringArray(["3"]))
	await _images(10)
	_verifier(absf(_nuit.heure - 180.0) < 1.0 and _nuit.acte == _nuit.Acte.ECHELLES, "la troisième, les échelles")
	_nuit.preparatifs.faits.append("signal")
	await _images(3)
	_verifier(_nuit.horloge.texte() == "L'aube dans 8 min", "le feu du signal allumé, l'aube avance : %s" % _nuit.horloge.texte())
	_nuit.aller_au_moment(PackedStringArray(["nimporte"]))
	_verifier(absf(_nuit.heure - 180.0) < 2.0, "un moment inconnu ne change rien")


# Ils ont une façon de la passer, et le héros une façon de répondre.
func _la_herse() -> void:
	print("-- La herse --")
	_lignes.clear()
	_nuit.aller_au_moment(PackedStringArray(["herse"]))
	_nuit.heros().global_position = Vector3(20, 7.1, 70)
	var herse: Node3D = _nuit.suite.herse
	await _attendre("la brute soulève la herse", 30.0)
	await _images(60 * 4)
	_verifier(herse._grille.position.y > herse._seuil.y + 2.0, "elle est à %.1f m du sol" % (herse._grille.position.y - herse._seuil.y))
	var passes := 0
	for i in 60:
		await _images(10)
		passes = maxi(passes, _nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.z > 47.0).size())
	_verifier(passes >= 2, "%d ennemis sont passés dessous" % passes)
	_verifier(herse.cible.pv < herse.cible.pv_max and _a_dit("la herse plie"), "et elle plie : %d %%" % roundi(100.0 * herse.cible.pv / herse.cible.pv_max))
	if herse.soulevee():
		_abattre(herse.brute)
		await _images(60)
		_verifier(herse.barre() and herse._grille.position.y < herse._seuil.y + 0.1, "la brute abattue, la herse retombe")
	var fin := await _attendre("la herse est enfoncée", 150.0)
	_verifier(fin >= 0.0, "personne ne s'y oppose : enfoncée %.0f s plus tard" % fin)
