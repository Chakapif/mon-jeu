extends RefCounted
## =============================================================================
## chiffres.gd — Les chiffres de dégâts en métal gravé (carte d'essai)
## =============================================================================
## chiffres_degats.gd garde tout : quand, où, quelle taille, combien de temps. Ici,
## seulement la police, le métal et le contour. Un coup critique n'a plus de « ! » :
## une entaille brûlante passe derrière lui. Couleurs : « chiffres » de
## bdd/data/signes_realistes.json.

const Signes := preload("res://scripts/signes/signes.gd")
const METAL := preload("res://scripts/signes/chiffres.gdshader")
const SORTES: Array[String] = ["auto", "sort", "fort", "critique", "mot", "en_vol", "en_vol_critique", "soin"]
const CONTOUR := 0.16  # part de la taille
const OMBRE := 0.42    # la même, pour l'ombre douce qui le détache d'un fond clair

var police: Font
var elan := 0.16       # il naît un peu plus gros

var _dessin: Control
var _matiere := ShaderMaterial.new()
var _entaille: Texture2D
var _taille := 0.0


func _init(dessin: Control) -> void:
	_dessin = dessin
	var r: Dictionary = Signes.reglages()["chiffres"]
	police = Signes.police("titre", int(r["graisse"]))
	_entaille = load(Signes.DOSSIER % "entaille")
	_matiere.shader = METAL
	var haut := PackedColorArray()
	var bas := PackedColorArray()
	var chaud := PackedFloat32Array()
	for sorte in SORTES:
		haut.append(Color(String(r["styles"][sorte]["haut"])))
		bas.append(Color(String(r["styles"][sorte]["bas"])))
		chaud.append(float(r["styles"][sorte]["chaud"]))
	_matiere.set_shader_parameter("haut", haut)
	_matiere.set_shader_parameter("bas", bas)
	_matiere.set_shader_parameter("chaud", chaud)
	dessin.material = _matiere


## Les tailles viennent de chiffres_degats.json ; [param taille] : le facteur choisi avec F1.
func mesurer(styles: Dictionary, taille: float) -> void:
	if taille == _taille:
		return
	_taille = taille
	var corps := PackedFloat32Array()
	for sorte in SORTES:
		corps.append(maxf(float(styles[sorte]["taille"]) * taille, 1.0))
	_matiere.set_shader_parameter("corps", corps)


## Dessine un chiffre, le repère déjà posé sous le milieu de son texte.
func dessiner(texte: String, sorte: String, corps: int, largeur: float, opacite: float) -> void:
	var rang := SORTES.find(sorte) / 255.0
	var origine := Vector2(-largeur / 2.0, 0.0)
	if sorte.ends_with("critique"):
		var long := largeur * 1.9
		var haut := corps * 1.15
		_dessin.draw_texture_rect(_entaille, Rect2(-long / 2.0, -corps * 0.36 - haut / 2.0, long, haut), false,
			Color(rang, 0.5, 0.0, opacite))
	for bord: Array in [[OMBRE, 0.22], [CONTOUR, 0.9]]:
		_dessin.draw_string_outline(police, origine, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, corps,
			maxi(roundi(corps * bord[0]), 2), Color(rang, 1.0, 0.0, opacite * bord[1]))
	_dessin.draw_string(police, origine, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, corps, Color(rang, 0.0, 0.0, opacite))
