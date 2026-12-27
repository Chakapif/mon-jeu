extends "res://scripts/boss_final/terre/phase_ver.gd"
## =============================================================================
## phase_ventre.gd — DANS SON VENTRE : grimper de côte en côte avant l'acide
## =============================================================================
## Il a avalé les héros. Ses côtes font un escalier autour de sa colonne ; l'acide
## monte derrière. Toutes les « battement_s » secondes son cœur bat : le ventre
## s'allume rouge (traverser l'onde au dash) ou jaune (parer). Au sommet, le cœur :
## l'examen, et il recrache tout le monde en mourant.
##
## Rouge, jaune, à tour de rôle ; mais jamais une couleur que les recharges du
## moment ne permettent pas (voir _prochaine_onde()).

signal battement(couleur: String)
signal au_sommet

const TOUR := TAU
const FOND := -8.0
const PLAFOND := 12.0
## D'où arrive l'onde, au-dessus de celui qui la reçoit.
const HAUTEUR_ONDE := 25.0

## Où est l'acide, compté depuis le bas du ventre.
var acide := 0.0
## « rouge », « jaune » ou "" (rien) : ce qui va battre.
var onde := ""
## L'examen est ouvert.
var au_coeur := false

var _entree := 0.0
var _depuis_battement := 0.0
var _temps := 0.0
var _derniere := {"rouge": -INF, "jaune": -INF}  # quand chaque couleur a battu
var _voulue := "rouge"
var _avant_examen := 0      # battements à passer avant l'examen
var _nappe: MeshInstance3D
var _peau: StandardMaterial3D
var _coeur: MeshInstance3D
var _lueurs := {}           # héros -> lumière de sa flamme
var _anneaux_onde := {}     # héros -> l'anneau de lumière qui descend vers lui
var _solides: Array = []


func _ready() -> void:
	reglages = Formes.reglages()["ventre"]
	position.y = -float(reglages["profondeur"])
	visible = false
	_construire()
	_rendre_solide(false)


func commencer() -> void:
	super()
	_rendre_solide(true)
	acide = -float(reglages["acide_retard"])
	_entree = float(reglages["entree_s"])
	_avant_examen = 0
	au_coeur = false
	ver.touchable = false
	var decalage := 0.0
	for joueur in joueurs():
		plateforme.poser(joueur, place_sur(0) + Vector3.UP * 2.0 + _travers(0) * decalage,
			_travers(0).rotated(Vector3.UP, PI / 2.0))
		decalage += 1.0
		_eclairer(joueur)
	_voulue = "rouge"
	onde = _prochaine_onde()
	_depuis_battement = 0.0


func arreter() -> void:
	super()
	for noeud in _lueurs.values() + _anneaux_onde.values():
		if is_instance_valid(noeud):
			noeud.queue_free()
	_lueurs.clear()
	_anneaux_onde.clear()
	_rendre_solide(false)
	visible = false


func _avancer(delta: float) -> void:
	_temps += delta
	for joueur in _lueurs:
		if is_instance_valid(joueur):
			_lueurs[joueur].global_position = joueur.global_position + Vector3(0.0, 2.2, 0.0)
	if _entree > 0.0:
		_entree -= delta
		return
	if not plateforme.quelqu_un_paie():
		acide = minf(acide + float(reglages["acide_allure"]) * delta,
			hauteur_de(sommet()) - float(reglages["acide_marge"]))
	_nappe.position.y = acide
	for joueur in joueurs():
		if not plateforme.porte(joueur) and to_local(joueur.global_position).y < acide:
			_repecher(joueur)
	if not au_coeur:
		_battre(delta)
		if _avant_examen <= 0 and joueurs().any(func(j) -> bool: return cote_de(j) >= sommet()):
			_ouvrir_l_examen()


# --- L'escalier de côtes --------------------------------------------------------------

## La première côte du palier, devant le cœur.
func sommet() -> int:
	return int(reglages["cotes"]) - int(reglages["palier_cotes"])


func hauteur_de(cote: int) -> float:
	return mini(cote, sommet()) * float(reglages["cote_hauteur"])


func _angle(cote: float) -> float:
	return cote * TOUR / float(reglages["cotes_par_tour"])


# Du cœur vers la peau, au milieu de cette côte.
func _travers(cote: int) -> Vector3:
	return Vector3(sin(_angle(cote)), 0.0, cos(_angle(cote)))


## Au milieu d'une côte, dans le monde.
func place_sur(cote: int) -> Vector3:
	var rayon := (float(reglages["rayon"]) + float(reglages["rayon_colonne"])) / 2.0
	return to_global(_travers(cote) * rayon + Vector3.UP * (hauteur_de(cote) + 0.05))


## La côte où il est posé (ou la dernière dépassée s'il est en l'air).
func cote_de(joueur: Node3D) -> int:
	var ici := to_local(joueur.global_position)
	var par_tour := int(reglages["cotes_par_tour"])
	var secteur := posmod(roundi(atan2(ici.x, ici.z) / TOUR * par_tour), par_tour)
	var meilleure := -1
	for cote in range(secteur, int(reglages["cotes"]), par_tour):
		if hauteur_de(cote) <= ici.y + 0.3:
			meilleure = cote
	return meilleure


# --- L'acide -----------------------------------------------------------------------------

# Pris par l'acide : une colonne le remonte sur une côte qui a de l'avance. L'acide
# est arrêté tant qu'il paie.
func _repecher(joueur: Node3D) -> void:
	punir(joueur, "terre", "acide")
	var voulue := acide + float(reglages["acide_marge"])
	var cote := clampi(ceili(voulue / float(reglages["cote_hauteur"])), 0, sommet())
	plateforme.porter(joueur, place_sur(cote))


# --- Le cœur bat ---------------------------------------------------------------------------

# À tour de rôle. Une couleur revenue trop tôt pour les recharges du dash ou du
# bouclier laisse la place à l'autre, ou à un battement sans onde.
func _prochaine_onde() -> String:
	var quand := _temps + maxf(_entree, 0.0) + float(reglages["battement_s"])
	for couleur: String in [_voulue, _autre(_voulue)]:
		if quand - _derniere[couleur] >= _recharge(couleur) - 0.01:
			_derniere[couleur] = quand
			_voulue = _autre(couleur)
			return couleur
	return ""


static func _autre(couleur: String) -> String:
	return "jaune" if couleur == "rouge" else "rouge"


# Le bouclier se recharge une fois baissé : garde et recharge s'ajoutent.
static func _recharge(couleur: String) -> float:
	var fiche := Catalogue.obtenir_capacite("dash" if couleur == "rouge" else "blocage")
	return float(fiche.get("delai_recharge", 0.0)) + float(fiche.get("duree_blocage", 0.0))


func _battre(delta: float) -> void:
	_depuis_battement += delta
	var part := minf(_depuis_battement / float(reglages["battement_s"]), 1.0)
	_annoncer(part)
	if part < 1.0:
		return
	_depuis_battement = 0.0
	plateforme.son("battement", _coeur.global_position)
	for joueur in exposes():
		if onde == "rouge" and not gestes().esquive(joueur):
			punir(joueur, "feu", "onde")
		elif onde == "jaune" and not Gestes.pare(joueur):
			punir(joueur, "eau", "onde")
	battement.emit(onde)
	_avant_examen -= 1
	onde = _prochaine_onde()


# Tout le ventre prend la couleur, et un anneau de lumière descend sur chacun : il
# arrive à l'instant du battement.
func _annoncer(part: float) -> void:
	var teinte := Color("3a1512")
	if onde != "":
		teinte = Formes.couleur("esquiver" if onde == "rouge" else "parer")
	_peau.emission = teinte
	_peau.emission_energy_multiplier = 0.15 + (part * part * 0.9 if onde != "" else 0.1)
	_coeur.scale = Vector3.ONE * (1.0 + 0.18 * maxf(1.0 - part * 5.0, 0.0))
	for joueur in _lueurs:
		if not is_instance_valid(joueur):
			continue
		if not _anneaux_onde.has(joueur):
			_anneaux_onde[joueur] = _creer_l_anneau()
		var anneau: MeshInstance3D = _anneaux_onde[joueur]
		anneau.visible = onde != "" and Gestes.vivant(joueur)
		if anneau.visible:
			anneau.material_override = Formes.matiere(Color(teinte, 0.6), 2.0)
			anneau.global_position = Vector3(global_position.x,
				joueur.global_position.y + 0.9 + HAUTEUR_ONDE * (1.0 - part), global_position.z)


func _creer_l_anneau() -> MeshInstance3D:
	var forme := TorusMesh.new()
	forme.inner_radius = float(reglages["rayon"]) - 0.9
	forme.outer_radius = float(reglages["rayon"])
	forme.rings = 32
	forme.ring_segments = 6
	var anneau := Formes.maille(forme, null)
	anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(anneau)
	return anneau


# --- Le cœur -----------------------------------------------------------------------------------

func _ouvrir_l_examen() -> void:
	au_coeur = true
	for anneau in _anneaux_onde.values():
		anneau.visible = false
	_peau.emission = Formes.couleur("esquiver")
	_peau.emission_energy_multiplier = 0.35
	ver.global_position = _coeur.global_position + Vector3.DOWN * 1.0
	ver.reset_physics_interpolation()
	ver.touchable = true
	au_sommet.emit()
	plateforme.ouvrir_examen(_coeur)


# Raté : le cœur se referme le temps de quelques battements.
func examen_fini(reussi: bool) -> void:
	if reussi:
		finie.emit()
		return
	au_coeur = false
	ver.touchable = false
	_avant_examen = int(reglages["ondes_apres_echec"])
	_depuis_battement = 0.0
	onde = _prochaine_onde()


# --- Le décor -------------------------------------------------------------------------------------

func _construire() -> void:
	var rayon := float(reglages["rayon"])
	var interieur := float(reglages["rayon_colonne"])
	var haut := hauteur_de(sommet())
	var total := haut + PLAFOND - FOND
	var os := _sombre(Color("d8c9a6"))
	for cote in int(reglages["cotes"]):
		_creer_la_cote(cote, interieur, rayon, os)
	# Après la dernière côte, le palier s'arrête contre un os.
	var butee := boite(Vector3(0.6, 5.0, rayon - interieur))
	var bout := _angle(int(reglages["cotes"]) - 0.5)
	butee.position = Vector3(sin(bout), 0.0, cos(bout)) * (rayon + interieur) / 2.0 + Vector3.UP * (haut + 2.5)
	butee.rotation.y = bout
	_solides.append(butee)
	add_child(butee)
	# Sa colonne, au milieu : personne ne tombe par là. Le cœur est posé dessus.
	var fut := CylinderShape3D.new()
	fut.radius = interieur
	fut.height = haut - FOND
	var collision := CollisionShape3D.new()
	collision.shape = fut
	var colonne := StaticBody3D.new()
	colonne.collision_mask = 0
	colonne.add_child(collision)
	colonne.position.y = (haut + FOND) / 2.0
	var tronc := CylinderMesh.new()
	tronc.top_radius = interieur
	tronc.bottom_radius = interieur
	tronc.height = haut - FOND
	tronc.radial_segments = 16
	colonne.add_child(Formes.maille(tronc, _sombre(Color("7a3b34"))))
	_solides.append(colonne)
	add_child(colonne)
	var pans := 20
	for i in pans:
		var angle := i * TAU / pans
		var mur := boite(Vector3(TAU * rayon / pans + 0.8, total, 1.0))
		mur.position = Vector3(sin(angle), 0.0, cos(angle)) * (rayon + 0.5) + Vector3.UP * (FOND + total / 2.0)
		mur.rotation.y = angle
		_solides.append(mur)
		add_child(mur)
	var boyau := CylinderMesh.new()
	boyau.top_radius = rayon + 0.2
	boyau.bottom_radius = rayon + 0.2
	boyau.height = total
	boyau.radial_segments = 28
	_peau = _sombre(Color("6b2a26"))
	_peau.emission_enabled = true
	var paroi := Formes.maille(boyau, _peau)
	paroi.position.y = FOND + total / 2.0
	paroi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED  # noir dedans
	add_child(paroi)
	var disque := CylinderMesh.new()
	disque.top_radius = rayon
	disque.bottom_radius = rayon
	disque.height = 0.2
	disque.radial_segments = 28
	_nappe = Formes.maille(disque, Formes.matiere(Formes.couleur("acide"), 1.2))
	add_child(_nappe)
	var boule := SphereMesh.new()
	boule.radius = 2.2
	boule.height = 4.8
	_coeur = Formes.maille(boule, Formes.matiere(Color("c22a2a"), 0.8))
	_coeur.position.y = haut + 2.0
	add_child(_coeur)


func _creer_la_cote(cote: int, interieur: float, exterieur: float, os: Material) -> void:
	var dessous := PackedVector3Array()
	var dessus := PackedVector3Array()
	var y := hauteur_de(cote)
	# Le bord extérieur est droit : il dépasse un peu dans la peau.
	for coin: Array in [[-0.495, interieur - 0.2], [-0.495, exterieur + 0.7], [0.495, exterieur + 0.7], [0.495, interieur - 0.2]]:
		var angle := _angle(cote + float(coin[0]))
		var point := Vector3(sin(angle), 0.0, cos(angle)) * float(coin[1])
		dessous.append(point + Vector3.UP * (y - 0.5))
		dessus.append(point + Vector3.UP * y)
	var forme := ConvexPolygonShape3D.new()
	forme.points = dessous + dessus
	var collision := CollisionShape3D.new()
	collision.shape = forme
	var corps := StaticBody3D.new()
	corps.collision_mask = 0
	corps.add_child(collision)
	corps.add_child(Formes.maille(Formes.bloc(dessous, dessus), os))
	_solides.append(corps)
	add_child(corps)


# Dans le ventre, seule la flamme du héros éclaire.
static func _sombre(teinte: Color) -> StandardMaterial3D:
	var matiere: StandardMaterial3D = Formes.matiere(teinte).duplicate()
	matiere.disable_ambient_light = true
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	return matiere


func _rendre_solide(solide: bool) -> void:
	for corps: StaticBody3D in _solides:
		corps.collision_layer = Calques.DECOR if solide else 0


func _eclairer(joueur: Node3D) -> void:
	var flamme := OmniLight3D.new()
	flamme.light_color = Color("ffb066")
	flamme.light_energy = 2.5
	flamme.omni_range = float(reglages["lumiere_portee"])
	add_child(flamme)
	_lueurs[joueur] = flamme
