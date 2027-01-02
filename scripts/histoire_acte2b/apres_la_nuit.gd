extends Node
## =============================================================================
## apres_la_nuit.gd — Un marchand mort dans l'histoire : qui vend, qui entraîne à sa place
## =============================================================================
## Histoire « Là où rien ne meurt ». Gaspard et Roland meurent dans la gorge (quête 11), Thibault
## parfois dans la brèche (quête 10) : leur place reste vide pour de bon (histoire.gd les cache).
## Choix provisoires :
##   - Isaure a repris l'étal de Gaspard : un bouton chez elle (« reprend », personnages.json).
##   - Thibault mort, elle vend aussi ce qu'il vendait : armures, bijoux, et son sac.
##   - Thibault vivant après la gorge ne vend plus : il entraîne, à la place de Roland, et
##     Isaure vend ce qu'il vendait. Mort, personne n'entraîne plus : les talents se changent
##     toujours dans leur panneau.
## Le catalogue est changé pendant la partie seulement (rien n'est écrit dans les données),
## et remis comme avant pour un autre héros. Un seul nœud veille, sous /root/Histoire, posé à
## chaque ouverture de carte (histoire.gd) : tout se déduit de la mémoire de la partie, une partie
## commencée avant ce réglage est donc réparée aussi.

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


## Ce qui doit être, selon la mémoire : "" (rien), "isaure" (elle vend ce que vendait Thibault),
## "isaure+thibault" (et lui entraîne).
static func voulu(memoire) -> String:
	if memoire == null or memoire.est_mort("isaure"):
		return ""
	if memoire.est_mort("thibault"):
		return "isaure"
	return "isaure+thibault" if memoire.est_mort("gaspard") and memoire.est_mort("roland") else ""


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
		rayons[ISAURE] = rayons.get(ISAURE, []) + rayons.get(THIBAULT, [])
		_rayons_vus = rayons
		Catalogue.reglages_marchand()["remplacants"] = {THIBAULT: ISAURE}
		if cible == "isaure+thibault":
			var thibault := Catalogue.obtenir_pnj(THIBAULT)
			rayons.erase(THIBAULT)
			thibault["marchand"] = false
			thibault["maitre_d_armes"] = true
			thibault["nom"] = "Thibault, maître d'armes"
	_applique = cible
	get_node("/root/Debug").noter("histoire", "après la nuit : %s" % {
		"": "chacun à sa place d'avant",
		"isaure": "Thibault est mort, Isaure vend ses armures",
		"isaure+thibault": "Isaure vend les armures de Thibault, il entraîne"}[cible])


func _garder(cle: String, valeur: Dictionary) -> void:
	if not _avant.has(cle):
		_avant[cle] = valeur


func _remettre() -> void:
	Catalogue.reglages_marchand().erase("remplacants")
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
