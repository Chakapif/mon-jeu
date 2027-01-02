extends SceneTree
## =============================================================================
## test_histoire_acte2a.gd — Les quêtes 7 à 9 de l'histoire, jouées sur la carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_acte2a.gd
## Il ouvre la vraie carte d'essai, fait commencer chaque quête par son bouton
## (/histoire N), parle aux personnages, marche jusqu'aux lieux, et lit le journal
## de partie pendant qu'il joue : chaque étape, chaque phrase dite, chaque passage.
## Les combats eux-mêmes (gardien des orages, Garm, roi du tumulus) ont leurs tests :
## ici, leur fin est écrite au journal comme ils l'écrivent.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const MarcheAuClavier := preload("res://scripts/marche_au_clavier.gd")
const Enchantements := preload("res://scripts/enchantements.gd")
const ACCELERE := 6.0

var _nb := 0
var _echecs := 0
var _journal: Array[String] = []
var _histoire: Node
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _lancer() -> void:
	print("=== Histoire, quêtes 7 à 9, sur la carte d'essai ===")
	Recit.oublier()
	var fautes := Recit.fautes()
	_verifier(fautes.is_empty(), "les fiches se lisent sans faute %s" % [fautes])
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _attendre(1.0)
	_histoire = root.get_node_or_null("Histoire")
	_verifier(_histoire != null, "l'histoire est là, sur la carte d'essai")
	if _histoire == null:
		_finir()
		return
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	Engine.time_scale = ACCELERE
	await _quete_7()
	await _quete_8()
	await _quete_9()
	Engine.time_scale = 1.0
	_finir()


func _finir() -> void:
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------------

func _attendre(secondes: float) -> void:
	await create_timer(secondes, true, false, true).timeout


func _jusqu_a(condition: Callable, secondes_de_jeu: float) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes_de_jeu * 1000.0 / ACCELERE) + 20000
	var images := 0
	while not condition.call():
		await physics_frame
		images += 1
		if images > secondes_de_jeu * 60.0 + 600 or Time.get_ticks_msec() > fin + int(secondes_de_jeu * 1000.0):
			return false
	return true


func _a_vu(motif: String) -> bool:
	var regex := RegEx.create_from_string(motif)
	return _journal.any(func(t: String) -> bool: return regex.search(t) != null)


func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


func _poser_le_heros(x: float, z: float) -> void:
	if not is_instance_valid(_heros):
		_heros = get_first_node_in_group("joueur") as CharacterBody3D
		_verifier(false, "le héros est mort pendant l'essai, la carte a été rouverte")
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(x, 60.0, z))
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, Vector3(x, (0.0 if y == null else float(y)) + 0.3, z)))


func _parler(id_pnj: String) -> String:
	return _histoire.replique(id_pnj)


func _commencer(numero: int) -> void:
	_journal.clear()
	var fiche: Dictionary = _histoire.deroulement.preparer(numero)
	_verifier(int(_histoire.deroulement.quete_en_cours().get("numero", 0)) == numero, "quête %d : commencée par son bouton (%s)" % [numero, fiche.get("titre", "?")])
	_verifier(_a_vu("\\[histoire\\] quête %d commencée" % numero), "quête %d : au journal, commencée" % numero)


# --- 7. Le cercle des orages --------------------------------------------------------------

func _quete_7() -> void:
	print("\n-- 7. Le cercle des orages --")
	_commencer(7)
	var dit := _parler("pnj_montreur")
	_verifier(dit.contains("nuage") and _a_vu("\\[histoire\\] dit : aldric : "), "Aldric parle du nuage, au journal : %s" % dit.replace("\n", " / "))
	await _la_bete_d_aldric()
	_verifier(_etape() == "nuage", "puis on part vers le nuage")
	var orages := LieuVivant.trouver(self, "orages")
	_verifier(orages != null, "le cercle des orages est sur la carte")
	if orages == null:
		return
	await _attendre(0.3)
	var croises := current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("EnChemin"))
	_verifier(croises.size() == 3 and _journal.filter(func(t: String) -> bool: return t.contains("en chemin vers orages")).size() == 3, "trois morts prient le nuage, chacun au journal")
	for mort: Node in croises:
		mort.queue_free()  # leur combat est celui de tous les squelettes
	_poser_le_heros(orages.global_position.x, orages.global_position.z + 40.0)
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "nuage", 10.0), "sous le nuage, l'étape est faite")
	_verifier(_a_vu("\\[histoire\\] passage : arrivée : orages") and _a_vu("dit :  : La pluie tombe droit"), "au journal : l'arrivée et ce qu'on voit")
	if _etape() == "gardien":
		# Le vrai signal du cercle (ecoute_du_jeu.gd), sans le combat : engagé, puis gagné ; il passe au calme.
		orages.se_degager(LieuVivant.QUITTE)
		orages.s_engager()
		orages.se_degager(LieuVivant.GAGNE)
	_verifier(_etape() == "voix", "le gardien tombé, la voix (%s)" % _etape())
	# À pied dans le cercle, la touche avancer tenue ; puis loin, et revenu. Le combat n'est pas
	# l'essai : ceux qu'il croise le suivent, il ne prend pas leurs coups ; ce qui le frappe quand
	# même (le terrain, l'eau, l'orage) est dit.
	var dedans := Vector3(orages.global_position.x + 3.0, 0.0, orages.global_position.z)
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	var pv_avant: int = root.get_node("Joueur").personnage.obtenir_pv()
	var lu_avant := _journal.size()
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, dedans, "dans le cercle", 60.0), "à pied, jusque dans le cercle")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("Nous sommes cinq"), 40.0), "la voix dit : « Nous sommes cinq. »")
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, Vector3(orages.global_position.x + 60.0, 0.0, orages.global_position.z), "loin du cercle", 60.0),
		"à pied, loin du cercle")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("la voix de l'orage se tait"), 5.0), "loin du cercle, elle se tait (au journal)")
	await _attendre(3.0)
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, dedans, "revenu dans le cercle", 60.0), "à pied, revenu dans le cercle")
	var pv_apres: int = root.get_node("Joueur").personnage.obtenir_pv()
	if pv_apres < pv_avant:
		print("    en chemin, le héros a perdu %d PV :" % (pv_avant - pv_apres))
		for ligne: String in _journal.slice(lu_avant):
			if ligne.contains("héros") or ligne.contains("dégât") or ligne.contains("coup"):
				print("      ", ligne)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("\\[histoire\\] quête 7 finie"), 60.0), "revenu, elle finit : quête 7 finie")
	# Ceux qu'il a croisés en chemin l'ont suivi : il les laisse, l'essai suivant le pose ailleurs.
	_heros.get_node("CombatJoueur").intouchable = false
	root.get_node("Joueur").personnage.immortel = false
	_verifier(_a_vu("éclair muet dans le nuage") and _a_vu("passage : voix dans l'orage"), "au journal : les éclairs et la voix")
	_verifier(root.get_node("Joueur").histoire.sait("vu:cinq"), "le monde se souvient : vu:cinq")


# La bête qui a brisé sa chaîne, au-delà de l'arène (en_chemin.gd) : abattue, l'étape est faite.
func _la_bete_d_aldric() -> void:
	_verifier(_etape() == "elephant", "Aldric parle de sa bête : l'étape de l'éléphant (%s)" % _etape())
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit : aldric : Une de mes bêtes"), 3.0), "au journal : sa bête a brisé sa chaîne")
	var betes := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("donnees") is Dictionary and str(e.donnees.get("id", "")) == "elephant_guerre" and e.est_vivant())
	_verifier(not betes.is_empty(), "la bête est sur la carte, vivante (%d)" % betes.size())
	if betes.is_empty():
		return
	betes[0].subir_degats(1000000)  # sa vraie mort : ennemi.gd, puis le signal ennemi_mort
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "elephant", 5.0), "la bête abattue, l'étape est faite (%s)" % _etape())
	_verifier(_a_vu("signal ennemi_mort elephant_guerre") and _a_vu("dit :  : Elle tombe sur le flanc"), "au journal : sa mort, et ce qu'on voit")


# --- 8. Le chien de la porte --------------------------------------------------------------

func _quete_8() -> void:
	print("\n-- 8. Le chien de la porte --")
	_commencer(8)
	await _la_tombe_du_geant()
	_un_champ("lances")
	var dit := _parler("pnj_enchanteresse")
	_verifier(dit.contains("neige") and _a_vu("\\[histoire\\] dit : melusine : "), "Mélusine parle de la porte sous la neige, au journal")
	await _la_rune()
	_verifier(_etape() == "ruines", "puis on part vers les ruines")
	await _jusqu_a(func() -> bool: return current_scene.get_node_or_null("RuinesSousLaNeige") != null, 3.0)
	var ruines := current_scene.get_node_or_null("RuinesSousLaNeige") as Node3D
	_verifier(ruines != null and _a_vu("ruines sous la neige posées"), "les ruines sont posées sur la carte (au journal)")
	if ruines == null:
		return
	_verifier(ruines.find_children("*", "Decal", true, false).size() == 1 and ruines.find_children("*", "CPUParticles3D", true, false).size() == 1, "la neige : au sol et qui tombe")
	var grattent := current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("GratteLaPorte"))
	_verifier(grattent.size() == 3 and _journal.filter(func(t: String) -> bool: return t.contains("gratte la porte")).size() == 3, "trois morts grattent la porte, chacun au journal")
	for mort: Node in grattent:
		mort.queue_free()  # leur combat est celui de tous les squelettes : ici, on regarde la suite
	_poser_le_heros(ruines.global_position.x, ruines.global_position.z + 18.0)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "garm", 5.0), "aux ruines, Garm attend")
	await _attendre(0.5)
	var arches := ruines.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_signal("traverse"))
	_verifier(arches.size() == 1 and _a_vu("l'arche des ruines est ouverte"), "une arche s'ouvre devant la porte")
	if arches.is_empty():
		return
	var arche: Node3D = arches[0]
	var passage := PassageMonde.de(_heros)
	# À pied, avec la touche avancer : par les chemins jusque devant l'arche, du côté du héros,
	# puis droit au travers.
	var cote := signf(arche.to_local(_heros.global_position).z) if absf(arche.to_local(_heros.global_position).z) > 0.01 else 1.0
	var pris := func() -> bool: return passage._en_route or passage.nom == "cour_de_garm"
	var devant := arche.to_global(Vector3(0.0, 0.0, 4.0 * cote))
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, devant, "devant l'arche", 60.0, pris)
		and await MarcheAuClavier.vers(_heros, [arche.to_global(Vector3(0.0, 0.0, -3.0 * cote))], "sous l'arche", 0.6, 10.0, pris),
		"à pied, jusque sous l'arche")
	_verifier(await _jusqu_a(func() -> bool: return passage.nom == "cour_de_garm" and not passage._en_route, 10.0), "l'arche mène à la cour de Garm")
	# Le vrai signal de Garm (ecoute_du_jeu.gd), sans le combat.
	for garm: Node in root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_signal("vaincu") and n.has_signal("recouche")):
		garm.vaincu.emit()
	await _attendre(0.2)
	_verifier(_etape() == "gnipa" and _a_vu("l'arche des ruines s'éteint"), "Garm mort : son arche s'éteint (%s)" % _etape())
	passage.revenir(_heros)
	_verifier(await _jusqu_a(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0), "retour sur la carte, devant les ruines")
	await _vers_gnipa(ruines, passage)
	_verifier(_etape() == "ombres", "revenu de Gnipa, la porte attend (%s)" % _etape())
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("la nuit tombe sur les ruines"), 5.0), "la nuit tombe (au journal)")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("la porte des ruines s'entrouvre"), 15.0), "la porte s'entrouvre")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("ombres vont passer"), 5.0), "les ombres vont passer")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("l'ombre s'arrête devant le héros"), 90.0), "une seule s'arrête et montre la main gauche")
	_verifier(_a_vu("dit :  : Une seule s'arrête") or await _jusqu_a(func() -> bool: return _a_vu("dit :  : Une seule s'arrête"), 8.0), "au journal : « Une seule s'arrête, et montre ta main gauche. »")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("passage : ombres"), 80.0), "la porte se referme, le jour revient (passage : ombres)")
	_verifier(_a_vu("la porte des ruines se referme") and _a_vu("le jour revient"), "au journal : la porte refermée, le jour")
	dit = _parler("pnj_marchande_armes")
	_verifier(dit.contains("main gauche") and _a_vu("\\[histoire\\] quête 8 finie"), "Isaure parle de la main gauche : quête 8 finie")
	_verifier(root.get_node("Joueur").histoire.sait("vu:soeur_isaure_ombre"), "le monde se souvient : vu:soeur_isaure_ombre")


# Sorti du cercle des orages, la tombe du géant sur sa route (en_chemin.gd) : aux pieds du géant,
# les feux s'éteignent, l'étape est faite.
# Un vieux champ de bataille sur la route : ses morts, test_lieux_relies.gd.
func _un_champ(id: String) -> void:
	_verifier(_etape() == id, "puis « %s » (%s)" % [id, _etape()])
	_histoire.deroulement.finir_etape(id)


func _la_tombe_du_geant() -> void:
	_verifier(_etape() == "geant", "la quête 8 commence par la tombe du géant (%s)" % _etape())
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit :  : Sur ta route, une allée de feux"), 3.0), "au journal : l'allée de feux dans la neige")
	var tombe := LieuVivant.trouver(self, "tombe_du_geant")
	_verifier(tombe != null, "la tombe du géant est sur la carte")
	if tombe == null:
		return
	var loin := tombe.to_global(Vector3(0.0, 0.0, 30.0))
	_poser_le_heros(loin.x, loin.z)
	await _attendre(1.0)
	var pres := tombe.to_global(Vector3(0.0, 0.0, 7.0))
	_poser_le_heros(pres.x, pres.z)
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "geant", 10.0), "aux pieds du géant, l'étape est faite (%s)" % _etape())
	_verifier(_a_vu("\\[lieu\\] tombe_du_geant : étape « silence »") and _a_vu("dit :  : Les feux s'éteignent"), "au journal : le silence du géant, et ce qu'on voit")


# La rune de Mélusine (rune_de_melusine.gd) : parti au loin, elle attend. Revenu sans un sou
# ni rien à sacrifier, il reçoit de quoi la payer ; gravée, l'étape est faite.
func _la_rune() -> void:
	_verifier(_etape() == "enchanter", "Mélusine propose une rune (%s)" % _etape())
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit : melusine : Je grave une rune sur une pièce que tu portes"), 3.0), "au journal : ce qu'elle demande pour graver")
	_poser_le_heros(20.0, 60.0)  # loin d'elle, et des morts de la plaine : ils le suivraient aux ruines
	await _attendre(1.0)
	_verifier(_etape() == "enchanter", "parti sans rune : l'étape attend (%s)" % _etape())
	var joueur := root.get_node("Joueur")
	joueur.inventaire.pieces = 0
	for cle: String in Enchantements.a_sacrifier(joueur):
		joueur.inventaire.retirer(cle, joueur.inventaire.compter(cle))
	_poser_le_heros(70.0, -9.0)
	await _attendre(1.0)
	_verifier(_a_vu("\\[histoire\\] rendu : ") and not Enchantements.a_sacrifier(joueur).is_empty(), "sans rien : elle donne de quoi payer, au journal")
	if Catalogue.lister_emplacements().all(func(e: Dictionary) -> bool: return joueur.personnage.equipement.a_lui(str(e["id"])) == ""):
		joueur.equiper("casque", Enchantements.a_sacrifier(joueur)[0])
	var grave := false
	for e: Dictionary in Catalogue.lister_emplacements():
		var cle: String = joueur.personnage.equipement.a_lui(str(e["id"]))
		if grave or cle == "" or Enchantements.choix(cle, 1).is_empty() or Enchantements.a_sacrifier(joueur).is_empty():
			continue
		grave = Enchantements.enchanter(joueur, str(e["id"]), str(Enchantements.choix(cle, 1)[0]["id"]), Enchantements.a_sacrifier(joueur)[0]) == ""
	_verifier(grave and _etape() != "enchanter", "gravée : l'étape est faite (%s)" % _etape())


# Garm mort, une arche froide devant la porte : à pied au travers, Gnipa ; puis son portail ramène
# devant les ruines. Le combat n'est pas l'essai : ceux de Gnipa ne le blessent pas.
func _vers_gnipa(ruines: Node3D, passage: Node) -> void:
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	await _aller_et_revenir_de_gnipa(ruines, passage)
	_heros.get_node("CombatJoueur").intouchable = false
	root.get_node("Joueur").personnage.immortel = false


func _aller_et_revenir_de_gnipa(ruines: Node3D, passage: Node) -> void:
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("l'arche froide des ruines est ouverte"), 5.0), "une arche froide s'ouvre devant la porte (au journal)")
	var arche := ruines.get_node_or_null("ArcheDeGnipa") as Node3D
	_verifier(arche != null and await _jusqu_a(func() -> bool: return _a_vu("dit :  : Là où l'arche s'est éteinte"), 3.0), "elle est là, et on le dit")
	if arche == null:
		return
	var cote := signf(arche.to_local(_heros.global_position).z) if absf(arche.to_local(_heros.global_position).z) > 0.01 else 1.0
	var pris := func() -> bool: return passage._en_route or passage.nom == "gnipa"
	# Le retour l'a posé dans l'arche : il en sort de trois pas, pas plus, comme un joueur. À
	# l'allure du jeu : accéléré, un seul pas fait un mètre.
	Engine.time_scale = 1.0
	await MarcheAuClavier.vers(_heros, [arche.to_global(Vector3(0.0, 0.0, 3.0 * cote))], "devant l'arche froide", 0.6, 10.0, pris)
	await _attendre(0.3)
	Engine.time_scale = ACCELERE
	var recul := Vector2(_heros.global_position.x - arche.global_position.x, _heros.global_position.z - arche.global_position.z).length()
	_verifier(not passage.ailleurs() and recul > 2.0 and recul < 3.4, "sorti de l'arche de trois pas, il est encore sur la carte (à %.1f m d'elle)" % recul)
	_verifier(await MarcheAuClavier.vers(_heros, [arche.to_global(Vector3(0.0, 0.0, -3.0 * cote))], "sous l'arche froide", 0.6, 10.0, pris),
		"à pied, jusque sous l'arche froide")
	_verifier(await _jusqu_a(func() -> bool: return passage.nom == "gnipa" and not passage._en_route, 10.0), "l'arche mène à Gnipa")
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "gnipa", 5.0) and _a_vu("dit :  : Un fjord pris dans la glace"),
		"arrivé dans Gnipa, l'étape est faite, et on dit ce qu'on voit")
	var portail: Node3D = passage.portail
	_verifier(portail != null, "Gnipa a son portail de retour")
	if portail == null:
		passage.revenir(_heros)
	else:
		var rentre := func() -> bool: return passage._en_route or not passage.ailleurs()
		var face := portail.to_global(Vector3(0.0, 0.0, 4.0))
		_poser_le_heros(face.x, face.z)
		await _attendre(0.3)
		_verifier(await MarcheAuClavier.vers(_heros, [portail.to_global(Vector3(0.0, 0.0, -3.0))], "dans le portail de Gnipa", 0.6, 10.0, rentre),
			"à pied, dans le portail de Gnipa")
	_verifier(await _jusqu_a(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0)
		and Vector2(_heros.global_position.x - ruines.global_position.x, _heros.global_position.z - ruines.global_position.z).length() < 30.0,
		"revenu de Gnipa, devant les ruines")


# --- 9. Le roi sans couronne ---------------------------------------------------------------

func _jusqu_au_roi() -> Node3D:
	_commencer(9)
	var dit := _parler("pnj_marchand_armures")
	_verifier(dit.contains("couronne") and _a_vu("dit : thibault : Qui porte la couronne"), "Thibault y croit, au journal : %s" % dit.get_slice("\n", 0))
	await _le_trone()
	await _le_toit()
	_un_champ("epees")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit :  : Sur la grande colline, un rocher"), 3.0) and _etape() == "rocher",
		"puis le rocher de la grande colline (%s)" % _etape())
	var tumulus := LieuVivant.trouver(self, "tumulus")
	_verifier(tumulus != null, "le tumulus est sur la carte")
	if tumulus == null:
		return null
	# Arrivé au tumulus sans l'avoir poussé : le rocher attend. Poussé, l'histoire continue.
	_poser_le_heros(tumulus.global_position.x + 30.0, tumulus.global_position.z)
	await _attendre(1.0)
	_verifier(_etape() == "rocher", "au tumulus sans pousser le rocher : il attend (%s)" % _etape())
	var rocher: Node3D = get_first_node_in_group("systeme_rochers_roulants").rochers.filter(func(r: Node3D) -> bool:
		return Vector2(r.maison().x + 78.0, r.maison().z + 10.0).length() < 15.0).front()
	_verifier(rocher != null, "le rocher de la colline est là")
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, rocher.global_position + Vector3(rocher.rayon() + 0.6, 0.3, 0.0)))
	rocher._recevoir(_heros, 8.0)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "fosse", 3.0), "poussé : l'étape est faite (%s)" % _etape())
	_un_champ("fosse")
	_poser_le_heros(tumulus.global_position.x + 30.0, tumulus.global_position.z)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "roi", 10.0), "devant le tumulus, le roi attend")
	root.get_node("Debug").noter("lieu", "tumulus : étape « eveille »")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit : roi : Non. Pas elle."), 20.0), "le roi se lève : « Non. Pas elle. »")
	root.get_node("Debug").noter("combat", "roi du tumulus : temps 2")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit : roi : Laisse-la-moi. Je t'en prie."), 20.0), "il supplie : « Laisse-la-moi. Je t'en prie. »")
	return tumulus


# Le vieux roi sur son trône de pierre, au fond de la grande salle : on lui parle, l'étape est faite.
# Passé devant lui avant, encore là quand elle commence : tout est dans test_deja_passe.gd.
func _le_trone() -> void:
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit : thibault : Le vieux roi"), 3.0) and _etape() == "trone",
		"Thibault parle du vieux roi : l'étape du trône (%s)" % _etape())
	var dit := _parler("pnj_vieux_roi")
	_verifier(_etape() == "toit" and dit.contains("Le vent du donjon te portera"), "parler au vieux roi : l'étape est faite (%s) : %s" % [_etape(), dit.replace("\n", " / ")])


# Le souffle du toit du donjon (en_chemin.gd) : le tremplin lance le héros, l'étape est faite.
func _le_toit() -> void:
	_verifier(_etape() == "toit" and await _jusqu_a(func() -> bool: return _a_vu("dit : thibault : Prends le vent du toit"), 3.0), "puis le toit du donjon (%s)" % _etape())
	# Hors du groupe « tremplin » (batiment_ouvert.gd : le dragon ne mène qu'aux îles).
	var tremplin := current_scene.get_node_or_null("Chateau/Donjon/DonjonOuvert/Haut/Tremplin") as Node3D
	_verifier(tremplin != null, "le tremplin est sur le toit du donjon")
	if tremplin == null:
		return
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, tremplin.global_position + Vector3(0.0, 2.0, 3.0)))
	await _attendre(0.3)
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, tremplin.global_position + Vector3.UP * 0.2))
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "toit", 5.0), "sur le tremplin du toit, l'étape est faite (%s)" % _etape())
	_verifier(_a_vu("\\[vol\\] décollage en .* : tremplin, toit du donjon") and _a_vu("dit :  : Le vent te prend"), "au journal : le décollage du toit, et ce qu'on voit")
	var vol := _heros.get_node_or_null("VolPlane")
	if vol != null and vol.actif():
		vol.arreter("essai : la suite")


func _sortir_et_lever(tumulus: Node3D) -> void:
	_poser_le_heros(tumulus.global_position.x + 30.0, tumulus.global_position.z + 10.0)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("l'armée du tumulus se réveille"), 5.0), "dehors, l'armée se réveille")
	_verifier(await _jusqu_a(func() -> bool: return _journal.filter(func(t: String) -> bool: return t.contains("sort de terre")).size() == 7, 30.0), "sept morts sortent de terre, chacun au journal")
	var leves := current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("LeveDuTumulus"))
	_verifier(leves.size() == 7 and leves.all(func(e: Node) -> bool: return e.has_method("est_vivant") and e.est_vivant()), "ils sont debout sur la carte (%d)" % leves.size())
	_poser_le_heros(tumulus.global_position.x + 120.0, tumulus.global_position.z + 10.0)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "retour", 5.0) and _a_vu("passage : armée réveillée, le héros a fui"), "loin, il a fui : rentrer à la forteresse")
	for e: Node in leves:
		e.queue_free()
	_poser_le_heros(66.5, -8.0)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("\\[histoire\\] quête 9 finie"), 5.0), "à la forteresse : quête 9 finie")
	_verifier(root.get_node("Joueur").histoire.sait("fait:armee_reveillee"), "le monde se souvient : fait:armee_reveillee")


func _quete_9() -> void:
	print("\n-- 9. Le roi sans couronne --")
	var tumulus := await _jusqu_au_roi()
	if tumulus == null:
		return
	# Le vrai signal du tumulus (ecoute_du_jeu.gd), sans le combat.
	if not tumulus.engage:
		tumulus.s_engager()
	tumulus.se_degager(LieuVivant.GAGNE)
	_verifier(_etape() == "armee", "le roi tombé, la couronne est prise")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit : roi : Ils vont se lever"), 20.0), "au journal : « Ils vont se lever. Tous. »")
	await _sortir_et_lever(tumulus)
	_verifier(not root.get_node("Joueur").histoire.est_mort("thibault"), "Thibault est vivant")
