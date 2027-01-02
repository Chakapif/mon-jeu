extends Node3D
## =============================================================================
## demon.gd — Le démon de feu, après la dixième manche des mines
## =============================================================================
## La mise en scène : les tambours se taisent, les torches s'éteignent une par une, les
## derniers gobelins s'enfuient, le sol tremble, il surgit sur le pont et le traverse jusqu'à
## la salle. Son combat est dans demon_corps.gd. À sa mort, la manche finit seule, et la suivante attend le nain.
##
## Il retient la fin de sa manche (vagues.gd, retenir_fin) à chaque image, car une partie
## rouverte ne redit pas que la manche commence. Quittée pendant le combat, elle reprend
## sans gobelin, et il recommence. Le contrat : docs/conception/2026-12-30-mines-contrat.md.
## Pour l'essayer tout de suite : /demon au terminal.

## Les tambours se taisent, les torches s'éteignent.
signal commence
## Il est mort : sa manche peut finir.
signal vaincu
## Ce qu'il y a à faire a changé (suivi_quetes.gd).
signal change

const Assaut := preload("res://scripts/assaut.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const Corps := preload("res://scripts/mines/demon_corps.gd")
const CLE := &"demon"

enum Etape { ATTEND, NOIR, COMBAT, VAINCU }

var etape := Etape.ATTEND
var corps: Corps  ## null tant qu'il n'est pas sorti

var _temps := 0.0        # depuis que le noir se fait
var _pas := 0            # combien de fois le sol a tremblé
var _dits := []          # les conseils déjà donnés pendant ce combat
var _tout_de_suite := false
var _au_tombeau := false

@onready var _vagues: Node3D = get_node("../Vagues")
@onready var _lieu: Lieu = get_node("../Lieu")


## assauts_demon.json.
static func reglages() -> Dictionary:
	return Assaut.reglages()["demon"]


func _ready() -> void:
	_vagues.vague_commencee.connect(func(_numero: int) -> void: _recommencer())
	var suivi := get_node_or_null("../SuiviQuetes")
	if suivi != null:
		suivi.ajouter_source(self)
	Commandes.ajouter("demon", "le démon de feu des mines, sans attendre la fin de sa manche", _commande)


func _exit_tree() -> void:
	Commandes.oublier("demon")


func _physics_process(delta: float) -> void:
	if not _vagues.en_cours() or _vagues.numero != int(reglages()["apres_la_vague"]):
		_vagues.liberer_fin(CLE)
		_recommencer()
		return
	if etape == Etape.VAINCU:
		return
	_vagues.retenir_fin(CLE)
	match etape:
		Etape.ATTEND:
			if _peut_venir():
				_faire_le_noir()
		Etape.NOIR:
			_approcher(delta)
		Etape.COMBAT:
			_casser_la_herse()
			_abimer_le_tombeau(delta)


# --- Il arrive -----------------------------------------------------------------------------

# Tous les gobelins sont là, et il n'en reste que quelques-uns.
func _peut_venir() -> bool:
	if _vagues._suite_dans > 0.0:
		return false  # la manche n'est pas encore partie
	if _tout_de_suite:
		_tout_de_suite = false
		_vagues._retirer_les_ennemis()
		_vagues.retenir_fin(CLE)
	var restent: int = _vagues.restants()
	var fuite := int(reglages()["fuite_des"]) if _vagues.has_method("faire_fuir") else 0
	return restent <= fuite and _vagues.ennemis_vivants().size() == restent


func _faire_le_noir() -> void:
	etape = Etape.NOIR
	_temps = 0.0
	_pas = 0
	_dits.clear()
	_au_tombeau = false
	commence.emit()
	_lieu.eteindre_les_torches(float(reglages()["noir_s"]))
	if _vagues.has_method("faire_fuir"):
		_vagues.call("faire_fuir")
	_annoncer("silence")
	change.emit()


func _approcher(delta: float) -> void:
	_temps += delta
	var pas: Array = reglages()["pas_s"]
	if _pas < pas.size() and _temps >= float(pas[_pas]):
		_pas += 1
		get_tree().call_group("impact", "secouer", 0.08 * _pas)
		get_node("/root/Sons").jouer("choc", Lieu.place(reglages()["place"]))
	if _temps >= float(reglages()["arrive_s"]):
		_sortir()


func _sortir() -> void:
	etape = Etape.COMBAT
	corps = Apparition.creer(reglages()["fiche"])
	corps.position = _d_ou_il_vient()
	corps.entree = Lieu.place(reglages()["place"])
	corps.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	corps.set_meta("origine", "démon")
	add_child(corps)
	corps.regler_sa_vie(get_node("/root/Joueur").personnage.degats_au_niveau(int(reglages()["vie"])))
	corps.prepare.connect(_conseiller)
	corps.embrase.connect(_sur_embrase)
	corps.mort.connect(_sur_mort)
	corps.sortir()
	get_tree().call_group("impact", "secouer", 0.5)
	get_node("/root/Sons").jouer("rugissement", corps.global_position + Vector3.UP * 4.0)
	_annoncer("arrive")
	change.emit()


# Sur le pont. Sans pont, là où il allait.
func _d_ou_il_vient() -> Vector3:
	var pont: Array = reglages()["pont"]
	var haut := Vector3(pont[0], 3.0, pont[1])
	var sol := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 4.0, Calques.DECOR))
	return Lieu.place(reglages()["place"]) if sol.is_empty() else sol["position"]


# --- Le combat -----------------------------------------------------------------------------

func _conseiller(attaque: String) -> void:
	if attaque in _dits:
		return
	_dits.append(attaque)
	_vagues._dire(reglages()["conseils"][attaque], Color(1.0, 0.75, 0.4))


func _sur_embrase() -> void:
	_vagues._dire(reglages()["mots"]["embrase"], Color(1.0, 0.45, 0.3))
	change.emit()


# Aucun abri : le héros enfermé dans le tombeau le voit entrer.
func _casser_la_herse() -> void:
	var herse := _vagues.get_node_or_null("Herse")
	if herse != null and herse.baissee() and corps.est_sorti() \
			and corps.global_position.distance_to(Lieu.place("porte")) < float(reglages()["casse_la_herse_m"]):
		herse.casser()
		get_tree().call_group("impact", "secouer", 0.4)


# Le combat se joue dans la salle : le mener au tombeau coûte cher.
func _abimer_le_tombeau(delta: float) -> void:
	var joueur := get_node("/root/Joueur")
	if not corps.est_sorti() or not joueur.personnage.est_vivant() or not Assaut.dans_la_cour(corps.global_position):
		return
	if not _au_tombeau:
		_au_tombeau = true
		_vagues._dire(reglages()["mots"]["au_tombeau"], Color(1.0, 0.5, 0.4))
	if joueur.assaut.abimer(delta, int(reglages()["poids_au_tombeau"])):
		# Le même chemin que dans vagues_chateau.gd : le héros tombe avec lui.
		get_node("/root/Debug").annoncer_attaque("château", _vagues.CHUTE)
		get_node("../Player/CombatJoueur").tuer(true, _vagues.CHUTE)


# La manche finit à l'image suivante : sa récompense, puis la onzième auprès du nain.
func _sur_mort() -> void:
	etape = Etape.VAINCU
	corps = null  # son corps attend d'être fouillé, puis s'en va seul
	_lieu.rallumer_les_torches(float(reglages()["rallume_s"]))
	vaincu.emit()
	_vagues.liberer_fin(CLE)
	change.emit()


# La manche n'est plus la sienne, ou elle repart : il n'est jamais venu.
func _recommencer() -> void:
	var etait := etape
	etape = Etape.ATTEND
	if etait not in [Etape.NOIR, Etape.COMBAT]:
		return
	if corps != null:
		corps.queue_free()
		corps = null
	_lieu.rallumer_les_torches(0.5)
	change.emit()


# --- Ce qu'on lit ----------------------------------------------------------------------------

func _annoncer(mot: String) -> void:
	_vagues._annoncer(reglages()["mots"][mot])
	_vagues._sous_titre.text = reglages()["mots"][mot + "_dessous"]


func suivis() -> Array[Dictionary]:
	var mots: Dictionary = reglages()["mots"]
	if etape == Etape.NOIR:
		return [{"id": "demon", "titre": "…", "suite": mots["suivi_noir"], "objectifs": []}]
	if etape == Etape.COMBAT and corps != null:
		return [{"id": "demon", "titre": corps.personnage.obtenir_nom(), "suite": mots["suivi"][corps.phase - 1], "objectifs": []}]
	return []


func _commande(_mots: PackedStringArray) -> String:
	_vagues.commande(PackedStringArray([str(int(reglages()["apres_la_vague"]))]))
	_tout_de_suite = true
	return "Il arrive. Pas de record pour cette partie."
