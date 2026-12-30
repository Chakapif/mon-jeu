extends "res://scripts/gardien_de_vague.gd"
## =============================================================================
## gardien_d_epreuve.gd — Le gardien d'un coin de Jeanzantest
## =============================================================================
## Posé par epreuves.gd, directement sous le nœud des vagues. Les attaques sont celles d'un
## gardien de vague. Ce qui change : il garde son coin (marche_de_coin.gd), il a moins de
## vie, il s'énerve sous la moitié, et la cuirasse ne fait pas plus mal contre lui.
## Réglages : epreuves.json, son coin.

## Il vient de tomber. Une seule fois.
signal vaincu

const CHEMIN_D_EPREUVE := "res://scripts/gardien_d_epreuve.gd"
const CHEMIN_EPREUVES := "res://scripts/epreuves.gd"  # il charge déjà ce fichier-ci
const MarcheDeCoin := preload("res://scripts/marche_de_coin.gd")

## Lu par Styles.facteur_contre() et Explosion.force_contre().
var sans_contre := true
## Son coin, de 1 à 4.
var rang := 0

var _enerve := false


static func creer_pour(rang_: int) -> CharacterBody3D:
	var coin: Dictionary = (load(CHEMIN_EPREUVES) as GDScript).coin(rang_)
	var iles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	var gardien: CharacterBody3D = (load(SCENE) as PackedScene).instantiate()
	gardien.set_script(load(CHEMIN_D_EPREUVE))
	gardien.id_pnj = coin["gardien"]
	gardien.rang = rang_
	gardien.reglage = iles["monstres"][coin["gardien"]].merged(coin.get("reglage", {}), true)
	gardien.reglage["degats_part"] = float(coin["degats_part"])
	gardien.reglage["annonce_s"] = float(gardien.reglage["annonce_s"]) * float(Assaut.reglages()["gardiens"]["annonce"])
	gardien.gains = iles["butin"]
	gardien.duree_corps = float(iles["duree_cadavre_s"])
	gardien.actif = true
	return gardien


func _ready() -> void:
	super()
	experience_donnee = int(_epreuves()["experience"])  # progression_joueur.gd la lit juste après


static func _epreuves() -> Dictionary:
	return (load(CHEMIN_EPREUVES) as GDScript).reglages()


## Une fois en place. Sa vie se fixe ici, d'après le niveau du héros. [param part_de_vie] :
## ce qu'il lui en reste.
func preparer_pour(rang_: int, part_de_vie := 1.0) -> void:
	rang = rang_
	var coin: Dictionary = (load(CHEMIN_EPREUVES) as GDScript).coin(rang)
	pv_max = get_node("/root/Joueur").personnage.degats_au_niveau(int(coin["vie"]))
	personnage.definir_pv_max(pv_max)
	personnage.definir_pv(clampi(roundi(pv_max * part_de_vie), 1, pv_max))
	set_meta("poids", int(_epreuves()["poids_au_chateau"]))
	_barre.definir(personnage.obtenir_nom(), pv_max)
	_barre.actualiser(personnage.obtenir_pv())


# Dans son coin, il attend. Sur la route du château, il casse tout comme les autres.
func _suivre_sa_route(delta: float) -> void:
	if marche is MarcheDeCoin and marche.arrive():
		_regarder(marche.regard())
	else:
		super(delta)


func attaquer() -> bool:
	_s_enerver()
	return super()


# Entre deux coups seulement : celui qui est annoncé garde sa durée.
func _s_enerver() -> void:
	if _enerve or personnage.obtenir_pv() * 2 > pv_max:
		return
	_enerve = true
	for duree: String in ["annonce_s", "repos_s"]:
		reglage[duree] = float(reglage[duree]) * float(_epreuves()["mi_vie_rythme"])


# Ses trois objets sont l'affaire d'epreuves.gd.
func _laisser_butin() -> void:
	vaincu.emit()
