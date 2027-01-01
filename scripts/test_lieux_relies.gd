extends SceneTree
## =============================================================================
## test_lieux_relies.gd — Les lieux de la carte que l'histoire demande, en jeu
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieux_relies.gd [-- champs|nord|montreur|livre]
## La vraie carte d'essai, un vrai fichier de partie à lui, un héros immortel posé sur place. Pour
## chaque lieu : l'étape se fait, se retrouve après une partie fermée et rouverte au milieu, et la
## suite vient. Les cinq lieux à ennemis (ceux_du_lieu.gd) : déjà abattus avant, il faut quand même
## venir ; plus personne ou introuvables, être venu suffit. La fenêtre d'Aldric, la tombe du Livre
## par sa porte. Le retour du siège. Les parties d'avant ces étapes gardent leur place.
## Fabriqué : les morts donnés d'un coup, le héros posé. Un mot : cette partie seule. Code 1 si échec.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const CeuxDuLieu := preload("res://scripts/histoire/ceux_du_lieu.gd")
const CHEMIN := "user://test_lieux_relies.json"
const LOIN := Vector2(30.0, 60.0)
const LOIN_AU_NORD := Vector2(-75.0, -190.0)  # devant la porte de guerre : le pays reste posé
const PARTIES := ["champs", "nord", "pierres", "montreur", "livre", "avant"]

var _nb := 0
var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les lieux reliés à l'histoire ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("meteorites", false)
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	var voulues := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a in PARTIES)
	for partie: String in voulues if not voulues.is_empty() else PARTIES:
		_oublier()
		await _ouvrir()
		await call("_" + partie)
	root.get_node("Sauvegarde").actif = false
	_oublier()
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 or _nb == 0 else 0)


# --- Outils --------------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	if not ok:
		_echecs += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _oublier() -> void:
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _d():
	return root.get_node("Histoire").deroulement


func _etape() -> String:
	return str(_d().etape_en_cours().get("id", ""))


func _au_journal(morceau: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return morceau in l)


func _ouvrir() -> void:
	var auto := root.get_node("Sauvegarde")
	auto.chemin = CHEMIN
	auto.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _secondes(3.0)
	for vagues in get_nodes_in_group("vagues"):
		vagues.set_physics_process(false)
	root.get_node("Joueur").personnage.immortel = true


# Écrite, fermée, rouverte, comme en quittant le jeu.
func _rouvrir() -> void:
	_verifier(root.get_node("Sauvegarde")._sauvegarder_partie(), "la partie s'écrit")
	await _ouvrir()


func _aller(numero: String, etape: String) -> void:
	_lignes.clear()
	root.get_node("Histoire")._commande({"numero": numero, "etape": etape})
	root.get_node("Joueur").personnage.immortel = true


func _poser(x: float, z: float) -> void:
	_heros().velocity = Vector3.ZERO
	var y: Variant = preload("res://scripts/place_de_combat.gd").terrain(current_scene, Vector3(x, 60.0, z))
	_heros().global_position = Vector3(x, maxf(0.0 if y == null else float(y), preload("res://scripts/emmene_moi.gd").hauteur_au_pays(self, Vector3(x, 0.0, z))) + 0.3, z)
	_heros().reset_physics_interpolation()


func _bulle() -> Node:
	return get_first_node_in_group(CeuxDuLieu.GROUPE)


# Ceux du lieu qui sont là, debout ou couchés sous terre.
func _la(centre: Vector2) -> Array:
	return _bulle()._postes.filter(func(p) -> bool:
		return p.vivant and is_instance_valid(p.noeud) and Vector2(p.transforme.origin.x, p.transforme.origin.z).distance_to(centre) <= 14.0) \
		.map(func(p) -> Node: return p.noeud)


func _tuer(ennemi: Node) -> void:
	ennemi.subir_degats(ennemi.personnage.obtenir_pv())


# --- Les lieux à ennemis ---------------------------------------------------------------------

func _champs() -> void:
	for cas: Array in [["8", "8 geant", "lances", "melusine", Vector2(-68, 94), 3, "dit : roland : Des morts tiennent le pré"],
			["9", "9 thibault", "epees", "rocher", Vector2(-42, 26), 2, "dit : thibault : Avant la colline"],
			["9", "9 thibault", "fosse", "tumulus", Vector2(-150, -64), 3, "dit : thibault : Ceux de la fosse"]]:
		await _un_lieu(cas[0], cas[1], cas[2], cas[3], cas[4], cas[5], cas[6])
	await _plus_personne()


func _nord() -> void:
	await _un_lieu("11", "10b torche", "abbaye", "route", Vector2(217, -443), 4, "dit : roland : Il en reste dans l'abbaye")
	print("\n-- Le départ pour la gorge, de l'abbaye --")
	_verifier(await _jusqu_a(func() -> bool: return _au_journal("il part de essai pour grand_siege"), 60.0), "de là, il part pour la gorge")
	var retour: Vector3 = root.get_node("Sauvegarde").visite.get("position", Vector3.ZERO)
	_verifier(Vector2(retour.x, retour.z).distance_to(Vector2(85, -351)) < 1.0 and absf(retour.y) < 30.0, "la nuit finie, il reviendra au village : %s" % retour)
	await _secondes(4.0)


func _pierres() -> void:
	await _un_lieu("12", "11 defile", "pierres", "cour", Vector2(121, -787), 3, "dit : osric : Ceux qui ont fui la gorge")


func _un_lieu(numero: String, avant: String, etape: String, suite: String, lieu: Vector2, combien: int, raison: String) -> void:
	var ceux := lieu
	print("\n-- %s, étape %s : abattre ceux du lieu, la partie rouverte au milieu --" % [numero, etape])
	await _aller(numero, etape)
	_verifier(_etape() == etape, "l'étape est là (« %s »)" % _etape())
	_verifier(await _jusqu_a(func() -> bool: return _la(ceux).size() == combien, 60.0), "%d ennemis à leur poste (%d)" % [combien, _la(ceux).size()])
	_verifier(await _jusqu_a(func() -> bool: return _au_journal("étape %s : le héros est venu" % etape), 5.0), "venu, c'est au journal")
	_verifier(await _jusqu_a(func() -> bool: return _au_journal(raison), 3.0), "quelqu'un dit pourquoi : « %s »" % raison)
	await _jusqu_a(func() -> bool: return get_first_node_in_group("but_histoire") != null, 5.0)
	var but := get_first_node_in_group("but_histoire") as Node3D
	_verifier(but != null and Vector2(but.global_position.x, but.global_position.z).distance_to(ceux) < 2.0, "le repère est sur eux (%s)" % [but.global_position if but != null else null])
	_tuer(_la(ceux)[0])
	_verifier(await _jusqu_a(func() -> bool: return _au_journal("étape %s : 1 sur %d abattus" % [etape, combien]), 5.0), "un de moins, au journal")
	_verifier(_etape() == etape, "il en reste : l'étape attend")
	await _rouvrir()
	_verifier(_etape() == etape, "rouverte : la même étape (« %s »)" % _etape())
	preload("res://scripts/emmene_moi.gd").preparer_le_pays(self, Vector3(lieu.x, 0.0, lieu.y))
	_poser(lieu.x, lieu.y)
	await _jusqu_a(func() -> bool: return _la(ceux).size() == combien, 60.0)
	_lignes.clear()
	for i in combien - 1:
		_verifier(_etape() == etape, "encore %d à abattre" % (combien - 1 - i))
		var restants := _la(ceux).filter(func(e: Node) -> bool: return not str(e.name) in str(_d().memoire().valeur("tombes:%s/%s" % [_d().quete_en_cours()["id"], etape], "")))
		if restants.is_empty():
			break
		_tuer(restants[0])
		await _secondes(1.2)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == suite, 5.0), "celui d'avant la fermeture compte : la suite vient (« %s »)" % _etape())
	_verifier(_au_journal("étape %s : tous abattus (%d)" % [etape, combien]), "au journal : tous abattus")

	print("   déjà abattus avant l'étape")
	await _rouvrir()
	await _aller(avant.get_slice(" ", 0), avant.get_slice(" ", 1))
	preload("res://scripts/emmene_moi.gd").preparer_le_pays(self, Vector3(lieu.x, 0.0, lieu.y))
	_poser(lieu.x, lieu.y)
	await _jusqu_a(func() -> bool: return _la(ceux).size() == combien, 60.0)
	for ennemi: Node in _la(ceux):
		_tuer(ennemi)
	await _secondes(1.0)
	var loin := LOIN_AU_NORD if lieu.y < -300.0 else LOIN
	_poser(loin.x, loin.y)
	_verifier(_etape() != etape and _la(ceux).is_empty(), "ils sont tombés avant l'étape (« %s »)" % _etape())
	for garde in 20:
		if _etape() == etape:
			break
		_d().finir_etape()
	await _secondes(4.0)
	_verifier(_etape() == etape, "ils sont déjà tombés, mais il n'est pas venu : elle attend (« %s »)" % _etape())
	_poser(lieu.x, lieu.y)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == suite, 30.0), "venu : la suite (« %s »)" % _etape())


func _plus_personne() -> void:
	print("\n-- Plus personne, ou introuvables --")
	for cas: Array in [["personne", "personne à ces postes", 5.0], ["fuit", "introuvables", 20.0]]:
		await _rouvrir()
		if cas[0] == "personne":
			_bulle().set_physics_process(false)
			_bulle()._postes.clear()
		else:
			for poste in _bulle()._postes:
				poste.fuit = true
		await _aller("9", "epees")
		await _secondes(float(cas[2]) - 2.0)
		_verifier(_etape() == "epees", "%s : elle ne passe pas tout de suite" % cas[0])
		_verifier(await _jusqu_a(func() -> bool: return _etape() == "rocher", 10.0) and _au_journal(cas[1]), "%s : être venu suffit, et le journal dit pourquoi" % cas[0])
		await _secondes(1.0)
		_verifier(not _au_journal("dit :  : Personne ne te suivra"), "%s : rien n'est dit au joueur" % cas[0])


# --- Aldric ------------------------------------------------------------------------------------

func _aldric() -> Node3D:
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == "pnj_montreur":
			return pnj
	return null


func _montreur() -> void:
	print("\n-- 13, Vorndrak chez Aldric --")
	var place := _aldric().global_position
	await _aller("13", "montreur")
	await _secondes(1.0)
	_verifier(_etape() == "montreur" and _au_journal("dit : aldric : L'autre gardien, c'est Vorndrak"), "Aldric le propose (« %s »)" % _etape())
	await _rouvrir()
	_verifier(_etape() == "montreur", "rouverte : la même étape (« %s »)" % _etape())
	var aldric := _aldric()
	_verifier(aldric != null and aldric.global_position.distance_to(place) < 1.0, "il est à sa place, pas sur le chemin du lac (%s)" % aldric.global_position)
	_poser(aldric.global_position.x + 1.5, aldric.global_position.z)
	await _secondes(1.0)
	current_scene.get_node("Dialogue")._ouvrir(aldric)
	var arene: Node = aldric.get_tree().get_nodes_in_group("fenetres_ouvertes").filter(func(n: Node) -> bool: return n.name == "FenetreMontreur").pop_front()
	_verifier(arene != null and arene.est_ouverte(), "un clic sur lui ouvre sa fenêtre")
	if arene == null:
		return
	_verifier(_objectif() == "Reparle à Aldric. Il peut te montrer Vorndrak, l'autre gardien.", "un seul but : « %s »" % _objectif())
	var exposition: Node = arene._arene.exposition
	await _jusqu_a(func() -> bool: return exposition.sujets.any(func(s: Dictionary) -> bool: return s["id"] == "jeu-vorndrak"), 30.0)
	_verifier(arene.onglet_ouvert() == "Dragons", "elle s'ouvre sur les dragons (« %s »)" % arene.onglet_ouvert())
	arene.choisir("jeu-vorndrak")
	_verifier(await _jusqu_a(func() -> bool: return _au_journal("[galerie] sujet jeu-vorndrak"), 60.0), "Vorndrak vient dans l'arène")
	await _secondes(1.0)
	_verifier(_etape() == "montreur" and _objectif() == "Clic droit sur Vorndrak, et demande-lui un geste.", "vu : il reste à lui demander un geste (« %s »)" % _objectif())
	var but := get_first_node_in_group("but_histoire") as Node3D
	_verifier(but != null and Vector2(but.global_position.x, but.global_position.z).distance_to(Vector2(exposition.etals[0].global_position.x, exposition.etals[0].global_position.z)) < 3.0, "le repère est sur lui")
	_verifier(aldric.global_position.distance_to(place) < 1.0, "Aldric n'a pas bougé")
	exposition.regarder(0)
	exposition.faire_le_geste("vol", false)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "cethiel", 3.0), "un geste : puis le lac (« %s »)" % _etape())
	_verifier(await _jusqu_a(func() -> bool: return aldric.global_position.distance_to(Vector3(55.0, aldric.global_position.y, -40.0)) < 6.0, 5.0), "alors seulement Aldric va sur le chemin du lac (%s)" % aldric.global_position)


# --- La tombe du Livre ----------------------------------------------------------------------------

func _portes() -> Node:
	return current_scene.get_node_or_null("PortailsDeMorvan")


func _porte_du_livre() -> Node3D:
	if _portes() == null:
		return null
	for p: Dictionary in _portes().portails:
		if p["fiche"]["id"] == "naneferkaptah":
			return p["noeud"]
	return null


func _entrer() -> bool:
	if not await _jusqu_a(func() -> bool: return _porte_du_livre() != null, 20.0):
		return false
	var porte := _porte_du_livre()
	_heros().global_position = porte.global_position + porte.global_basis.z * 4.0 + Vector3.UP * 0.2
	await _secondes(1.5)
	_heros().global_position = porte.global_position + Vector3.UP * 0.2
	return await _jusqu_a(func() -> bool: return PassageMonde.de(_heros()).nom == "tombe_du_livre", 30.0)


func _rentrer() -> void:
	await _secondes(1.5)
	PassageMonde.de(_heros()).revenir(_heros())
	await _jusqu_a(func() -> bool: return not PassageMonde.de(_heros()).ailleurs(), 20.0)
	await _secondes(1.5)


func _objectif() -> String:
	return str(_d().etape_en_cours().get("journal", ""))


func _livre() -> void:
	print("\n-- 14, la tombe du Livre --")
	await _aller("14", "vorndrak")
	_poser(66.5, -8.0)
	await _jusqu_a(func() -> bool: return _portes() != null, 20.0)
	await _secondes(2.0)
	_verifier(_portes() != null and _porte_du_livre() == null, "Vorndrak vivant, sa porte n'est pas ouverte")
	await _aller("14", "livre")
	_poser(66.5, -8.0)
	_verifier(await _jusqu_a(func() -> bool: return _porte_du_livre() != null, 20.0), "Vorndrak tombé : la porte s'ouvre dans la cour")
	_verifier(_au_journal("dit : melusine : Une porte s'est ouverte avec le ciel"), "Mélusine dit pourquoi y aller")
	await _rouvrir()
	_verifier(_etape() == "livre", "rouverte : la même étape (« %s »)" % _etape())
	_poser(66.5, -8.0)
	_verifier(_objectif() == "Passe la porte du Livre, dans la cour.", "dans la cour, un seul but : « %s »" % _objectif())
	_verifier(await _entrer(), "sa porte mène à la tombe")
	_verifier(_objectif() == "Abats ce qui garde le Livre.", "dedans, un autre : « %s »" % _objectif())
	await _rentrer()
	_verifier(_objectif() == "Passe la porte du Livre, dans la cour.", "ressorti, le premier de nouveau : « %s »" % _objectif())
	_verifier(_etape() == "livre" and _au_journal("sans avoir gagné : la porte reste ouverte"), "revenu sans gagner : elle attend, la porte reste ouverte")
	_verifier(await _entrer(), "il y retourne")
	var salle: Node = PassageMonde.de(_heros()).monde
	_verifier(salle.ennemis.size() == 4, "quatre morts l'attendent (%d)" % salle.ennemis.size())
	for mort: CharacterBody3D in salle.ennemis:
		var bas: Array = salle._donnees["rayon"]["bas"]
		for i in 120:  # dans le noir, les coups le traversent : il est tenu dans le rayon
			mort.global_position = salle.to_global(Vector3(bas[0], 0.1, bas[1]))
			await physics_frame
			if mort.epargne == "":
				break
		_tuer(mort)
	await _secondes(1.0)
	_verifier(_etape() == "livre" and _objectif() == "Le Livre n'y est plus. Reviens dans la cour.", "gagné : il reste à revenir, et l'objectif le dit (« %s »)" % _objectif())
	await _rentrer()
	_verifier(_etape() == "ciel", "revenu : Mélusine relit la pierre (« %s »)" % _d().cle_de_l_etape())
	var fiche: Dictionary = preload("res://scripts/histoire/recit.gd").quete("14_vorndrak")["etapes"][2]
	_verifier(fiche["id"] == "livre" and fiche["journal"] == "Passe la porte du Livre, dans la cour.", "la fiche est rendue telle quelle (« %s »)" % fiche["journal"])


# --- Les parties d'avant -----------------------------------------------------------------------------

# Une partie de la version d'avant retient un rang, et combien d'étapes avait la quête.
func _avant() -> void:
	print("\n-- Des parties d'avant ces étapes --")
	for numero: String in ["8", "9", "11", "12", "13", "14"]:
		root.get_node("Histoire")._commande({"numero": numero})
		var fiche: Dictionary = _d().quete_en_cours()
		var anciennes: Array = fiche["etapes"].filter(func(e: Dictionary) -> bool: return not e.get("ajoutee", false))
		var rates: Array[String] = []
		for rang in anciennes.size():
			var etat: EtatQuete = root.get_node("Joueur").quetes.enregistrer_quete(_d().id_etat(fiche), anciennes.size())
			etat.commencer()
			etat.etape_actuelle = rang
			if anciennes[rang].get("retiree", false):
				continue
			if _etape() != str(anciennes[rang]["id"]):
				rates.append("%s devenu %s" % [anciennes[rang]["id"], _etape()])
		_verifier(rates.is_empty(), "quête %s : ses %d étapes d'avant, chacune à sa place %s" % [numero, anciennes.size(), rates])
	var fini: EtatQuete = root.get_node("Joueur").quetes.enregistrer_quete("histoire_14_vorndrak", 3)
	fini.commencer()
	for i in 3:
		fini.avancer_etape()
	fini.donner_recompense()
	_d().avancer()
	_verifier(int(_d().quete_en_cours().get("numero", 0)) == 15, "la 14 déjà finie le reste : la 15, jamais la tombe en arrière (« %s »)" % _d().cle_de_l_etape())
