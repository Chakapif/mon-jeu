extends Node
## =============================================================================
## talents_arc.gd — La branche « Arc » : ce que chaque choix change aux flèches
## =============================================================================
## Posé par sorts_talents.gd. combat_joueur.gd (_tirer) lui montre chaque flèche avant qu'elle
## parte ; coup_automatique.gd et ultimes_talents.gd lui demandent le reste. Les choix et
## leurs nombres sont dans data/talents.json (« permet », « reglages ») :
##   perforante, clouante, ricochet             le tir puissant
##   tir_en_roulant                             la roulade (Souplesse : sorts_talents.gd)
##   souffle_explosif, brasier, grappe          la flèche explosive
##   bout_portant, serre                        le tir en éventail
##   barrage                                    la pluie de flèches (Tempête : des nombres)
##   guetteur, carquois_vivant, sang_froid      la règle d'archer
## Perforer, rebondir et surprendre sont dans projectile.gd : une flèche sait le faire seule.

const Controles := preload("res://scripts/controles_ennemi.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Projectile := preload("res://scripts/projectile.gd")
const FlecheExplosive := preload("res://scripts/fleche_explosive.gd")
const SolEnFeu := preload("res://scripts/sol_en_feu.gd")

const PUISSANT := "tir_puissant"
const EVENTAIL := "tir_en_eventail"
const SIMPLE := "auto_attaque"
const FLECHES := [PUISSANT, EVENTAIL, SIMPLE, "tir_rapide"]
## Là où le sang-froid allonge la portée.
const PORTEES := ["tir_puissant.portee", "tir_en_eventail.portee", "tir_auto.portee"]
const ARC := {"demande_arme": "distance"}
## De combien les flèches serrées partent de côté, en mètres par radian d'éventail.
const COTE := 3.0
const IMMOBILE := 0.3  # m/s

var _sorts: Node
var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node
var _talents: RefCounted
var _simples := 0      # flèches simples tirées, pour le carquois
var _immobile := 0.0   # s
var _calme := false


func _ready() -> void:
	_sorts = get_parent()
	_combat = _sorts.get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")
	_talents = _donnees.talents
	_sorts.roule.connect(_tirer_en_roulant)


func _exit_tree() -> void:
	_talents.du_moment = {}


# --- Les flèches ----------------------------------------------------------------

## Vrai si les flèches de [param capacite] doivent se rejoindre sur la cible.
func serre(capacite: Dictionary, cible) -> bool:
	return capacite.get("id", "") == EVENTAIL and _talents.permet("serre") \
		and is_instance_valid(cible) and cible.est_vivant()


## Prépare [param fleche], tirée par [param capacite], selon les talents pris.
func armer(fleche: Projectile, capacite: Dictionary) -> void:
	var id: String = capacite.get("id", "")
	if fleche is FlecheExplosive:
		_armer_l_explosive(fleche)
		return
	if not id in FLECHES or _sorts.frappes.refus(ARC) != "":
		return
	if _talents.permet("guetteur"):
		fleche.surprise = _talents.reglage("guetteur", "fois")
	fleche.perce = _calme or id == PUISSANT and _talents.permet("perforante")
	if id == PUISSANT and _talents.permet("ricochet"):
		fleche.rebonds = int(_talents.reglage("ricochet", "rebonds"))
		fleche.rayon_de_rebond = _talents.reglage("ricochet", "rayon_m")
		fleche.part_du_rebond = _talents.reglage("ricochet", "part")
		fleche.part_seul = _talents.reglage("ricochet", "part_seul")
	if id == PUISSANT and _talents.permet("clouante"):
		fleche.coup_porte.connect(_clouer)
	if id == EVENTAIL and _talents.permet("bout_portant"):
		fleche.coup_porte.connect(_repousser)


func _clouer(ennemi: Node3D, _degats: int) -> void:
	var controles := Controles.de(ennemi) if ennemi.est_vivant() else null
	if controles == null:
		return
	if controles.resiste():
		controles.alourdir(_talents.reglage("clouante", "boss_part"), _talents.reglage("clouante", "boss_s"))
		_noter("clouante : boss ralenti")
	elif controles.immobiliser(_talents.reglage("clouante", "cloue_s")):
		_noter("clouante : cloué")


func _repousser(ennemi: Node3D, _degats: int) -> void:
	var vers := ennemi.global_position - _joueur.global_position
	if vers.length() > _talents.reglage("bout_portant", "portee_m") or not ennemi.est_vivant():
		return
	var controles := Controles.de(ennemi)
	if controles != null and controles.repousser(vers, _talents.reglage("bout_portant", "recul_m")):
		_noter("bout portant : repoussé")


# --- La flèche explosive ----------------------------------------------------------

func _armer_l_explosive(fleche: FlecheExplosive) -> void:
	fleche.met_a_terre = fleche.met_a_terre and _talents.permet("souffle_explosif")
	if _talents.permet("brasier"):
		fleche.sautee.connect(_embraser.bind(fleche.degats_explosion, fleche.rayon_explosion, fleche.sort))
	if _talents.permet("grappe"):
		fleche.recul = 0.0  # repoussés, ils seraient partis quand les éclats tombent
		fleche.sautee.connect(_diviser.bind(fleche.degats_explosion, fleche.sort))


func _embraser(point: Vector3, degats: int, rayon: float, sort: String) -> void:
	var feu := SolEnFeu.new()
	feu.rayon = rayon
	feu.duree = _talents.reglage("brasier", "duree_s")
	feu.entre_deux = _talents.reglage("brasier", "toutes_les_s")
	feu.degats = maxi(roundi(degats * _talents.reglage("brasier", "part")), 1)
	feu.sort = sort
	feu.coup_porte.connect(_combat.coup_porte.emit)
	feu.position = point
	_joueur.get_parent().add_child(feu)
	_noter("brasier : sol en feu")


func _diviser(point: Vector3, degats: int, sort: String) -> void:
	var monde: Node3D = _joueur.get_parent()
	var nombre := int(_talents.reglage("grappe", "nombre"))
	var rayon: float = _talents.reglage("grappe", "rayon_m")
	var force := maxi(roundi(degats * _talents.reglage("grappe", "part")), 1)
	var tour := randf() * TAU
	var pris := {}  # un corps énorme serait sous tous les éclats à la fois
	for i in nombre:
		var vers := Vector3.FORWARD.rotated(Vector3.UP, tour + TAU * i / nombre)
		var but: Vector3 = point + vers * _talents.reglage("grappe", "ecart_m")
		var mur := Explosion.obstacle(monde, point, but)
		if not mur.is_empty():
			but = mur.position - vers * 0.2
		await get_tree().create_timer(_talents.reglage("grappe", "entre_deux_s"), false).timeout
		if not is_inside_tree() or not is_instance_valid(monde):
			return
		get_node("/root/Debug").annoncer_coup(sort)
		var touches: Array = []
		EffetsSorts.explosion(monde, but, rayon, "", "joueur")
		for ennemi: Node3D in _sorts.ennemis_atteignables():
			var loin := Explosion.distance_au_corps(but, ennemi)
			var deja: int = pris.get(ennemi.get_instance_id(), 0)
			if loin > rayon or deja >= int(_talents.reglage("grappe", "au_plus")) \
					or not Explosion.voit(monde, but, ennemi.global_position + Explosion.HAUTEUR_CORPS, ennemi):
				continue
			pris[ennemi.get_instance_id()] = deja + 1
			var donnes := Explosion.blesser(ennemi, force, true, "", true)
			touches.append([ennemi, donnes, loin])
			_combat.coup_porte.emit(ennemi, donnes)
		Projectile.journaliser(get_tree(), sort, null, touches)
	_noter("grappe : %d éclats" % nombre)


# --- Tirer en plus -----------------------------------------------------------------

# Le héros recule : une flèche part sur sa cible, ou sur l'ennemi le plus proche.
func _tirer_en_roulant(_depart: Vector3) -> void:
	if not _talents.permet("tir_en_roulant") or _sorts.frappes.refus(ARC) != "":
		return
	var tir: Dictionary = _donnees.capacite("coup_puissant")
	if tir.get("id", "") != PUISSANT:
		return
	var cible: Node3D = _combat._cible_du_clic()
	if cible == null or _combat._refus_de_visee(cible, tir) != "":
		cible = _combat._ennemi_le_plus_proche(tir)
	if cible == null:
		return
	tir["degats"] = roundi(float(tir["degats"]) * _talents.reglage("tir_en_roulant", "part"))
	_tirer(tir, cible)
	_noter("tir en roulant")


## Une flèche simple vient de partir sur [param cible] : la cinquième en emmène deux autres.
func compter_une_simple(tir: Dictionary, cible: Node3D) -> void:
	if not _talents.permet("carquois_vivant"):
		_simples = 0
		return
	_simples += 1
	if _simples < int(_talents.reglage("carquois_vivant", "toutes_les")):
		return
	_simples = 0
	var ecart := deg_to_rad(_talents.reglage("carquois_vivant", "ecart_degres"))
	for cote: float in [-ecart, ecart]:
		_tirer(tir, cible, cote)
	_noter("carquois vivant : éventail")


# Par le même chemin que les autres tirs. Ce que CombatJoueur préparait est rendu tel quel.
func _tirer(tir: Dictionary, cible: Node3D, ecart := 0.0) -> void:
	var avant := [_combat._en_cours, _combat._cible, _combat._cible_designee]
	_combat._en_cours = tir
	_combat._cible = cible
	_combat._cible_designee = ecart == 0.0  # écartée, elle file droit
	_combat._tirer(ecart)
	_combat._en_cours = avant[0]
	_combat._cible = avant[1]
	_combat._cible_designee = avant[2]


# --- Sang-froid ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var bouge := Vector2(_joueur.velocity.x, _joueur.velocity.z).length() > IMMOBILE
	_immobile = 0.0 if bouge or not _talents.permet("sang_froid") else _immobile + delta
	var calme: bool = _talents.permet("sang_froid") and _immobile >= _talents.reglage("sang_froid", "immobile_s") \
		and _sorts.frappes.refus(ARC) == ""
	if calme == _calme:
		return
	_calme = calme
	_talents.du_moment = {}
	if calme:
		for nom: String in PORTEES:
			_talents.du_moment[nom] = _talents.reglage("sang_froid", "portee_m")
		_noter("sang-froid : prêt")


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("talents", message)
