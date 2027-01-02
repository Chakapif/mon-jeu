extends "res://scripts/test_mort_au_chateau.gd"
## =============================================================================
## test_mort_sur_place.gd — Relevé sans recharger : la carte est-elle vraiment comme neuve ?
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_sur_place.gd -- --quetes=1,2,3
## Pour chaque quête : le héros y meurt, il est relevé sans recharger la carte (relever_sur_place.gd), et on
## photographie ce qui compte. Puis la même partie est fermée et rouverte : la carte neuve. Les deux doivent
## être pareilles : ennemis et postes, événements du monde, lieux, murs et portes, habitants, ce qui est posé
## sur la carte, tirs, sons, ciel, mémoire de l'histoire. Une différence est rouge, ou expliquée dans PERMIS.
## Sans « --quetes » : D_OFFICE, une dizaine de minutes. « --quetes=toutes » : tout, plus d'une heure, à découper en
## plusieurs lancements ; il y a aussi dix morts de suite : ni les nœuds ni la mémoire ne montent.
## Code 1 si échec.

const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
const Kill := preload("res://scripts/commande_kill.gd")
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
	"5/cale/navire": "_a_bord", "7/aldric/vague": "_vague_libre", "7/aldric/tues": "_tout_tuer", "10/dernieres/etal": "_un_etal_brule", "12/nuit/venue": "_la_nuit_vient", "12/breche/rouverte": "_rouvrir", "13/cethiel/rouverte": "_rouvrir", "7/nuage/rouverte": "_rouvrir", "9/rocher/rouverte": "_rouvrir", "10/chute/rouverte": "_rouvrir", "18/aube/rouverte": "_rouvrir", "14/livre/rouverte": "_rouvrir",
	"13/cethiel/morte": "_cethiel_morte", "14/vorndrak/corps": "_vorndrak_par_terre",
	"17/devant": "", "18/aube": "_sur_place", "18/geste": "_sur_place",
}
## Joué à chaque passe : un mur réparé, un autre monde, un combat de boss, et ce qui casse.
const D_OFFICE := ["2/mur", "8/garm", "9/roi", "panne"]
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
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fermer="):
			await _fermer_pendant(argument.trim_prefix("--fermer=").replace("_", " "))
			return  # le jeu se ferme tout seul : son code de sortie juge
		if argument == "--rouvrir":
			await _rouvrir_apres_la_croix()
			return
	await _ouvrir_le_jeu()
	_objectifs = _les_objectifs()
	var voulues: Array = D_OFFICE
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--quetes="):
			voulues = argument.trim_prefix("--quetes=").split(",", false)
	var toutes := "toutes" in voulues
	for voulue: String in voulues:
		for mort: String in MORTS:
			if mort == voulue or mort.get_slice("/", 0) == voulue or voulue == "toutes":
				await _comparer_la_carte(mort.get_slice("/", 0), mort.get_slice("/", 1), MORTS[mort])
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--toutes="):
			await _rouverte_a_chaque_etape(argument.trim_prefix("--toutes=").split(",", false))
	if toutes or "accueil" in voulues:
		await _partir_a_l_accueil()
	if toutes or "chute" in voulues:
		await _pendant_la_chute()
	if toutes or "panne" in voulues:
		await _une_panne()
	if toutes or "dix" in voulues:
		await _dix_morts()
	if toutes or "variees" in voulues:
		await _des_morts_variees()
	if toutes or "poses" in voulues:
		await _poses_a_l_ouverture()
	if toutes or "gestes" in voulues:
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
	await _pareille_qu_une_neuve("%s/%s" % [numero, etape])
	await _finir_la_quete(id)


# La carte où il vient d'être relevé, puis la même partie fermée et rouverte.
func _pareille_qu_une_neuve(cas: String) -> void:
	await _secondes(6.0)
	var sur_place := _carte()
	var mortes := _references_mortes()
	var changes := _les_objectifs()
	_verifier(changes.keys().all(func(c: String) -> bool: return c == _d().cle_de_l_etape() or changes[c] == _objectifs[c]),
		"les objectifs des étapes sont ceux des fiches %s" % [changes.keys().filter(func(c: String) -> bool: return changes[c] != _objectifs[c]).map(
		func(c: String) -> String: return "%s : « %s »" % [c, changes[c]])])
	await _rouvrir()
	var neuve := _carte()
	# Celles d'une carte neuve ne viennent pas de la mort.
	var deja_la := _references_mortes()
	mortes = mortes.filter(func(r: String) -> bool: return not r in deja_la and not LIBERES_SANS_DANGER.has(r))
	_verifier(mortes.is_empty(), "personne ne garde un nœud que la mort a libéré %s" % [mortes])
	for quoi: String in neuve:
		var en_plus := _sans_permis(_moins(sur_place[quoi], neuve[quoi]))
		var en_moins := _sans_permis(_moins(neuve[quoi], sur_place[quoi]))
		_verifier(en_plus.is_empty() and en_moins.is_empty(), "%s, %s : pareil qu'une carte neuve (%d)%s%s" % [cas, quoi, neuve[quoi].size(),
			"" if en_plus.is_empty() else ", EN PLUS : %s" % [en_plus.slice(0, 14)], "" if en_moins.is_empty() else ", EN MOINS : %s" % [en_moins.slice(0, 14)]])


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


const NOIR_AU_PLUS_S := 10.0  # la limite, du coup mortel à l'image revenue


# Chaque mort écrit son attente. Le temps est celui de la machine qui joue l'essai, sans carte graphique
# sur le serveur : ce n'est pas celui d'un joueur, que son journal de partie dit (« [mort] »).
func _mourir(verifier_l_ecran := true) -> float:
	var deja := _lignes.size()
	_morts = 0
	var carte := current_scene
	var refaite: int = int(_joueur.histoire.depart.get("fois", 0))
	var manche: int = _auto.manche()
	var en_quete := _quete() != ""
	_joueur.personnage.pv_change.connect(_compter_les_morts)
	var s: float = await super(verifier_l_ecran)
	_joueur.personnage.pv_change.disconnect(_compter_les_morts)
	if carte == current_scene:
		_verifier(_morts == 1, "sa vie n'est annoncée à zéro qu'une fois (%d)" % _morts)
	var fois := int(_joueur.histoire.depart.get("fois", 0)) - refaite
	var payees := _combien(deja, "[combat] mort : ")
	var tombees := _combien(deja, "[combat] mort du joueur")
	var perdus := _combien(deja, " perdu : ")
	_verifier(payees == 1 and tombees == 1 and fois == int(en_quete) and _auto.manche() == manche and perdus <= 1,
		"payée une seule fois : %d au journal, %d mort du joueur, quête refaite %d fois de plus, manche %d puis %d, %d combat perdu" % [payees, tombees, fois, manche, _auto.manche(), perdus])
	var evenement := get_first_node_in_group("evenement_manche")
	_verifier(evenement == null or not evenement._joueur_mort, "les dragons le savent debout")
	_le_noir(deja)
	return s


func _combien(deja: int, quoi: String) -> int:
	return _lignes.slice(deja).filter(func(l: String) -> bool: return quoi in l).size()


var _morts := 0


func _compter_les_morts(pv: int, _pv_max: int) -> void:
	_morts += int(pv <= 0)


func _le_noir(deja: int) -> void:
	var dite := _lignes.slice(deja).filter(func(l: String) -> bool: return l.begins_with("[mort] du coup mortel"))
	_verifier(dite.size() == 1, "l'attente de cette mort est au journal (%d)" % dite.size())
	if dite.size() == 1:
		var duree := float(dite[0].get_slice(" : ", 1))
		_verifier(not "carte rechargée" in dite[0] and duree <= NOIR_AU_PLUS_S, "%s, sur cette machine" % dite[0])


# Le paquet des joueurs n'a pas les fiches d'essai, exprès : le panneau d'essai le dit à chaque ouverture.
func _finir() -> void:
	if OS.has_feature("template"):
		_erreurs.lues = _erreurs.lues.filter(func(l: String) -> bool: return not "fiches_essais" in l)
	super()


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


# --- Les références à ce qui n'est plus là ---------------------------------------------------

# Dans le jeu livré, se servir d'un nœud libéré ferme le jeu sans un mot. Tout ce que les scripts en marche
# gardent (variables, tableaux, dictionnaires, méta), et qui pointe sur un nœud libéré : « script : où ».
const LIBERES_SANS_DANGER := {
	"fondu_arbres.gd : _index{}[]": "chaque case est triée par is_instance_valid avant de servir",
	"fondu_arbres.gd : _boites{clé}": "on y cherche un paquet vivant, les autres clés ne sont jamais lues",
	"effet_niveau_joueur.gd : _effet": "is_instance_valid avant de le retirer",
	"sons_jeu.gd : _eau": "is_instance_valid avant d'en lire la distance",
	"navire/navire_fantome.gd : equipage": "lu avec le pont, ou après is_instance_valid ; refait à chaque venue",
	"navire/navire_fantome.gd : trappe": "cale.gd la demande après is_instance_valid ; refaite à chaque venue",
	"beaux_sorts/beaux_sorts.gd : _explosions[]": "triées par is_instance_valid au début de exploser(), seul endroit qui les lit",
	"beaux_sorts/beaux_sorts.gd : _lampes[]": "triées par is_instance_valid avant de servir",
	"boss_final/sorcier/corps_sorcier.gd : _lampe": "modèle dessiné une fois hors de vue (prechauffage_evenement.gd) : ses lampes sont retirées, et il ne joue pas",
	"boss_final/sorcier/corps_sorcier.gd : _eclair": "de même",
	"portail_crocs/portail_crocs.gd : _lumiere": "de même",
	"boss_final/ossature/combat_final.gd : barriere": "partie avec la dalle ; refaite par entrer(), lue seulement en combat",
	"boss_final/ossature/combat_final.gd : fantomes": "de même",
	"boss_final/ossature/combat_final.gd : punitions": "de même",
}


func _references_mortes() -> Array[String]:
	var debut := Time.get_ticks_msec()
	_deja_vus.clear()
	_par_variable.clear()
	_fin_de_recherche = debut + 30000
	var trouvees := {}
	var a_lire: Array[Node] = [root]
	while not a_lire.is_empty():
		var noeud: Node = a_lire.pop_back()
		a_lire.append_array(noeud.get_children(true))
		var script := noeud.get_script() as Script
		var qui := script.resource_path.trim_prefix("res://scripts/") if script != null else noeud.get_class()
		for meta: StringName in noeud.get_meta_list():
			_chercher(noeud.get_meta(meta), "%s : méta %s" % [qui, meta], trouvees, 0)
		if script == null or noeud == self:
			continue
		for propriete: Dictionary in noeud.get_property_list():
			if propriete["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				_chercher(noeud.get(propriete["name"]), "%s : %s" % [qui, propriete["name"]], trouvees, 0)
	var liste: Array[String] = []
	liste.assign(trouvees.keys())
	liste.sort()
	var lourdes := _par_variable.keys()
	lourdes.sort_custom(func(a: String, b: String) -> bool: return _par_variable[a] > _par_variable[b])
	print("        objets libérés cherchés en %d ms ; les plus lourdes : %s" % [Time.get_ticks_msec() - debut,
		lourdes.slice(0, 4).map(func(v: String) -> String: return "%s %d" % [v, _par_variable[v]])])
	_verifier(Time.get_ticks_msec() < _fin_de_recherche, "la recherche des objets libérés est allée au bout")
	return liste


# Au plus REGARDS valeurs par variable, et chaque objet une seule fois par recherche : ceux que cent ennemis
# partagent prenaient des heures (055154, 055631). Une variable coupée est nommée.
const REGARDS := 3000
const REGARDS_EN_TOUT := 30000  # la même variable, chez tous les nœuds qui portent ce script
var _regards := 0
var _variable := ""
var _par_variable := {}
var _fin_de_recherche := 0
var _deja_vus := {}


func _chercher(quoi: Variant, ou: String, trouvees: Dictionary, profondeur: int) -> void:
	if profondeur == 0:
		_regards = 0
		_variable = ou
	else:
		_regards += 1
	_par_variable[_variable] = _par_variable.get(_variable, 0) + 1
	if _par_variable[_variable] > REGARDS_EN_TOUT or Time.get_ticks_msec() > _fin_de_recherche:
		return
	if _regards >= REGARDS:
		if _regards == REGARDS:
			print("        trop grand, pas tout regardé : ", ou)
		return
	match typeof(quoi):
		TYPE_OBJECT:
			if not is_instance_valid(quoi):
				if str(quoi) == "<Freed Object>":  # sinon, une variable vide
					trouvees[ou] = true
			elif quoi is RefCounted and not quoi is Resource and quoi.get_script() != null and profondeur < 3 and not _deja_vus.has(quoi.get_instance_id()):
				_deja_vus[quoi.get_instance_id()] = true
				for propriete: Dictionary in quoi.get_property_list():
					if propriete["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
						_chercher(quoi.get(propriete["name"]), "%s.%s" % [ou, propriete["name"]], trouvees, profondeur + 1)
		TYPE_ARRAY:
			if profondeur < 3 and quoi.size() < 2000:
				for un: Variant in quoi:
					_chercher(un, ou + "[]", trouvees, profondeur + 1)
		TYPE_DICTIONARY:
			if profondeur < 3 and quoi.size() < 2000:
				# Par listes : parcourir un dictionnaire dont deux clés sont des nœuds libérés, passés par la même adresse,
				# tourne sans fin (Godot les prend l'une pour l'autre, et repart de la première).
				for cle: Variant in quoi.keys():
					_chercher(cle, ou + "{clé}", trouvees, profondeur + 1)
				for valeur: Variant in quoi.values():
					_chercher(valeur, ou + "{}", trouvees, profondeur + 1)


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
	var lui: Personnage = _joueur.personnage
	# La longue-vue : rendue à chaque ouverture de la carte, et _amener() l'a ôtée.
	p["héros"].append_array(["niveau %d" % lui.obtenir_niveau(), "vie %d sur %d" % [lui.obtenir_pv(), lui.obtenir_pv_max()], "mana %d sur %d" % [lui.obtenir_mana(), lui.obtenir_mana_max()],
		"porte %s" % lui.equipement.vers_dictionnaire(), "sorts %s" % JSON.stringify(lui.vers_dictionnaire().get("sorts")), "barre %s" % [_joueur.barre_objets], "or %d" % _joueur.inventaire.pieces,
		"sac %s" % JSON.stringify(_joueur.inventaire.cases().filter(func(c: Dictionary) -> bool: return c.get("cle") != "longue_vue")), "coffre %s" % JSON.stringify(_auto.coffre.cases()), "talents %s" % JSON.stringify(_joueur.talents.vers_dictionnaire())])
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


# Ceux que la carte pose elle-même, hors des postes et des boss.
func _tout_tuer() -> void:
	var eux := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.has_method("est_vivant") and e.est_vivant() and not e.has_meta("poste_bulle") and not e.is_in_group("boss") and e.is_visible_in_tree() and e.get("id_pnj") != null)
	print("        tués : ", eux.map(func(e: Node) -> String: return "%s (%s)" % [current_scene.get_path_to(e), e.get("id_pnj")]))
	for ennemi: Node in eux:
		if is_instance_valid(ennemi) and ennemi.est_vivant():
			Kill.achever(ennemi)
	await _secondes(3.0)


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
	if etals.etals.values().all(func(e: Node3D) -> bool: return e.est_pille()):
		_joueur.marchand.pilles.clear()  # tous brûlés par les tours d'avant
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


# La partie rouverte à chacune de ses étapes, puis une mort : ce que l'histoire fait en s'ouvrant ne doit
# jamais passer pour la carte. Le grand siège est une autre carte.
func _rouverte_a_chaque_etape(numeros: PackedStringArray) -> void:
	for numero: String in numeros:
		for etape: Dictionary in Recit.etapes_jouees(Recit.trouver(numero)):
			if str(etape.get("sur_la_carte", Recit.trouver(numero).get("sur_la_carte", "essai"))) == "essai":
				await _comparer_la_carte(numero, str(etape["id"]), "_rouvrir")


# Parti vers l'accueil pendant la mort, à plusieurs moments ; puis la partie rouverte.
func _partir_a_l_accueil() -> void:
	for moment: String in ["la chute", "le noir", "la remise en place", "l'image d'après", "la dernière image", "le retour de l'image"]:
		for ferme: bool in [false, true]:
			print("\n-- Parti %s pendant %s --" % ["en fermant la partie" if ferme else "à l'accueil", moment])
			await _amener("3", "tables")
			await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
			var id := _quete()
			var avant := _photo()
			var retour := _heros().get_node("RetourAuSpawn")
			_heros().get_node("CombatJoueur").intouchable = false
			_joueur.personnage.immortel = false
			_joueur.personnage.definir_pv(0)
			await _jusqu_a(_au_moment.bind(retour, moment), 30.0)
			if moment in ["l'image d'après", "la dernière image"]:
				for i in 1 if moment == "l'image d'après" else 4:
					await process_frame
			if ferme:
				_auto.conclure()
			change_scene_to_file(Cartes.ACCUEIL)
			_verifier(await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0), "à l'accueil")
			await _secondes(3.0)
			_verifier(get_first_node_in_group("ecran_mort") == null and not _auto.actif and _auto._a_relever.is_empty(), "rien ne reste de la mort à l'accueil")
			_auto.fermer_carte()
			_lignes.clear()
			await _ouvrir_la_carte()
			await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
			_au_chateau()
			_comparer(avant, "parti pendant %s" % moment)
			_verifier(_quete() == id and _etape() == str(Recit.etapes_jouees(Recit.quete(id))[0]["id"]), "la quête est à refaire du début (%s/%s)" % [_quete(), _etape()])


# La croix de la fenêtre pendant la mort : deux vrais lancements. « --fermer=la_remise_en_place », où le jeu
# doit se fermer seul, code 0 ; puis « --rouvrir », dans le même dossier de données.
func _fermer_pendant(moment: String) -> void:
	await _ouvrir_le_jeu()
	await _amener("3", "tables")
	await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
	_enrichir()
	_auto.ecrire_maintenant()
	FileAccess.open("user://avant_la_croix.json", FileAccess.WRITE).store_string(JSON.stringify(_photo()))
	var retour := _heros().get_node("RetourAuSpawn")
	_heros().get_node("CombatJoueur").intouchable = false
	_joueur.personnage.immortel = false
	_joueur.personnage.definir_pv(0)
	_verifier(await _jusqu_a(_au_moment.bind(retour, moment), 30.0), "fermé pendant %s, %d erreur(s) avant" % [moment, _erreurs.lues.size()])
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)  # la croix, telle que le moteur la dit
	root.close_requested.emit()
	await _secondes(30.0)
	quit(4)  # il ne s'est pas fermé


func _rouvrir_apres_la_croix() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_mort_au_chateau_manches.cfg"
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	var avant: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://avant_la_croix.json"))
	await _ouvrir_la_carte()
	_au_chateau()
	for cle: String in avant["sac"]:  # plus : la longue-vue et les pièces dues viennent en ouvrant la carte
		_verifier(_joueur.inventaire.compter(cle) >= int(avant["sac"][cle]), "gardé au sac : %s" % cle)
	for cle: String in ["niveau", "pieces", "coffre"]:
		_verifier(_rien(_differences(avant[cle], JSON.parse_string(JSON.stringify(_photo()[cle])))), "gardé : %s" % cle)
	_verifier(_quete() == "03_le_village_vide" and _etape() == str(Recit.etapes_jouees(Recit.quete("03_le_village_vide"))[0]["id"]), "la quête est à refaire du début (%s/%s)" % [_quete(), _etape()])
	await _finir_la_quete("03_le_village_vide")
	_finir()


func _au_moment(retour: Node, moment: String) -> bool:
	match moment:
		"la chute":
			return retour.en_cours()
		"le noir":
			return get_first_node_in_group("ecran_mort") != null
		"le retour de l'image":
			return retour._phase == retour.Phase.ECLAIRCIT
	return retour._en_travaux


# --- Entre le coup mortel et le réveil --------------------------------------------------------

# Meurt ; [param pendant] se passe une fois le héros à terre, avant le noir.
func _mourir_avec(pendant: Callable) -> void:
	var deja := _lignes.size()
	_heros().get_node("CombatJoueur").intouchable = false
	_joueur.personnage.immortel = false
	_joueur.personnage.definir_pv(0)
	await _secondes(0.3)
	_verifier(_heros().get_node("RetourAuSpawn").en_cours() and get_first_node_in_group("ecran_mort") == null, "il tombe, l'écran n'est pas encore noir")
	_photo_de_tout = _auto._a_relever.get("photo")
	pendant.call()
	var bouge := _differences(_photo_de_tout, _toute_la_partie())
	_verifier(bouge.size() >= 3, "pendant la chute, la partie a changé en %d endroits : %s" % [bouge.size(), bouge.map(func(d: String) -> String: return d.get_slice(" : ", 0))])
	await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") != null, 20.0)
	_verifier(await _jusqu_a(_est_debout, 300.0), "debout")
	_ecarts = _differences(_photo_de_tout, _toute_la_partie())
	_le_noir(deja)
	_a_l_abri()
	await _chemins_prets()
	await _secondes(1.0)


# Toute la partie, comme elle s'écrirait ([param photo] : au coup mortel). Ce qui bouge de soi-même n'y est pas.
const BOUGE := ["/partie/position", "/partie/lieux/horloge_du_monde/", "/partie/joueur/personnage/points_de_vie", "/partie/joueur/personnage/mana",
	"/partie/joueur/combat", "/partie/joueur/attentes", "/partie/joueur/histoire", "/partie/coffres", "/compte/temps"]
var _photo_de_tout: Variant
var _ecarts: Array[String] = []


func _toute_la_partie() -> Variant:
	return JSON.parse_string(JSON.stringify(_auto._tout_a_ecrire(Vector3.ZERO, _joueur)))


# Vide, ou pas écrit : pareil.
func _rien(quoi: Variant) -> bool:
	return quoi == null or (quoi is Dictionary or quoi is Array) and quoi.is_empty()


func _differences(a: Variant, b: Variant, ou := "") -> Array[String]:
	var trouvees: Array[String] = []
	if BOUGE.any(func(c: String) -> bool: return ou.begins_with(c)) or _rien(a) and _rien(b):
		return trouvees
	if a is Dictionary and b is Dictionary:
		for cle: String in a:
			trouvees.append_array(_differences(a[cle], b.get(cle), ou + "/" + cle))
		for cle: String in b:
			if not a.has(cle):
				trouvees.append_array(_differences(null, b[cle], ou + "/" + cle))
	elif JSON.stringify(a) != JSON.stringify(b):
		trouvees.append("%s : %s, puis %s" % [ou, JSON.stringify(a).left(120), JSON.stringify(b).left(120)])
	return trouvees


func _est_debout() -> bool:
	return current_scene != null and current_scene.is_node_ready() and get_first_node_in_group("ecran_mort") == null and _heros() != null \
		and not _heros().get_node("RetourAuSpawn").en_cours() and _joueur.personnage.est_vivant()


# Le coup mortel fige tout : ce que la quête, un ennemi ou un coffre donne pendant la chute ne compte pas,
# et la quête refaite ne le donne qu'une fois.
func _pendant_la_chute() -> void:
	print("\n-- Ce qui arrive entre le coup mortel et le noir --")
	await _amener("3", "retour")
	var id := _quete()
	PiecesDesQuetes._donnees(_joueur).erase(id + "#0")  # les cas d'avant ont pu finir cette quête
	PiecesDesQuetes.rattraper(_joueur, _d())
	var avant := _photo()
	await _finir_la_quete(id)
	await _secondes(1.0)
	var donne := _gagne(avant, _photo())
	_verifier(not donne.is_empty(), "sans mourir, la quête donne %s" % donne)
	await _amener("3", "retour")
	PiecesDesQuetes._donnees(_joueur).erase(id + "#0")  # donnée juste avant : ce héros ne l'a pas encore
	PiecesDesQuetes.rattraper(_joueur, _d())  # celles des quêtes d'avant, que la commande d'essai n'a pas données
	avant = _photo()
	var eux := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.has_method("est_vivant") and e.est_vivant() and not e.is_in_group("boss"))
	await _mourir_avec(_tout_arrive.bind(id, avant, eux))
	_verifier(_ecarts.is_empty(), "toute la partie est celle du coup mortel, la quête à refaire %s" % [_ecarts.slice(0, 20)])
	var apres := _photo()
	var ecarts: Array[String] = []
	for cle: String in avant:
		if str(apres[cle]) != str(avant[cle]):
			ecarts.append("%s : %s au lieu de %s" % [cle, str(apres[cle]).left(160), str(avant[cle]).left(160)])
	_verifier(ecarts.is_empty(), "tout est comme au coup mortel %s" % [ecarts])
	_verifier(_quete() == id and _etape() == str(Recit.etapes_jouees(Recit.quete(id))[0]["id"]), "la quête est à refaire du début (%s/%s)" % [_quete(), _etape()])
	_verifier(_histoire()._file_phrases.all(func(f: Array) -> bool: return not "de la chute" in f[1]), "la phrase de la chute ne se dit pas")
	await _finir_la_quete(id)
	await _secondes(1.0)
	_verifier(str(_gagne(avant, _photo())) == str(donne), "refaite, elle donne une seule fois : %s" % _gagne(avant, _photo()))


func _tout_arrive(id: String, avant: Dictionary, eux: Array) -> void:
	_d().finir_etape()
	_verifier(_quete() != id, "la dernière étape finit pendant la chute : quête « %s »" % _quete())
	if not eux.is_empty() and is_instance_valid(eux[0]):
		Kill.achever(eux[0])
	_joueur.inventaire.ajouter("pain")
	_joueur.inventaire.gagner_pieces(50)
	_auto.coffre.ajouter("pain")
	_d().dire("Une phrase de la chute.")
	_verifier(str(_photo()) != str(avant), "le sac, l'or, le coffre et le niveau ont bougé")


# Ce que le sac, le coffre et la bourse ont de plus.
func _gagne(avant: Dictionary, apres: Dictionary) -> Dictionary:
	var plus := {}
	for ou: String in ["sac", "coffre"]:
		for cle: String in apres[ou]:
			if int(apres[ou][cle]) != int(avant[ou].get(cle, 0)):
				plus[cle] = int(plus.get(cle, 0)) + int(apres[ou][cle]) - int(avant[ou].get(cle, 0))
	if apres["pieces"] != avant["pieces"]:
		plus["pieces"] = apres["pieces"] - avant["pieces"]
	return plus


# Un dossier de postes qui sait tout faire, sauf se remettre en place : une erreur de script au milieu.
class PosteCasse extends Node:
	var _postes := []

	func obtenir_postes() -> Array:
		return []

	func deplacer(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
		pass


# Un ordinateur lent : des images très longues pendant la remise en place. Ce n'est pas un silence.
func _de_longues_images(combien: int, ms: int) -> void:
	while _heros() == null or not _heros().get_node("RetourAuSpawn")._en_travaux:
		await process_frame
	for i in combien:
		OS.delay_msec(ms)
		await process_frame
	print("        %d image(s) de %d ms, pendant la remise en place" % [combien, ms])


# La photo de la partie ne se relit pas.
func _photo_illisible() -> void:
	while _heros() == null or not _heros().get_node("RetourAuSpawn")._en_travaux:
		await process_frame
	_auto._a_relever["photo"] = {"version": 0.0}


func _la_panne_s_en_va(ligne: String, casse: Node) -> void:
	if "remise en place ratée" in ligne and is_instance_valid(casse):
		casse.remove_from_group("postes_ennemis")


# La remise en place casse, ou ne répond plus : elle se refait d'une traite, sans recharger la carte, qui prend à elle
# seule plus de dix secondes chez un joueur. Le deuxième mot : ce que le secours doit faire. "" : il ne sert pas.
# « --pannes=0,2 » : celles de ces rangs seulement.
const PANNES := {"une erreur": "tout", "une erreur qui reste": "les postes", "aucune réponse": "tout", "la photo illisible": "tout",
	"une image de 4 secondes": "", "cinq images de 600 ms": ""}


func _une_panne() -> void:
	var sur_place: Object = SurPlace
	var rangs := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pannes="):
			rangs = argument.trim_prefix("--pannes=").split(",", false)
	for comment: String in PANNES:
		if not rangs.is_empty() and not str(PANNES.keys().find(comment)) in rangs:
			continue
		print("\n-- La remise en place casse : %s --" % comment)
		await _amener("3", "tables")
		await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
		var id := _quete()
		var avant := _photo()
		var carte := current_scene
		var casse := PosteCasse.new()
		root.add_child(casse)
		match comment:
			"une erreur", "une erreur qui reste":
				casse.add_to_group("postes_ennemis")
			"aucune réponse":
				sur_place.set("muette", true)
			"la photo illisible":
				_photo_illisible()
			"une image de 4 secondes":
				_de_longues_images(1, 4000)
			"cinq images de 600 ms":
				_de_longues_images(5, 600)
		_lignes.clear()
		var debug := root.get_node("Debug")
		var ecoute := _la_panne_s_en_va.bind(casse)
		if comment == "une erreur":
			debug.ligne_notee.connect(ecoute)
		Engine.print_error_messages = not comment.begins_with("une erreur")  # provoquée : elle n'est pas à compter
		await _mourir()
		Engine.print_error_messages = true
		if comment == "une erreur":
			debug.ligne_notee.disconnect(ecoute)
		sur_place.set("muette", false)
		casse.free()
		_verifier(carte == current_scene, "la carte est restée")
		# Le programme livré n'arrête pas une fonction en faute : il saute la ligne et continue, sans secours.
		var attendu: String = "" if comment.begins_with("une erreur") and OS.has_feature("template") and not OS.is_debug_build() else PANNES[comment]
		_verifier((_combien(0, "[mort] remise en place ratée") == 1) == (attendu != ""), "le secours %s : %s" % ["sert" if attendu != "" else "ne sert pas", _ligne("remise en place ratée")])
		if attendu != "":
			_verifier(_ligne("[mort] secours fini").ends_with("tout est en place" if attendu == "tout" else "ouverture de la carte : " + attendu), "il le dit : %s" % _ligne("[mort] secours fini"))
		_au_chateau()
		_comparer(avant, "après la panne")
		_premiere_etape(id)
		if attendu == "tout":
			await _pareille_qu_une_neuve("secours, " + comment)
		await _finir_la_quete(id)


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


# Des tours des morts qui posent le plus de choses, sur la même carte : ce qui ne se crée qu'une fois l'est
# au premier, et les derniers ne laissent rien de plus. « --tours=7 » ; « --sans-mourir » : les mêmes
# scènes sans la mort, pour savoir à qui est ce qui monte.
func _des_morts_variees() -> void:
	var tours := 3
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--tours="):
			tours = int(argument.trim_prefix("--tours="))
	var mourir := not "--sans-mourir" in OS.get_cmdline_user_args()
	print("\n-- %d tours de six %s, sans jamais recharger --" % [tours, "morts variées" if mourir else "scènes, sans mourir"])
	await _amener("5", "cale")
	await _jusqu_a(func() -> bool: return current_scene.has_meta(SurPlace.D_ORIGINE), 60.0)
	var carte := current_scene
	var noeuds: Array[int] = []
	var memoire: Array[int] = []
	var orphelins: Array[int] = []
	for tour in tours:
		for mort: Array in [["5", "cale", "_a_bord"], ["2", "vague", "_la_vague"], ["10", "dernieres", "_un_etal_brule"],
				["12", "nuit", "_la_nuit_vient"], ["14", "vorndrak", "_vorndrak_par_terre"], ["14", "livre", "_au_livre"]]:
			await _amener(mort[0], mort[1])
			await call(mort[2])
			if mourir:
				await _mourir(false)
			await _secondes(4.0)
		print("        tour %d : %d objets, %d ressources, %d nœuds, %d Mo" % [tour + 1, Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
		noeuds.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		orphelins.append(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
		memoire.append(int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	_verifier(carte == current_scene, "la même carte du début à la fin")
	_verifier(noeuds[-1] <= noeuds[0] * 1.01 + 20, "les nœuds ne montent pas : %s" % [noeuds])
	_verifier(orphelins[-1] <= orphelins[0] + 20, "ni ceux qui n'ont plus de place : %s" % [orphelins])
	# Mesuré le 01/01/2027 sur sept tours : 11 à 12 Mo par tour de six morts, et 10 pour les mêmes scènes sans
	# mourir. Ce qui monte vient des scènes, pas de la mort. Le premier tour remplit ce qui ne se charge qu'une fois.
	_verifier(memoire[-1] - memoire[1] <= 20 * (tours - 2), "la mémoire ne monte pas plus qu'en jouant les mêmes scènes : %s Mo" % [memoire])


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
