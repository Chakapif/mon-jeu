extends Node3D
## =============================================================================
## acte1b.gd — Les lieux des quêtes 4 à 6 de l'histoire, sur la carte d'essai
## =============================================================================
## Système « histoire » (scripts/histoire/), carte d'essai seulement : main.gd l'ajoute,
## il s'en va seul ailleurs. Il pose le phare (toujours là), et passe à chacun, deux fois
## par seconde, l'étape en cours de sa quête :
##   phare.gd   quête 4, « Le phare »
##   cale.gd    quête 5, « Trois coups de cloche » (avec le navire fantôme)
##   messe.gd   quête 6, « L'église noire »
## Et retenue_du_monde.gd : pendant une scène d'une des dix-huit quêtes, l'horloge du monde attend.
## Les fiches : scripts/bdd/data/essai/histoire/04…06 ; les réglages :
## scripts/bdd/data/essai/histoire/acte1b/lieux.json. Chacun finit ses étapes en notant au
## journal « [histoire] passage : … », que les fiches attendent.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Phare := preload("res://scripts/histoire_acte1b/phare.gd")
const Cale := preload("res://scripts/histoire_acte1b/cale.gd")
const Messe := preload("res://scripts/histoire_acte1b/messe.gd")
const RetenueDuMonde := preload("res://scripts/histoire_acte1b/retenue_du_monde.gd")
const Etalement := preload("res://scripts/etalement.gd")
const CHEMIN := "res://scripts/bdd/data/essai/histoire/acte1b/lieux.json"
const SCENE_ESSAI := "res://scenes/essai.tscn"
const INTERVALLE_S := 0.5
const Commandes := preload("res://scripts/commandes_terminal.gd")

var reglages: Dictionary
var phare: Phare
var cale: Cale
var messe: Messe
var pret := false
var _attente := 0.0


static func lire() -> Dictionary:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN)) if FileAccess.file_exists(CHEMIN) else null
	return lu if lu is Dictionary else {}


func _init() -> void:
	name = "LieuxActe1b"


func _ready() -> void:
	set_physics_process(false)  # avant de partir aussi : elle suivrait un phare jamais bâti
	var carte := get_parent().scene_file_path if get_parent() != null else ""
	reglages = lire()
	if not Histoire.actif() or carte != SCENE_ESSAI or reglages.is_empty():
		queue_free()
		return
	# Tout de suite : la liste « À tester » regarde ses commandes à l'ouverture de la carte.
	Commandes.ajouter("cale", "quête 5 : la scène de la cale, sur le pont du navire à quai, la trappe à ouvrir", _commande_cale)
	tree_exiting.connect(func() -> void: Commandes.oublier("cale"))
	add_child(RetenueDuMonde.new())
	# Le sol n'a sa collision qu'après une image de physique. Puis son tour (etalement.gd).
	await Etalement.son_tour(self, "phare, cale et messe")
	if not is_inside_tree():
		return
	_batir_le_phare()
	cale = Cale.new(reglages, phare)
	add_child(cale)
	messe = Messe.new(reglages)
	add_child(messe)
	get_node("/root/Debug").ligne_notee.connect(_sur_trace)
	pret = true
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = INTERVALLE_S
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var quete := _quete()
	var etape := _etape()
	if quete == Phare.QUETE and etape == "cote" and (phare.allume or phare.porte_ouverte) \
			and not get_node("/root/Joueur").histoire.sait("fait:phare_ouvert"):
		_batir_le_phare()  # la quête reprise du début (« À tester ») : le phare d'avant elle
	phare.suivre(etape if quete == Phare.QUETE else "", heros)
	cale.suivre(etape if quete == Cale.QUETE else "", heros, INTERVALLE_S)
	messe.suivre(etape if quete == Messe.QUETE else "", heros)


# « À tester » : la quête 5 reprise (sa partie copiée, comme tout bouton d'histoire), puis la
# scène de la cale, sans la marche ni l'attente du navire.
func _commande_cale(_mots: PackedStringArray) -> String:
	var dit := Commandes.executer("/histoire 5")
	if _quete() != Cale.QUETE or cale == null:
		return dit
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	cale.scene_a_quai.call_deferred(heros)
	return "Quête 5, la cale : le navire vient à quai, tu seras sur son pont. La trappe est à côté."


func _batir_le_phare() -> void:
	var place := Vector3.INF
	if phare != null:
		place = phare.position  # l'ancien est encore là, le sol se chercherait sur son toit
		if is_instance_valid(phare.gardien):
			phare.gardien.queue_free()
		phare.name = "PhareDAvant"
		phare.queue_free()
		get_node("/root/Debug").noter("histoire", "phare : rebâti, la quête 4 reprend du début")
	phare = Phare.new(reglages["phare"])
	phare.position = place if place != Vector3.INF else Phare.chercher_sa_place(self, reglages["phare"])  # avant _ready, qui pose les épaves
	add_child(phare)
	if cale != null:
		cale.phare = phare


func _sur_trace(texte: String) -> void:
	if _quete() == Cale.QUETE:
		cale.sur_trace(texte, _etape())


func _deroulement() -> RefCounted:
	var histoire := Histoire.ici(self)
	return histoire.deroulement if histoire != null and histoire.get("deroulement") != null else null


func _quete() -> String:
	var d := _deroulement()
	return "" if d == null else str(d.quete_en_cours().get("id", ""))


func _etape() -> String:
	var d := _deroulement()
	return "" if d == null else str(d.etape_en_cours().get("id", ""))
