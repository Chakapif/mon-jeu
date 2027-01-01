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
	if _flane.has(cle) or not p._heros_la() or p._a_terre or p._fini or p._fini_sur_mort:
		return
	_flane[cle] = true
	if p._dans_un_monde() or p._sur_une_autre_carte() or p._dragons_sur_la_carte() or p._ennemi_eveille(25.0) != null:
		return
	c._der = der
	c._cle = cle
	if cle in MORVAN:
		await _mauvaise_porte(str(etape.get("monde", "")))
		return
	if p._sans_pause() or PRESSEES.any(func(debut: String) -> bool: return cle.begins_with(debut)) \
			or not str(etape.get("type", "")) in ["parler", "aller", "script", "choisir", "attendre"]:
		return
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


# --- Ce que l'écran ne dit pas ----------------------------------------------------------------

const ATTENTE_S := 30.0
var _regarde_a := 0.0
var _neuf_a := 0.0
var _ou := Vector3.INF
var _vus := {}
var _pour := ""


## Chaque seconde : sans rien de neuf à l'écran (ni phrase, ni ennemi éveillé, ni coup, ni quatre mètres
## faits), plus de trente secondes, c'est une attente. Le pilote peut en être la cause : sa dernière note suit.
func surveiller() -> void:
	if p._temps - _regarde_a < 1.0:
		return
	_regarde_a = p._temps
	var ici: Vector3 = p._joueur.global_position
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
	return "« %s »" % str(ligne.text).left(90) if is_instance_valid(ligne) and ligne.is_visible_in_tree() else "AUCUN objectif écrit"
