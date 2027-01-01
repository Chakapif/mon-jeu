extends "res://scripts/test_mort_au_chateau.gd"
## =============================================================================
## test_mort_au_siege.gd — Mourir au grand siège : relevé dans la gorge, la nuit seule recommence
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_au_siege.gd [-- --cas=nuits,fin,quitter,panne,suite]
## Quête 11, étape « nuit ». Le héros meurt à chaque grand moment de la nuit ; la gorge, photographiée quelques
## secondes après son réveil, doit être celle d'une nuit neuve : ennemis, échelles, bélier, mur, herse, feux, défenseurs,
## ciel, sons, habitants, mémoire de l'histoire. Puis : la nuit gagnée ne se rejoue pas, le jeu quitté en plein assaut
## ou pendant le noir, une remise en place ratée, et des morts de suite sans rien qui s'accumule.
## Du coup mortel au réveil : rouge au-delà de NOIR_MAX_S, à l'horloge.

const SurPlace := preload("res://scripts/histoire/relever_sur_place.gd")
const AuSiege := preload("res://scripts/grand_siege/relever_au_siege.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const NUIT := "11_la_nuit_du_grand_siege/nuit"
const NOIR_MAX_S := 10.0
const A_L_HEURE := 4.0    # de la nuit, en secondes : quand on photographie
const AVANT_LEUR_CHUTE := ["attente", "echelles"]  # les autres moments : après la chute de Roland et de Gaspard
const DE_SUITE := 14      # deux fois chaque moment
## Ce qui peut différer d'une nuit neuve, et pourquoi.
const PERMIS := {
	"Navigation": "la carte des chemins d'un gros ennemi, calculée à sa première venue ; elle reste, et sert aux suivants",
	"Etourdissement": "créé au premier coup qui étourdit, il reste sur le héros et n'agit plus",
	"SigneEtourdi": "avec lui",
	"Bousculade": "créée à la première bousculade, elle reste et ne fait rien",
}


func _lancer() -> void:
	await _ouvrir_le_jeu()
	var voulus := PackedStringArray(["nuits", "fin", "quitter", "panne", "suite"])
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--cas="):
			voulus = argument.trim_prefix("--cas=").split(",", false)
	if "nuits" in voulus:
		await _chaque_moment()
	if "fin" in voulus:
		await _la_nuit_gagnee()
	if "quitter" in voulus:
		await _quitter_en_plein_assaut()
	if "panne" in voulus:
		await _une_remise_ratee()
	if "suite" in voulus:
		await _morts_de_suite()
	if OS.has_feature("template"):  # ces fiches ne partent pas dans le programme livré
		_erreurs.lues = _erreurs.lues.filter(func(l: String) -> bool: return not "fiches_essais" in l)
	_finir()


func _nuit() -> Node3D:
	return AuSiege.nuit_de(self)


# La quête 11 amenée à sa nuit : le jeu l'emmène de lui-même dans la gorge.
func _dans_la_gorge() -> void:
	if not _auto.en_visite():
		await _amener("11", "nuit")
	var la := await _jusqu_a(func() -> bool: return _auto.en_visite() and _nuit() != null and current_scene.is_node_ready() \
		and current_scene.has_meta(SurPlace.D_ORIGINE), 120.0)
	_verifier(la and _d().cle_de_l_etape() == NUIT, "dans la gorge, à l'étape de la nuit (%s)" % _d().cle_de_l_etape())
	_a_l_abri()


func _jusqu_a_l_heure(s: float) -> void:
	await _jusqu_a(func() -> bool: return _nuit() != null and _nuit().heure >= s, 30.0)


# Un moment de la vraie nuit, par les mêmes gestes que « /nuit », sans qu'elle devienne un essai.
func _amener_la_nuit(nom: String) -> void:
	var nuit := _nuit()
	nuit._repartir(nom, nuit.reglages["moments"][nom])
	nuit._pour_essayer = false
	nuit._dire_si_c_est_un_essai()
	_a_l_abri()
	await _secondes(12.0)


func _mourir_au_siege(quand: String) -> void:
	var carte := current_scene
	var defenseurs: int = _nuit().defenseurs.size()
	var avant := _photo()
	var sa_carte := _ce_qui_l_attend()
	_lignes.clear()
	var debut := Time.get_ticks_msec()
	_joueur.personnage.immortel = false
	_heros().get_node("CombatJoueur").intouchable = false
	_joueur.personnage.definir_pv(0)
	_verifier(await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") != null, 20.0), "%s : l'écran noir vient" % quand)
	var texte: Label = get_first_node_in_group("ecran_mort").get_node("Voile/Texte")
	_verifier(texte.text == "Tu es mort." and texte.get_node("Suite").text == "La nuit recommence." and not texte.has_node("Monde"),
		"il dit : « %s %s »" % [texte.text, texte.get_node("Suite").text])
	_verifier(_lire()["partie"]["joueur"]["histoire"]["faits"].keys().all(func(f: String) -> bool: return not f in Refaire.FAITS_DE_LA_NUIT)
		and not _lire()["partie"].has("quitter_tue"), "la partie est déjà écrite, la nuit oubliée, rien de plus à payer")
	var debout := await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") == null and _joueur.personnage.est_vivant() \
		and not _heros().get_node("RetourAuSpawn").en_cours(), AU_PLUS_S)
	var s := (Time.get_ticks_msec() - debut) / 1000.0
	_a_l_abri()
	_verifier(debout and s <= NOIR_MAX_S, "%s : debout %.1f s après le coup mortel (%.0f s au plus)" % [quand, s, NOIR_MAX_S])
	var ecrit := _lignes.filter(func(l: String) -> bool: return "relevé dans la gorge" in l)
	_verifier(ecrit.size() == 1 and "la nuit recommence" in ecrit[0], "au journal : %s" % [ecrit])
	_verifier(is_instance_valid(carte) and carte == current_scene and _auto.en_visite(), "la carte n'a pas été rechargée")
	var nuit := _nuit()
	var ou: Array = nuit.reglages["depart"]
	_verifier(_heros().global_position.distance_to(Vector3(ou[0], ou[1], ou[2])) < 1.5, "à l'entrée du rempart, en %s" % _heros().global_position.snappedf(0.1))
	_verifier(nuit.attente() and nuit.heure < 8.0 and nuit.vraie_mort(), "au début de la nuit (%.1f s), et elle compte" % nuit.heure)
	_verifier(nuit.defenseurs.size() == defenseurs and nuit.defenseurs.all(func(d: Node3D) -> bool: return d.debout()), "les %d soldats sont là, debout" % defenseurs)
	_verifier(_d().cle_de_l_etape() == NUIT, "la quête en est toujours à la nuit (%s)" % _d().cle_de_l_etape())
	var p: Personnage = _joueur.personnage
	_verifier(p.obtenir_pv() == p.obtenir_pv_max() and p.obtenir_mana() == p.obtenir_mana_max() and not _auto.quitter_tue, "vie et mana pleines, rien à payer")
	_comparer(avant, quand)
	_verifier(sa_carte.length() > 300 and _ce_qui_l_attend() == sa_carte, "%s : ce qui l'attend sur la grande carte n'a pas bougé (%d caractères)%s" % [quand, sa_carte.length(),
		"" if _ce_qui_l_attend() == sa_carte else " ; avant %s ; après %s" % [sa_carte, _ce_qui_l_attend()]])


# Là-bas, chaque mort rend les événements calmes un moment (horloge_du_monde.gd, calmer()) : l'horloge ne se compare pas.
func _ce_qui_l_attend() -> String:
	var visite: Dictionary = _auto.visite.duplicate(true)
	visite["garde"]["lieux"].erase(Horloge.SYSTEME)
	return JSON.stringify(visite, "", true)


# --- Chaque moment, comparé à une nuit neuve -------------------------------------------------

func _chaque_moment() -> void:
	await _dans_la_gorge()
	await _jusqu_a_l_heure(A_L_HEURE)
	await _sans_eclair()
	var neuve := _gorge()
	var deja_mortes := _references_mortes()
	print("        neuve, références à ce qui n'est plus là : %s" % [deja_mortes])
	for cle: String in neuve:
		print("        neuve, %s : %d" % [cle, neuve[cle].size()])
	print("        neuve, ce qui joue : %s" % [neuve["sons"]])
	_verifier(not neuve["sons"].is_empty(), "une nuit neuve a des sons à comparer")
	for nom: String in _nuit().reglages["moments"]:
		print("\n-- Mort pendant la nuit : %s --" % nom)
		await _amener_la_nuit(nom)
		var tombes := not nom in AVANT_LEUR_CHUTE
		if tombes:
			_ce_que_l_histoire_y_met()
		_enrichir()
		await _secondes(1.0)
		_verifier(_le_script()._roland_fait == tombes and _le_script()._gaspard_fait == tombes, "%s : Roland et Gaspard %s" % [nom, "sont tombés" if tombes else "sont encore là"])
		print("        %s, ce qui joue avant la mort : %s" % [nom, _ce_qui_joue()])
		await _mourir_au_siege(nom)
		var debout_ms := Time.get_ticks_msec()
		_roland_et_gaspard(nom)
		await _jusqu_a_l_heure(A_L_HEURE)
		await _sans_eclair()
		print("        %s, références à ce qui n'est plus là, en plus : %s" % [nom, _moins(_references_mortes(), deja_mortes)])
		var vieux := _sons_d_avant((Time.get_ticks_msec() - debout_ms) / 1000.0 + 0.6)  # 0,6 : le pas du relevé des sons
		_verifier(vieux.is_empty(), "%s : aucun bruit d'avant la mort ne continue %s" % [nom, vieux])
		var refaite := _gorge()
		for quoi: String in neuve:
			var plus := _sans_permis(_moins(refaite[quoi], neuve[quoi]))
			var moins := _sans_permis(_moins(neuve[quoi], refaite[quoi]))
			_verifier(plus.is_empty() and moins.is_empty(), "%s, %s : comme une nuit neuve (%d)%s%s" % [nom, quoi, neuve[quoi].size(),
				"" if plus.is_empty() else ", EN PLUS : %s" % [plus.slice(0, 12)], "" if moins.is_empty() else ", EN MOINS : %s" % [moins.slice(0, 12)]])


# Gaspard sort, Roland prend le coup : le script de l'étape le fait lui-même, tout de suite.
func _ce_que_l_histoire_y_met() -> void:
	var script := _le_script()
	if script == null:
		_verifier(false, "le script de la nuit est là")
		return
	script._gaspard_dans = 0.01
	script._roland_prend_le_coup("pour l'essai")


# Ce que l'histoire sait de la nuit perdue est oublié : ils sont là, et tomberont de nouveau (joué au moment d'après).
func _roland_et_gaspard(quand: String) -> void:
	var script := _le_script()
	_verifier(script != null and not script._roland_fait and not script._gaspard_fait and script._gaspard_dans < 0.0 and script._gaspard_tombe_dans < 0.0
		and script._releves == 0 and not script._mercenaires_partis, "%s : pour l'histoire, Roland et Gaspard ne sont pas tombés, personne n'a été relevé" % quand)
	var faits: Dictionary = _joueur.histoire.faits
	_verifier(Refaire.FAITS_DE_LA_NUIT.all(func(f: String) -> bool: return not faits.has(f)), "%s : rien d'eux dans la mémoire de la partie" % quand)


func _le_script() -> Node:
	for noeud: Variant in _histoire()._scripts.values():
		if is_instance_valid(noeud) and noeud.get("nuit") != null:
			return noeud
	return null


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
	return liste.filter(func(un: Variant) -> bool: return not PERMIS.keys().any(func(p: String) -> bool: return p in str(un)))


func _nom(noeud: Node) -> String:
	var script := noeud.get_script() as Script
	return "%s (%s)" % [RegEx.create_from_string("@?([A-Za-zÀ-ÿ_]+).*").sub(str(noeud.name), "$1"),
		script.resource_path.get_file() if script != null else noeud.get_class()]


func _gorge() -> Dictionary:
	var carte := current_scene
	var nuit := _nuit()
	var p := {"posé sur la carte": [], "la nuit": [], "forteresse": [], "habitants": [], "groupes": [], "ciel": [], "sol": [], "histoire": [],
		"héros": [], "interface": [], "sons": [], "règles": []}
	for enfant: Node in carte.get_children():
		p["posé sur la carte"].append(_nom(enfant))
	for noeud: Node in nuit.find_children("*", "", true, false):
		if nuit.forteresse.is_ancestor_of(noeud):
			if noeud is Node3D:
				p["forteresse"].append("%s %s %s" % [_nom(noeud), noeud.visible, noeud.transform.origin.snappedf(0.1)])
			if noeud is CollisionShape3D:
				p["forteresse"].append("forme %s coupée %s" % [_nom(noeud), noeud.disabled])
		elif not noeud.is_queued_for_deletion():
			p["la nuit"].append("%s%s" % [_nom(noeud), " caché" if noeud is Node3D and not noeud.visible else ""])
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		p["habitants"].append("%s %s" % [pnj.get("id_pnj"), pnj.visible])
	for groupe: String in ["ennemis", "projectiles_ennemis", "projectiles_joueur", "boss", "essai_en_cours", "mort_gratuite", "but_histoire", "ecran_mort", "combats_de_quete"]:
		p["groupes"].append("%s : %d" % [groupe, get_nodes_in_group(groupe).size()])
	var monde: Environment = (carte.get_node("WorldEnvironment") as WorldEnvironment).environment
	var soleil: DirectionalLight3D = carte.get_node("Sun")
	p["ciel"] = ["lune %.2f %s" % [soleil.light_energy, soleil.light_color], "ambiance %.2f %s" % [monde.ambient_light_energy, monde.ambient_light_color],
		"brume %.4f %s" % [monde.fog_density, monde.fog_light_color], "exposition %.2f" % monde.tonemap_exposure]
	# Jamais changé : la valeur de départ du sol (sol.gdshader).
	for cle: String in ["mine", "reflet"]:
		var vu: Variant = nuit.sol.get_shader_parameter(cle)
		p["sol"].append("%s %s" % [cle, vu if vu != null else {"mine": 0.0, "reflet": Color(0.34, 0.42, 0.52)}[cle]])
	p["sol"].append("front %.0f, allée %.1f, colonnes %s" % [nuit.armee.front, nuit.armee._allee, nuit.armee._colonnes.snappedf(0.1)])
	p["histoire"] = [_d().cle_de_l_etape(), str(_joueur.histoire.compteurs)] + _joueur.histoire.faits.keys()
	p["héros"] = ["vitesse %.1f" % _heros().vitesse, "collision %d" % _heros().collision_mask, "visible %s" % _heros().visible] + _heros().get_children().map(_nom)
	p["interface"] = [nuit._voile.visible, nuit.etat_porte.visible, nuit.horloge.visible, nuit.effort.occupe(), carte.get_node("Hud").visible]
	p["sons"] = _ce_qui_joue()
	p["règles"] = ["acte %d" % nuit.acte, "postes pris %d" % nuit.postes_pris(), "porte tombée %s, %d coups" % [nuit.porte.est_tombee(), nuit.porte.coups],
		"bélier %s" % nuit.belier.la(), "mur tombé %s" % nuit.suite.mur_tombe, "préparé %s" % [nuit.preparatifs.faits], "poterne %s" % nuit.poterne.ouverte,
		"brute %s" % nuit.brute_abattue, "coffre %s" % (nuit.coffre != null), "salle %d / %d" % [nuit.suite.cible_salle.pv, nuit.suite.cible_salle.pv_max],
		"chute à %.0f s, aube à %.0f s" % [nuit.suite.chute_s(), nuit.suite.aube_s()], "quitter tue %s" % _auto.quitter_tue]
	return p


# Ce que les scripts en marche gardent et qui n'existe plus : s'en servir ferme le jeu livré sans un mot. « script : où ».
# Repris de test_mort_sur_place.gd.
func _references_mortes() -> Array:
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
	var liste := trouvees.keys()
	liste.sort()
	return liste


func _chercher(quoi: Variant, ou: String, trouvees: Dictionary, profondeur: int) -> void:
	match typeof(quoi):
		TYPE_OBJECT:
			if not is_instance_valid(quoi):
				if str(quoi) == "<Freed Object>":
					trouvees[ou] = true
			elif quoi is RefCounted and not quoi is Resource and quoi.get_script() != null and profondeur < 3:
				for propriete: Dictionary in quoi.get_property_list():
					if propriete["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
						_chercher(quoi.get(propriete["name"]), "%s.%s" % [ou, propriete["name"]], trouvees, profondeur + 1)
		TYPE_ARRAY:
			if profondeur < 3 and quoi.size() < 2000:
				for un: Variant in quoi:
					_chercher(un, ou + "[]", trouvees, profondeur + 1)
		TYPE_DICTIONARY:
			if profondeur < 3 and quoi.size() < 2000:
				for cle: Variant in quoi:
					_chercher(cle, ou + "{clé}", trouvees, profondeur + 1)
					_chercher(quoi[cle], ou + "{}", trouvees, profondeur + 1)


# Un éclair change la lune une demi-seconde : la photo attend qu'il soit passé.
func _sans_eclair() -> void:
	await _jusqu_a(func() -> bool: return _nuit().ciel._eclat <= 0.0, 10.0)


# Ce qu'on entend sans fin : musique, pluie, feux, bruits qui reviennent. Par leur nom : le morceau, lui, est tiré au sort.
func _ce_qui_joue() -> Array:
	var sons := root.get_node("Sons")
	var liste: Array = sons.revenants().map(func(r: Array) -> String: return "revient : %s" % r[0])
	for boucle: String in sons._cibles:
		if sons._cibles[boucle] > 0.0:
			liste.append("boucle : %s, vers %.1f" % [boucle, sons._cibles[boucle]])
	for d: Dictionary in _lecteurs().lister():
		if d["boucle"] and not d["noeud"] in sons._boucles.values():
			liste.append("sans fin : %s (%s)" % [d["nom"], d["fichier"]])
	return liste


# Les bruits brefs commencés il y a plus de [param s] secondes : ceux d'avant la mort.
func _sons_d_avant(s: float) -> Array:
	var boucles: Array = root.get_node("Sons")._boucles.values()
	return _lecteurs().lister().filter(func(d: Dictionary) -> bool: return d["depuis_s"] > s and not d["boucle"] and not d["noeud"] in boucles) \
		.map(func(d: Dictionary) -> String: return "%s (%s), depuis %.1f s" % [d["nom"], d["fichier"], d["depuis_s"]])


func _lecteurs() -> Node:
	for enfant: Node in root.get_node("Sons").get_children():
		if enfant.has_method("lister") and enfant.has_method("tout_remettre"):
			return enfant
	return null


# --- La nuit gagnée ---------------------------------------------------------------------------

func _la_nuit_gagnee() -> void:
	print("\n-- Mort après l'aube : rien ne se rejoue, rien ne se donne deux fois --")
	await _dans_la_gorge()
	var nuit := _nuit()
	nuit._passer(nuit.Acte.REPLI)
	nuit._voir_l_aube()
	_verifier(await _jusqu_a(func() -> bool: return nuit.coffre != null, 40.0) and _etape() == "coffre", "l'aube, et le coffre (%s)" % _etape())
	nuit.coffre.fenetre.pris.emit({}, nuit.coffre.objets[0])
	await _secondes(2.0)
	var etape := _etape()
	var gains: Array = _joueur.gains_fixes.duplicate()
	_lignes.clear()
	_joueur.personnage.immortel = false
	_heros().get_node("CombatJoueur").intouchable = false
	_joueur.personnage.definir_pv(0)
	await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") != null, 20.0)
	_verifier(get_first_node_in_group("ecran_mort").get_node("Voile/Texte/Suite").text == RetourAuSpawn.regles()["aube"], "l'écran ne dit pas que la nuit recommence")
	_verifier(await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") == null and _joueur.personnage.est_vivant(), 60.0), "debout")
	_a_l_abri()
	_verifier(nuit == _nuit() and nuit.acte == nuit.Acte.AUBE and _etape() == etape, "toujours l'aube, à la même étape (%s)" % _etape())
	_verifier(nuit.coffre._vide and _joueur.gains_fixes == gains, "le coffre reste vide, les gains sont les mêmes")
	var neuf: Node = (load("res://scripts/grand_siege/coffre_de_l_aube.gd") as GDScript).new()
	nuit.add_child(neuf)
	neuf.remplir(3, {}, nuit.hasard)
	_verifier(not GainsFixes.actif() or neuf._vide, "et une autre aube n'en redonnerait pas")
	neuf.free()
	var niveau: int = _joueur.personnage.obtenir_niveau()
	await _finir_la_quete("11_la_nuit_du_grand_siege")
	_verifier(_joueur.personnage.obtenir_niveau() >= niveau, "la quête se finit")
	_auto.visite = {}
	await _ouvrir_la_carte()


# --- Quitter ------------------------------------------------------------------------------------

func _quitter_en_plein_assaut() -> void:
	for pendant_le_noir: bool in [false, true]:
		print("\n-- Le jeu quitté %s --" % ("pendant l'écran noir" if pendant_le_noir else "en plein assaut"))
		await _dans_la_gorge()
		await _amener_la_nuit("echelles")
		_ce_que_l_histoire_y_met()
		await _secondes(1.0)
		if pendant_le_noir:
			_joueur.personnage.immortel = false
			_heros().get_node("CombatJoueur").intouchable = false
			_joueur.personnage.definir_pv(0)
			await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") != null, 20.0)
		else:
			_verifier(await _jusqu_a(func() -> bool: return _auto.quitter_tue, 5.0), "quitter compte comme une mort")
		_auto.conclure()
		change_scene_to_file(Cartes.ACCUEIL)
		await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0)
		_auto.fermer_carte()
		await _ouvrir_la_carte()
		_verifier(_d().cle_de_l_etape() == NUIT and Refaire.FAITS_DE_LA_NUIT.all(func(f: String) -> bool: return not _joueur.histoire.sait(f)),
			"rouvert : la nuit est à refaire, entière (%s)" % _d().cle_de_l_etape())
		await _dans_la_gorge()
		_verifier(_nuit().attente() and _nuit().vivants().is_empty(), "et il se retrouve au début de la nuit, sans rien demander (%.0f s)" % _nuit().heure)


# --- Une panne --------------------------------------------------------------------------------------

func _une_remise_ratee() -> void:
	for comment: String in ["une erreur", "aucune réponse"]:
		if comment == "une erreur" and OS.has_feature("template") and not OS.is_debug_build():
			print("        dans le programme livré, l'erreur provoquée (une donnée effacée) ferme le jeu : pas jouée")
			continue
		print("\n-- La remise en place rate : %s. La carte se recharge --" % comment)
		await _dans_la_gorge()
		await _amener_la_nuit("echelles")
		_ce_que_l_histoire_y_met()
		var avant := _photo()
		_lignes.clear()
		_joueur.personnage.immortel = false
		_heros().get_node("CombatJoueur").intouchable = false
		_joueur.personnage.definir_pv(0)
		await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") != null, 20.0)
		if comment == "une erreur":
			_nuit().reglages.erase("depart")  # recommencer() ne sait plus où le poser
		else:
			(SurPlace as Object).set("muette", true)
		var debut := Time.get_ticks_msec()
		_verifier(await _jusqu_a(func() -> bool: return current_scene != null and current_scene.is_node_ready() and get_first_node_in_group("ecran_mort") == null \
			and _heros() != null and _joueur.personnage.est_vivant(), AU_PLUS_S), "pas d'écran noir sans fin : il est debout, %.1f s plus tard" % ((Time.get_ticks_msec() - debut) / 1000.0))
		(SurPlace as Object).set("muette", false)
		_a_l_abri()
		_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[mort] ") and "la carte se recharge" in l), "c'est au journal : %s" % [
			_lignes.filter(func(l: String) -> bool: return l.begins_with("[mort] "))])
		_verifier(_d().cle_de_l_etape() == NUIT, "la nuit est toujours à faire (%s)" % _d().cle_de_l_etape())
		_comparer(avant, "après la panne")
		_erreurs.lues = _erreurs.lues.filter(func(l: String) -> bool: return not "depart" in l)  # celle qu'on a provoquée


# --- Plusieurs de suite ------------------------------------------------------------------------------

func _morts_de_suite() -> void:
	print("\n-- %d morts de suite --" % DE_SUITE)
	await _dans_la_gorge()
	var moments: Array = _nuit().reglages["moments"].keys()
	var comptes := []
	for i in DE_SUITE:
		await _amener_la_nuit(moments[i % moments.size()])
		_ce_que_l_histoire_y_met()
		await _secondes(1.0)
		await _mourir_au_siege("mort %d, %s" % [i + 1, moments[i % moments.size()]])
		await _jusqu_a_l_heure(A_L_HEURE)
		comptes.append([int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
			snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1)])
	print("        nœuds, orphelins, Mo : %s" % [comptes])
	# Le premier tour charge ce que chaque moment montre : on compare chaque moment à lui-même, au tour d'après.
	for i in range(1, moments.size()):
		var debut: Array = comptes[i]
		var fin: Array = comptes[i + moments.size()]
		_verifier(absi(fin[0] - debut[0]) < 20 and fin[1] - debut[1] < 5, "%s : ni nœuds ni orphelins qui montent (%s puis %s)" % [moments[i], debut, fin])
	_verifier(comptes[-1][2] - comptes[moments.size() - 1][2] < 8.0, "ni la mémoire (%.1f Mo de plus en un tour)" % (comptes[-1][2] - comptes[moments.size() - 1][2]))
