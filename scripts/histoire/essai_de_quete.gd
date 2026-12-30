extends RefCounted
## =============================================================================
## essai_de_quete.gd — Le bouton « À tester » d'une quête : un héros d'essai, à part
## =============================================================================
## Système « histoire ». /histoire N prête au joueur un héros d'essai : neuf, du niveau
## de la quête, équipé pour elle, avec la mémoire du monde d'avant elle. La vraie partie
## ne change jamais :
##   - en entrant, elle est écrite une dernière fois, puis plus rien ne s'écrit
##     (Sauvegarde.suspendre()) ; ses octets, le héros, le coffre, le compte et ce que la
##     carte retient sont gardés ici ;
##   - mourir ne coûte rien (groupe « mort_gratuite », posé par histoire.gd) ;
##   - quitter le jeu en plein essai laisse le fichier tel qu'il était ;
##   - en sortant (/histoire_fin, la mort, une autre quête essayée garde le même départ),
##     tout revient tel quel, et le fichier est réécrit octet par octet.
## Chaque entrée et chaque sortie ont leur ligne au journal de partie.

const Recit := preload("res://scripts/histoire/recit.gd")
const Butin := preload("res://scripts/butin.gd")

## La couleur de l'équipement prêté, selon l'acte (choix provisoire, voir le butin sans hasard).
const RARETE_PAR_ACTE := {1: "peu_commun", 2: "rare", 3: "epique", 4: "epique"}
const CARTE := ["au_sol", "chateau", "lieux", "coffres"]

signal note(message: String)

var sauvegarde  # l'autoload Sauvegarde, ou une Sauvegarde.new() des tests
var joueur      # l'autoload Joueur, ou un Joueur.new() des tests
## Le numéro de la quête essayée, 0 hors essai.
var en_cours := 0
var _avant := {}


func _init(la_sauvegarde = null, le_joueur = null) -> void:
	sauvegarde = la_sauvegarde
	joueur = le_joueur


func en_essai() -> bool:
	return en_cours > 0


## Le héros d'essai de la quête [param numero], préparé par [param deroulement].
## Renvoie la fiche, {} si ce numéro n'existe pas (rien n'a changé).
func entrer(numero: int, deroulement: RefCounted) -> Dictionary:
	if Recit.par_numero(numero, deroulement.dossier).is_empty():
		return {}
	if not en_essai():
		_retenir()
	joueur.reinitialiser()
	var fiche: Dictionary = deroulement.preparer(numero)
	var rarete := str(fiche.get("a_tester", {}).get("rarete", RARETE_PAR_ACTE.get(int(fiche.get("acte", 1)), "peu_commun")))
	var portes := _equiper(rarete)
	joueur.personnage.restaurer_tout()
	en_cours = numero
	note.emit("essai : entrée, quête %d (%s), héros d'essai niveau %d, %d pièces %s ; la vraie partie est gardée" % [
		numero, fiche["titre"], joueur.personnage.obtenir_niveau(), portes, rarete])
	return fiche


## Le vrai héros revient, exactement comme avant. [param pourquoi] : pour le journal.
func sortir(pourquoi := "demandé") -> bool:
	if not en_essai():
		return false
	var numero := en_cours
	en_cours = 0
	joueur.charger_dictionnaire(_avant["joueur"].duplicate(true))
	if joueur.get("talents") != null and joueur.talents.has_method("relire_les_arbres"):
		joueur.talents.relire_les_arbres(_avant["arbres"].duplicate(true))
	sauvegarde.coffre.charger_cases(_avant["coffre"].duplicate(true))
	sauvegarde.compte = _avant["compte"].duplicate(true)
	for quoi: String in CARTE:
		sauvegarde.set(quoi, _avant["carte"][quoi].duplicate(true))
	var fichier: Variant = _avant["fichier"]
	if fichier is PackedByteArray:
		var ecrit := FileAccess.open(str(_avant["chemin"]), FileAccess.WRITE)
		if ecrit != null:
			ecrit.store_buffer(fichier)
			ecrit.close()
	sauvegarde.reprendre()
	_avant = {}
	note.emit("essai : sortie (%s), quête %d ; le vrai héros revient, niveau %d" % [
		pourquoi, numero, joueur.personnage.obtenir_niveau()])
	return true


## La place du vrai héros avant l'essai, Vector3.INF si elle n'est pas connue.
func place_d_avant() -> Vector3:
	return _avant.get("place", Vector3.INF)


func retenir_la_place(place: Vector3) -> void:
	if en_essai() and not _avant.has("place"):
		_avant["place"] = place


func _retenir() -> void:
	sauvegarde.suspendre()  # écrite telle qu'elle est, puis plus rien
	var chemin := str(sauvegarde.chemin)
	_avant = {
		"joueur": joueur.vers_dictionnaire().duplicate(true),
		"arbres": joueur.talents.arbres_a_ecrire().duplicate(true) if joueur.get("talents") != null else {},
		"coffre": sauvegarde.coffre.cases().duplicate(true),
		"compte": sauvegarde.compte.duplicate(true),
		"carte": {},
		"chemin": chemin,
		"fichier": FileAccess.get_file_as_bytes(chemin) if FileAccess.file_exists(chemin) else null,
	}
	for quoi: String in CARTE:
		_avant["carte"][quoi] = sauvegarde.get(quoi).duplicate(true)


# Une pièce par emplacement, la première de chaque dans le catalogue, à la couleur voulue.
func _equiper(rarete: String) -> int:
	var portes := 0
	var faits := {}
	for objet: Dictionary in Catalogue.lister_equipements():
		var place := str(objet.get("emplacement", ""))
		if place == "" or faits.has(place) or joueur.est_une_longue_vue(objet["id"]):
			continue
		var cle := Butin.cle(objet["id"], rarete)
		if joueur.inventaire.ramasser(cle) and joueur.equiper(place, cle):
			faits[place] = true
			portes += 1
	return portes
