extends RefCounted
## coup_du_bord.gd — Ce qu'un geste des morts du navire fait au héros, selon la même règle
## que les gros coups (coup_annonce.gd) : la part écrite est celle que perd le héros de
## référence, son armure comptée.

const RegleDegats := preload("res://scripts/regle_degats.gd")
const CoupDore := preload("res://scripts/coup_dore.gd")
const TOUCHE := "touché"
const PARE := "paré"


## Renvoie TOUCHE ou PARE. [param rarete] : l'équipement de référence de celui qui frappe.
static func porter(heros: Node3D, part: float, parable: bool, rarete: String, nom: String) -> String:
	var combat := heros.get_node("CombatJoueur")
	var pare: bool = parable and combat.bouclier_leve()
	var maximum: int = heros.get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	var brut := part if rarete == "" else RegleDegats.avant_armure(part, rarete)
	combat.recevoir_degats(roundi(maximum * brut), not parable, nom)
	if parable:  # un coup doré : non paré, il étourdit (coup_dore.gd)
		CoupDore.toucher(heros, "gros coup du navire", nom, pare)
	return PARE if pare else TOUCHE


static func a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
