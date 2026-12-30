extends Node3D
## =============================================================================
## acte1a.gd — Les quêtes 1 à 3 de l'histoire : ce que les fiches ne savent pas dire
## =============================================================================
## Système « histoire », carte d'essai (scenes/essai.tscn, Essais/HistoireActe1a).
## Les fiches (data/essai/histoire/01 à 03) attendent des passages ; ce nœud les écrit
## au journal de partie quand ils arrivent pour de bon :
##   quête 1 : la pluie, sur la route (pluie.gd) ;
##   quête 2 : le héros à la forteresse, la vague de l'horloge du monde est appelée ;
##             le mur des noms, dans la cour (mur_des_noms.gd) ;
##   quête 3 : les tables, les portes griffées, l'enfant sous le plancher (village_vide.gd).
## Il lit l'histoire (/root/Histoire), il ne la change pas : il ne fait que noter
## « [histoire] passage : … », que deroulement.gd reconnaît.
## Réglages : data/essai/histoire/acte1a.json. Tout est provisoire.

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const MurDesNoms := preload("res://scripts/histoire/acte1a/mur_des_noms.gd")
const VillageVide := preload("res://scripts/histoire/acte1a/village_vide.gd")
const Pluie := preload("res://scripts/histoire/acte1a/pluie.gd")
const DONNEES := "res://scripts/bdd/data/essai/histoire/acte1a.json"
const VEILLE_S := 0.5

var reglages: Dictionary
var mur: MurDesNoms
var village: VillageVide
var pluie: Pluie
var _veille := 0.0
var _reessai := 0.0
var _refus := ""


static func lire() -> Dictionary:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	return lu if lu is Dictionary else {}


## Le nœud de la carte, null s'il n'y est pas.
static func ici(noeud: Node) -> Node:
	if not noeud.is_inside_tree():
		return null
	for trouve: Node in noeud.get_tree().get_nodes_in_group("histoire_acte1a"):
		return trouve
	return null


func _ready() -> void:
	if not Catalogue.systeme_actif("histoire"):
		queue_free()
		return
	add_to_group("histoire_acte1a")
	reglages = lire()
	if reglages.is_empty():
		noter("acte 1 : réglages illisibles (%s)" % DONNEES)
		return
	mur = MurDesNoms.new()
	mur.name = "MurDesNoms"
	mur.acte = self
	mur.reglages = reglages["mur"]
	add_child(mur)
	village = VillageVide.new()
	village.name = "VillageVide"
	village.acte = self
	village.reglages = reglages["village"]
	add_child(village)
	pluie = Pluie.new()
	pluie.name = "Pluie"
	pluie.acte = self
	pluie.reglages = reglages["pluie"]
	add_child(pluie)


# --- Ce que lisent mur_des_noms.gd et village_vide.gd -------------------------------

func deroulement():  # deroulement.gd, ou null
	var histoire := get_tree().root.get_node_or_null("Histoire")
	return histoire.deroulement if histoire != null and histoire.get("deroulement") != null else null


## Vrai si la quête [param quete] est à son étape [param etape].
func en_cours(quete: String, etape: String) -> bool:
	var d = deroulement()
	if d == null:
		return false
	return str(d.quete_en_cours().get("id", "")) == quete and str(d.etape_en_cours().get("id", "")) == etape


func memoire():  # memoire_du_monde.gd
	return get_node("/root/Joueur").histoire


func heros() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D


## Une ligne au journal de partie, « [histoire] … ».
func noter(quoi: String) -> void:
	get_node("/root/Debug").noter("histoire", quoi)


## Des phrases à l'écran, comme celles des fiches : au journal (« dit : … ») et en sous-titre.
func dire(phrases: Array) -> void:
	var d = deroulement()
	if d != null:
		d._dire(phrases)
		return
	for phrase: Dictionary in phrases:
		noter("dit : %s : %s" % [phrase.get("qui", ""), phrase.get("texte", "")])


static func a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- La vague de la quête 2 ---------------------------------------------------------

func _process(delta: float) -> void:
	_veille -= delta
	if _veille > 0.0 or reglages.is_empty():
		return
	_veille = VEILLE_S
	_veiller_la_vague()


# La fiche attend « vague N finie » : elle vient de l'horloge du monde, qu'on appelle tant
# que le héros est à la forteresse. Refusée (autre événement, outil ouvert) : plus tard.
func _veiller_la_vague() -> void:
	var r: Dictionary = reglages["vague"]
	if not en_cours(str(r["quete"]), str(r["etape"])):
		_refus = ""
		return
	_reessai -= VEILLE_S
	var lui := heros()
	if _reessai > 0.0 or lui == null:
		return
	var centre := Vector3(float(r["centre"][0]), 0.0, float(r["centre"][1]))
	if a_plat(lui.global_position, centre) > float(r["pres_m"]):
		return
	_reessai = float(r["reessai_s"])
	var horloge := Horloge.de(self)
	if horloge == null:
		_refuser("pas d'horloge du monde sur cette carte")
		return
	if horloge.en_cours() == "vagues":
		return  # elle vient déjà
	var raison: String = horloge.appeler("vagues")
	if raison == "":
		_refus = ""
		noter("passage : la porte, la nuit tombe, la vague est appelée, héros à %d m" % roundi(a_plat(lui.global_position, centre)))
	else:
		_refuser(raison)


func _refuser(raison: String) -> void:
	if raison != _refus:
		_refus = raison
		noter("passage : la porte, la vague attend : %s" % raison)
