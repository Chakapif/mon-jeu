extends "res://scripts/test_mort_au_chateau.gd"
## =============================================================================
## test_mort_sur_place.gd — Relevé sans recharger : la carte est-elle vraiment comme neuve ?
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_sur_place.gd -- --quetes=1,2,3
## Pour chaque quête : le héros y meurt, il est relevé sans recharger la carte (relever_sur_place.gd), et on
## photographie ce qui compte. Puis la même partie est fermée et rouverte : la carte neuve. Les deux doivent
## être pareilles : ennemis et postes, événements du monde, lieux, murs et portes, habitants, ce qui est posé
## sur la carte, tirs, sons, ciel, mémoire de l'histoire. Une différence est rouge, ou expliquée dans PERMIS.
## Sans « --quetes » : toutes. Puis dix morts de suite : ni les nœuds ni la mémoire ne montent.
## Code 1 si échec.

const SurPlace := preload("res://scripts/histoire/relever_sur_place.gd")
## « quête/étape » où l'on meurt -> ce qui s'y passe avant (le nom d'une fonction d'ici, "" : rien).
## Un troisième mot : un autre cas de la même étape.
const MORTS := {
	"1/os": "", "2/vague": "_la_vague", "2/mur": "_attendre", "3/plancher": "", "3/retour": "_sur_place", "3/plancher/enfant": "_l_enfant_suit", "4/allumer": "", "4/gardien": "_sur_place",
	"5/soeur": "", "5/retour": "_attendre", "6/messe": "_sur_place", "7/elephant": "_sur_place", "7/gardien": "_gardien", "7/voix": "_sur_place",
	"8/garm": "_chez_garm", "8/ombres": "_sur_place", "9/rocher": "_le_rocher", "9/roi": "_roi", "9/armee": "_sur_place",
	"10/premieres": "_la_vague", "10/etal": "_attendre", "10b/carrefour": "_les_feux", "12/visiteur": "_sur_place", "12/sabres": "_au_pont",
	"12/breche": "_attendre", "12/nuit": "_sur_place", "13/cethiel": "_les_dragons", "14/vorndrak": "_les_dragons", "14/livre": "_au_livre",
	"14/ciel": "_sur_place", "15/oeuf": "_l_oeuf_couve", "15/sorcier": "_sur_place", "15/tour": "", "16/nuit_eau": "_combat_final",
	"5/cale/navire": "_a_bord", "7/aldric/vague": "_vague_libre", "10/dernieres/etal": "_un_etal_brule", "12/nuit/venue": "_la_nuit_vient", "12/breche/rouverte": "_rouvrir", "14/livre/rouverte": "_rouvrir",
	"13/cethiel/morte": "_cethiel_morte", "14/vorndrak/corps": "_vorndrak_par_terre",
	"17/devant": "", "18/aube": "_sur_place", "18/geste": "_sur_place",
}
## Ce qui peut différer, et pourquoi.
const PERMIS := {
	"NavigationGros": "la carte des chemins d'un gros ennemi, calculée à sa première venue ; elle reste, et sert aux suivants",
	"PassageMonde": "créé au premier voyage, il reste et ne fait rien",
	"Etourdissement": "créé au premier coup qui étourdit, il reste sur le héros et n'agit plus",
	"SigneEtourdi": "avec lui",
	"Bousculade": "créée à la première bousculade, elle reste et ne fait rien",
	"PremiersPasPanneau": "décidé à l'ouverture, selon le niveau : cet essai commence au niveau 1, la partie rouverte non",
	"Nord0": "le pays derrière la porte de guerre, posé quand on s'en approche ; ses postes sont tous debout",
}


var _objectifs := {}  # quête/étape -> ce que dit sa fiche, avant tout


func _lancer() -> void:
	await _ouvrir_le_jeu()
	_objectifs = _les_objectifs()
	var voulues: Array = MORTS.keys()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--quetes="):
			voulues = argument.trim_prefix("--quetes=").split(",", false)
	for voulue: String in voulues:
		for mort: String in MORTS:
			if mort == voulue or mort.get_slice("/", 0) == voulue:
				await _comparer_la_carte(mort.get_slice("/", 0), mort.get_slice("/", 1), MORTS[mort])
	if voulues.size() == MORTS.size() or "dix" in voulues:
		await _dix_morts()
	if voulues.size() == MORTS.size() or "variees" in voulues:
		await _des_morts_variees()
	if voulues.size() == MORTS.size() or "poses" in voulues:
		await _poses_a_l_ouverture()
	if voulues.size() == MORTS.size() or "gestes" in voulues:
		await _dans_toutes_les_postures()
	_finir()


func _comparer_la_carte(numero: String, etape: String, avant_de_mourir: String) -> void:
	print("\n-- Quête %s, mort à « %s », sans recharger%s --" % [numero, etape, " : " + avant_de_mourir.trim_prefix("_") if avant_de_mourir != "" else ""])
	await _amener(numero, etape)
	_verifier(await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0), "la carte est posée")
	if avant_de_mourir != "":
		await call(avant_de_mourir)
	var carte := current_scene
	var id := _quete()
	var avant := _photo()
	_lignes.clear()
	var debut := Time.get_ticks_msec()
	await _mourir()
	_verifier(is_instance_valid(carte) and carte == current_scene, "la carte n'a pas été rechargée")
	print("        %d ms entre la mort et le réveil ; %s" % [Time.get_ticks_msec() - debut, _ligne("relevé au château sans recharger")])
	_au_chateau()
	_comparer(avant, "quête %s" % numero)
	_premiere_etape(id)
	await _secondes(6.0)
	var sur_place := _carte()
	var changes := _les_objectifs()
	_verifier(changes.keys().all(func(c: String) -> bool: return c == _d().cle_de_l_etape() or changes[c] == _objectifs[c]),
		"les objectifs des étapes sont ceux des fiches %s" % [changes.keys().filter(func(c: String) -> bool: return changes[c] != _objectifs[c]).map(
		func(c: String) -> String: return "%s : « %s »" % [c, changes[c]])])
	await _rouvrir()
	var neuve := _carte()
	for quoi: String in neuve:
		var en_plus := _sans_permis(_moins(sur_place[quoi], neuve[quoi]))
		var en_moins := _sans_permis(_moins(neuve[quoi], sur_place[quoi]))
		_verifier(en_plus.is_empty() and en_moins.is_empty(), "%s/%s, %s : pareil qu'une carte neuve (%d)%s%s" % [numero, etape, quoi, neuve[quoi].size(),
			"" if en_plus.is_empty() else ", EN PLUS : %s" % [en_plus.slice(0, 14)], "" if en_moins.is_empty() else ", EN MOINS : %s" % [en_moins.slice(0, 14)]])
	await _finir_la_quete(id)


# La partie fermée puis rouverte : une carte neuve.
func _rouvrir() -> void:
	_auto.ecrire_maintenant()
	_auto.conclure()
	change_scene_to_file(Cartes.ACCUEIL)
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0)
	_auto.fermer_carte()
	await _ouvrir_la_carte()
	await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
	await _secondes(6.0)


# Les fiches restent en mémoire d'une carte à l'autre : une scène qui change un objectif doit le rendre.
func _les_objectifs() -> Dictionary:
	var dits := {}
	for quete: Dictionary in Recit.quetes():
		for etape: Dictionary in quete["etapes"]:
			dits["%s/%s" % [quete["id"], etape.get("id")]] = "%s (%s, %s)" % [etape.get("journal"), etape.get("ou"), etape.get("repere")]
	return dits


func _ligne(quoi: String) -> String:
	var lignes := _lignes.filter(func(l: String) -> bool: return quoi in l)
	return lignes.back() if not lignes.is_empty() else "aucune ligne « %s »" % quoi


# Ce que [param a] a de plus que [param b], chaque chose comptée.
func _moins(a: Array, b: Array) -> Array:
	var reste := b.duplicate()
	var plus: Array = []
	for un: Variant in a:
		var ou := reste.find(un)
		if ou >= 0:
			reste.remove_at(ou)
		else:
			plus.append(un)
	return plus


func _sans_permis(liste: Array) -> Array:
	return liste.filter(func(un: Variant) -> bool: return not PERMIS.keys().any(func(p: String) -> bool: return p in str(un) and not "tombé" in str(un)))


# --- La photo de la carte ---------------------------------------------------------------

func _carte() -> Dictionary:
	var carte := current_scene
	var p := {"posé sur la carte": [], "postes": [], "ennemis": [], "habitants": [], "événements": [], "lieux": [], "château": [],
		"groupes": [], "ciel": [], "histoire": [], "héros": [], "sons": [], "dragons": [], "étals": [], "maison": [], "vagues": []}
	for enfant: Node in carte.get_children():
		p["posé sur la carte"].append(_nom(enfant))
	for bulle: Node in get_nodes_in_group("postes_ennemis"):
		for poste: Dictionary in bulle.obtenir_postes():
			p["postes"].append("%s %s" % [poste["nom"], "debout" if poste["vivant"] else "tombé"])
	for ennemi: Node in get_nodes_in_group("ennemis"):
		if ennemi.has_method("est_vivant") and not ennemi.has_meta("poste_bulle"):
			p["ennemis"].append("%s %s %s" % [str(ennemi.get("id_pnj")), "debout" if ennemi.est_vivant() else "tombé", ennemi.get_parent().name])
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		p["habitants"].append("%s %s %s" % [pnj.get("id_pnj"), pnj.visible, pnj.global_position.snappedf(2.0) if pnj is Node3D else ""])
	var horloge := get_first_node_in_group("horloge_du_monde")
	for id: String in horloge.memoire["evenements"]:
		var e: Dictionary = horloge.memoire["evenements"][id]
		p["événements"].append("%s %s, rang %d, acquis %s" % [id, e["etat"], e["rang"], e["garde"].get("acquis", {})])
	for lieu: Node in get_nodes_in_group(LieuVivant.GROUPE):
		p["lieux"].append("%s « %s »" % [lieu.id, "dort" if lieu.etape == "pilleur" else lieu.etape])
	var chateau := get_first_node_in_group("chateau_cassable")
	for nom: String in chateau.murs:
		p["château"].append("%s %s" % [nom, chateau.murs[nom].etat()])
	for rocher: Node in get_first_node_in_group("systeme_rochers_roulants").get_children():
		if rocher is Node3D:
			p["château"].append("rocher %s" % rocher.global_position.snappedf(1.0))
	for nom: String in chateau.portes:
		p["château"].append("%s %s" % [nom, chateau.portes[nom].etat()])
	for groupe: String in ["projectiles_ennemis", "projectiles_joueur", "essai_en_cours", "mort_gratuite", "dragon_allie", "feux", "boss",
			"combats_de_quete", "oeuf_de_la_carte", "loup_de_la_carte", "elephants_guerre", "systeme_rochers_roulants", "but_histoire", "ecran_mort", "boss_final"]:
		p["groupes"].append("%s : %d" % [groupe, get_nodes_in_group(groupe).size()])
	var soleil: DirectionalLight3D = carte.get_node("Sun")
	var monde: Environment = (carte.get_node("WorldEnvironment") as WorldEnvironment).environment
	p["ciel"] = ["soleil %.2f" % soleil.light_energy, "ambiance %.2f" % monde.ambient_light_energy, "ciel %.2f" % monde.background_energy_multiplier,
		"brume %s %.4f" % [monde.fog_enabled, monde.fog_density], "lumière %.2f" % monde.adjustment_brightness]
	p["histoire"] = [_d().cle_de_l_etape(), str(_joueur.histoire.compteurs)] + _joueur.histoire.faits.keys()
	var iles := get_first_node_in_group("iles_volantes")
	p["lieux"].append("îles %s, portail noir %s" % [iles.presentes if iles != null else "aucune", get_first_node_in_group("boss_final").portail != null])
	p["héros"] = ["vague %d" % _joueur.vague, "dragon %s" % _joueur.dragon.get("etape", "aucun"), "loup %s" % not _joueur.compagnon.is_empty(),
		"vitesse %.1f" % _heros().vitesse, "collision %d" % _heros().collision_mask, "vol %s" % _heros().get_node("VolPlane").actif(),
		"visible %s" % _heros().visible, "interface %s" % carte.get_node("Hud").visible] + _heros().get_children().map(_nom)
	var evenement := get_first_node_in_group("evenement_manche")
	for nom: String in evenement.acteurs:
		var acteur: Node3D = evenement._acteur(nom)
		p["dragons"].append("%s %s" % [nom, "parti" if acteur == null else "visible %s, actif %s" % [acteur.is_visible_in_tree(), acteur.can_process()]])
	p["dragons"].append("victoire %s, morts %s, scène %s" % [evenement.victoire(), evenement.memoire.etat.get("morts", []), evenement._en_cours])
	for noeud: Node in get_nodes_in_group(&"navire_fantome"):
		p["événements"].append("navire %s, à bord %s, retenu %s" % [noeud.pont != null, noeud.a_bord, noeud._retenu])
	for noeud: Node in get_nodes_in_group(&"etals_pilles"):
		for nom: String in noeud.etals:
			p["étals"].append("%s pillé %s, en feu %s" % [nom, noeud.etals[nom].est_pille(), noeud.etals[nom]._feu != null])
	for noeud: Node in get_nodes_in_group(Navigation.OUVERTURES):
		if "petites_pieces" in noeud:
			p["maison"].append("petites pièces %s, trous %d, usure %s" % [noeud.petites_pieces, noeud._trous.size(), noeud._usure])
	for vagues: Node in get_nodes_in_group("vagues"):
		p["vagues"].append("%s n° %d, %d ennemis, seule %s, derniers %s" % [vagues.name, vagues.numero, vagues.ennemis_vivants().size(), vagues.seule, vagues._derniers().size()])
	p["sons"] = root.get_node("Sons").revenants().map(func(r: Array) -> String: return str(r[0]))
	return p


# Son nom sans le numéro que Godot ajoute, et son script.
func _nom(noeud: Node) -> String:
	var script := noeud.get_script() as Script
	return "%s (%s)" % [RegEx.create_from_string("@?([A-Za-zÀ-ÿ_]+).*").sub(str(noeud.name), "$1"),
		script.resource_path.get_file() if script != null else noeud.get_class()]


# --- Avant de mourir ----------------------------------------------------------------------

func _sur_place() -> void:
	var lieu: Variant = _d().etape_en_cours().get("lieu")
	if lieu is Array:
		_poser(Vector3(lieu[0], float(lieu[1]) + 1.0, lieu[2]))
	await _secondes(8.0)


func _attendre() -> void:
	await _secondes(10.0)


func _le_rocher() -> void:
	var systeme := get_first_node_in_group("systeme_rochers_roulants")
	for rocher: Node3D in systeme.get_children().filter(func(n: Node) -> bool: return n is Node3D):
		rocher.global_position += Vector3(6.0, 2.0, 6.0)
	await _secondes(2.0)


func _au_pont() -> void:
	await _partir_pour("pont_des_sabres")


func _l_oeuf_couve() -> void:
	await _oeuf()
	await _oeuf()


func _la_vague() -> void:
	_poser(Vector3(80.0, 0.5, 0.0))
	var vagues := get_first_node_in_group("vagues")
	_verifier(await _jusqu_a(func() -> bool: return vagues.en_cours() and vagues.ennemis_vivants().size() >= 3, 120.0), "la vague est là")


func _gardien() -> void:
	_poser(Vector3(-108.0, 1.0, 82.0))
	LieuVivant.trouver(self, "orages").passer_a("combat")
	await _secondes(6.0)


func _roi() -> void:
	LieuVivant.trouver(self, "tumulus").passer_a("eveille")
	await _secondes(6.0)


func _les_feux() -> void:
	await _gagner_le_lieu("feux", "allumage")


func _partir_pour(monde: String) -> void:
	_verifier(PassageMonde.de(_heros()).partir(_heros(), monde), "parti pour %s" % monde)
	await _jusqu_a(func() -> bool: return PassageMonde.de(_heros()).nom == monde, 30.0)
	await _secondes(4.0)


func _chez_garm() -> void:
	await _partir_pour("cour_de_garm")


func _au_livre() -> void:
	await _partir_pour("tombe_du_livre")


func _les_dragons() -> void:
	Horloge.imposee = 1
	_poser(Vector3(67.0, 1.5, -104.0))
	var horloge := get_first_node_in_group("horloge_du_monde")
	await _jusqu_a(func() -> bool: return horloge.etat("dragons") != Horloge.ATTENTE, 40.0)
	while horloge.etat("dragons") == Horloge.SIGNES:
		horloge.avancer(0.5)
	_verifier(horloge.etat("dragons") == Horloge.LA, "les dragons sont là")
	await _secondes(20.0)
	Horloge.imposee = 0


# --- Ce que les réparations du gel ont ajouté : rien n'en reste non plus.

func _a_bord() -> void:
	Horloge.imposee = 1
	var horloge := get_first_node_in_group("horloge_du_monde")
	var refus: String = horloge.appeler("navire")
	_verifier(refus == "" or horloge.etat("navire") != Horloge.ATTENTE, "le navire est appelé %s" % refus)
	while horloge.etat("navire") == Horloge.SIGNES:
		horloge.avancer(0.5)
	var navire := get_first_node_in_group(&"navire_fantome")
	await _jusqu_a(func() -> bool: return navire.pont != null, 20.0)
	_poser(navire.pont.global_position + Vector3.UP * 4.0)
	_verifier(await _jusqu_a(func() -> bool: return navire.a_bord, 20.0), "le héros est à bord")
	await _secondes(2.0)
	Horloge.imposee = 0


func _vague_libre() -> void:
	Horloge.imposee = 1
	var horloge := get_first_node_in_group("horloge_du_monde")
	_verifier(horloge.appeler("vagues") == "", "une vague libre est appelée")
	while horloge.etat("vagues") == Horloge.SIGNES:
		horloge.avancer(0.5)
	await _la_vague()
	Horloge.imposee = 0


func _l_enfant_suit() -> void:
	var village := current_scene.find_children("*", "Node3D", true, false).filter(
		func(n: Node) -> bool: return n.get_script() != null and n.get_script().resource_path.ends_with("/village_vide.gd"))
	_verifier(not village.is_empty(), "le village vide est là")
	_poser(village[0].trappe.global_position + Vector3(1.0, 1.0, 0.0))
	await _secondes(1.0)
	if village[0].etat == village[0].Etat.CACHE:
		village[0]._ouvrir()
	_verifier(await _jusqu_a(func() -> bool: return village[0].etat == village[0].Etat.SUIT, 20.0), "l'enfant suit le héros")
	await _secondes(2.0)


func _un_etal_brule() -> void:
	var etals := get_first_node_in_group(&"etals_pilles")
	etals.bruler_le_plus_proche(Vector3(80.0, 0.5, 0.0))
	_verifier(etals.etals.values().any(func(e: Node3D) -> bool: return e.est_pille() and e._feu != null), "un étal brûle")
	await _secondes(2.0)


func _la_nuit_vient() -> void:
	_verifier(await _jusqu_a(func() -> bool: return get_nodes_in_group(Navigation.OUVERTURES).any(
		func(n: Node) -> bool: return "petites_pieces" in n and n.petites_pieces), 60.0), "la nuit est là : même une petite pièce n'abrite plus")
	await _secondes(4.0)


func _cethiel_morte() -> void:
	await _les_dragons()
	var evenement := get_first_node_in_group("evenement_manche")
	_verifier(await _jusqu_a(func() -> bool: return int(evenement.memoire.etat.get("etape", 0)) >= 2 and not evenement._en_cours, 200.0), "le combat est commencé")
	evenement.tuer_par_commande(evenement._corps_du_boss())
	await _secondes(6.0)
	_verifier(_joueur.histoire.sait("mort:cethiel") and _quete() == "14_vorndrak", "Cethiel est morte, la 14 commence (%s)" % _quete())


func _vorndrak_par_terre() -> void:
	await _les_dragons()
	var evenement := get_first_node_in_group("evenement_manche")
	_verifier(await _jusqu_a(func() -> bool: return int(evenement.memoire.etat.get("etape", 0)) >= 2 and not evenement._en_cours, 200.0), "le combat est commencé")
	var combat: Node = evenement._acteur("dragon_volant").get_node("Combat")
	evenement.tuer_par_commande(combat.cible)
	_verifier(await _jusqu_a(func() -> bool: return combat.situation == combat.Situation.CADAVRE, 30.0), "Vorndrak est par terre, pas fouillé")
	await _secondes(2.0)
	_verifier(_quete() == "14_vorndrak" and _etape() != "vorndrak", "l'étape est faite (%s)" % _etape())


func _combat_final() -> void:
	get_first_node_in_group("boss_final").entrer()
	await _secondes(6.0)


# --- Ceux que la carte ne pose qu'en s'ouvrant ------------------------------------------------

# Tués, la partie fermée et rouverte (ils n'y sont plus, ou pas), puis la quête refaite sans recharger : ils
# doivent être là, debout, comme sur une carte neuve.
func _poses_a_l_ouverture() -> void:
	for cas: Array in [["7", "nuage", "elephant_guerre", ""], ["7", "voix", "gardien_orages", "orages"], ["9", "armee", "roi_du_tumulus", "tumulus"]]:
		print("\n-- %s, mort avant que la partie soit rouverte --" % cas[2])
		await _amener(cas[0], cas[1])
		if cas[3] != "":
			LieuVivant.trouver(self, cas[3]).passer_a({"orages": "calme", "tumulus": "ouvert"}[cas[3]])
		for ennemi: Node in _ceux(cas[2]):
			ennemi.free()
		_auto.ecrire_maintenant()
		_auto.conclure()
		change_scene_to_file(Cartes.ACCUEIL)
		await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0)
		_auto.fermer_carte()
		await _ouvrir_la_carte()
		await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
		for ennemi: Node in _ceux(cas[2]):
			ennemi.free()  # ce que fait la réparation des bêtes mortes qui ne reviennent pas
		var carte := current_scene
		await _mourir()
		_verifier(carte == current_scene, "sans recharger")
		if cas[3] != "":
			var lieu := LieuVivant.trouver(self, cas[3])
			_verifier(lieu.etape == lieu.fiche["depart"], "%s est à refaire (%s)" % [cas[3], lieu.etape])
			if cas[3] == "tumulus":
				lieu.passer_a("eveille")
		_verifier(await _jusqu_a(func() -> bool: return _ceux(cas[2]).size() >= 1, 20.0), "%s est revenu (%d)" % [cas[2], _ceux(cas[2]).size()])


func _ceux(id: String) -> Array:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("donnees") is Dictionary and str(e.donnees.get("id", "")) == id and e.est_vivant())


# --- Dix morts, et toutes les postures ------------------------------------------------------

func _dix_morts() -> void:
	print("\n-- Dix morts de suite --")
	await _amener("9", "roi")
	await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
	var noeuds: Array[int] = []
	var objets: Array[int] = []
	for i in 10:
		LieuVivant.trouver(self, "tumulus").passer_a("eveille")
		await _secondes(2.0)
		await _mourir(false)
		await _secondes(3.0)
		noeuds.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		objets.append(int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	_verifier(noeuds[9] <= noeuds[1] * 1.01 + 20, "les nœuds ne montent pas : %s" % [noeuds])
	_verifier(objets[9] <= objets[1] + 25, "la mémoire non plus : %s Mo" % [objets])


# Trois tours des morts qui posent le plus de choses, sur la même carte : le troisième ne laisse rien de
# plus que le premier, qui a créé ce qui ne se crée qu'une fois.
func _des_morts_variees() -> void:
	print("\n-- Dix-huit morts variées, sans jamais recharger --")
	await _amener("5", "cale")
	await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
	var carte := current_scene
	var noeuds: Array[int] = []
	var memoire: Array[int] = []
	var orphelins: Array[int] = []
	for tour in 3:
		for mort: Array in [["5", "cale", "_a_bord"], ["2", "vague", "_la_vague"], ["10", "dernieres", "_un_etal_brule"],
				["12", "nuit", "_la_nuit_vient"], ["14", "vorndrak", "_vorndrak_par_terre"], ["14", "livre", "_au_livre"]]:
			await _amener(mort[0], mort[1])
			await call(mort[2])
			await _mourir(false)
			await _secondes(4.0)
		noeuds.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		orphelins.append(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
		memoire.append(int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	_verifier(carte == current_scene, "la même carte du début à la fin")
	_verifier(noeuds[2] <= noeuds[0] * 1.01 + 20, "les nœuds ne montent pas : %s" % [noeuds])
	_verifier(orphelins[2] <= orphelins[0] + 20, "ni ceux qui n'ont plus de place : %s" % [orphelins])
	_verifier(memoire[2] <= memoire[0] + 25, "la mémoire non plus : %s Mo" % [memoire])


func _dans_toutes_les_postures() -> void:
	for posture: String in ["en planant", "à dos de dragon", "dans l'eau", "dans la maison", "pendant une scène"]:
		print("\n-- Mort %s --" % posture)
		await _amener("15" if posture == "à dos de dragon" else "12" if posture == "dans la maison" else "3", "")
		await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
		match posture:
			"en planant":
				_poser(Vector3(0.0, 60.0, 60.0))
				_heros().get_node("VolPlane").decoller()
				await _secondes(1.0)
				_verifier(_heros().get_node("VolPlane").actif(), "il plane")
			"à dos de dragon":
				await _oeuf(["grand"])
				await _jusqu_a(func() -> bool: return not get_nodes_in_group("dragon_allie").is_empty(), 20.0)
				get_first_node_in_group("dragon_allie").monter()
				await _secondes(1.0)
				_verifier(get_first_node_in_group("dragon_allie").en_selle, "en selle")
			"dans l'eau":
				_poser(Vector3(100.0, -0.5, -105.0))
				await _secondes(1.5)
			"dans la maison":
				_auto.compte["maison"] = _une_maison()
			"pendant une scène":
				_d().dire("Une phrase qui ne doit pas rester.")
				_d().dire("Ni celle-ci.")
				EcranHistoire.ici(current_scene)._annoncer("Titre d'avant la mort", "", 40.0, false)
				_verifier(await _jusqu_a(func() -> bool: return EcranHistoire.ici(current_scene).annonce_montree() == "Titre d'avant la mort", 30.0), "un titre est au milieu de l'écran")
		var id := _quete()
		await _mourir()
		_au_chateau()
		await _secondes(1.0)
		var h := _heros()
		_verifier(h.is_on_floor() and h.visible and not h.get_node("VolPlane").actif() and get_nodes_in_group("dragon_allie").all(
			func(d: Node) -> bool: return not d.en_selle), "debout, à terre, visible")
		Input.action_press("avancer")
		var ici := h.global_position
		await _secondes(1.0)
		Input.action_release("avancer")
		_verifier(h.global_position.distance_to(ici) > 2.0, "il marche")
		_verifier(_histoire()._file_phrases.all(func(f: Array) -> bool: return not "ne doit pas rester" in f[1]), "rien d'avant ne reste à dire")
		_verifier(EcranHistoire.ici(current_scene).annonce_montree() != "Titre d'avant la mort", "ni à montrer (« %s »)" % EcranHistoire.ici(current_scene).annonce_montree())
		await _finir_la_quete(id)
