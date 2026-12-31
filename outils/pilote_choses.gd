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
	"10_les_dix_vagues/etal": "_etal",
	"12_le_visiteur/breche": "_breche",
	"12_le_visiteur/maison": "_maison",
}
const RECOLTE_M := 160.0   # il ne va pas chercher plus loin

var p            # le pilote (pilote_alpha.gd)
var _der
var _cle := ""
var _rates := {} # arbre ou rocher -> fois où rien n'est venu


func _init(pilote) -> void:
	p = pilote


func sait(cle: String) -> bool:
	return ETAPES.has(cle)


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
func _cliquer(point: Vector3, bouton := MOUSE_BUTTON_RIGHT) -> bool:
	if not p._heros_la() or p._camera.is_position_behind(point):
		return false
	var ou: Vector2 = p._camera.unproject_position(point)
	if not Rect2(Vector2.ZERO, Vector2(p.root.size)).has_point(ou):
		return false
	await p._clic(ou, bouton)
	return true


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


func _reparer(objet: String, pres_de: Vector3, limite: float) -> void:
	var depuis: float = p._temps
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
		await _regarder(place.global_position)
		for haut: float in [0.0, 0.6, -0.6]:
			await _cliquer(place.global_position + Vector3.UP * haut)
			await p._attendre(0.3)
			if place.en_cours():
				break
		if not place.en_cours() and not _finie():
			_noter("%s : le clic ne prend pas (à portée %s, « %s »)" % [place.quoi["nom"], place.a_portee(), place.raison_du_refus()])
			await p._aller_vers(place, 1.2, 6.0)
		while is_instance_valid(place) and place.en_cours() and p._heros_la():
			await p._attendre(0.2)
		await p._attendre(0.5)


# --- Les étapes ------------------------------------------------------------------------------

## Quête 10 : six bûches, et l'étal d'Isaure se rebâtit. Les arbres sont devant les murs.
func _etal(etape: Dictionary) -> void:
	await _reparer("buche", _lieu(etape), 420.0)


## Quête 12 : des pierres, et le mur fendu se referme.
func _breche(etape: Dictionary) -> void:
	await _reparer("pierre", _lieu(etape), 540.0)


## Quête 12 : H, un plancher, un lit dessus. Les bûches sont données au début.
func _maison(etape: Dictionary) -> void:
	var chantier: Node3D = p.current_scene.find_child("Construction", true, false)
	if chantier == null:
		_noter("pas de construction sur cette carte")
		return
	if _sac("buche") < 6 and not await _recolter("buche", 6, 300.0):
		return
	await p._aller_au_point(_lieu(etape), 4.0)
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
		for loin: float in ([5.0, 7.0, 4.0] if ici == Vector3.INF else [0.0]):
			var point: Vector3 = p._au_sol(p._joueur.global_position + sens * loin) if ici == Vector3.INF else ici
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
