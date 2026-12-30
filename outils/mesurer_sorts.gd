extends SceneTree
## =============================================================================
## mesurer_sorts.gd — Ce que vaut chaque sort du héros sur la carte d'essai, en chiffres
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/mesurer_sorts.gd
##   ... -- arc 60          : un ou plusieurs profils (PROFILS), un ou plusieurs niveaux
##   ... -- arc 60 boss     : au rythme des combats de boss (combats_dynamiques.gd)
##   ... -- arc 60 minutes  : seulement des combats de deux minutes, avec la vraie mana
##   ... -- arc 60 minutes sans_ultimes : les mêmes, sans les coups ultimes (90 s d'attente)
##   ... -- baton 60 minutes sans=econome,esprit_clair cibles=5 : sans ces talents, contre cinq ennemis
##   ... -- baton 60 grille=1.0:1.0:0.04,1.5:1.0:0.02 : prix, retour en combat et esquive essayés un à un,
##                             sans Économe, puis avec lui à la place d'un talent de force
##
## Sur une plateforme en l'air (banc_combat.gd), des mannequins qui ne meurent pas : le
## vrai héros, équipement rare complet, et des points de talents : une branche pure, ou deux
## mélangées avec autant de points. Un talent appris compte, quelle que soit la tenue.
## Repère : les attaques normales, qui partent seules.
## N'écrit rien, ne juge rien : la règle est vérifiée par test_sorts_en_pourcentage.gd.
##
## Colonnes : par lancer, sur une cible et sur cinq ; « occupé » : secondes pendant
## lesquelles il ne peut rien faire d'autre ; « seul » : le sort sans attaque normale, par
## seconde ; « avec » : le sort et les attaques normales ensemble, « × » les attaques
## normales seules.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Butin := preload("res://scripts/butin.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
## Un profil de plus (une nouvelle branche, un autre mélange) : une ligne ici. « branches » :
## les points se mettent à parts égales entre elles, de haut en bas, puis dans « Pour tous ».
const PROFILS := {
	"arc": {"arme": "arc", "branches": ["elfe"]},
	"epee": {"arme": "epee", "branches": ["guerrier"]},
	"baton": {"arme": "baton", "branches": ["mage"]},
	"arc_baton": {"arme": "arc", "branches": ["elfe", "mage"]},
	"arc_epee": {"arme": "epee", "branches": ["guerrier", "elfe"]},
	"epee_baton": {"arme": "epee", "branches": ["guerrier", "mage"]},
}
## Le même nombre de points pour tous : à égalité, un mélange se compare à une branche pure.
const POINTS := {20: 20, 60: 34}
const DUREE := 16.0
const TRAINE := 3.5     # le temps que les dernières flèches arrivent
const LOIN := {"epee": 2.0, "arc": 8.0, "baton": 2.0}
const GROUPE := [Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0), Vector3(0.9, 0, 1.3), Vector3(-0.9, 0, 1.3)]
const COMBAT_LONG := 90.0

var _banc := BancCombat.new()
var _total := 0
var _lancers: Array = []   # [instant, id, coût]
var _places := {}
var _sans_ultimes := false
var _sans_talents: Array = []   # leurs points vont ailleurs
var _cibles := 1                # combats de deux minutes : combien d'ennemis
var _grille: Array = []
var _rangs_d_econome := 4
var _economes: Array = [false, true]   # « econome=non » ou « econome=oui » : un seul des deux


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandes := Array(OS.get_cmdline_user_args())
	demandes.erase("boss")
	var minutes := "minutes" in demandes
	demandes.erase("minutes")
	_sans_ultimes = "sans_ultimes" in demandes
	demandes.erase("sans_ultimes")
	for d: String in demandes.duplicate():
		if d.begins_with("sans="):
			_sans_talents = Array(d.trim_prefix("sans=").split(","))
			demandes.erase(d)
		elif d.begins_with("econome="):
			_economes = [d == "econome=oui"]
			demandes.erase(d)
		elif d.begins_with("rangs="):  # d'Économe : 4 pour −32 %, 2 pour −16 %
			_rangs_d_econome = int(d.trim_prefix("rangs="))
			demandes.erase(d)
		elif d.begins_with("grille="):  # prix:retour:esquive, plusieurs séparés par des virgules
			_grille = Array(d.trim_prefix("grille=").split(","))
			demandes.erase(d)
		elif d.begins_with("cibles="):
			_cibles = int(d.trim_prefix("cibles="))
			demandes.erase(d)
	Catalogue.choisir_reglages("essai")
	await _preparer()
	var noms := demandes.filter(func(d: String) -> bool: return not d.is_valid_int())
	var niveaux := demandes.filter(func(d: String) -> bool: return d.is_valid_int()).map(func(d: String) -> int: return int(d))
	for nom: String in PROFILS if noms.is_empty() else noms:
		for niveau: int in POINTS if niveaux.is_empty() else niveaux:
			if not _grille.is_empty():
				await _balayer(nom, niveau)
			elif minutes:
				await _deux_minutes(nom, niveau)
			else:
				await _mesurer(nom, niveau)
	print("=== fini ===")
	quit()


# La plateforme, et tous les talents appris qui agissent.
func _preparer() -> void:
	if "boss" in Array(OS.get_cmdline_user_args()):  # le rythme des combats de boss
		Catalogue.forcer_systeme("combats_dynamiques", false)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.add_child(_banc)
	await _banc.ouvrir("essai")
	Catalogue.forcer_systeme("mise_a_mort", false)
	_banc.combat.coup_porte.connect(func(_c: Node, degats: int) -> void: _total += degats)
	_banc.combat.capacite_lancee.connect(func(c: Dictionary) -> void:
		_lancers.append([_banc.temps, c["id"], int(c["cout_mana"])]))
	for branche: Dictionary in Catalogue.arbre_talents()["branches"]:
		branche.erase("tenue")


# --- Le héros ------------------------------------------------------------------

func _equiper(profil: Dictionary, niveau: int, qualite := "rare") -> void:
	var p: Personnage = _banc.donnees.personnage
	p.perdre_les_niveaux()
	p.gagner_niveaux(niveau - 1)
	for emplacement in Catalogue.lister_emplacements():
		var id: String = profil["arme"]
		if emplacement["accepte"] != "arme":
			id = Catalogue.filtrer_objets(func(o: Dictionary) -> bool: return o["emplacement"] == emplacement["accepte"])[0]["id"]
		p.equipement.equiper_objet(emplacement["id"], Butin.cle(id, qualite, niveau))
	var talents: RefCounted = _banc.donnees.talents
	talents.arbres[talents.utilise].clear()
	talents.perdre_les_points()
	var points: int = POINTS[niveau]
	var restent: Array = profil["branches"].duplicate()
	while points > 0 and not restent.is_empty():
		for branche: String in restent.duplicate():
			if points > 0 and _un_point(talents, branche):
				points -= 1
			else:
				restent.erase(branche)
	while points > 0 and _un_point(talents, "tous"):
		points -= 1
	await _banc.images(5)
	p.restaurer_tout()


# Le premier talent de la branche, en partant du haut, qui prend encore un point.
func _un_point(talents: RefCounted, branche: String) -> bool:
	return talents.talents(branche).any(func(t: Dictionary) -> bool:
		return not t["id"] in _sans_talents and talents.pris_a_la_place(t["id"]) == "" and talents.mettre(t["id"]))


## Les sorts qui blessent et que cette arme permet.
func _sorts(arme: String) -> Array:
	var a_distance: bool = Catalogue.obtenir_objet(arme).get("combat", "") == "distance"
	return Catalogue.lister_capacites().filter(func(c: Dictionary) -> bool:
		if c.get("systeme", "arbre_talents") != "arbre_talents" or c["id"] == "coup_rapide" or c.has("remplace"):
			return false
		if not c.has("degats") and not c.has("facteur_degats"):
			return false
		if _sans_ultimes and float(c["delai_recharge"]) >= 90.0:
			return false
		return c.get("demande_arme", "") in ["", "distance" if a_distance else "contact"]) \
		.map(func(c: Dictionary) -> String: return c["id"])


# --- Une mesure ----------------------------------------------------------------

func _poser(arme: String, nombre: int, loin := 0.0) -> void:
	await _banc.vider(_banc.donnees.personnage.equipement.obtenir("arme").get_slice(":", 0))
	_places.clear()
	var centre := Vector3(0, 0, loin if loin > 0.0 else LOIN[arme])
	for ecart: Vector3 in [Vector3.ZERO] + GROUPE.slice(0, nombre - 1):
		var e := _banc.poser(centre + ecart)
		_places[e] = e.global_position
	await _banc.images(5)
	_banc.ciblage.choisir(_places.keys()[0])


# Personne ne bouge : ni recul, ni héros parti avec sa charge.
func _remettre() -> void:
	var talents: Node = _banc.combat.sorts_talents
	if talents != null and talents.en_charge():
		return
	for e: Node3D in _places:
		e.global_position = _places[e]
	_banc.joueur.global_position = BancCombat.SOL + Vector3.UP * 0.05
	_banc.joueur.cap = 0.0
	if _banc.ciblage.cible_actuelle() == null:
		_banc.ciblage.choisir(_places.keys()[0])


## Enchaîne [param ids] pendant [param duree] secondes, le premier prêt d'abord.
func _jouer(arme: String, nombre: int, ids: Array, avec_auto: bool, duree := DUREE, loin := 0.0, mana_infinie := true, vie := 0) -> Dictionary:
	await _poser(arme, nombre, loin)
	var p: Personnage = _banc.donnees.personnage
	_total = 0
	_lancers.clear()
	_banc.auto._attente = 0.0
	_banc.auto.set_physics_process(avec_auto)
	var debut := _banc.temps
	var occupe := 0
	var vide := -1.0
	while _banc.temps - debut < duree and (vie == 0 or _total < vie):
		_banc.auto.engagee = avec_auto
		if mana_infinie:
			p.restaurer_tout()
		elif vide < 0.0 and p.obtenir_mana() < 0.05 * p.obtenir_mana_max():
			vide = _banc.temps - debut
		for id: String in ids:
			if _banc.combat.lancer(id):
				break
		occupe += int(_banc.combat.en_action())
		await physics_frame
		_remettre()
	var tient := _banc.temps - debut
	_banc.auto.set_physics_process(false)
	var fin := _banc.temps
	while _banc.temps - fin < TRAINE:
		await physics_frame
		_remettre()
	_banc.auto.set_physics_process(true)
	var cycle := 0.0
	if _lancers.size() > 1:
		cycle = (_lancers[-1][0] - _lancers[0][0]) / (_lancers.size() - 1)
	return {"total": _total, "n": _lancers.size(), "cycle": cycle, "occupe": occupe / 60.0, "duree": tient, "vide": vide,
		"mana": _lancers.reduce(func(s: int, l: Array) -> int: return s + l[2], 0), "reste": p.obtenir_mana()}


func _mesurer(nom: String, niveau: int) -> void:
	var arme: String = PROFILS[nom]["arme"]
	await _equiper(PROFILS[nom], niveau)
	var p: Personnage = _banc.donnees.personnage
	print("\n### %s, niveau %d : %d de mana, %d de vie, talents %s" % [nom, niveau, p.obtenir_mana_max(), p.obtenir_pv_max(),
		_banc.donnees.talents.vers_dictionnaire()["rangs"]])
	var normale: Dictionary = await _jouer(arme, 1, [], true)
	var repere: float = normale["total"] / DUREE
	print("| Sort | Une cible | Cinq cibles | Attente vraie (s) | Occupé (s) | Mana | Portée (m) | Seul, par s | × normales | Avec, par s | × normales | Cinq, × normales |")
	print("|---|---|---|---|---|---|---|---|---|---|---|---|")
	print("| Attaques normales | | | | | 0 | | %d | 1,00 | %d | 1,00 | |" % [repere, repere])
	var valeurs := {}
	for id: String in _sorts(arme):
		var essais := [0.0, 1.3, 3.5] if id == "tir_en_eventail" else [6.0] if arme == "baton" and Catalogue.obtenir_capacite(id)["effet"] in ["projectile", "eclair"] else [0.0]
		for loin: float in essais:
			var un := await _jouer(arme, 1, [id], false, DUREE, loin)
			if un["n"] == 0:
				print("| %s | ne part pas |" % id)
				continue
			var cinq := await _jouer(arme, 5, [id], false, DUREE, loin)
			var avec := await _jouer(arme, 1, [id], true)
			var coup: float = float(un["total"]) / un["n"]
			var par_s: float = coup / maxf(un["cycle"], 0.1)
			var groupe: float = float(cinq["total"]) / maxi(cinq["n"], 1)
			valeurs[id] = coup / maxf(un["occupe"] / un["n"], 0.1)
			var su: bool = p.sorts.connait(id)
			print("| %s%s%s | %d | %d | %.2f | %.2f | %d | %s | %d | %.2f | %d | %.2f | %.2f |" % [_banc.donnees.capacite(id)["nom"],
				" (à %.1f m)" % loin if id == "tir_en_eventail" and loin > 0.0 else "", "" if su else " (pas appris)", coup, groupe, un["cycle"], un["occupe"] / un["n"],
				un["mana"] / un["n"], _banc.donnees.capacite(id).get("portee", _banc.donnees.capacite(id).get("rayon", 0)), par_s, par_s / repere,
				avec["total"] / DUREE, avec["total"] / DUREE / repere, groupe / maxf(cinq["cycle"], 0.1) / repere])
	var ids := valeurs.keys().filter(func(id: String) -> bool: return p.sorts.connait(id))
	ids.sort_custom(func(a: String, b: String) -> bool: return valeurs[a] > valeurs[b])
	for nombre: int in [1, 5]:
		var fond := await _jouer(arme, nombre, ids, true, 40.0)
		print("Tout enchaîné, mana sans fin, %d cible(s) : %d par s, %.2f × les attaques normales sur une cible ; %.0f de mana par s (%.1f %% de la barre)" % [nombre,
			fond["total"] / 40.0, fond["total"] / 40.0 / repere, fond["mana"] / 40.0, 100.0 * fond["mana"] / 40.0 / p.obtenir_mana_max()])
	var vrai := await _jouer(arme, 1, ids, true, COMBAT_LONG, 0.0, false)
	print("Tout enchaîné, vraie mana, 90 s : %d par s ; barre vide %s ; il reste %d" % [vrai["total"] / COMBAT_LONG,
		"jamais" if vrai["vide"] < 0.0 else "à %.0f s" % vrai["vide"], vrai["reste"]])
	var sobre := await _jouer(arme, 1, ids.slice(0, 2), true, COMBAT_LONG, 0.0, false)
	print("Deux sorts seulement (%s), vraie mana, 90 s : %d par s ; barre vide %s ; il reste %d" % [", ".join(ids.slice(0, 2)), sobre["total"] / COMBAT_LONG,
		"jamais" if sobre["vide"] < 0.0 else "à %.0f s" % sobre["vide"], sobre["reste"]])
	await _gardien(nom, niveau, ids)


## Une cible solide : un gardien des îles, sa vraie vie, sans qu'il se défende. Elle est
## réglée pour « combat_s » secondes face au héros moyen en objets rares.
func _gardien(nom: String, niveau: int, ids: Array) -> void:
	var arme: String = PROFILS[nom]["arme"]
	var voulu := float(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))["combat_s"])
	for qualite: String in ["rare", "legendaire"]:
		await _equiper(PROFILS[nom], niveau, qualite)
		var vie := VieSelonNiveau.vie_pour(_banc.joueur, voulu, "rare")
		var normales := await _jouer(arme, 1, [], true, 60.0, 0.0, false, vie)
		var tout := await _jouer(arme, 1, ids, true, 60.0, 0.0, false, vie)
		print("Gardien (%d de vie, réglé pour %.0f s), équipement %s : attaques normales seules %.1f s, tout enchaîné %.1f s" % [
			vie, voulu, qualite, normales["duree"], tout["duree"]])


## Trois joueurs, deux minutes, la vraie mana. « Sans faute » lance tout dès que c'est prêt.
## « Joue bien » aussi, et réussit une esquive parfaite toutes les 10 s. « Moyen » n'attaque
## que 53 % du temps (« part_reelle », vie_selon_niveau.json), par périodes de 6 s.
func _deux_minutes(nom: String, niveau: int) -> void:
	var arme: String = PROFILS[nom]["arme"]
	await _equiper(PROFILS[nom], niveau)
	var p: Personnage = _banc.donnees.personnage
	var ids := _sorts(arme).filter(func(id: String) -> bool: return p.sorts.connait(id))
	ids.sort_custom(func(a: String, b: String) -> bool: return _force_entiere(a) > _force_entiere(b))
	print("\n### %s, niveau %d, deux minutes : %d de mana, sorts %s" % [nom, niveau, p.obtenir_mana_max(), ids])
	for joueur: String in ["sans faute", "joue bien", "moyen"]:
		await _poser(arme, _cibles)
		p.restaurer_tout()
		_total = 0
		_lancers.clear()
		_banc.auto._attente = 0.0
		var debut := _banc.temps
		var vide := -1.0
		var a_sec := 0       # images sous 5 % de la barre
		var beaux_gestes := 0
		var minute := 0
		while _banc.temps - debut < 120.0:
			var t := _banc.temps - debut
			var attaque := joueur != "moyen" or fmod(t, 6.0) < 6.0 * float(VieSelonNiveau.reglage("part_reelle"))
			_banc.auto.engagee = attaque
			_banc.auto.set_physics_process(attaque)
			var a_bout := p.obtenir_mana() < 0.05 * p.obtenir_mana_max()
			a_sec += int(a_bout)
			if a_bout and vide < 0.0:
				vide = t
			if joueur == "joue bien" and t >= 10.0 * (beaux_gestes + 1):
				beaux_gestes += 1
				var rendue: Node = _banc.combat.get_node_or_null("ManaDesSorts")
				if rendue != null:
					rendue.rendre("esquive_parfaite")
			if minute == 0 and t >= 60.0:
				minute = _total
			if attaque:
				for id: String in ids:
					if _banc.combat.lancer(id):
						break
			await physics_frame
			_remettre()
		_banc.auto.set_physics_process(true)
		print("%s, %d, %s : %d par s sur 120 s, %d sur la première minute ; barre vide %s, à sec %d %% du temps" % [nom, niveau, joueur,
			_total / 120.0, minute / 60.0, "jamais" if vide < 0.0 else "à %.0f s" % vide, roundi(100.0 * a_sec / 7200.0)])


func _force_entiere(id: String) -> int:
	var c: Dictionary = _banc.donnees.capacite(id)
	if c.has("facteur_degats"):  # le Géant renforce tout le reste : d'abord lui
		return 1000000
	return int(c["degats"]) * int(c.get("par_ennemi", c.get("nombre", 1)))


## Le talent de force que quatre points d'Économe remplacent.
const FORCE_CONTRE_ECONOME := {"arc": "pointes_affutees", "epee": "lame_lourde", "baton": "feu_ardent"}


func _balayer(nom: String, niveau: int) -> void:
	var arme: String = PROFILS[nom]["arme"]
	var mana: Dictionary = load("res://scripts/mana_des_sorts.gd").reglages()
	var ou: String = load("res://scripts/force_des_sorts.gd").colonne_de(arme)
	var talents: RefCounted = _banc.donnees.talents
	for econome: bool in _economes:
		await _equiper(PROFILS[nom], niveau)
		talents._rangs.erase("econome")
		if econome:
			talents._rangs.erase(FORCE_CONTRE_ECONOME[nom])
			talents._rangs["econome"] = _rangs_d_econome
		talents._accorder()
		await _banc.images(3)
		var ids := _sorts(arme).filter(func(id: String) -> bool: return _banc.donnees.personnage.sorts.connait(id))
		ids.sort_custom(func(a: String, b: String) -> bool: return _force_entiere(a) > _force_entiere(b))
		for essai: String in _grille:
			var n := essai.split(":")
			mana["par_arme"][ou] = {"prix": float(n[0]), "retour": float(n[1])}
			mana["rendue"]["esquive_parfaite"] = float(n[2])
			var dit := []
			for gestes: bool in [false, true]:
				var b := await _combat_de_deux_minutes(arme, ids, gestes)
				dit.append("%d par s, vide %s" % [b["force"], "jamais" if b["vide"] < 0.0 else "%.0f s" % b["vide"]])
			print("GRILLE %s %d %s prix %s retour %s esquive %s | sans faute : %s | joue bien : %s" % [
				nom, niveau, "AVEC econome (%d rangs)" % _rangs_d_econome if econome else "sans econome", n[0], n[1], n[2], dit[0], dit[1]])


func _combat_de_deux_minutes(arme: String, ids: Array, gestes: bool) -> Dictionary:
	await _poser(arme, _cibles)
	var p: Personnage = _banc.donnees.personnage
	p.restaurer_tout()
	_total = 0
	_banc.auto._attente = 0.0
	var debut := _banc.temps
	var vide := -1.0
	var faits := 0
	while _banc.temps - debut < 120.0:
		var t := _banc.temps - debut
		_banc.auto.engagee = true
		if vide < 0.0 and p.obtenir_mana() < 0.05 * p.obtenir_mana_max():
			vide = t
		if gestes and t >= 10.0 * (faits + 1):
			faits += 1
			_banc.combat.get_node("ManaDesSorts").rendre("esquive_parfaite")
		for id: String in ids:
			if _banc.combat.lancer(id):
				break
		await physics_frame
		_remettre()
	return {"force": _total / 120.0, "vide": vide}
