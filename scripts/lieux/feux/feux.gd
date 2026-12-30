extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## feux.gd — Les feux d'alarme : sept bûchers du sud à la porte de guerre, et l'horizon
## =============================================================================
## On prend une torche au brasero du départ et on allume le premier bûcher. Chacun répond
## au précédent, tout seul, quelques secondes plus tard : on le voit prendre au loin. Mais
## des maillons sont cassés (« a_la_torche ») : l'un est tenu par des gardes, l'autre a son
## bois mouillé. Là, il faut porter le feu soi-même avant que la torche meure. Le septième
## pris, la chaîne continue seule de sommet en sommet, hors de la carte (chaine_au_loin.gd).
##
## Un feu brûle « brule_s », puis s'éteint. Rien n'arrête ce temps, pas même le départ du
## héros. Ce qui brûle à un moment donné, et le temps qu'a pris la chaîne, se lisent dans la
## partie : resultat_dans(). Le siège s'en servira.

const Bucher := preload("res://scripts/lieux/feux/bucher.gd")
const Torche := preload("res://scripts/lieux/feux/torche.gd")
const ChaineAuLoin := preload("res://scripts/lieux/feux/chaine_au_loin.gd")
const Flamme := preload("res://scripts/lieux/flamme.gd")
const CoupDeGarde := preload("res://scripts/lieux/coup_de_garde.gd")
const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const GARDER_TOUTES_LES_S := 5.0

var buchers: Array[Node3D] = []
var source: Node3D                 # le brasero du départ, toujours allumé
var torche: Node3D
## Secondes de flamme qui restent à la torche.
var reste := 0.0
var au_loin: ChaineAuLoin          # null sans sommets derrière la carte

var _image: Node3D
var _vie := 0
var _garder_dans := 0.0


# --- Construire ------------------------------------------------------------------------------

func _preparer() -> void:
	for place: Dictionary in fiche["buchers"]:
		var bucher := Bucher.new()
		add_child(bucher)
		bucher.global_position = _au_sol(to_global(Vector3(place["x"], 0.0, place["z"])))
		buchers.append(bucher)
		_ouvrir_une_clairiere(bucher.global_position)
		ZoneACliquer.poser(bucher, Vector3(3.4, 3.4, 3.4), 4.4, _ce_qu_on_lit.bind(bucher), _prendre_une_torche) \
			.add_to_group(Porteur.SOURCES)
	_poser_le_brasero()
	Navigation.refaire(self)
	_image = Torche.new()
	torche = ObjetPorte.creer("torche", _image)
	add_child(torche)
	torche.pose.connect(_sur_pose)
	_ranger_la_torche()
	_preparer_l_horizon()
	_poster_les_gardes.call_deferred()


# Le même tas de bois, plus bas, sans sa colonne de fumée : de quoi prendre une torche.
func _poser_le_brasero() -> void:
	var place: Dictionary = fiche["brasero"]
	source = Bucher.new()
	source.petit = true
	add_child(source)
	source.global_position = _au_sol(to_global(Vector3(place["x"], 0.0, place["z"])))
	source.allumer(0.0)
	ZoneACliquer.poser(source, Vector3(2.0, 2.0, 2.0), 3.6, _ce_qu_on_lit.bind(source), _prendre_une_torche) \
		.add_to_group(Porteur.SOURCES)


# Des lueurs sans sommet dessous seraient en l'air : pas de chaîne lointaine sans eux.
func _preparer_l_horizon() -> void:
	var r: Dictionary = fiche["au_loin"]
	if r["places"].is_empty() or not Catalogue.a_un_systeme(r["systeme"]) or not Catalogue.systeme_actif(r["systeme"]):
		return
	au_loin = ChaineAuLoin.new()
	get_parent().add_child(au_loin)
	au_loin.preparer(r["places"], r["entre_s"])
	au_loin.prend.connect(func(rang: int) -> void: noter("au loin, feu %d" % (rang + 1)))
	tree_exiting.connect(au_loin.queue_free)


# Rien n'est retiré de la carte : ces arbres ne se dessinent plus et ne gênent plus.
func _ouvrir_une_clairiere(ici: Vector3) -> void:
	var rayon: float = fiche["clairiere_m"]
	var nature := get_tree().current_scene.get_node_or_null("Essais/Nature")
	if nature != null:
		for modele: String in nature.groupes:
			var lieux: PackedVector2Array = nature.groupes[modele].lieux
			for rang in lieux.size():
				if lieux[rang].distance_to(Vector2(ici.x, ici.z)) < rayon:
					nature.montrer(modele, rang, false)
	for decor: String in ["DecorsForest", "ForestFar", "DecorsCollines"]:
		var foret := get_tree().current_scene.find_child(decor, true, false)
		if foret != null:
			for corps: StaticBody3D in foret.find_children("*", "StaticBody3D", true, false):
				if _a_plat(corps.global_position, ici) < rayon and Arbres.est_un_arbre(corps):
					corps.visible = false
					corps.collision_layer = 0


# Le toit d'une tour ou le haut d'un mur compte comme un sol.
func _au_sol(point: Vector3) -> Vector3:
	var y: Variant = sol(point)
	return Vector3(point.x, y if y != null else point.y, point.z)


func _poster_les_gardes() -> void:
	for i in buchers.size():
		if buchers[i].allume or buchers[i].gardes.any(_vivant):
			continue
		buchers[i].gardes.clear()
		var sortes: Array = fiche["buchers"][i].get("gardes", [])
		for k in sortes.size():
			var ecart := Vector3.BACK.rotated(Vector3.UP, TAU * k / sortes.size() + 0.6) * float(fiche["poste_m"])
			buchers[i].gardes.append(_faire_un_garde(sortes[k], _au_sol(buchers[i].global_position + ecart) + Vector3.UP * 0.1))


func _faire_un_garde(sorte: String, ou: Vector3) -> CharacterBody3D:
	var r: Dictionary = fiche["gardes"][sorte]
	var garde := Apparition.creer(r["pnj"])
	add_child(garde)
	garde.deplacer_poste(ou)
	var coup := CoupDeGarde.new()
	coup.preparer(garde, r["coup"], self)
	coup.peut = _aucun_autre_n_annonce
	coup.annonce.connect(func(quoi: String) -> void: get_node("/root/Debug").noter("combat", "%s : %s annoncé" % [r["pnj"], quoi]))
	coup.tombe.connect(func(touches: Array) -> void: regle("esquivé" if touches.is_empty() else "touché"))
	if r["coup"].get("souffle", false):
		coup.a_touche.connect(_souffler_la_torche)
	return garde


# Deux gardes au même sommet : un seul coup annoncé à la fois.
func _aucun_autre_n_annonce() -> bool:
	return not buchers.any(func(b: Node3D) -> bool: return b.gardes.any(func(g: Variant) -> bool:
		return _vivant(g) and g.get_node("CoupDeGarde").tombe_dans() < INF))


# --- Les étapes -------------------------------------------------------------------------------

func _entrer_dans(nouvelle: String, avant: String) -> void:
	if avant == "":
		_reprendre_la_partie()
	if au_loin != null:
		if nouvelle != "complete":
			au_loin.eteindre()
		elif avant == "":
			au_loin.tous_pris()
		else:
			au_loin.partir()


# Ce qui brûlait brûle encore, pour le temps qui lui restait.
func _reprendre_la_partie() -> void:
	var restes: Array = memoire.get("feux", [])
	for i in mini(restes.size(), buchers.size()):
		if float(restes[i]) > 0.0:
			buchers[i].allumer(0.0)
			buchers[i].reste = restes[i]


func _vivre(delta: float) -> void:
	if heros != null:
		Porteur.de(heros)  # dès qu'il est là : sans lui, F ne prendrait pas la première torche
	_user_les_feux(delta)
	_repondre()
	_courir(delta)
	_garder_dans -= delta
	if _garder_dans <= 0.0:
		_garder_dans = GARDER_TOUTES_LES_S
		_retenir()
		_garder()


# --- Les feux -----------------------------------------------------------------------------------

func allumes() -> int:
	return buchers.filter(func(b: Node3D) -> bool: return b.allume).size()


func _user_les_feux(delta: float) -> void:
	for bucher in buchers:
		if not bucher.allume:
			continue
		bucher.depuis += delta
		bucher.reste -= delta
		bucher.faiblir(clampf(bucher.reste / float(fiche["faiblit_s"]), 0.0, 1.0))
		if bucher.reste <= 0.0:
			bucher.eteindre(2.0)
			noter("feu %d éteint, %d brûlent encore" % [buchers.find(bucher) + 1, allumes()])
			if etape == "complete":
				passer_a("veille")
			_poster_les_gardes()


# Le suivant voit le feu et y répond, si rien ne l'en empêche.
func _repondre() -> void:
	for i in range(1, buchers.size()):
		var bucher := buchers[i]
		if bucher.allume or not buchers[i - 1].allume or fiche["buchers"][i].get("a_la_torche", false):
			continue
		if buchers[i - 1].depuis >= float(fiche["repond_s"]):
			_allumer(bucher, "répond")


func _allumer(bucher: Node3D, comment: String) -> void:
	if allumes() == 0:
		memoire["debut"] = depuis_toujours()
		memoire.erase("duree_s")
	bucher.allumer()
	bucher.reste = fiche["brule_s"]
	bucher.depuis = 0.0
	noter("feu %d allumé, %s, %d sur %d" % [buchers.find(bucher) + 1, comment, allumes(), buchers.size()])
	get_node("/root/Sons").jouer("bombe_feu_impact", bucher.global_position)
	if allumes() == buchers.size() and etape != "complete":
		memoire["duree_s"] = snappedf(depuis_toujours() - float(memoire["debut"]), 0.1)
		noter("chaîne complète en %d s" % roundi(memoire["duree_s"]))
		passer_a("complete")
	_retenir()
	_garder()
	get_node("/root/Sauvegarde").demander_sauvegarde()


# --- Ce que la partie en garde ---------------------------------------------------------------------

## Secondes de jeu de ce lieu, d'une partie à l'autre.
func depuis_toujours() -> float:
	return float(memoire.get("horloge", 0.0))


func _retenir() -> void:
	memoire["feux"] = buchers.map(func(b: Node3D) -> float: return snappedf(maxf(b.reste, 0.1), 0.1) if b.allume else 0.0)


## Pour qui n'est pas sur cette carte : {"feux": combien brûlent, "duree_s": le temps de la
## chaîne, -1 si un feu manque}. [param partie] : le contenu d'un fichier de partie, tel que
## JSON le rend. Rien, ou une partie illisible ou perdue : aucun feu.
static func resultat_dans(partie: Variant) -> Dictionary:
	var la: Variant = partie
	for cle: String in ["partie", "lieux", "feux", "memoire"]:
		la = la.get(cle) if la is Dictionary else null
	if not la is Dictionary or not la.get("feux") is Array:
		return {"feux": 0, "duree_s": -1.0}
	var restes: Array = la["feux"]
	var brulent := restes.filter(func(s: Variant) -> bool: return s is float and s > 0.0).size()
	var duree: Variant = la.get("duree_s")
	return {"feux": brulent, "duree_s": duree if brulent > 0 and brulent == restes.size() and duree is float else -1.0}


# --- La torche ----------------------------------------------------------------------------------

func _ranger_la_torche() -> void:
	reste = 0.0
	if torche.porteur != null:
		torche.porteur.poser()
	torche.visible = false
	torche.prenable = false
	_image.montrer(0.0)


func _ce_qu_on_lit(feu: Node3D) -> String:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or not feu.allume or Porteur.de(joueur).porte() != null:
		return ""
	return "prendre une torche"


func _prendre_une_torche() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or torche.en_vol or Porteur.de(joueur).porte() != null:
		return false
	reste = 0.0
	torche.visible = true
	torche.prenable = true
	torche.se_poser(joueur.global_position)
	if not Porteur.de(joueur).prendre(torche):
		_ranger_la_torche()
		return false
	reste = fiche["torche_s"]
	_vie = get_node("/root/Joueur").personnage.obtenir_pv()
	if etape == "veille":
		passer_a("course")
	return true


# Le garde des neiges souffle dessus.
func _souffler_la_torche(quel_heros: Node3D) -> void:
	if torche.porteur != null and torche.porteur.get_parent() == quel_heros and reste > 0.0:
		reste = 0.0
		regle("torche soufflée")
		noter("torche soufflée")


# Lancée sur un garde, elle le brûle et le sonne.
func _sur_pose(point: Vector3) -> void:
	if reste <= 0.0:
		return
	for bucher in buchers:
		for garde: Variant in bucher.gardes:
			if _vivant(garde) and garde.global_position.distance_to(point) < float(fiche["brule"]["rayon_m"]):
				garde.subir_degats(roundi(garde.pv_max * float(fiche["brule"]["part"])))
				garde.etourdir(fiche["brule"]["sonne_s"])
				regle("garde brûlé")
				noter("garde brûlé par la torche")


# Contre le bois, la torche le fait prendre ; le temps et les coups la mangent, un feu la ranime.
func _courir(delta: float) -> void:
	memoire["horloge"] = depuis_toujours() + delta
	if not torche.visible:
		return
	var ou := torche.global_position
	if torche.porteur != null:
		ou = torche.porteur.get_parent().global_position
	var coup := _part_du_coup()
	if torche.porteur != null:
		reste -= float(fiche["coup_coute_s"]) * coup
	reste = maxf(reste - delta, 0.0)
	if not torche.en_vol and (_pres(source, ou) or buchers.any(func(b: Node3D) -> bool: return b.allume and _pres(b, ou))):
		reste = fiche["torche_s"]
	_image.montrer(reste / float(fiche["torche_s"]))
	for i in buchers.size():
		var bucher := buchers[i]
		if bucher.allume:
			continue
		bucher.prise = maxf(bucher.prise - coup, 0.0)
		var contre: bool = reste > 0.0 and not torche.en_vol and _a_plat(ou, bucher.global_position) <= float(fiche["contre_m"]) \
			and absf(ou.y - bucher.global_position.y) < 4.0
		if bucher.chauffer(delta, fiche["buchers"][i].get("prend_s", fiche["prend_s"]), contre, fiche["refroidit_part"]):
			_allumer(bucher, "à la torche")


func _pres(feu: Node3D, ou: Vector3) -> bool:
	return _a_plat(ou, feu.global_position) <= float(fiche["ranime_m"]) and absf(ou.y - feu.global_position.y) < 4.0


# Ce que coûte le coup reçu à cette image : 0 aucun, 1 un vrai coup, entre les deux une égratignure.
func _part_du_coup() -> float:
	var perso: Object = get_node("/root/Joueur").personnage
	var perdu: float = float(_vie - perso.obtenir_pv()) / perso.obtenir_pv_max()
	_vie = perso.obtenir_pv()
	if perdu <= 0.0:
		return 0.0
	return 1.0 if perdu >= float(fiche["petit_coup"]["sous_part"]) else float(fiche["petit_coup"]["reste"])


# --- Outils -------------------------------------------------------------------------------------------

static func _vivant(garde: Variant) -> bool:
	return is_instance_valid(garde) and garde.est_vivant()


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Au pied du brasero, tourné vers le premier bûcher.
func amener_le_heros() -> String:
	fiche["arrivee_m"] = [source.position.x + 2.5, 0.0, source.position.z + 2.5]
	var dit := super()
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur != null:
		var vers := buchers[0].global_position - joueur.global_position
		joueur.cap = atan2(vers.x, vers.z)
		joueur.camera_rig.rotation.y = joueur.cap + PI
	return dit
