extends "res://scripts/boss_final/terre/phase_ver.gd"
## =============================================================================
## phase_ventre.gd — DANS SON VENTRE : grimper jusqu'au cœur avant l'acide
## =============================================================================
## Il a avalé les héros. Une pente tourne autour de sa colonne (pente_ventre.gd) ;
## l'acide monte derrière, des pierres dévalent et de l'acide goutte du plafond
## (chutes_ventre.gd). Au sommet, la salle du cœur : l'examen, et le cœur se défend
## (salle_du_coeur.gd). Il recrache tout le monde en mourant.

signal au_sommet

const Chairs := preload("res://scripts/boss_final/terre/chairs_ver.gd")
const Pente := preload("res://scripts/boss_final/terre/pente_ventre.gd")
const Chutes := preload("res://scripts/boss_final/terre/chutes_ventre.gd")
const Salle := preload("res://scripts/boss_final/terre/salle_du_coeur.gd")

## Où est l'acide, compté depuis le bas du ventre.
var acide := 0.0
## L'examen est ouvert.
var au_coeur := false
var pente: Node3D
var chutes: Node3D
var salle: Node3D

var _entree := 0.0
var _repos := 0.0           # secondes avant que le cœur se rouvre
var _nappe: MeshInstance3D
var _coeur: MeshInstance3D
var _lueurs := {}           # héros -> lumière de sa flamme


func _ready() -> void:
	reglages = Formes.reglages()["ventre"]
	position.y = -float(reglages["profondeur"])
	visible = false
	pente = Pente.new()
	add_child(pente)
	pente.construire(reglages)
	chutes = Chutes.new()
	add_child(chutes)
	chutes.preparer(self, pente)
	_creer_le_coeur()
	salle = Salle.new()
	add_child(salle)
	salle.position.y = pente.haut()
	salle.preparer(self, _coeur)


func commencer() -> void:
	super()
	pente.rendre_solide(true)
	acide = -float(reglages["acide_retard"])
	_nappe.position.y = acide
	_entree = float(reglages["entree_s"])
	_repos = 0.0
	au_coeur = false
	ver.touchable = false
	var decalage := 0.0
	for joueur in joueurs():
		plateforme.poser(joueur, pente.place(0.0, decalage) + Vector3.UP * 2.0, pente.repere_a(0.0).basis.x)
		decalage += 1.2
		_eclairer(joueur)
	chutes.commencer()


func arreter() -> void:
	super()
	chutes.arreter()
	salle.arreter()
	for joueur in _lueurs:
		_lueurs[joueur].queue_free()
	_lueurs.clear()
	pente.rendre_solide(false)
	visible = false


func _avancer(delta: float) -> void:
	for joueur in _lueurs:
		if is_instance_valid(joueur):
			_lueurs[joueur].global_position = joueur.global_position + Vector3(0.0, 2.2, 0.0)
	if _entree > 0.0:
		_entree -= delta
		return
	if not plateforme.quelqu_un_paie():
		acide = minf(acide + float(reglages["acide_allure"]) * delta, pente.haut() - float(reglages["acide_marge"]))
	_nappe.position.y = acide
	for joueur in joueurs():
		if plateforme.porte(joueur):
			continue
		pente.retenir(joueur)
		if to_local(joueur.global_position).y < acide:
			_repecher(joueur)
	chutes.avancer(delta, not au_coeur and not joueurs().any(_est_arrive))
	salle.avancer(delta)
	if not au_coeur:
		_repos -= delta
		if _repos <= 0.0 and joueurs().any(_est_arrive):
			_ouvrir_l_examen()


func _est_arrive(joueur: Node3D) -> bool:
	return pente.dans_la_salle(joueur.global_position) and joueur.is_on_floor()


# Pris par l'acide : une colonne le remonte plus haut, avec de l'avance. L'acide est
# arrêté tant qu'il paie.
func _repecher(joueur: Node3D) -> void:
	punir(joueur, "terre", "acide")
	var avance: float = (acide + float(reglages["acide_marge"])) / pente.raideur
	plateforme.porter(joueur, pente.place(clampf(avance, 0.0, pente.longueur - 2.0)))


# --- Le cœur ----------------------------------------------------------------------------

func _ouvrir_l_examen() -> void:
	au_coeur = true
	pente.fermer_la_trappe(true)
	# Ceux qui étaient encore dessous montent avec le sol.
	for joueur in joueurs():
		var ici: Vector3 = pente.to_local(joueur.global_position)
		if ici.y < pente.haut():
			var place := pente.to_global(Vector3(ici.x, pente.haut() + 0.05, ici.z))
			if pente.haut() - ici.y < 0.6:
				joueur.global_position = place
			else:
				plateforme.porter(joueur, place)
	ver.global_position = _coeur.global_position + Vector3.DOWN * 1.0
	ver.reset_physics_interpolation()
	ver.touchable = true
	salle.commencer()
	au_sommet.emit()
	plateforme.ouvrir_examen(_coeur, float(reglages["examen_s"]), float(reglages["esquives_s"]))


# Raté : le cœur se referme un instant, mais il ne s'arrête pas de se défendre.
func examen_fini(reussi: bool) -> void:
	if reussi:
		salle.arreter()
		finie.emit()
		return
	au_coeur = false
	ver.touchable = false
	_repos = float(reglages["repos_s"])


# --- Le décor -------------------------------------------------------------------------------------

func _creer_le_coeur() -> void:
	_nappe = Chairs.acide(float(reglages["rayon"]) + 0.6)
	add_child(_nappe)
	var chair: StandardMaterial3D = Chairs.matiere("chair", true).duplicate()  # à lui seul : il change de couleur
	chair.emission_enabled = true
	chair.emission_texture = Chairs.lueur_du_coeur()
	chair.emission_on_uv2 = true
	chair.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_coeur = Formes.maille(Chairs.coeur(2.2, float(reglages["salle_hauteur"]) - 1.0), chair)
	_coeur.position.y = pente.haut() + 2.0
	add_child(_coeur)


func _eclairer(joueur: Node3D) -> void:
	var flamme := OmniLight3D.new()
	flamme.light_color = Color("ffb066")
	flamme.light_energy = 4.5
	flamme.omni_range = float(reglages["lumiere_portee"])
	add_child(flamme)
	_lueurs[joueur] = flamme
