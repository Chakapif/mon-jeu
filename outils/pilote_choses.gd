extends RefCounted
## =============================================================================
## pilote_choses.gd — Les étapes en chemin, faites pour de vrai par le pilote de l'alpha
## =============================================================================
## Couper du bois, casser de la pierre, rebâtir l'étal, refermer le mur, bâtir un toit… Ces étapes se
## laissaient (en_chemin.gd) ; elles deviennent obligatoires. Une fonction par étape, dans ETAPES. Rien
## que les touches et la souris du joueur : clic droit sur un tronc, un rocher ou ce qui est cassé, H pour
## construire. Ce qui est lu dans le jeu est ce qu'un joueur voit : où sont les arbres, ce que dit l'aperçu.
## Vrai si l'étape a passé ; sinon le pilote fait comme avant (il la laisse).

const Arbres := preload("res://scripts/arbres.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const ETAPES := {
	"02_la_porte/point": "_point",
	"02_la_porte/os_des_morts": "_os_des_morts",
	"04_le_phare/canon": "_canon",
	"08_le_chien_de_la_porte/geant": "_geant",
	"08_le_chien_de_la_porte/enchanter": "_enchanter",
	"08_le_chien_de_la_porte/gnipa": "_gnipa",
	"09_le_roi_sans_couronne/trone": "_trone",
	"09_le_roi_sans_couronne/toit": "_toit",
	"09_le_roi_sans_couronne/rocher": "_rocher",
	"10_les_dix_vagues/mercenaires": "_mercenaires",
	"10_les_dix_vagues/etal": "_etal",
	"12_le_visiteur/forge": "_forge",
	"12_le_visiteur/breche": "_breche",
	"12_le_visiteur/maison": "_maison",
	"14_vorndrak/longue_vue": "_longue_vue",
	"15_celle_qui_attendait/oeuf": "_oeuf",
	"15_celle_qui_attendait/sorcier": "_sorcier",
	"15_celle_qui_attendait/tour": "_tour",
	"16_les_cinq_prisonniers/dragon": "_dragon",
	# Skydown, écrites sur la description de l'agent des lieux reliés, avant le code du jeu.
	"08_le_chien_de_la_porte/lances": "_abattre",
	"09_le_roi_sans_couronne/epees": "_abattre",
	"09_le_roi_sans_couronne/fosse": "_abattre",
	"11_la_nuit_du_grand_siege/abbaye": "_abattre",
	"12_le_visiteur/pierres": "_abattre",
	"13_la_dame_du_lac/montreur": "_montreur",
}
const RECOLTE_M := 160.0   # il ne va pas chercher plus loin

var p            # le pilote (pilote_alpha.gd)
var _der
var _cle := ""
var _rates := {} # arbre ou rocher -> fois où rien n'est venu


func _init(pilote) -> void:
	p = pilote


## Dans une partie, seulement celles dont l'essai court est vert ; les autres se laissent, comme avant.
const PROUVEES := ["12_le_visiteur/forge", "12_le_visiteur/breche", "12_le_visiteur/maison",  # 047532
	"08_le_chien_de_la_porte/geant", "08_le_chien_de_la_porte/enchanter", "10_les_dix_vagues/etal",  # 047590
	"02_la_porte/os_des_morts", "04_le_phare/canon", "08_le_chien_de_la_porte/gnipa", "09_le_roi_sans_couronne/rocher",  # 047680
	"09_le_roi_sans_couronne/trone", "15_celle_qui_attendait/tour",  # 047756
	"10_les_dix_vagues/mercenaires", "16_les_cinq_prisonniers/dragon",  # 048084, 048108
	"15_celle_qui_attendait/oeuf", "15_celle_qui_attendait/sorcier",  # 048168
	"14_vorndrak/longue_vue", "09_le_roi_sans_couronne/toit",  # 048267, 048301
	"08_le_chien_de_la_porte/lances", "09_le_roi_sans_couronne/epees", "09_le_roi_sans_couronne/fosse",  # 048186
	"11_la_nuit_du_grand_siege/abbaye", "13_la_dame_du_lac/montreur",
	"12_le_visiteur/pierres"]  # 048365


func sait(cle: String) -> bool:
	# « choses=<étape>,<étape> » sur la ligne de commande : celles qu'un essai joue dans une vraie quête.
	# « etapes=toutes » : la preuve de Skydown, il les joue toutes, vertes ou non.
	for mot in OS.get_cmdline_user_args():
		if mot == "etapes=toutes":
			return ETAPES.has(cle)
		if mot.begins_with("choses=") and cle in mot.substr(7).split(","):
			return ETAPES.has(cle)
	return cle in PROUVEES and ETAPES.has(cle)


func faire(der, etape: Dictionary, cle: String) -> bool:
	_der = der
	_cle = cle
	var depuis: float = p._temps
	_noter("il la fait")
	await call(ETAPES[cle], etape)
	await p._attendre(0.3)
	_noter("%s en %d s" % ["faite" if vraiment(cle, etape) else ("LAISSÉE par le jeu" if _finie() else "PAS faite"), roundi(p._temps - depuis)])
	return _finie()


## Faite, et pas seulement laissée par l'histoire (« passe:… » = laissé ; un choix : la première option).
func vraiment(cle: String, etape: Dictionary) -> bool:
	if _der.cle_de_l_etape() == cle:
		return false
	var memoire = _der.memoire()
	if etape.get("type") == "choisir":
		return str(memoire.valeur("choix:" + str(etape.get("choix", "")), "")) == str(etape["options"][0]["id"])
	return str(memoire.valeur("passe:" + cle, "")) != "laissé"


func _finie() -> bool:
	return _der.cle_de_l_etape() != _cle


func _arret() -> bool:
	return _finie() or p._fini_sur_mort or p._a_terre or not p._heros_la()


func _noter(quoi: String) -> void:
	p._noter("chose %s : %s" % [_cle, quoi])


# --- Les gestes ------------------------------------------------------------------------------

func _sac(objet: String) -> int:
	return p._joueur_commun.inventaire.compter(objet)


func _loin(point: Vector3) -> float:
	return Vector2(point.x - p._joueur.global_position.x, point.z - p._joueur.global_position.z).length()


## Tourne la vue vers [param point], comme avec A et D.
func _regarder(point: Vector3) -> void:
	var depuis: float = p._temps
	while p._temps - depuis < 3.0 and p._heros_la():
		if p._orienter(point - p._joueur.global_position):
			break
		await p.physics_frame
	p._lacher_les_pivots()
	await p._attendre(0.15)


## Un clic à l'endroit de l'écran où est [param point] ; faux s'il n'est pas à l'écran.
func _cliquer(point: Vector3, bouton := MOUSE_BUTTON_RIGHT, sans_bruit := false) -> bool:
	if not p._heros_la() or p._camera.is_position_behind(point):
		return false
	var ou: Vector2 = p._camera.unproject_position(point)
	if not _ecran().has_point(ou):
		if sans_bruit:
			return false
		_noter("%s n'est pas à l'écran (%s dans %s)" % [p._arrondi(point), ou.round(), _ecran().size])
		return false
	await p._clic(ou, bouton)
	return true


## L'image du jeu, pas la fenêtre : sans écran, elle fait 64 points de côté (047460, aucun clic ne partait).
func _ecran() -> Rect2:
	return p.root.get_visible_rect()


func _metier(nom: String) -> Node:
	for m: Node in p.get_nodes_in_group("metiers"):
		if m.name == nom:
			return m
	return null


## Coupe des arbres (« buche ») ou casse des rochers (« pierre ») jusqu'à en avoir [param combien].
func _recolter(objet: String, combien: int, limite: float) -> bool:
	var metier := _metier("Bucheron" if objet == "buche" else "Mineur")
	if metier == null:
		_noter("pas de métier pour « %s »" % objet)
		return false
	var depuis: float = p._temps
	while _sac(objet) < combien and p._temps - depuis < limite and not _arret():
		await p._se_defendre(null)
		if _arret():
			break
		var quoi := _le_plus_proche(metier)
		if quoi == null:
			_noter("rien à prendre à moins de %d m (« %s »)" % [roundi(RECOLTE_M), objet])
			return false
		var id: int = quoi.get_instance_id()
		var rayon: float = Arbres.rayon_tronc(quoi)
		if _loin(quoi.global_position) > rayon + 1.4:
			await p._aller_vers(quoi, rayon + 1.2, maxf(20.0, _loin(quoi.global_position) / 3.0))
		if _arret() or not is_instance_valid(quoi):
			continue
		var avant := _sac(objet)
		await _regarder(quoi.global_position)
		for haut: float in [1.0, 0.5, 1.6]:
			if await _cliquer(quoi.global_position + Vector3.UP * haut):
				await p._attendre(0.3)
			if metier.coupe_en_cours():
				break
		var debut: float = p._temps
		while metier.coupe_en_cours() and p._temps - debut < 20.0 and p._heros_la():
			await p._attendre(0.2)
		await p._attendre(0.6)
		if _sac(objet) == avant:
			_rates[id] = int(_rates.get(id, 0)) + 1
			if int(_rates[id]) == 2:
				_noter("%s en %s ne donne rien (à %.1f m, rayon %.1f) : un autre" % [quoi.name, p._arrondi(quoi.global_position), _loin(quoi.global_position), rayon])
		else:
			_noter("%s : %d → %d (il en faut %d)" % [objet, avant, _sac(objet), combien])
	return _sac(objet) >= combien


func _le_plus_proche(metier: Node) -> StaticBody3D:
	var tous: Array = []
	for n: Node in p.current_scene.find_children(str(metier.debut_du_nom) + "*", "StaticBody3D", true, false):
		if Arbres.est_debout(n) and Arbres.est_dessine(n) and int(_rates.get(n.get_instance_id(), 0)) < 2 and _loin(n.global_position) < RECOLTE_M \
				and absf(n.global_position.y - p._joueur.global_position.y) < 12.0 and not metier._coupes.has(n):
			tous.append(n)
	tous.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _loin(a.global_position) < _loin(b.global_position))
	for n: StaticBody3D in tous.slice(0, 25):
		if p._plus_proche_vivant(n.global_position) > 14.0 and p._on_y_va_a_pied(n.global_position):
			return n
	return null


## Ce qui se répare d'un clic droit (a_reparer.gd) avec [param objet], là où il manque quelque chose.
func _a_reparer(objet: String, pres_de: Vector3) -> Area3D:
	var mieux: Area3D = null
	for n: Node in p.current_scene.find_children("*", "Area3D", true, false):
		if n.get("quoi") is Dictionary and n.quoi.get("objet") == objet and n.quoi.has("combien") and int(n.quoi["combien"].call()) > 0:
			if mieux == null or n.global_position.distance_to(pres_de) < mieux.global_position.distance_to(pres_de):
				mieux = n
	return mieux


## Des points à cliquer sur une place à réparer, repère de la place : le milieu, puis de part et d'autre, plus haut
## et plus bas ; ceux du bas, à hauteur d'homme, d'abord après le milieu.
func _points_de(place: Area3D, _ici: Vector3) -> Array[Vector3]:
	var t: Vector3 = place.taille
	var long := Vector3.RIGHT if t.x >= t.z else Vector3.BACK
	var points: Array[Vector3] = [Vector3.ZERO, Vector3.UP * 0.6, Vector3.DOWN * 0.6]
	for haut: float in [-t.y / 2.0 + 1.2, -t.y / 2.0 + 2.2, -t.y / 2.0 + 0.5, 0.0]:
		for cote: float in [0.0, 0.25, -0.25, 0.42, -0.42]:
			points.append(long * maxf(t.x, t.z) * cote + Vector3.UP * haut)
	return points


## De face, à deux mètres et demi du bord, du côté de [param pres_de] ; à chaque essai, un peu à côté.
func _reculer_devant(place: Area3D, pres_de: Vector3, essai: int) -> void:
	var t: Vector3 = place.taille
	var mince := Vector3.BACK if t.x >= t.z else Vector3.RIGHT
	var long := Vector3.RIGHT if t.x >= t.z else Vector3.BACK
	var cote := 1.0 if place.to_local(Vector3(pres_de.x, place.global_position.y, pres_de.z)).dot(mince) >= 0.0 else -1.0
	var ou: Vector3 = place.to_global(mince * cote * (minf(t.x, t.z) / 2.0 + 2.5) + long * [0.0, 1.8, -1.8][essai % 3])
	var balise := Node3D.new()
	p._scene.add_child(balise)
	balise.global_position = Vector3(ou.x, p._joueur.global_position.y, ou.z)
	await p._longer_les_chemins(balise, 0.7, 45.0)
	if is_instance_valid(balise):
		balise.queue_free()


func _du_cote_de(place: Area3D, pres_de: Vector3) -> bool:
	var mince := Vector3.BACK if place.taille.x >= place.taille.z else Vector3.RIGHT
	var ici: float = place.to_local(p._joueur.global_position).dot(mince)
	return ici * place.to_local(Vector3(pres_de.x, place.global_position.y, pres_de.z)).dot(mince) > 0.0 and absf(ici) > 0.5


func _reparer(objet: String, pres_de: Vector3, limite: float) -> void:
	var depuis: float = p._temps
	var essais := 0
	while p._temps - depuis < limite and not _arret():
		var place := _a_reparer(objet, pres_de)
		if place == null:
			await p._attendre(1.0)
			continue
		var combien := int(place.quoi["combien"].call())
		if _sac(objet) < combien:
			_noter("%s : il faut %d « %s », il en a %d" % [place.quoi["nom"], combien, objet, _sac(objet)])
			if not await _recolter(objet, combien, 300.0):
				return
			continue
		if not place.a_portee():
			await p._aller_vers(place, 2.0, maxf(20.0, _loin(place.global_position) / 3.0))
		await p._se_defendre(null)
		if _arret():
			return
		# Le mur se referme depuis la cour : de dehors, le héros resterait dehors, et la carte des chemins du jeu
		# passe encore par l'ancien trou tant que la partie n'est pas rouverte (051430).
		if objet == "pierre" or essais > 0:
			await _reculer_devant(place, pres_de, essais)
			if objet == "pierre" and not _du_cote_de(place, pres_de) and essais < 3:
				essais += 1
				_noter("%s : pas encore du bon côté, héros en %s" % [place.quoi["nom"], p._arrondi(p._joueur.global_position)])
				continue
		await _regarder(place.global_position)
		# Le milieu d'abord, puis d'autres points de la place : un pan tombé tout entier est un trou, le clic
		# passe au travers ou s'arrête sur un reste de mur (050143, quinze pierres en poche, un quart d'heure).
		var ici: Vector3 = place.to_local(p._joueur.global_position)
		for point: Vector3 in _points_de(place, ici):
			await _cliquer(place.to_global(point), MOUSE_BUTTON_RIGHT, true)
			await p._attendre(0.3)
			if place.en_cours() or _finie():
				break
		if not place.en_cours() and not _finie():
			essais += 1
			_noter("%s : le clic ne prend pas, essai %d (à portée %s, « %s », héros en %s, place en %s, %s m)" % [place.quoi["nom"], essais, place.a_portee(),
				place.raison_du_refus(), p._arrondi(p._joueur.global_position), place.global_position.snappedf(0.1), place.taille])
		while is_instance_valid(place) and place.en_cours() and p._heros_la():
			await p._attendre(0.2)
		await p._attendre(0.5)


# --- Les étapes ------------------------------------------------------------------------------

## Quête 10 : payer Thibault. Trop pauvre (ou il ne prend pas) : dire à Roland qu'on s'en passe.
## « sans_mercenaires=1 » : il les refuse tout de suite, comme un joueur avare ; Thibault meurt alors dans la brèche.
## « sans_or=1 » : essai d'un joueur ruiné. Sa bourse est vidée juste avant de parler à Thibault, et c'est écrit : il doit pouvoir continuer.
func _mercenaires(_etape: Dictionary) -> void:
	if "sans_or=1" in OS.get_cmdline_user_args():
		_noter("ESSAI SANS OR : bourse vidée (%d pièces avant)" % p._joueur_commun.inventaire.pieces)
		p._joueur_commun.inventaire.pieces = 0
	for qui: String in (["roland", "roland"] if "sans_mercenaires=1" in OS.get_cmdline_user_args() else ["thibault", "thibault", "roland"]):
		if _arret():
			return
		var lui: Node3D = p._pnj(load("res://scripts/histoire/recit.gd").pnj_de(qui))
		if lui == null:
			_noter("%s n'est pas là" % qui)
			continue
		var or_avant: int = p._joueur_commun.inventaire.pieces
		await p._parler(lui, {"notes": []})
		await p._fermer_le_dialogue()
		await p._attendre(1.0)
		_noter("parlé à %s : bourse %d → %d" % [qui, or_avant, p._joueur_commun.inventaire.pieces])


## Quête 10 : six bûches, et l'étal d'Isaure se rebâtit. Les arbres sont devant les murs.
func _etal(etape: Dictionary) -> void:
	await _reparer("buche", _lieu(etape), 420.0)


## Quête 12 : des pierres, et le mur fendu se referme.
func _breche(etape: Dictionary) -> void:
	var place := _a_reparer("pierre", _lieu(etape))
	var ou := place.global_position if place != null else Vector3.INF
	await _reparer("pierre", _lieu(etape), 540.0)
	if _finie() and ou != Vector3.INF:
		p._mur_referme(ou)


## Quête 12 : H, un plancher, un lit dessus. Les bûches sont données au début.
func _maison(etape: Dictionary) -> void:
	var chantier: Node3D = p.current_scene.find_child("Construction", true, false)
	if chantier == null:
		_noter("pas de construction sur cette carte")
		return
	if _sac("buche") < 6 and not await _recolter("buche", 6, 300.0):
		return
	for fois in 4:  # hors des murs d'abord : dans la cour, « Trop près du château » (051089)
		await p._aller_au_point(_lieu(etape), 4.0)
		if _arret() or _loin(_lieu(etape)) < 9.0:
			break
	await p._se_defendre(null)
	for essai in 4:
		if _arret():
			return
		if not chantier.actif():
			await p._appuyer(KEY_H)
			await p._attendre(0.3)
		if not chantier.actif():
			_noter("H n'ouvre pas la construction")
			await p._attendre(1.0)
			continue
		if p._curieux != null and essai == 0:
			await p._curieux.maison_d_une_case(chantier)
			if chantier.actif():
				await p._appuyer(KEY_H)
			await p._attendre(1.0)
			continue
		var sol: Variant = await _poser(chantier, KEY_1, "sol", Vector3.INF)
		if sol != null:
			await _poser(chantier, KEY_5, "lit", sol)
		if chantier.actif():
			await p._appuyer(KEY_H)
		await p._attendre(1.0)
		if not _finie():
			await p._aller_au_point(p._joueur.global_position + Vector3(9.0, 0.0, 0.0).rotated(Vector3.UP, essai * 1.7), 2.0)


## Montre des places à la souris, autour de lui, jusqu'à ce que l'aperçu soit vert, et clique.
## Rend le milieu de la case, ou null.
func _poser(chantier: Node3D, touche: Key, nom: String, ici: Vector3) -> Variant:
	await p._appuyer(touche)
	await p._attendre(0.2)
	if chantier.piece != nom:
		_noter("la touche ne choisit pas « %s » mais « %s »" % [nom, chantier.piece])
		return null
	var dits := {}
	var avant: int = chantier.maison.plan.pieces.size()
	for tour in 8:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, TAU * tour / 8.0)
		await _regarder(ici if ici != Vector3.INF else p._joueur.global_position + sens * 6.0)
		# Sur une pente, le plancher est plus haut que le sol cliqué : plusieurs hauteurs, sinon la souris tombe
		# sur la case d'à côté (« Il faut un sol en dessous », quatre fois de suite, 051089).
		for loin: float in ([5.0, 7.0, 4.0] if ici == Vector3.INF else [0.0, 0.35, 0.7, 1.1, -0.3]):
			var point: Vector3 = p._au_sol(p._joueur.global_position + sens * loin) if ici == Vector3.INF else ici + Vector3.UP * loin
			if p._camera.is_position_behind(point):
				continue
			p._souris(p._camera.unproject_position(point))
			for i in 4:
				await p.physics_frame
			if chantier._vise == null or chantier._raison != "":
				dits["rien sous la souris" if chantier._vise == null else chantier._raison] = true
				continue
			var milieu: Vector3 = Plan.centre(chantier._vise)
			await _cliquer(point, MOUSE_BUTTON_LEFT)
			await p._attendre(0.3)
			if chantier.maison.plan.pieces.size() > avant:
				_noter("« %s » posé en %s" % [nom, p._arrondi(milieu)])
				milieu.y = point.y + 0.15
				return milieu
			dits["cliqué, rien de posé"] = true
		if ici != Vector3.INF:
			await p._appuyer(KEY_R)  # le lit tourne : un autre côté est peut-être libre
	_noter("« %s » : aucune place (%s)" % [nom, " ; ".join(PackedStringArray(dits.keys()))])
	return null


func _lieu(etape: Dictionary) -> Vector3:
	var l: Array = etape.get("lieu", [0, 0, 0])
	return Vector3(float(l[0]), 0.0, float(l[2]))


## Clic droit sur ce qui répond « a_portee() » (enclume, œuf, canon, rocher, dragon), ou F.
func _se_servir_de(quoi: Node3D, approche: float, fait: Callable, haut := 0.6) -> bool:
	for essai in 5:
		if _arret() or not is_instance_valid(quoi):
			return is_instance_valid(quoi) and bool(fait.call())
		await p._se_defendre(null)
		if not quoi.a_portee():
			await p._aller_vers(quoi, approche, maxf(20.0, _loin(quoi.global_position) / 3.0))
		if _arret() or not is_instance_valid(quoi):
			continue
		await _regarder(quoi.global_position)
		if essai % 2 == 0:
			await _cliquer(quoi.global_position + Vector3.UP * haut)
		else:
			await p._appuyer(KEY_F)
		await p._attendre(0.6)
		if bool(fait.call()) or _finie():
			return true
	_noter("%s ne répond pas (à %.1f m, à portée %s%s)" % [quoi.name if is_instance_valid(quoi) else "?", _loin(quoi.global_position) if is_instance_valid(quoi) else -1.0,
		quoi.a_portee() if is_instance_valid(quoi) else false, ", « %s »" % quoi.raison_du_refus() if is_instance_valid(quoi) and quoi.has_method("raison_du_refus") else ""])
	return false


func _au_script(fin: String) -> Node3D:
	return p._noeud_au_script(fin)


func _clic_bouton(b: Control) -> void:
	await p._clic(b.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await p._attendre(0.3)


## Dans le sac ouvert, un clic droit sur l'objet dont la clé commence par [param debut].
func _porter(debut: String) -> bool:
	var hud: Node = p._hud()
	if hud == null:
		return false
	await p._appuyer(KEY_B)
	await p._attendre(0.3)
	var pris := false
	for c: Node in hud.grille_objets.get_children():
		if c is Control and str(c.get("cle")).begins_with(debut):
			await p._clic((c as Control).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
			await p._attendre(0.3)
			pris = true
			break
	await p._appuyer(KEY_B)
	await p._attendre(0.2)
	return pris


## Le lieu de la fiche, tout simplement (le trône, au fond de la grande salle).
func _y_aller(etape: Dictionary) -> void:
	for rayon: float in [2.0, 1.5]:
		await _marcher(_haut(etape), rayon, 120.0)
		await p._attendre(1.0)
		if _arret():
			return


## Comme _aller_au_point, mais à la hauteur dite : dans une tour, sur un toit.
func _marcher(ou: Vector3, rayon: float, limite: float) -> bool:
	var balise := Node3D.new()
	p._scene.add_child(balise)
	balise.global_position = ou
	var depuis: float = p._temps
	while p._temps - depuis < limite and not _arret() and balise.global_position.distance_to(p._joueur.global_position) > rayon + 0.6:
		await p._aller_vers(balise, rayon, 25.0)
		await p._se_defendre(null)
	var la: bool = p._heros_la() and balise.global_position.distance_to(p._joueur.global_position) <= rayon + 1.5
	if is_instance_valid(balise):  # partie avec l'ancienne carte
		balise.queue_free()
	return la


## Un colimaçon (escalier_colimacon.gd) : ses points, un tous les 20 degrés, au milieu de la marche, au pas.
func _gravir(escalier: Node3D) -> bool:
	var milieu := (float(escalier.rayon_interieur) + float(escalier.rayon_sortie)) / 2.0
	await _marcher(escalier.to_global(escalier.point(0.0, milieu)), 1.0, 90.0)
	p._touche(KEY_SHIFT, true)
	var rates := 0
	var angle := 0.0
	while angle <= float(escalier.angle_total) and rates < 6 and not _arret():
		var vise: Vector3 = escalier.to_global(escalier.point(angle, milieu))
		if await _pas(vise, 0.6, 5.0):
			rates = 0
			angle += 20.0
			continue
		rates += 1
		await p._appuyer(KEY_SPACE)
		await p._attendre(0.4)
		angle = maxf(angle - 20.0, 0.0)  # glissé : il reprend un point plus bas
	p._touche(KEY_SHIFT, false)
	p._touche(KEY_W, false)
	p._lacher_les_pivots()
	var monte: float = p._joueur.global_position.y - escalier.global_position.y if p._heros_la() else 0.0
	_noter("escalier : monté de %.1f m sur %.1f" % [monte, escalier.hauteur])
	return monte > float(escalier.hauteur) - 1.5


## W tenu vers ce point, tout près ; faux s'il n'y est pas en [param limite] secondes.
func _pas(vise: Vector3, rayon: float, limite: float) -> bool:
	var depuis: float = p._temps
	while p._temps - depuis < limite and not _arret():
		if _loin(vise) < rayon and absf(vise.y - p._joueur.global_position.y) < 1.6:
			return true
		p._touche(KEY_W, true)
		p._orienter(vise - p._joueur.global_position)
		await p.physics_frame
	p._touche(KEY_W, false)
	return false


func _escalier_de(batiment: Node) -> Node3D:
	for n: Node in batiment.find_children("*", "Node3D", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("escalier_colimacon.gd"):
			return n
	return null


## Le bâtiment ouvert le plus proche de ce point.
func _batiment_pres_de(ou: Vector3) -> Node3D:
	var mieux: Node3D = null
	for n: Node in p.get_nodes_in_group("batiments_ouverts"):
		if n is Node3D and (mieux == null or n.global_position.distance_to(ou) < mieux.global_position.distance_to(ou)):
			mieux = n
	return mieux


## Entre par la porte, puis monte jusqu'en haut.
func _monter_dans(batiment: Node3D) -> bool:
	if batiment == null:
		return false
	var escalier := _escalier_de(batiment)
	if escalier == null:
		return false
	await _marcher(batiment.devant(), 1.5, 150.0)
	await p._ouvrir_une_porte_proche()
	return await _gravir(escalier)


func _haut(etape: Dictionary) -> Vector3:
	var l: Array = etape.get("lieu", [0, 0, 0])
	return Vector3(float(l[0]), float(l[1]), float(l[2]))


## Il attend d'être retombé après un vol (tremplin, canon).
func _se_poser() -> void:
	var depuis: float = p._temps
	await p._attendre(1.5)
	while p._temps - depuis < 60.0 and p._heros_la() and not p._joueur.is_on_floor():
		await p._attendre(0.5)


## Quête 2 : N, un point de talent.
func _point(_etape: Dictionary) -> void:
	for essai in 3:
		await p._placer_les_points(true)
		await p._attendre(0.6)
		if _arret():
			return


## Quête 2 : un corps fouillé (F), puis un clic droit dessus, et la part choisie.
## Depuis #2005 (pre-alpha-2), les os d'un mort sont dans son butin : le fouiller suffit, rien ne se dépèce.
func _os_des_morts(etape: Dictionary) -> void:
	var equarrisseur := _metier("Equarrisseur")
	if equarrisseur == null:
		return
	var os_au_butin := equarrisseur.has_method("os_a_prendre")
	await p._ramasser_autour(60.0)
	var depuis: float = p._temps
	while p._temps - depuis < 150.0 and not _arret():
		var corps: Node3D = null
		for e: Node in p.get_nodes_in_group("ennemis"):
			if equarrisseur._est_tombe(e) and (not os_au_butin or equarrisseur.os_a_prendre(e)) and (corps == null or _loin(e.global_position) < _loin(corps.global_position)) and _loin(e.global_position) < 120.0 \
					and int(_rates.get(e.get_instance_id(), 0)) < 3:
				corps = e
		if corps == null:
			_noter("aucun corps à moins de 120 m")
			await p._aller_au_point(_lieu(etape), 8.0)
			await p._attendre(3.0)
			continue
		_rates[corps.get_instance_id()] = int(_rates.get(corps.get_instance_id(), 0)) + 1
		await p._aller_vers(corps, 1.2, 30.0)
		if _arret() or not is_instance_valid(corps):
			continue
		if corps.get("butin") is Dictionary and not corps.butin.is_empty():
			await p._appuyer(KEY_F)
			await p._attendre(0.5)
		if os_au_butin:
			await p._attendre(1.0)
			continue
		if not is_instance_valid(corps):
			continue
		await _regarder(corps.global_position)
		for haut: float in [0.3, 0.1, 0.7]:
			await _cliquer(corps.global_position + Vector3.UP * haut)
			await p._attendre(0.3)
			if equarrisseur.au_travail():
				break
		if not equarrisseur.au_travail():
			_noter("%s ne se dépèce pas : %s" % [corps.name, equarrisseur.pourquoi_pas(corps)])
			continue
		var debut: float = p._temps
		while equarrisseur.au_travail() and p._temps - debut < 15.0:
			await p._attendre(0.2)
		await p._attendre(0.3)
		if is_instance_valid(equarrisseur._choix):
			var parts: Array = equarrisseur._choix.find_children("*", "Button", true, false)
			if not parts.is_empty():
				await _clic_bouton(parts[0])
		await p._attendre(0.8)


## Quête 4 : en haut de la tour de guet, F dans le canon, viser la côte, tirer, puis retomber.
func _canon(_etape: Dictionary) -> void:
	var canon := _au_script("scripts/canon.gd")
	if canon == null:
		_noter("pas de canon")
		return
	if canon.global_position.y - p._joueur.global_position.y > 4.0:
		await _monter_dans(_batiment_pres_de(canon.global_position))
	await _pas(canon.global_position, 2.0, 8.0)
	p._touche(KEY_W, false)
	if not await _se_servir_de(canon, 1.5, func() -> bool: return canon.occupe):
		return
	var but := Vector3(-105.0, 0.0, -150.0)   # la côte, un peu avant le phare
	var depuis: float = p._temps
	while p._temps - depuis < 25.0 and canon.occupe:
		var vers := but - canon.global_position
		var ecart := angle_difference(canon.lacet, atan2(vers.x, vers.z))
		var bout: Vector3 = canon.courbe[-1] if canon.courbe.size() > 1 else canon.global_position
		var trop_court := vers.length() - Vector2(bout.x - canon.global_position.x, bout.z - canon.global_position.z).length()
		if absf(ecart) < 0.03 and canon.permis and (absf(trop_court) < 25.0 or p._temps - depuis > 12.0):
			break
		var souris := InputEventMouseMotion.new()
		souris.relative = Vector2(clampf(-ecart / canon._sensibilite(), -40.0, 40.0), (-3.0 if trop_court > 0.0 else 3.0) if absf(trop_court) > 25.0 else 0.0)
		souris.position = _ecran().get_center()
		p.root.push_input(souris, true)
		await p.physics_frame
	_noter("canon : cap et angle %s, tir permis %s" % [canon._visee(), canon.permis])
	await p._clic(_ecran().get_center(), MOUSE_BUTTON_LEFT)
	await _se_poser()


## Quête 8 : jusqu'aux pieds du géant qui dort. On ne le touche pas.
func _geant(etape: Dictionary) -> void:
	await _marcher(_lieu(etape), 8.0, 200.0)
	await p._attendre(2.0)
	if not _arret():
		await _marcher(_lieu(etape), 5.0, 30.0)
		await p._attendre(3.0)


## Quête 8 : chez Mélusine, une pièce portée, un enchantement, un objet du sac, « Enchanter », « Oui ».
func _enchanter(_etape: Dictionary) -> void:
	var melusine: Node3D = p._pnj("pnj_enchanteresse")
	for n: Node in p.get_nodes_in_group("pnj") if melusine == null else []:
		if str(n.get("id_pnj")).contains("enchant") or str(n.get("id_pnj")).contains("melusine"):
			melusine = n
	var fenetre: Node = null
	for n: Node in p.root.find_children("*", "CanvasLayer", true, false):
		if n.get("liste_pieces") != null and n.get("bouton_enchanter") != null:
			fenetre = n
	if melusine == null or fenetre == null:
		_noter("Mélusine %s, sa fenêtre %s" % [melusine, fenetre])
		return
	for essai in 4:
		if _arret():
			return
		if not fenetre.est_ouverte():
			await p._aller_vers(melusine, 1.8, 90.0)
			await _regarder(melusine.global_position)
			if essai % 2 == 0:
				await _cliquer(melusine.global_position + Vector3.UP * 1.2)
			else:
				await p._appuyer(KEY_F)
			await p._attendre(0.8)
		if not fenetre.est_ouverte():
			await p._fermer_le_dialogue()
			continue
		# La première pièce qu'il peut payer : près d'elle, le jeu donne le prix de la moins chère, pas des autres (049229).
		var combien: int = fenetre.liste_pieces.find_children("*", "Button", true, false).size()
		for k in combien:
			var vide := ""
			for liste: String in ["liste_pieces", "liste_choix", "liste_sac"]:
				var lignes: Array = fenetre.get(liste).find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return not b.is_queued_for_deletion())
				if lignes.is_empty():
					vide = liste
					break
				var ligne: Control = lignes[mini(k, lignes.size() - 1)] if liste == "liste_pieces" else lignes[0]
				await p._defiler_jusqu_a(ligne)
				await _clic_bouton(ligne)
			if vide != "":
				_noter("%s : vide" % vide)
			if not fenetre.bouton_enchanter.disabled or _arret():
				break
			_noter("pièce %d sur %d : %s" % [k + 1, combien, fenetre.bilan.text])
		if fenetre.bouton_enchanter.disabled:
			_noter("« Graver » grisé : %s" % fenetre.bilan.text)
		else:
			await _clic_bouton(fenetre.bouton_enchanter)
			await _clic_bouton(fenetre.bouton_oui)
			_noter(fenetre.bilan.text)
		await p._attendre(0.8)
		if fenetre.est_ouverte():
			await p._appuyer(KEY_ESCAPE)


## Quête 8 : l'arche froide, devant les ruines. Le portail du retour se prend ensuite.
func _gnipa(etape: Dictionary) -> void:
	var depuis: float = p._temps
	await _marcher(_lieu(etape), 8.0, 120.0)
	while p._temps - depuis < 200.0 and not _arret():
		var arche: Node3D = null
		for n: Node3D in p._passages:
			if is_instance_valid(n) and n.is_inside_tree() and bool(n.ouvert) and _loin(n.global_position) < 60.0 and (arche == null or _loin(n.global_position) < _loin(arche.global_position)):
				arche = n
		if arche == null:
			await p._attendre(1.0)
			continue
		p._portail_voulu = arche
		await p._aller_vers(arche, 0.3, 20.0)
		await p._attendre(1.5)
	p._portail_voulu = null
	await p._attendre(1.0)


## Quête 9 : dans la grande salle, jusqu'à la marche devant le trône.
func _trone(etape: Dictionary) -> void:
	var trone := _au_script("scripts/trone_grande_salle.gd")
	var devant: Node3D = trone.get_node_or_null("Devant") if trone != null else null
	if devant == null:
		await _y_aller(etape)
		return
	for essai in 3:
		if _arret():
			return
		await _marcher(devant.global_position, 2.0, 90.0)
		await _pas(Vector3(devant.global_position.x, p._joueur.global_position.y, devant.global_position.z), 0.5, 6.0)
		p._touche(KEY_W, false)
		p._lacher_les_pivots()
		await p._attendre(0.6)
		if etape.get("type") == "parler" and not _arret():
			await _parler_au_roi()


## Depuis la PR 1915, passer devant ne suffit plus : un clic droit sur le vieux roi, à moins de 4 m.
func _parler_au_roi() -> bool:
	var roi: Node3D = p._pnj("pnj_vieux_roi")
	if roi == null:
		_noter("le vieux roi n'est pas sur la carte")
		return false
	await p._viser(roi)
	if not is_instance_valid(roi):
		return false
	var ouvert := false
	for haut: float in [1.2, 1.7, 0.7]:
		await _cliquer(roi.global_position + Vector3.UP * haut)
		await p._attendre(0.5)
		ouvert = p._dialogue.est_ouvert()
		if ouvert or _finie():
			break
	_noter("clic droit sur le vieux roi, à %.1f m : %s" % [_loin(roi.global_position), "« %s »" % str(p._dialogue.texte.text).left(60) if ouvert else "rien ne s'ouvre"])
	await p._fermer_le_dialogue()
	await p._attendre(0.4)
	return ouvert


## Les trois volées du donjon (donjon_ouvert.tscn), dans le repère du bâtiment : le pied, puis chaque palier.
const VOLEES := [Vector3(3.2, 0.9, 5.0), Vector3(4.74, 0.9, 4.6), Vector3(4.74, 2.9, 0.0), Vector3(4.7, 4.9, -4.6), Vector3(0.0, 6.9, -4.7),
	Vector3(-4.7, 8.9, -4.6), Vector3(-4.7, 10.9, 0.0), Vector3(-4.7, 13.0, 4.4),
	# Le toit, à plat (plan dressé par essai_toit.gd, 048241) : le long de z 5, puis droit au souffle.
	Vector3(-3.0, 13.2, 5.0), Vector3(0.0, 13.2, 5.0)]


## Quête 9 : en haut du donjon, puis dans le souffle.
func _toit(etape: Dictionary) -> void:
	var donjon := _batiment_pres_de(_haut(etape))
	if donjon != null and _haut(etape).y - p._joueur.global_position.y > 4.0:
		await _marcher(donjon.devant(), 1.5, 90.0)
		await p._ouvrir_une_porte_proche()
		await _marcher(donjon._batiment.to_global(VOLEES[0]), 1.0, 40.0)
		p._touche(KEY_SHIFT, true)
		var rates := 0
		var i := 0
		while i < VOLEES.size() and rates < 8 and not _arret():
			if await _pas(donjon._batiment.to_global(VOLEES[i]), 0.7, 6.0):
				i += 1
				continue
			rates += 1
			if rates % 3 == 1:
				var vise: Vector3 = donjon._batiment.to_global(VOLEES[i])
				_noter("volée, point %d en %s : héros en %s, devant : %s" % [i, p._arrondi(vise), p._arrondi(p._joueur.global_position), p._obstacle_vers(vise)])
			await p._appuyer(KEY_SPACE)
			await p._attendre(0.5)
			if rates % 3 == 0:
				i = maxi(i - 1, 0)
		p._touche(KEY_SHIFT, false)
		p._touche(KEY_W, false)
		_noter("donjon : %d points sur %d, héros en %s" % [i, VOLEES.size(), p._arrondi(p._joueur.global_position) if p._heros_la() else "?"])
	var souffle: Node3D = donjon.find_child("Tremplin", true, false) if donjon != null else null
	if souffle == null:
		_noter("pas de souffle sur le toit")
		return
	for essai in 3:
		if _arret() or not p._joueur.is_on_floor():
			break
		await _pas(souffle.global_position, 0.3, 10.0)
		p._touche(KEY_W, false)
		await p._attendre(0.5)
		if not _arret() and p._joueur.is_on_floor():
			_noter("souffle en %s, héros en %s : il contourne" % [p._arrondi(souffle.global_position), p._arrondi(p._joueur.global_position)])
			var vers: Vector3 = souffle.global_position - p._joueur.global_position
			await _pas(p._joueur.global_position + vers.rotated(Vector3.UP, 1.2 if essai % 2 == 0 else -1.2).limit_length(4.0), 0.6, 3.0)
	p._lacher_les_pivots()
	await _se_poser()


## Quête 9 : le rocher en haut de la colline. Il se met de l'autre côté de la pente, et le pousse.
func _rocher(_etape: Dictionary) -> void:
	var rocher := _au_script("scripts/rocher_roulant.gd")
	if rocher == null:
		_noter("pas de rocher")
		return
	var ici := rocher.global_position
	await _se_servir_de(rocher, rocher.rayon() + 1.2, func() -> bool: return not is_instance_valid(rocher) or rocher.global_position.distance_to(ici) > 0.5, 1.0)


## Quête 12 : l'épée à deux mains en main, l'enclume, « Forger » ; puis il reprend son arbalète.
func _forge(_etape: Dictionary) -> void:
	var enclume: Node3D = p._scene.find_child("EnclumeDuForgeron", true, false)
	if enclume == null:
		_noter("pas d'enclume")
		return
	var tenue := str(p._personnage().equipement.obtenir("arme"))
	await _marcher(enclume.global_position, 1.8, 90.0)
	await p._se_defendre(null)
	if not tenue.begins_with("epee_deux_mains") and not await _porter("epee_deux_mains"):
		_noter("pas d'épée à deux mains dans le sac")
	for essai in 3:
		if _arret():
			break
		if not enclume.fenetre.est_ouverte() and not await _se_servir_de(enclume, 1.6, func() -> bool: return enclume.fenetre.est_ouverte()):
			break
		for b: Node in enclume.fenetre.liste.find_children("*", "Button", true, false):
			if str(b.get_meta("place", "")) == "arme":
				# Treize pièces portées : l'arme est plus bas que le cadre. Sans la molette, le clic partait à côté (060843).
				await p._defiler_jusqu_a(b)
				await _clic_bouton(b)
				break
		_noter("à l'enclume, pièce choisie : %s ; « Forger » %s" % [enclume.fenetre.emplacement, "grisé" if enclume.fenetre.bouton_forger.disabled else "prêt"])
		if enclume.fenetre.bouton_forger.disabled:
			_noter("« Forger » grisé : %s" % enclume.fenetre._raison.text)
			await p._appuyer(KEY_ESCAPE)
			break
		await _clic_bouton(enclume.fenetre.bouton_forger)
		var debut: float = p._temps
		while enclume.forgeron.au_travail() and p._temps - debut < 20.0:
			await p._attendre(0.3)
		await p._attendre(0.6)
	if not tenue.begins_with("epee_deux_mains") and tenue != "":
		await _porter(tenue)
		if str(p._personnage().equipement.obtenir("arme")) != tenue:
			await p._s_equiper_du_sac()


## Quête 14 : V, le clic droit tenu, la visée s'ouvre ; puis il la range.
func _longue_vue(_etape: Dictionary) -> void:
	p._longue_vue_voulue = true
	for essai in 3:
		if _arret():
			break
		if not p._joueur_commun.longue_vue_en_main:
			await p._appuyer(KEY_V)
			await p._attendre(0.3)
		_bouton_droit(true)
		for i in 90:  # tenu une seconde et demie de jeu : les images, sans écran, passent bien plus vite
			await p.physics_frame
		_bouton_droit(false)
		for i in 30:
			await p.physics_frame
	p._longue_vue_voulue = false
	if p._joueur_commun.longue_vue_en_main:
		await p._appuyer(KEY_V)
	await p._attendre(0.3)


## Le clic droit tenu, par le chemin d'une vraie souris : le jeu demande à Godot s'il est encore enfoncé
## (longue_vue.gd), et push_input ne le lui dit pas.
func _bouton_droit(enfonce: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.button_mask = MOUSE_BUTTON_MASK_RIGHT if enfonce else 0
	clic.pressed = enfonce
	clic.position = Vector2(p.root.size) / 2.0
	clic.global_position = clic.position
	Input.parse_input_event(clic)
	Input.flush_buffered_events()


func _oeufs() -> Node:
	var par_groupe: Node = p.get_first_node_in_group("oeuf_de_la_carte")
	if par_groupe != null:
		return par_groupe
	for n: Node in p._scene.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("oeuf_de_la_carte.gd"):
			return n
	return null


## Quête 15 : l'œuf, pris au lac s'il ne l'a pas, puis posé devant le feu de la forteresse.
func _oeuf(etape: Dictionary) -> void:
	for tour in 3:
		if _arret():
			return
		var oeufs := _oeufs()
		var ou_en_est := str(p._joueur_commun.dragon.get("etape", ""))
		if oeufs == null:
			_noter("pas d'œuf sur cette carte")
			return
		if ou_en_est in ["couve", "petit"]:
			# Il chauffe : l'étape finit quand il éclot (une minute), depuis le 1er janvier. Il reste à côté.
			var debut: float = p._temps
			while p._temps - debut < 110.0 and not _arret():
				await p._se_defendre(null)
				await p._attendre(1.0)
			return
		var prise: Node3D = oeufs.get("_prise")
		if ou_en_est == "porte":
			await _marcher(_lieu(etape), 2.5, 200.0)
		elif oeufs.get("oeuf") is Node3D and is_instance_valid(oeufs.oeuf):
			await _marcher(oeufs.oeuf.global_position, 2.0, 200.0)
		else:
			_noter("ni œuf porté ni œuf par terre (« %s »)" % ou_en_est)
			return
		prise = oeufs.get("_prise")
		if prise == null or _arret():
			continue
		for essai in 3:
			if is_instance_valid(prise) and prise.a_portee():
				await p._appuyer(KEY_F)
				await p._attendre(0.8)
			if _arret() or str(p._joueur_commun.dragon.get("etape", "")) != ou_en_est:
				break


## Quête 15 : près de la route, sans s'approcher du portail, jusqu'à ce qu'il s'ouvre.
func _sorcier(etape: Dictionary) -> void:
	var la := _lieu(etape)
	await _marcher(la + Vector3(24.0, 0.0, 0.0), 5.0, 200.0)
	var depuis: float = p._temps
	while p._temps - depuis < 120.0 and not _arret():
		await p._se_defendre(null)
		await p._attendre(1.0)


## Quête 15 : une tour du dôme, jusqu'à son cristal.
func _tour(etape: Dictionary) -> void:
	var tour: Node3D = null
	for n: Node in p.get_nodes_in_group("batiments_ouverts"):
		if n is Node3D and n.get_script() != null and str(n.get_script().resource_path).ends_with("tour_du_dome.gd") \
				and (tour == null or n.global_position.distance_to(_lieu(etape)) < tour.global_position.distance_to(_lieu(etape))):
			tour = n
	if tour == null:
		_noter("pas de tour du dôme ouverte")
		return
	for essai in 2:
		if _arret() or await _monter_dans(tour):
			break
	await p._attendre(1.0)


## Quête 16 : l'œuf couve une minute, le petit grandit trois minutes ; clic droit sur le dragon, puis il
## redescend et met pied à terre (F).
func _dragon(etape: Dictionary) -> void:
	if str(p._joueur_commun.dragon.get("etape", "")) in ["", "a_prendre", "porte"]:
		await _oeuf({"lieu": [80, 0, 9]})
	var depuis: float = p._temps
	while p._temps - depuis < 300.0 and not _arret() and str(p._joueur_commun.dragon.get("etape", "")) != "grand":
		await p._se_defendre(null)
		await p._attendre(1.0)
	var dragon: Node3D = p.get_first_node_in_group("dragon_allie")
	if dragon == null:
		_noter("pas de dragon (« %s »)" % p._joueur_commun.dragon.get("etape", ""))
		return
	await _se_servir_de(dragon, 4.0, func() -> bool: return dragon.en_selle, 0.4)
	await p._attendre(1.5)
	if is_instance_valid(dragon) and dragon.en_selle:
		await p._appuyer(KEY_F)
	await _se_poser()


## Skydown : des morts qui sortent de terre à l'approche ; tous les abattre, ceux du lieu seulement.
func _abattre(etape: Dictionary) -> void:
	var la := _lieu(etape)
	var depuis: float = p._temps
	await _marcher(Vector3(la.x, p._joueur.global_position.y, la.z), 9.0, 240.0)
	while p._temps - depuis < 420.0 and not _arret():
		if p._part_de_vie() < 0.45 and p._ennemi_a_ses_trousses(20.0) == null:
			await p._se_reposer()
		var qui: Node3D = null
		for e: Node in p.get_nodes_in_group("ennemis"):
			if e is Node3D and e.has_method("est_vivant") and e.est_vivant() and not p._mannequin(e) and p._visible_et_debout(e) \
					and Vector2(e.global_position.x - la.x, e.global_position.z - la.z).length() < 45.0 \
					and (qui == null or p._distance(e) < p._distance(qui)):
				qui = e
		if qui != null:
			await p._tuer(qui)
			continue
		# Personne debout : il s'approche encore, le dernier se lève peut-être de l'autre côté.
		var pas := Vector3(la.x, 0.0, la.z) + Vector3(6.0, 0.0, 0.0).rotated(Vector3.UP, float(int(p._temps) % 6))
		await p._aller_au_point(pas, 2.0)
		await p._attendre(1.0)


## Skydown, quête 13 : chez Aldric, l'onglet et la ligne de Vorndrak, puis un de ses gestes dans la liste.
func _montreur(_etape: Dictionary) -> void:
	var aldric: Node3D = p._pnj(load("res://scripts/histoire/recit.gd").pnj_de("aldric"))
	var fenetre: Node = null
	for n: Node in p.root.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("fenetre_montreur.gd"):
			fenetre = n
	if aldric == null or fenetre == null:
		_noter("Aldric %s, sa fenêtre %s" % [aldric, fenetre])
		return
	for essai in 4:
		if _arret():
			return
		if not fenetre.est_ouverte():
			await p._aller_vers(aldric, 1.8, 90.0)
			await _regarder(aldric.global_position)
			if essai % 2 == 0:
				await _cliquer(aldric.global_position + Vector3.UP * 1.2)
			else:
				await p._appuyer(KEY_F)
			await p._attendre(0.8)
		if not fenetre.est_ouverte():
			await p._fermer_le_dialogue()
			continue
		if not await _ligne_du_sujet(fenetre, "jeu-vorndrak"):
			await p._appuyer(KEY_ESCAPE)
			continue
		# Le modèle vient dans l'arène ; ses gestes sont dans le panneau d'à côté.
		var depuis: float = p._temps
		while p._temps - depuis < 40.0 and not _arret():
			await p._attendre(1.0)
			var liste := _liste_des_gestes()
			if liste == null:
				var etal := _au_script("galerie/etal.gd")
				if etal != null and p._temps - depuis > 6.0:
					await _regarder(etal.global_position)
					await _cliquer(etal.global_position + Vector3.UP * 1.5)
				continue
			var ou := liste.get_item_rect(0).get_center() + liste.global_position
			_noter("%d gestes dans la liste : il demande « %s »" % [liste.item_count, liste.get_item_text(0)])
			await p._clic(ou, MOUSE_BUTTON_LEFT)
			await p._attendre(1.0)
	if not _finie():
		_noter("aucun geste demandé")


## La ligne d'un sujet dans la fenêtre du montreur : son onglet, la molette, un clic.
func _ligne_du_sujet(fenetre: Node, debut: String) -> bool:
	var onglets: TabContainer = fenetre._onglets
	for page: Node in onglets.get_children():
		for b: Node in page.find_children("*", "Button", true, false):
			if not str(b.get_meta("sujet", "")).begins_with(debut):
				continue
			var rang := page.get_index()
			if onglets.current_tab != rang:
				var barre := onglets.get_tab_bar()
				await p._clic(barre.get_tab_rect(rang).get_center() + barre.global_position, MOUSE_BUTTON_LEFT)
				await p._attendre(0.4)
			if onglets.current_tab != rang or not is_instance_valid(b):
				_noter("l'onglet de « %s » ne s'ouvre pas" % debut)
				return false
			await p._defiler_jusqu_a(b)
			await _clic_bouton(b)
			return true
	_noter("pas de ligne « %s » chez le montreur" % debut)
	return false


func _liste_des_gestes() -> ItemList:
	for n: Node in p.root.find_children("*", "ItemList", true, false):
		if n.is_visible_in_tree() and n.item_count > 0:
			return n
	return null
