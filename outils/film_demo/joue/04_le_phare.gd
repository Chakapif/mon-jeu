extends "res://outils/pilote_combats/04_le_phare.gd"
## Quête 4, Le phare : en haut, il allume le feu ; le gardien se retourne et remonte derrière lui.
## Le combat est celui du pilote (il reste sur la dalle : un pas de trop, et c'est quinze mètres). Ici, quand on tourne.

const FEU_S := 3.0             # le feu qui prend, puis le gardien
const SUIVRE_S := 2.5

var cadreur: Node
var _de := -1


func presse(etape: Dictionary) -> bool:
	return str(etape["id"]) in ["allumer", "gardien"]


func debut(p, etape: Dictionary) -> bool:
	if str(etape["id"]) == "allumer":
		# La molette, trois crans : la dalle est petite, la vue doit rester au-dessus du parapet.
		for i in 3:
			p._souris(Vector2(640, 300), MOUSE_BUTTON_WHEEL_DOWN, true)
			p._souris(Vector2(640, 300), MOUSE_BUTTON_WHEEL_DOWN, false)
			await p.process_frame
		cadreur.tourner("feu")
	return await super(p, etape)


func fin(p, etape: Dictionary) -> void:
	await super(p, etape)
	if not heros_vivant(p):
		return
	if str(etape["id"]) == "allumer":
		_de = Engine.get_process_frames() - int(FEU_S * 60.0)
	elif str(etape["id"]) == "gardien" and _de > 0:
		await attendre(p, SUIVRE_S)
		cadreur.garder(_de, Engine.get_process_frames(), "feu et gardien")
		await cadreur.finir()
