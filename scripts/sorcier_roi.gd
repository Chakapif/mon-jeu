extends "res://scripts/sorcier.gd"
## =============================================================================
## sorcier_roi.gd — Le sorcier de mise en scène, avec le corps du combat final
## =============================================================================
## Carte d'essai, système « roi_dechu » : c'est le même personnage du lac jusqu'au dernier
## duel. Mêmes scènes, mêmes places, mêmes durées que sorcier.gd ; seuls le corps et les gestes
## changent. Son armure est entière : les fissures viennent des duels.
## Réglages : « mise_en_scene », dans boss_final/corps_sorcier.json.

const Corps := preload("res://scripts/boss_final/sorcier/corps_sorcier.gd")

var corps: Corps
var lieu := "lac"

var _fiche: Dictionary = ReglagesBossFinal.lire("corps_sorcier")
var _appel := 0  # change à chaque geste demandé


func _ready() -> void:
	taille = float(_fiche["mise_en_scene"]["taille_m"][lieu])
	corps = Corps.new()
	corps.entier = true
	corps.scale = Vector3.ONE * taille / float(_fiche["hauteur_m"])
	add_child(corps)


## Les noms de gestes de l'ancien modèle. Ses jambes suivent ses pas toutes seules.
func jouer(nom: String) -> void:
	_appel += 1
	corps.jouer(_fiche["mise_en_scene"]["gestes"].get(nom, "attente"))


func tenir_le_geste() -> void:
	_appel += 1
	corps.tenir_le_geste()
	_noter()


## L'épée levée, la foudre tombe dessus. Il la garde levée si on le lui redemande aussitôt ;
## sinon il la baisse.
func incanter() -> void:
	_appel += 1
	var appel := _appel
	if corps.geste() == "incante":
		corps.foudroyer()
	else:
		corps.tenir_le_geste()
		_noter()
	await get_tree().create_timer(float(_fiche["mise_en_scene"]["epee_levee_s"]), false).timeout
	if appel == _appel and is_inside_tree():
		corps.jouer("attente")


func _noter() -> void:
	get_node("/root/Debug").noter("sorcier", "le roi déchu (%.1f m) lève son épée" % taille)
