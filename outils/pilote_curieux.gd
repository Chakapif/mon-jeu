extends RefCounted
## =============================================================================
## pilote_curieux.gd — Un joueur curieux : avant chaque quête, il va partout (curieux=1)
## =============================================================================
## Une étape qui attend une ligne écrite une seule fois par ouverture ne se voit pas quand on va droit
## au but (quête 9, le trône : un joueur y était passé à la quête 2). Ici, le pilote commence par les
## visites de pilote_curieux.json, avec les touches et la souris, sans commande ; puis il joue la quête.
## Une visite ratée ne l'arrête jamais : elle se dit (« CURIEUX | … »), et il passe à la suite.

const FICHE := "res://outils/pilote_curieux.json"
const COUR := Vector3(84.0, 0.0, 0.0)
const COUR_M := 62.0
const GENS_MAX := 12

var p            # le pilote (pilote_alpha.gd)
var c            # ses gestes (pilote_choses.gd), un exemplaire à lui
var _faites := {}
var _visites: Array = []


func _init(pilote) -> void:
	p = pilote
	c = load("res://outils/pilote_choses.gd").new(p)
	_visites = JSON.parse_string(FileAccess.get_file_as_string(FICHE))["visites"]


static func rang(id: String) -> float:
	var nombre := id.get_slice("_", 0)
	return float(nombre.trim_suffix("b")) + (0.5 if nombre.ends_with("b") else 0.0)


## Au début de la quête [param id] : ses visites, et celles d'avant que cette ouverture du jeu n'a pas vues.
func avant(der, id: String) -> void:
	var ici := rang(id)
	for i in _visites.size():
		var v: Dictionary = _visites[i]
		if _faites.has(i) or rang(str(v["avant"])) > ici or rang(str(v["utile_a"])) < ici:
			continue
		if p._fini or p._fini_sur_mort or p._a_terre or not p._heros_la() or der.quete_en_cours().get("id") != id:
			return
		if str(v.get("etape", "")) == der.cle_de_l_etape():
			_dire("avant %s | %s | PAS refaite : c'est l'étape en cours, le jeu rouvert la débloquerait" % [id.get_slice("_", 0), v["nom"]])
			continue
		_faites[i] = true  # une seule fois, même ratée : jamais de boucle
		p._cle_en_cours = der.cle_de_l_etape()
		c._der = der
		c._cle = p._cle_en_cours
		var depuis: float = p._temps
		var dit: String = await call("_" + str(v["quoi"]), v)
		await p._fermer_le_dialogue()
		p._lacher_tout()
		_dire("avant %s | %s | %s | %d s | héros en %s%s" % [id.get_slice("_", 0), v["nom"], dit, roundi(p._temps - depuis),
			p._arrondi(p._joueur.global_position) if p._heros_la() else "?", " | l'histoire a avancé : %s" % der.cle_de_l_etape() if c._finie() else ""])


func _dire(quoi: String) -> void:
	print("CURIEUX | " + quoi)
	p._noter("curieux : " + quoi)


func _trone(_v: Dictionary) -> String:
	var trone: Node3D = c._au_script("scripts/trone_grande_salle.gd")
	await c._trone({"lieu": [105, 0, 0]})
	var devant: bool = is_instance_valid(trone) and trone.get("_vu") == true
	var roi := ", pas de roi à qui parler"
	if p._pnj("pnj_vieux_roi") != null and not c._arret():
		roi = ", le vieux roi répond" if await c._parler_au_roi() else ", le vieux roi ne répond PAS"
	return ("fait" if devant else "PAS fait, ou rien ne le dit") + roi


func _lieu(v: Dictionary) -> String:
	var ou := Vector3(v["ou"][0], 0.0, v["ou"][2])
	var rayon := float(v["rayon_m"])
	var depuis: float = p._temps
	var balise := Node3D.new()
	p._scene.add_child(balise)
	balise.global_position = p._au_sol(ou)
	while p._temps - depuis < 150.0 and not c._arret() and is_instance_valid(balise) and c._loin(ou) > rayon + 1.5:
		await p._aller_vers(balise, rayon, 25.0)
		await p._se_defendre(null)
	if is_instance_valid(balise):
		balise.queue_free()
	if not p._heros_la():
		return "PAS fait"
	return "%s, à %.0f m" % ["fait" if c._loin(ou) <= rayon + 3.0 else "PAS fait", c._loin(ou)]


## À chacun, F (« parler à … »), sinon le clic droit ; il lit, et referme. Jamais à celui que l'histoire attend.
func _gens(_v: Dictionary) -> String:
	var parles: PackedStringArray = []
	var rates: PackedStringArray = []
	var ids: Array[String] = []
	for n: Node in p.get_nodes_in_group("pnj_amicaux"):
		if n is Node3D and n.is_inside_tree() and (n as Node3D).global_position.distance_to(COUR) < COUR_M and ids.size() < GENS_MAX:
			ids.append(str(n.get("id_pnj")))
	for id in ids:
		if c._arret():
			break
		var lui: Node3D = p._pnj(id)
		if lui == null or id == "pnj_vieux_roi" or p._histoire.has_method("attend") and p._histoire.attend(id):
			continue
		await p._aller_vers(lui, 1.8, 40.0)
		await p._se_defendre(null)
		lui = p._pnj(id)
		if lui == null or c._arret():
			continue
		var fois := 0
		for essai in 2:  # deux fois, comme quelqu'un qui n'a pas bien lu
			if not is_instance_valid(lui) or c._arret():
				break
			await p._viser(lui)
			await p._appuyer(KEY_F)
			await p._attendre(0.5)
			if _ouvertes().is_empty() and is_instance_valid(lui):
				await p._clic(p._camera.unproject_position(lui.global_position + Vector3.UP * 1.2), MOUSE_BUTTON_RIGHT)
				await p._attendre(0.5)
			fois += int(not _ouvertes().is_empty())
			await _refermer()
		if fois > 0:
			parles.append("%s ×%d" % [id, fois])
		else:
			rates.append(id)
	return "%s : %s%s" % ["fait" if not parles.is_empty() else "PAS fait", ", ".join(parles), " ; pas répondu : " + ", ".join(rates) if not rates.is_empty() else ""]


func _refermer() -> void:
	await p._attendre(0.8)
	for essai in 3:
		if _ouvertes().is_empty():
			break
		await p._appuyer(KEY_ESCAPE)
		await p._attendre(0.3)
	await p._fermer_le_dialogue()


## Les fenêtres ouvertes à l'écran (conversation, étal, runes, train, coffre, forge…), par leur script.
func _ouvertes() -> PackedStringArray:
	var noms: PackedStringArray = []
	for n: Node in p.root.find_children("*", "", true, false):
		if n.get_script() == null or not (n is CanvasLayer or n is Control):
			continue
		if n.has_method("est_ouverte") and n.est_ouverte() or n.has_method("est_ouvert") and n.est_ouvert():
			noms.append(str(n.get_script().resource_path).get_file().get_basename())
	return noms


## Sac, profil, carte, talents, journal : il les ouvre toutes, et les referme de la même touche.
func _fenetres(_v: Dictionary) -> String:
	var textes: PackedStringArray = []
	for touche: Array in [[KEY_B, "sac"], [KEY_C, "profil"], [KEY_M, "carte"], [KEY_N, "talents"], [KEY_J, "journal"]]:
		if c._arret():
			break
		var avant_texte := _textes().size()
		await p._appuyer(touche[0])
		await p._attendre(0.8)
		textes.append("%s %+d textes" % [touche[1], _textes().size() - avant_texte])
		await p._appuyer(touche[0])
		await p._attendre(0.4)
	await p._sortir_de_la_pause()
	return "essayé : " + ", ".join(textes)


func _boutiques(_v: Dictionary) -> String:
	var vues: PackedStringArray = []
	for m: Variant in p._marchands():
		if c._arret() or not is_instance_valid(m) or m.global_position.distance_to(COUR) > COUR_M:
			continue
		var id := str(m.get("id_pnj"))
		await p._aller_vers(m, 2.0, 40.0)
		if is_instance_valid(m) and not c._arret() and await p._ouvrir_la_boutique(m, id) != null:
			vues.append(id)
		await _refermer()
	return "fait : " + ", ".join(vues) if not vues.is_empty() else "PAS fait"


func _coffre(_v: Dictionary) -> String:
	var coffre: Node3D = c._au_script("/coffre_personnel.gd")
	if coffre == null:
		return "PAS fait, aucun coffre"
	await p._aller_vers(coffre, 1.6, 90.0)
	if c._arret() or not is_instance_valid(coffre):
		return "PAS fait"
	await p._viser(coffre)
	await p._appuyer(KEY_F)
	await p._attendre(0.6)
	var fenetre = coffre.get("fenetre")
	var ouverte: bool = fenetre != null and fenetre.est_ouverte()
	if ouverte:
		await p._appuyer(KEY_ESCAPE)
		await p._attendre(0.3)
	return "fait" if ouverte else "PAS fait, à %.1f m" % p._distance(coffre)


## Six portes de la forteresse au plus : F l'ouvre, F la referme.
func _portes(_v: Dictionary) -> String:
	var bougees := 0
	var vues := 0
	for porte: Variant in p.get_nodes_in_group("portes_du_chateau"):
		if c._arret() or vues >= 6:
			break
		if not is_instance_valid(porte) or not porte is Node3D or not porte.get("ouverte") is bool or not porte.has_method("a_portee") \
				or porte.global_position.distance_to(COUR) > COUR_M:
			continue
		vues += 1
		await p._aller_vers(porte, 1.8, 40.0)
		for fois in 2:
			if c._arret() or not is_instance_valid(porte) or not porte.a_portee():
				break
			var etat: bool = porte.ouverte
			await p._viser(porte)
			await p._appuyer(KEY_F)
			await p._attendre(1.2)
			bougees += int(is_instance_valid(porte) and porte.ouverte != etat)
	return "%s : %d portes vues, %d gestes pris" % ["fait" if bougees > 0 else "PAS fait", vues, bougees]


func _mannequin(_v: Dictionary) -> String:
	return "essayé : " + str(await p._frapper_un_mannequin(c._der, c._cle))


func _forge(_v: Dictionary) -> String:
	var enclume: Node3D = p._scene.find_child("EnclumeDuForgeron", true, false)
	if enclume == null:
		return "PAS fait, pas d'enclume"
	await c._marcher(enclume.global_position, 1.8, 90.0)
	if not is_instance_valid(enclume):
		return "PAS fait"
	var ouverte: bool = await c._se_servir_de(enclume, 1.6, func() -> bool: return enclume.fenetre.est_ouverte())
	if ouverte and enclume.fenetre.est_ouverte():
		await p._appuyer(KEY_ESCAPE)
		await p._attendre(0.3)
	return "fait" if ouverte else "PAS fait"


func _longue_vue(_v: Dictionary) -> String:
	await c._longue_vue({})
	return "essayé"


func _toit(_v: Dictionary) -> String:
	await c._toit({"lieu": [105, 13, 0]})
	return "essayé"


func _canon(_v: Dictionary) -> String:
	await c._canon({})
	return "essayé"


func _tour(v: Dictionary) -> String:
	await c._tour(v)
	var haut: float = p._joueur.global_position.y if p._heros_la() else 0.0
	return "fait, à %.0f m de haut" % haut if haut > 8.0 else "PAS fait"


# --- Il ne fait pas tout de suite ce qu'on lui dit ------------------------------------------------

const MORVAN := ["12_le_visiteur/sabres", "12_le_visiteur/labyrinthe", "12_le_visiteur/clairiere", "14_vorndrak/livre"]
const PRESSEES := ["05_", "16_", "17_", "10_les_dix_vagues/armee"]
var _flane := {}


## Au début d'une étape : il reste là six secondes, part à l'opposé du repère, puis revient sur ses pas.
func flaner(der, etape: Dictionary, cle: String) -> void:
	if _flane.has(cle) and cle != "02_la_porte/portes" or not p._heros_la() or p._a_terre or p._fini or p._fini_sur_mort:
		return
	_flane[cle] = true
	if p._dans_un_monde() or p._sur_une_autre_carte() or p._dragons_sur_la_carte() or p._ennemi_eveille(25.0) != null:
		return
	c._der = der
	c._cle = cle
	if cle == "02_la_porte/portes":
		await _fermer_les_portes()
		return
	if "lambin=" + cle in OS.get_cmdline_user_args():
		await _lambiner(cle)
		return
	if cle == "16_les_cinq_prisonniers/dragon":
		_au_lac()
	if cle == "12_le_visiteur/nuit":
		await _attendre_chez_lui()
		return
	if cle in MORVAN:
		await _mauvaise_porte(str(etape.get("monde", "")))
		return
	if p._sans_pause() or PRESSEES.any(func(debut: String) -> bool: return cle.begins_with(debut)) \
			or not str(etape.get("type", "")) in ["parler", "aller", "script", "choisir", "attendre"]:
		return
	_flane_depuis = p._temps
	await p._attendre(6.0)
	var but: Node3D = p._repere_du_but()
	if c._arret() or but == null or not p._joueur.is_on_floor():
		return
	var ici: Vector3 = p._joueur.global_position
	var loin := (ici - but.global_position) * Vector3(1, 0, 1)
	if loin.length() < 1.0:
		return
	var vers: Vector3 = p._au_sol(ici + loin.normalized() * 14.0)
	if absf(vers.y - ici.y) > 2.0 or not p._on_y_va_a_pied(vers):
		return
	var balise := Node3D.new()
	p._scene.add_child(balise)
	balise.global_position = vers
	await p._aller_vers(balise, 1.5, 8.0)
	if is_instance_valid(balise):
		balise.queue_free()
	_flane_s[cle] = p._temps - _flane_depuis


## Il se trompe de porte dans la cour, regarde ce que dit l'écran, puis rentre.
func _mauvaise_porte(la_bonne: String) -> void:
	var autre: Node3D = null
	var monde := ""
	for n: Variant in p._portes_de_morvan:
		if not is_instance_valid(n):
			continue
		for porte: Dictionary in n.get("portails"):
			var nom := str(porte["fiche"].get("monde", ""))
			if nom != la_bonne and bool(porte.get("ouvert", false)) and is_instance_valid(porte["noeud"]) and porte["noeud"].is_inside_tree():
				autre = porte["noeud"]
				monde = nom
	if autre == null:
		_dire("mauvaise porte | %s | aucune autre porte ouverte" % c._cle)
		return
	await p._devant_la_porte_de(monde, Vector3.INF)
	if c._arret() or not is_instance_valid(autre):
		return
	var depuis: float = p._temps
	p._module_joue = "curieux"  # celle-ci, il ne l'évite pas
	await p._attendre(0.4)
	if is_instance_valid(autre):
		await c._pas(autre.global_position, 0.2, 8.0)
	p._touche(KEY_W, false)
	await p._attendre(3.0)
	p._module_joue = ""
	if not p._dans_un_monde():
		_dire("mauvaise porte | %s | PAS entré dans « %s »" % [c._cle, monde])
		return
	_dire("mauvaise porte | %s | entré dans « %s » | l'écran : %s" % [c._cle, monde, _objectif()])
	await p._attendre(6.0)
	await p._rentrer_du_monde()
	_dire("mauvaise porte | %s | %s en %d s | l'écran : %s" % [c._cle, "ENCORE dedans" if p._dans_un_monde() else "rentré", roundi(p._temps - depuis), _objectif()])


## Quête 2 : « Ferme les portes de la forteresse. » Il en ferme une, à la main, au lieu d'attendre qu'on le fasse.
func _fermer_les_portes() -> void:
	var depuis: float = p._temps
	for porte: Variant in p.get_nodes_in_group("portes_du_chateau"):
		if c._arret() or p._temps - depuis > 60.0:
			break
		if not is_instance_valid(porte) or not porte is Node3D or porte.get("ouverte") != true or not porte.has_method("a_portee"):
			continue
		await p._aller_vers(porte, 2.0, 25.0)
		if c._arret() or not is_instance_valid(porte) or not porte.a_portee():
			continue
		await p._viser(porte)
		await p._appuyer(KEY_F)
		await p._attendre(1.5)
		_dire("porte fermée à la main | %s | %s | %d s" % [porte.name, "fermée" if porte.ouverte == false else "TOUJOURS OUVERTE", roundi(p._temps - depuis)])


## Quête 16, à l'ouverture : plus aucun dragon ennemi ne doit attendre au lac.
func _au_lac() -> void:
	var la: PackedStringArray = []
	for e: Node in p.get_nodes_in_group("ennemis"):
		if e is Node3D and e.is_inside_tree() and e.has_method("est_vivant") and e.est_vivant() and e.get("donnees") is Dictionary \
				and str(e.donnees.get("id", "")) in ["dragon_boss", "vorndrak"]:
			la.append("%s en %s" % [e.name, p._arrondi(e.global_position)])
	_dire("AU LAC | %s | duel en cours : %s" % ["aucun dragon ennemi" if la.is_empty() else "FAUTE : " + ", ".join(la), "OUI" if p.get_first_node_in_group("duel_dragons") != null else "non"])


# --- Mourir pour de vrai ------------------------------------------------------------------------
# mourir=<étape>,<étape>… : là, une fois chacune, dès qu'un ennemi est sur lui, il ne fait plus rien jusqu'à sa mort.

var _a_mourir: PackedStringArray = []
var _mourir_lu := false
var _morts_max := 99      # mourir_max=3 : des étapes de rechange dans la liste, si l'une ne le tue pas
var _morts_voulues := 0
const GESTE := "18_le_nord_s_endort/geste"  # personne ne l'y frappe : le ciel descend, cinq minutes sans rien faire
const SIEGE := "11_la_nuit_du_grand_siege/nuit"
const SAUT := "15_celle_qui_attendait/route"  # en haut de la tour du dôme, 33 m : il saute dans le vide
const SANS_COMBAT := ["03_le_village_vide/plancher", "04_le_phare/gardien", SAUT]  # personne n'y vient à lui : il va chercher sa mort


func veut_mourir(cle: String) -> bool:
	if not _mourir_lu:
		_mourir_lu = true
		for mot in OS.get_cmdline_user_args():
			if mot.begins_with("mourir="):
				_a_mourir = mot.substr(7).split(",", false)
			elif mot.begins_with("mourir_max="):
				_morts_max = int(mot.substr(11))
	if _morts_voulues >= _morts_max or cle != SIEGE and SIEGE in _a_mourir and _morts_voulues >= _morts_max - 1:
		return false  # une mort reste toujours pour le siège
	if cle.begins_with("17_") and not p._sur_la_dalle():
		return false  # en remontant au portail noir, pas encore
	return cle in _a_mourir and not p._a_terre and p._heros_la() and (cle == GESTE or cle in SANS_COMBAT or p._temps - p._coup_recu_a < 5.0 or p._ennemi_eveille(9.0) != null or cle == "08_le_chien_de_la_porte/garm" and p._dans_un_monde())


func se_laisser_tuer(cle: String) -> void:
	_a_mourir.remove_at(_a_mourir.find(cle))
	p._lacher_tout()
	var depuis: float = p._temps
	_dire("MORT VOULUE | %s | il ne fait plus rien, vie %d, bourse %d" % [cle, p._personnage().obtenir_pv(), p._joueur_commun.inventaire.pieces])
	p._passif = true
	if cle == SAUT:
		await _sauter_dans_le_vide()
	var seul := 0.0
	while not p._a_terre and not p._fini and p._temps - depuis < (420.0 if cle == GESTE else 900.0 if cle in SANS_COMBAT else 300.0) and seul < (400.0 if cle == GESTE else 45.0):
		await p.physics_frame
		if Engine.get_physics_frames() % 15 == 0:
			p._voir_si_mort()
		if p._a_terre or not p._heros_la():
			continue
		if p._histoire.deroulement.cle_de_l_etape() != cle:
			break  # l'étape s'est finie sans lui : plus rien ne le tuera ici
		# L'attaque automatique part toute seule tant qu'il a une cible : un clic droit dans le vide, en haut de l'écran.
		# À la 17, c'est ce qui le tue : plus frappé, le Sorcier se soigne, et l'explosion du dernier assaut ne se pare pas.
		if Engine.get_physics_frames() % 60 == 0 and p._joueur.get_node("Ciblage").cible_actuelle() != null:
			await p._clic(Vector2(p.root.get_visible_rect().size.x / 2.0, 4.0), MOUSE_BUTTON_RIGHT)
		if p._temps - p._coup_recu_a > 10.0 and not cle.begins_with("17_") and Engine.get_physics_frames() % 60 == 0:
			var lui: Node3D = p._ennemi_proche(150.0)  # plus personne ne le frappe : il y va, par les chemins
			if lui == null or not is_instance_valid(lui):
				seul += 1.0
			elif p._distance(lui) > 2.5:
				await p._aller_vers(lui, 1.5, 15.0, true)
				p._touche(KEY_W, false)
	p._passif = false
	p._lacher_tout()
	_morts_voulues += int(p._a_terre)
	_dire("MORT VOULUE | %s | %s en %d s" % [cle, "mort" if p._a_terre else "TOUJOURS EN VIE, l'étape s'est finie" if p._heros_la() and p._histoire.deroulement.cle_de_l_etape() != cle else "TOUJOURS EN VIE, plus personne pour le tuer" if seul >= (400.0 if cle == GESTE else 45.0) else "TOUJOURS EN VIE", roundi(p._temps - depuis)])


## Du haut de la tour : W vers le bord, un saut au pied du garde-corps, jamais Espace en l'air (la voile).
func _sauter_dans_le_vide() -> void:
	var milieu: Vector3 = p._joueur.global_position
	for b: Node in p.get_nodes_in_group("batiments_ouverts"):
		if b is Node3D and Vector2(b.global_position.x - milieu.x, b.global_position.z - milieu.z).length() < 9.5:
			milieu = b.global_position
			break
	var haut: float = p._joueur.global_position.y
	if haut < 23.0:
		_dire("SAUT | pas assez haut (%.0f m)" % haut)
		return
	for i in 16:
		if p._a_terre or not p._heros_la() or p._joueur.global_position.y < haut - 6.0:
			break
		var vers := Vector3(sin(i * TAU / 16.0), 0.0, cos(i * TAU / 16.0))
		await p._au_pas_vers(Vector3(milieu.x, haut, milieu.z) + vers * 20.0, 0.5, 3.0)
		for saut in 2:
			if p._heros_la() and not p._a_terre and p._joueur.is_on_floor():
				p._touche(KEY_W, true)
				await p._appuyer(KEY_SPACE)
				await p._au_pas_vers(Vector3(milieu.x, haut, milieu.z) + vers * 20.0, 0.5, 1.2)
	p._touche(KEY_W, false)
	for i in 60 * 6:
		if p._a_terre or not p._heros_la() or p._joueur.is_on_floor():
			break
		await p.physics_frame
	await p._attendre(0.5)
	p._voir_si_mort()
	_dire("SAUT | parti de %.0f m | %s" % [haut, "mort en tombant" if p._a_terre else "pas mort, héros en %s, vie %d" % [p._arrondi(p._joueur.global_position), p._personnage().obtenir_pv()] if p._heros_la() else "la carte se refait"])


## lambin=02_la_porte/os_des_morts : il reste plus de cinq minutes dans la cour ; les morts de la vague sont
## partis, le jeu en pose un lui-même. Le niveau d'avant et d'après se lit dans les lignes ÉTAPE VUE.
func _lambiner(cle: String) -> void:
	var depuis: float = p._temps
	_dire("LAMBIN | %s | il attend dans la cour, niveau %d" % [cle, p._personnage().obtenir_niveau()])
	while p._temps - depuis < 340.0 and not c._arret() and p._histoire.deroulement.cle_de_l_etape() == cle:
		if c._loin(COUR) > 8.0:
			await _lieu({"ou": [COUR.x, 0, COUR.z], "rayon_m": 5})
		await p._se_defendre(null)
		await p._attendre(2.0)
	if p._heros_la():
		_dire("LAMBIN | %s | %d s attendues, niveau %d" % [cle, roundi(p._temps - depuis), p._personnage().obtenir_niveau()])


## Relevé au château : aucune vague ne doit l'y attendre, ni personne sur son dos.
func au_reveil() -> void:
	await p._attendre(6.0)
	if not p._heros_la():
		return
	var vagues: Node = p.get_first_node_in_group("vagues")
	var en_cours: bool = vagues != null and vagues.en_cours()
	var autour := 0
	for e: Node in p.get_nodes_in_group("ennemis"):
		if e is Node3D and e.is_inside_tree() and e.has_method("est_vivant") and e.est_vivant() and not p._mannequin(e) and p._distance(e) < 45.0:
			autour += 1
	_dire("AU RÉVEIL | héros en %s, vie %d, bourse %d | vague en cours : %s | ennemis vivants à 45 m : %d%s" % [p._arrondi(p._joueur.global_position), p._personnage().obtenir_pv(), p._joueur_commun.inventaire.pieces,
		"OUI" if en_cours else "non", autour, " | FAUTE : une vague l'attendait" if en_cours else ""])


# --- Chez lui, sans frapper (quête 12) ----------------------------------------------------------

const CHEZ_LUI_S := 200.0


func _attendre_chez_lui() -> void:
	var chantier: Node3D = p.current_scene.find_child("Construction", true, false)
	if chantier == null or chantier.maison.plan.pieces.is_empty():
		_dire("chez lui | pas de maison")
		return
	var plan = chantier.maison.plan
	var sols: Array = plan.pieces.keys().filter(func(ou: Vector3i) -> bool: return plan.pieces[ou]["piece"] == "sol")
	p._passif = true  # dès maintenant : il rentre chez lui sans se battre
	var milieu: Vector3 = chantier.Plan.centre(sols[0])
	milieu.y = float(plan.pieces[sols[0]]["y"])
	var balise := Node3D.new()
	p._scene.add_child(balise)
	balise.global_position = milieu
	for essai in 4:
		await p._aller_vers(balise, 0.9, 12.0, true)
		if c._loin(milieu) < 1.2 or c._arret():
			break
		await p._ouvrir_une_porte_proche()
	if is_instance_valid(balise):
		balise.queue_free()
	await _porte_proche(false)
	_dire("chez lui | %d cases, %d pièces, à %.1f m du milieu | il attend sans frapper" % [sols.size(), plan.pieces.size(), c._loin(milieu)])
	var depuis: float = p._temps
	var vie: int = p._personnage().obtenir_pv()
	var dit_a := 0.0
	while p._temps - depuis < CHEZ_LUI_S and not c._arret():
		await p._attendre(1.0)
		if p._temps - depuis - dit_a >= 30.0:
			dit_a = p._temps - depuis
			var pres: Node3D = p._ennemi_proche(60.0)
			_dire("chez lui | %d s | le plus proche : %s | vie %d → %d | l'écran : %s" % [roundi(dit_a),
				"%s à %.1f m" % [pres.name, p._distance(pres)] if pres != null else "personne à 60 m", vie, p._personnage().obtenir_pv() if p._heros_la() else 0, _objectif()])
	p._passif = false
	_dire("chez lui | fini d'attendre, %d s%s" % [roundi(p._temps - depuis), ", mort" if p._a_terre else ""])
	await _porte_proche(true)


## F devant la porte de sa maison, pour qu'elle soit ouverte ou fermée.
func _porte_proche(ouverte: bool) -> void:
	for n: Node in p.get_nodes_in_group("clic_droit") if p._heros_la() else []:
		if n is Node3D and n.is_inside_tree() and n.get("ouverte") is bool and n.has_method("a_portee") and n.a_portee() and n.get("ouverte") != ouverte:
			await p._viser(n)
			await p._appuyer(KEY_F)
			await p._attendre(0.8)
			return


## Quête 12 : une maison d'une seule case, fermée : plancher, trois murs, une porte, un toit, puis le lit.
## Rend vrai si tout est posé ; sinon le pilote bâtit la sienne, plancher et lit.
func maison_d_une_case(chantier: Node3D) -> bool:
	var sol: Variant = await c._poser(chantier, KEY_1, "sol", Vector3.INF)
	if sol == null:
		return false
	# Sur une pente, le dessus du plancher est bien plus haut que la terre : il vise le plancher (054017 : pas de porte).
	for ou: Vector3i in chantier.maison.plan.pieces:
		if chantier.maison.plan.pieces[ou]["piece"] == "sol" and Vector2(chantier.Plan.centre(ou).x - sol.x, chantier.Plan.centre(ou).z - sol.z).length() < 0.5:
			sol = Vector3(sol.x, float(chantier.maison.plan.pieces[ou]["y"]) + 0.05, sol.z)
	var demi: float = chantier.Plan.CASE / 2.0 - 0.3
	var bords := [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]
	var vers: Vector3 = p._joueur.global_position - sol
	bords.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.dot(vers) < b.dot(vers))  # la porte de son côté, en dernier
	var manque: PackedStringArray = []
	for i in 4:
		if await c._poser(chantier, KEY_2 if i < 3 else KEY_3, "mur" if i < 3 else "porte", sol + bords[i] * demi) == null:
			manque.append("mur %d" % (i + 1) if i < 3 else "porte")
	for bord: Vector3 in bords if "porte" in manque else []:  # la porte n'a pas trouvé sa place : n'importe quel bord libre
		if await c._poser(chantier, KEY_3, "porte", sol + bord * demi) != null:
			manque.remove_at(manque.find("porte"))
			break
	if await c._poser(chantier, KEY_4, "toit", sol) == null:
		manque.append("toit")
	if await c._poser(chantier, KEY_5, "lit", sol) == null:
		manque.append("lit")
	_dire("maison d'une case | en %s | %s" % [p._arrondi(sol), "complète" if manque.is_empty() else "MANQUE " + ", ".join(manque)])
	return not "lit" in manque


# --- Ce que l'écran ne dit pas ----------------------------------------------------------------

const ATTENTE_S := 30.0
const BUTE_S := 6.0
## Un objectif dit quoi faire : au moins un de ces verbes.
const VERBES := "va|vas|monte|parle|reparle|bats|tue|abats|prends|reprends|passe|repasse|trouve|cherche|suis|reste|écoute|regarde|attends|tiens|rentre|reviens|retourne|pose|poses|plante|allume|frappe|casse|coupe|referme|répare|rebâtis|bâtis|forge|retrempe|porte|grave|fais|choisis|paie|refuse|refuse-les|lis|ouvre|arrache|dégage|étrangle|libère|marche|pousse|approche|entre|roule|mets|ramasse|finis|rejoins|demande|aide|défends|descends|dépèce|souffle|touche|ferme|sauve|donne|garde|traverse|fouille|équipe|apprends|place|dors|cours|fuis|saute"

var _regarde_a := 0.0
var _neuf_a := 0.0
var _ou := Vector3.INF
var _vus := {}
var _pour := ""
var _flane_depuis := 0.0
var _flane_s := {}
var _verbes := RegEx.create_from_string("(?i)(^|[^a-zà-ÿ])(%s)($|[^a-zà-ÿ])" % VERBES)
# l'étape en cours : quand elle a commencé, où il était, ce que l'écran a dit, la première action utile
var _etape := ""
var _etape_a := 0.0
var _etape_ou := Vector3.INF
var _etape_dit := ""
var _etape_agit := -1.0
var _etape_appuis := 0
var _bute_ou := Vector3.INF
var _bute_a := 0.0


## Dix fois par seconde au plus. Trois relevés : l'étape (ce qu'elle dit, quand il agit), les attentes de plus
## de trente secondes sans rien de neuf à l'écran, et les endroits où il pousse sans avancer.
func surveiller() -> void:
	if p._temps - _regarde_a < 0.5:
		return
	_regarde_a = p._temps
	var ici: Vector3 = p._joueur.global_position
	_suivre_l_etape(ici)
	_voir_s_il_bute(ici)
	_voir_la_fleche()
	_lire_le_roi()
	if Engine.get_physics_frames() % 2 == 0 and p._temps - _neuf_a < 1.0:
		return
	var la := {}
	for texte in _textes():
		la[texte] = true
	var neuf: bool = la.keys().any(func(s: String) -> bool: return not _vus.has(s))
	_vus = la
	if neuf or _ou == Vector3.INF or ici.distance_to(_ou) > 4.0 or p._cle_en_cours != _pour or p._temps - p._coup_recu_a < 3.0 or p._ennemi_eveille(25.0) != null:
		_dire_l_attente(ici)
		_neuf_a = p._temps
		_ou = ici
		_pour = p._cle_en_cours


func _suivre_l_etape(ici: Vector3) -> void:
	var cle := ""
	if is_instance_valid(p._histoire) and p._histoire.get("deroulement") != null:
		cle = p._histoire.deroulement.cle_de_l_etape()
	if cle != _etape:
		_dire_l_etape()
		if _etape == "16_les_cinq_prisonniers/portail" and cle.begins_with("16_les_cinq_prisonniers/nuit"):
			_dire("PORTAIL NOIR | ouvert et passé, en %d s" % roundi(p._temps - _etape_a))
		_etape = cle
		_etape_a = p._temps
		_etape_ou = ici
		_etape_dit = ""
		_etape_agit = -1.0
		_etape_appuis = p._appuis
	if cle == "":
		return
	# « Tu reviens de loin. Tout est à refaire. » : quatre secondes après une mort, ce n'est pas encore l'objectif.
	if _etape_dit == "" and p._temps - _etape_a >= 1.5 and not _objectif().contains("Tu reviens de loin"):
		_etape_dit = _juger(p._histoire.deroulement.etape_en_cours())
	if _etape_agit < 0.0 and (ici.distance_to(_etape_ou) > 3.0 or p._appuis != _etape_appuis or p._dialogue.est_ouvert() or p._ennemi_eveille(20.0) != null):
		_etape_agit = p._temps - _etape_a


## Ce que l'écran demande : quoi faire, et où (un repère sur la carte, ou un lieu nommé).
func _juger(etape: Dictionary) -> String:
	var dit := _objectif()
	var fautes: PackedStringArray = []
	var but: Node3D = p._repere_du_but()
	if dit.begins_with("AUCUN") and p._sur_la_dalle():
		return "objectif caché pendant le combat final (voulu) | pas de repère | clair"
	if dit.begins_with("AUCUN"):
		fautes.append("AUCUN OBJECTIF À L'ÉCRAN")
	elif _verbes.search(dit) == null and not p._cle_en_cours.begins_with("16_") and not p._cle_en_cours.begins_with("17_"):
		fautes.append("NE DIT PAS QUOI FAIRE")
	if but == null and p._dit_ou({}, etape, false) != "":
		fautes.append("NE DIT PAS OÙ")
	return "%s | %s | %s" % [dit, "repère à %d m" % roundi(p._distance(but)) if but != null else "pas de repère", "FAUTE : " + ", ".join(fautes) if not fautes.is_empty() else "clair"]


func _dire_l_etape() -> void:
	if _etape == "":
		return
	var dit := "ÉTAPE VUE | %s | %s | 1re action à %s%s | durée %d s | bourse %d | niveau %d" % [_etape, _etape_dit if _etape_dit != "" else "passée en moins de 2 s",
		"%d s" % roundi(_etape_agit) if _etape_agit >= 0.0 else "JAMAIS", " (flâné %d s)" % roundi(_flane_s[_etape]) if _flane_s.has(_etape) else "", roundi(p._temps - _etape_a), p._joueur_commun.inventaire.pieces, p._personnage().obtenir_niveau()]
	print(dit)
	p._noter(dit)


## Quête 9, devant le trône : chaque phrase de l'étape vue à l'écran, une fois.
var _phrases_du_roi: PackedStringArray = []
var _phrases_lues := 0


func _lire_le_roi() -> void:
	if not _etape.begins_with("09_"):
		return
	if _etape == "09_le_roi_sans_couronne/trone" and _phrases_du_roi.is_empty() and _phrases_lues == 0:
		for phrase: Dictionary in p._histoire.deroulement.etape_en_cours().get("phrases", []):
			_phrases_du_roi.append(str(phrase["texte"]))
	if _phrases_du_roi.is_empty():
		return
	var la: Array = _textes()
	for dite in _phrases_du_roi.duplicate():
		if la.any(func(t: String) -> bool: return t.contains(dite)):
			_phrases_du_roi.remove_at(_phrases_du_roi.find(dite))
			_phrases_lues += 1
			_dire("LE ROI | à l'écran : « %s » | reste %d" % [dite, _phrases_du_roi.size()])


## Quête 10 : la flèche vers les derniers ennemis, dite une fois par étape.
var _fleches: Node = null
var _fleches_cherchees := -100.0
var _fleche_dite := ""


func _voir_la_fleche() -> void:
	if not _etape.begins_with("10_") or _fleche_dite == _etape:
		return
	if not is_instance_valid(_fleches) and p._temps - _fleches_cherchees > 10.0:
		_fleches_cherchees = p._temps
		for n: Node in p.root.find_children("*", "", true, false):
			if n.get_script() != null and str(n.get_script().resource_path).ends_with("fleches_des_derniers.gd"):
				_fleches = n
				break
	if is_instance_valid(_fleches) and _fleches.get("_reperes") is Array and not (_fleches._reperes as Array).is_empty():
		_fleche_dite = _etape
		_dire("FLÈCHE | %s | %d ennemi(s) montré(s)" % [_etape, (_fleches._reperes as Array).size()])


## Une touche de marche tenue, et pas un demi-mètre en six secondes : un mur, une arête, un coin.
func _voir_s_il_bute(ici: Vector3) -> void:
	if _bute_ou == Vector3.INF or ici.distance_to(_bute_ou) > 0.5 or not ["avancer", "pas_gauche", "pas_droite"].any(func(a: String) -> bool: return Input.is_action_pressed(a)):
		if _bute_ou != Vector3.INF and p._temps - _bute_a > BUTE_S:
			var dit := "BUTE | %s | en %s | %d s%s | devant : %s" % [_etape, str(_bute_ou.snappedf(0.01)), roundi(p._temps - _bute_a),
				" | dans un autre monde" if p._dans_un_monde() else "", p._obstacle_vers(ici + p._joueur.devant() * 2.0)]
			print(dit)
			p._noter(dit)
		_bute_ou = ici
		_bute_a = p._temps


func _dire_l_attente(ici: Vector3) -> void:
	var duree: float = p._temps - _neuf_a
	if _pour != "" and duree > ATTENTE_S:
		var dit := "ATTENTE VUE | %s | %d s | en %s | l'écran : %s | le pilote : %s" % [_pour, roundi(duree), p._arrondi(ici), _objectif(), str(p._note_d_avant).left(110)]
		print(dit)
		p._noter(dit)


## Les phrases à l'écran, sans leurs chiffres (un compte à rebours n'est pas une nouvelle).
func _textes() -> PackedStringArray:
	var phrases: PackedStringArray = []
	for n: Node in p.root.find_children("*", "Label", true, false) + p.root.find_children("*", "RichTextLabel", true, false):
		if not (n as Control).is_visible_in_tree() or str(n.text).length() < 12:
			continue
		var s := ""
		for lettre in str(n.text):
			if not lettre.is_valid_int():
				s += lettre
		phrases.append(s)
	return phrases


func _objectif() -> String:
	var ecran: Node = p.root.get_node_or_null("Histoire/EcranHistoire")
	var ligne: Variant = ecran.get("_objectif_ligne") if ecran != null else null
	return "« %s »" % str(ligne.text).left(110) if is_instance_valid(ligne) and ligne.is_visible_in_tree() and ligne.text != "" else "AUCUN objectif écrit"
