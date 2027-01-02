extends Node
## =============================================================================
## apres_la_nuit.gd — Après la nuit du grand siège : qui vend, qui entraîne
## =============================================================================
## Histoire « Là où rien ne meurt ». Gaspard et Roland sont morts dans la gorge (quête 11) :
## leur place reste vide pour de bon (histoire.gd les cache). Choix provisoires :
##   - Isaure prend les étagères de Gaspard : elle vend tout (potions comprises).
##   - Thibault, s'il a survécu aux six vagues, ne vend plus : il entraîne, à la place de
##     Roland. Mort, personne n'entraîne plus : les talents restent ce qu'ils sont.
## Le catalogue est changé pendant la partie seulement (rien n'est écrit dans les données),
## et remis comme avant pour un autre héros. Un seul nœud veille, sous /root/Histoire.
## Tant que l'histoire ne le relance pas à l'ouverture d'une carte, il ne vit qu'après un
## script des quêtes 10 et 11 (demandé à l'agent « histoire »).

const NOM := "ApresLaNuit"
const ISAURE := "pnj_marchande_armes"
const THIBAULT := "pnj_marchand_armures"
const INTERVALLE_S := 2.0

var _avant := {}       # ce que disait le catalogue avant
var _applique := ""    # "" : rien ; sinon ce qui est fait, pour le journal
var _attente := 0.0
var _rayons_vus: Dictionary   # ceux qu'on a changés : un catalogue relu en donne d'autres


## Pose le veilleur, une seule fois, sous /root/Histoire.
static func veiller(depuis: Node) -> void:
	var histoire := depuis.get_tree().root.get_node_or_null("Histoire")
	if histoire == null or histoire.get_node_or_null(NOM) != null:
		return
	var veilleur := (load("res://scripts/histoire_acte2b/apres_la_nuit.gd") as GDScript).new() as Node
	veilleur.name = NOM
	histoire.add_child.call_deferred(veilleur)


## Ce qui doit être, selon la mémoire : "" (rien), "isaure", "isaure+thibault".
static func voulu(memoire) -> String:
	if memoire == null or not (memoire.est_mort("gaspard") and memoire.est_mort("roland")):
		return ""
	if memoire.est_mort("isaure"):
		return ""
	return "isaure" if memoire.est_mort("thibault") else "isaure+thibault"


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = INTERVALLE_S
	appliquer()


func appliquer() -> void:
	var joueur := get_node_or_null("/root/Joueur")
	var cible := voulu(joueur.histoire if joueur != null else null)
	var rayons_lus: Dictionary = Catalogue.reglages_marchand().get("rayons", {})
	if _applique != "" and not is_same(rayons_lus, _rayons_vus):
		_avant.clear()  # le catalogue a été relu (autre carte) : tout y est comme avant
		_applique = ""
	if cible == _applique:
		return
	_remettre()
	if cible != "":
		var rayons: Dictionary = Catalogue.reglages_marchand().get("rayons", {})
		_garder("rayons", rayons.duplicate())
		_garder(THIBAULT, Catalogue.obtenir_pnj(THIBAULT).duplicate())
		rayons[ISAURE] = ["tout"]
		_rayons_vus = rayons
		if cible == "isaure+thibault":
			var thibault := Catalogue.obtenir_pnj(THIBAULT)
			rayons.erase(THIBAULT)
			thibault["marchand"] = false
			thibault["maitre_d_armes"] = true
			thibault["nom"] = "Thibault, maître d'armes"
	_applique = cible
	get_node("/root/Debug").noter("histoire", "après la nuit : %s" % {
		"": "chacun à sa place d'avant",
		"isaure": "Isaure vend tout, personne n'entraîne plus",
		"isaure+thibault": "Isaure vend tout, Thibault entraîne"}[cible])


func _garder(cle: String, valeur: Dictionary) -> void:
	if not _avant.has(cle):
		_avant[cle] = valeur


func _remettre() -> void:
	if _avant.has("rayons"):
		var rayons: Dictionary = Catalogue.reglages_marchand().get("rayons", {})
		rayons.clear()
		rayons.merge(_avant["rayons"])
	if _avant.has(THIBAULT):
		var thibault := Catalogue.obtenir_pnj(THIBAULT)
		thibault.clear()
		thibault.merge(_avant[THIBAULT])
	_avant.clear()


func _exit_tree() -> void:
	_remettre()
