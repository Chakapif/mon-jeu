extends SceneTree
## =============================================================================
## test_epargnes.gd — Qui ne se combat pas maintenant : ni ciblé, ni blessé, sans barre rouge
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_epargnes.gd
## Un seul moyen, dans l'ennemi (ennemi.gd, epargner()), que chaque lieu allume et éteint.
## Un par un, sur la carte d'essai : le roi endormi, Garm couché, le gardien des orages de
## pierre, le Sorcier en visite, Maëlle, les habitants et les
## marchands. Cethiel, neutre, s'attaque : c'est voulu. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Apparition := preload("res://scripts/apparition.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")

var _joueur: CharacterBody3D
var _ciblage: Node
var _debug: Node
var _journal: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_ouvrir_le_journal()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(90)
	_joueur = current_scene.get_node("Player")
	_ciblage = _joueur.get_node("Ciblage")
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	await _le_roi()
	await _garm()
	await _le_gardien_des_orages()
	await _les_amis()
	await _le_sorcier()
	await _cethiel()
	_le_journal()
	_fermer_le_journal()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Ni ciblé, ni blessé, sans barre ; puis, la raison éteinte, un ennemi comme un autre.
func _epargne(qui: Node3D, nom: String) -> void:
	_verifier(qui.epargne != "", "%s : épargné, « %s »" % [nom, qui.epargne])
	_verifier(qui.is_in_group(&"ennemis_epargnes"), "%s : dans le groupe des épargnés" % nom)
	var barre := qui.get_node_or_null("BarreVie") as Node3D
	_verifier(barre == null or not barre.visible, "%s : aucune barre rouge" % nom)
	_ciblage.attaquer(qui)
	_verifier(_ciblage.cible_actuelle() == null, "%s : le clic droit ne le prend pas pour cible" % nom)
	_verifier(not _joueur.get_node("CombatJoueur")._attaquable(qui), "%s : aucun coup automatique ne le vise" % nom)
	var pv: int = qui.personnage.obtenir_pv()
	qui.subir_degats(400)
	CoupDonne.porter(qui, 400)
	_verifier(qui.personnage.obtenir_pv() == pv, "%s : aucun coup ne le blesse (%d puis %d)" % [nom, pv, qui.personnage.obtenir_pv()])


func _attaquable(qui: Node3D, nom: String) -> void:
	_verifier(qui.epargne == "" and not qui.is_in_group(&"ennemis_epargnes"), "%s : à combattre" % nom)
	_ciblage.choisir(qui)
	_verifier(_ciblage.cible_actuelle() == qui, "%s : il se cible" % nom)
	_ciblage.perdre()


func _poser_a_cote(qui: Node3D) -> void:
	_joueur.global_position = qui.global_position + Vector3(0.0, 0.2, 4.0)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await _images(5)


func _faire_venir(id: String) -> CharacterBody3D:
	var qui := Apparition.creer(id)
	current_scene.add_child(qui)
	qui.global_position = _joueur.global_position + Vector3(6.0, 0.0, 0.0)
	await _images(10)
	return qui


# --- Un par un ------------------------------------------------------------------------------

func _le_roi() -> void:
	print("-- le roi du tumulus --")
	var tumulus := Lieu.trouver(self, "tumulus")
	_verifier(tumulus != null, "le tumulus est là")
	if tumulus == null:
		return
	Lieu.commande(PackedStringArray(["tumulus", "dort"]), self)
	await _images(20)
	await _poser_a_cote(tumulus.roi)
	await _epargne(tumulus.roi, "le roi endormi")


func _garm() -> void:
	print("-- Garm --")
	var garm := await _faire_venir("garm")
	_verifier(garm.fait_quoi == garm.Garm.DORT, "Garm est couché")
	await _epargne(garm, "Garm couché")
	garm._changer(garm.Garm.SE_LEVE)
	await _images(2)
	_attaquable(garm, "Garm levé")
	garm._changer(garm.Garm.DORT)
	_verifier(garm.epargne != "", "Garm recouché : de nouveau épargné")
	garm.queue_free()


func _le_gardien_des_orages() -> void:
	print("-- le gardien des orages --")
	var gardien := await _faire_venir("gardien_orages")
	_verifier(gardien.fait_quoi == gardien.Gardien.ETEINT, "il est de pierre")
	await _epargne(gardien, "le gardien de pierre")
	gardien.commencer(_joueur)
	await _images(2)
	_attaquable(gardien, "le gardien éveillé")
	gardien.cesser()
	_verifier(gardien.epargne != "", "le combat cessé, il redevient pierre : épargné")
	gardien.queue_free()


# Maëlle, les habitants, les marchands : des personnages, jamais des ennemis.
func _les_amis() -> void:
	print("-- Maëlle, les habitants, les marchands --")
	var amis := get_nodes_in_group("pnj").filter(func(p: Node) -> bool: return not p.is_in_group("ennemis") and p is Node3D)
	_verifier(amis.size() >= 3, "%d personnages sur la carte d'essai" % amis.size())
	var noms := PackedStringArray()
	for ami: Node3D in amis:
		noms.append(str(ami.get("id_pnj")))
		_ciblage._sur_personnage_clique(ami)  # le vrai chemin d'un clic droit sur un personnage
		if _ciblage.cible_actuelle() != null:
			_verifier(false, "%s se prend pour cible" % ami.get("id_pnj"))
			_ciblage.perdre()
		var barre := ami.get_node_or_null("BarreVie") as Node3D
		if barre != null and barre.visible:
			_verifier(false, "%s a une barre rouge" % ami.get("id_pnj"))
	print("  vus : ", ", ".join(noms))
	_verifier("pnj_villageoise" in noms, "Maëlle en est")
	_verifier(noms.has("pnj_marchand") or noms.has("pnj_marchande_armes") or noms.has("pnj_marchand_armures"), "un marchand en est")
	_verifier(_ciblage.cible_actuelle() == null, "aucun ne se prend pour cible, aucun n'a de barre rouge")


func _le_sorcier() -> void:
	print("-- le Sorcier en visite --")
	var lieu := Lieu.trouver(self, "sorcier")
	if lieu == null:
		print("  pas de retour du Sorcier sur cette carte")
		return
	var corps: GDScript = load("res://scripts/boss_final/sorcier/corps_sorcier.gd")
	_verifier(corps.get_instance_base_type() == &"Node3D" and not corps.get_base_script(), "son corps n'est qu'une figure, pas un ennemi")
	_verifier(lieu.get("sorcier") == null or not (lieu.sorcier as Node).is_in_group("ennemis"),
		"son corps en visite n'est pas un ennemi : ni cible, ni barre")


func _cethiel() -> void:
	print("-- Cethiel --")
	var cethiel: Node3D = null
	for boss: Node in get_nodes_in_group("ennemis"):
		if boss.get("id_pnj") == "dragon_boss":
			cethiel = boss
	if cethiel == null:
		cethiel = await _faire_venir("dragon_boss")
	_verifier(cethiel.epargne == "", "Cethiel, neutre, n'est jamais épargné")
	_ciblage.attaquer(cethiel)
	_verifier(_ciblage.cible_actuelle() == cethiel, "on peut l'attaquer")
	_ciblage.perdre()


# --- Journal -----------------------------------------------------------------------------------

func _ouvrir_le_journal() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal


func _le_journal() -> void:
	print("-- journal --")
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for quoi: String in ["épargné : endormi sur son trône", "épargné : couché, il dort", "épargné : pierre éteinte",
			"ciblage refusé : couché", "coup de 400 refusé : pierre éteinte", "de nouveau à combattre"]:
		_verifier(quoi in texte, "le journal dit : %s" % quoi)


func _fermer_le_journal() -> void:
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
