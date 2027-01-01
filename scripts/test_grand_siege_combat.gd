extends SceneTree
## =============================================================================
## test_grand_siege_combat.gd — Le grand siège, joué pour de vrai par trois joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_grand_siege_combat.gd
## Un habile, un moyen, un maladroit (grand_siege/pilote.gd) : vrais sorts, vrais coups reçus,
## vraie mort : tomber finit la nuit. Le jeu est voulu dur : l'habile tient souvent la nuit, le
## moyen rarement, le maladroit presque jamais. Chaque nuit a son propre tirage. Code 1 si échec.
## Le héros a la tenue que reçoit une partie neuve (grand_siege/tenue.gd), et sa barre d'essai.
## « -- moyen » : seulement lui. « -- nuits=1 » : une nuit chacun ;
## « -- graine=20 » : d'autres tirages. « -- jusqua=200 » : on arrête à cette
## seconde de la nuit, sans juger de la difficulté : l'essai court, une vague. « -- coup=0.2 vie=1.5
## tours=0.8 entrent=5 grimpe=5 potions=8 » : pour doser, sans toucher aux données (voir _doser).
## « -- arme=arc » : il tire, au lieu de l'épée. « -- niveau=40 » : un autre niveau. « -- depuis=porte » : la
## nuit part de ce moment. La nuit finit par la dernière charge, à cheval derrière le roi.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Pilote := preload("res://scripts/grand_siege/pilote.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Tenue := preload("res://scripts/grand_siege/tenue.gd")
const DerniereCharge := preload("res://scripts/grand_siege/derniere_charge.gd")
const Butin := preload("res://scripts/butin.gd")
const NUITS := 5
## Ce qui fait basculer une nuit : imprimé après chacune, pour qu'une défaite ait une cause.
const TOURNANTS := ["est pris", "est repris", "la grande porte tombe", "le bélier est brisé", "le mur tombe", "la herse", "le héros meurt", "rejoint la grande salle", "le seigneur des morts", "est perdue", "est tenue",
	"la dernière charge", "monte à cheval", "descend de cheval", "frappe de son cheval", "un cavalier tombe", "le cor sonne", "un cor, loin", "cavalier seul", "toute la ligne", "brise l'armée"]
const JOUEURS := {
	"habile": {"reaction_s": 0.22, "esquive": 0.93, "pause_s": 0.1, "hesite_s": 0.25, "prudence": 0.35, "prepare": 3, "tire": true},
	"moyen": {"reaction_s": 0.35, "esquive": 0.6, "pause_s": 0.45, "hesite_s": 1.4, "prudence": 0.25, "prepare": 2, "tire": true},
	"maladroit": {"reaction_s": 0.45, "esquive": 0.25, "pause_s": 0.9, "hesite_s": 3.0, "prudence": 0.0, "prepare": 1, "tire": false},
}

var _echecs := 0
var _fin := []
var _jusqua := INF
var _dose := {}
var _arme := ""        # « arme=arc » : au lieu de l'épée
var _depuis := ""      # « depuis=porte » : la nuit part de ce moment (nuit.json), sans juger
var _niveau := 0       # « niveau=40 » : au lieu de celui de nuit.json


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var demandes := OS.get_cmdline_user_args()
	var nuits := NUITS
	var premiere := 11
	for d in demandes:
		if d.begins_with("nuits="):
			nuits = d.trim_prefix("nuits=").to_int()
		if d.begins_with("graine="):
			premiere = d.trim_prefix("graine=").to_int()
		if d.begins_with("arme="):
			_arme = d.trim_prefix("arme=")
		if d.begins_with("depuis="):
			_depuis = d.trim_prefix("depuis=")
		if d.begins_with("niveau="):
			_niveau = d.trim_prefix("niveau=").to_int()
		if d.begins_with("jusqua="):
			_jusqua = d.trim_prefix("jusqua=").to_float()
		for quoi in ["coup", "vie", "tours", "entrent", "grimpe", "potions"]:
			if d.begins_with(quoi + "="):
				_dose[quoi] = d.trim_prefix(quoi + "=").to_float()
	var bilans := {}
	for nom: String in JOUEURS:
		if not nom in demandes and Array(demandes).any(func(d: String) -> bool: return d in JOUEURS):
			continue
		bilans[nom] = []
		for k in nuits:
			bilans[nom].append(await _une_nuit(nom, premiere + k))
	if _jusqua == INF and _depuis == "":
		_juger(bilans, nuits)
	else:
		for nom: String in bilans:
			_verifier(_moyenne(bilans[nom], "coups") > 0.0, "%s s'est battu" % nom)
	print("GRAND SIÈGE, POUR DE VRAI : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _heure(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


func _une_nuit(nom: String, graine: int) -> Dictionary:
	var banc := Banc.new()
	banc.avec_image = false
	banc.nuit_prete.connect(func(n: Node3D) -> void:
		n.reglages["graine"] = graine
		if _niveau > 0:
			n.reglages["heros"]["niveau"] = _niveau
		_doser(n.reglages))
	root.add_child(banc)
	var nuit: Node3D = banc.nuit
	var heros: CharacterBody3D = banc.heros
	nuit.add_child(DerniereCharge.new())  # la vraie carte la pose (carte.gd) ; le banc, non
	var joueur := root.get_node("Joueur")
	joueur.reinitialiser()
	Tenue.donner(joueur, nuit.reglages["heros"])
	if _arme != "":
		var cle: String = Butin.creer_objet(joueur, _arme, nuit.reglages["heros"]["rarete"])
		joueur.inventaire.ajouter(cle, 1)
		print("   arme : %s%s" % [_arme, "" if joueur.equiper("arme", cle) else ", REFUSÉE"])
	heros.set_physics_process(false)  # le pilote le déplace lui-même
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(nuit).est_prete():
			break
	nuit.recommencer()
	if _depuis != "":
		print("   ", nuit.aller_au_moment(PackedStringArray([_depuis])))
	_fin.clear()
	nuit.finie.connect(func(tenu: bool) -> void: _fin.append(tenu))
	var pilote := Pilote.new(nuit, heros, graine)
	for reglage: String in JOUEURS[nom]:
		pilote.set(reglage, JOUEURS[nom][reglage])
	pilote.de_loin = _arme in ["arc", "arbalete", "baton"]
	if _depuis == "":
		pilote.poser(Vector3(0, 0.05, 24))
	var perdus := 0       # combien d'images à moins de la moitié de sa vie
	var images := 0
	while _fin.is_empty() and images < 60 * 60 * 14 and nuit.heure < _jusqua:
		await physics_frame
		images += 1
		pilote.jouer(1.0 / 60.0)
		var lui: Personnage = root.get_node("Joueur").personnage
		if lui.obtenir_pv() * 2 < lui.obtenir_pv_max():
			perdus += 1
	var bilan := {"tenu": _fin == [true], "heure": nuit.heure, "acte": nuit.acte, "morts": pilote.morts, "coups": pilote.coups_leves, "presse": pilote.coups_leves * 60.0 / maxf(pilote.contact_s, 1.0),
		"postes": nuit.postes_pris(), "porte": nuit.porte.est_tombee(), "salle": float(nuit.suite.cible_salle.pv) / nuit.suite.cible_salle.pv_max}
	print("   %-10s nuit %d : %s à %s, %d mort(s), %d coups levés contre lui (%d par minute de contact), %d ennemis debout au plus, sous la moitié de sa vie %d %% du temps, %d poste(s) pris%s, porte de la salle à %d %%" % [
		nom, graine, "tenue" if bilan["tenu"] else ("arrêtée" if _fin.is_empty() else "perdue"), _heure(bilan["heure"]), bilan["morts"], bilan["coups"], roundi(bilan["presse"]), nuit.plus_grand_nombre,
		100 * perdus / maxi(images, 1), bilan["postes"], ", porte enfoncée" if bilan["porte"] else "", roundi(100 * bilan["salle"])])
	print("        sorts partis : %s, %d potion(s), %d coups reçus de %.1f %% de sa vie, niveau %d, vie %d" % [pilote.partis, pilote.potions_bues, pilote.blessures, 100.0 * pilote.part_perdue / maxi(pilote.blessures, 1), root.get_node("Joueur").personnage.obtenir_niveau(), root.get_node("Joueur").personnage.obtenir_pv_max()])
	print("        à cheval %.0f s, %d coups partis de la selle" % [pilote.en_selle_s, pilote.coups_en_selle])
	for ligne: String in nuit.histoire:
		if TOURNANTS.any(func(mot: String) -> bool: return mot in ligne):
			print("        " + ligne)
	banc.queue_free()
	await process_frame
	await process_frame
	return bilan


func _doser(r: Dictionary) -> void:
	for quoi: String in _dose:
		var valeur: float = _dose[quoi]
		match quoi:
			"coup":
				r["coups"]["ordinaire_part"] = valeur
			"tours":
				r["coups"]["tours_s"] = r["coups"]["tours_s"].map(func(s: float) -> float: return s * valeur)
			"entrent":
				r["suite"]["entrent_s"] = valeur
			"potions":
				r["heros"]["objets"]["potion_vie"] = int(valeur)
			"grimpe":
				r["echelles"]["un_grimpeur_s"] = valeur
			"vie":
				for fiche: Dictionary in r["grimpeurs"] + [r["belier"]["brute"], r["suite"]["seigneur"], r["suite"]["seigneur"]["sinon"]]:
					fiche["vie"] = float(fiche["vie"]) * valeur


func _moyenne(bilans: Array, quoi: String) -> float:
	return bilans.reduce(func(s: float, b: Dictionary) -> float: return s + float(b[quoi]), 0.0) / bilans.size()


func _juger(bilans: Dictionary, nuits: int) -> void:
	var tenues := func(nom: String) -> int: return bilans[nom].filter(func(b: Dictionary) -> bool: return b["tenu"]).size()
	if bilans.has("habile"):
		# Il en tient environ quatre sur cinq ; d'une passe à l'autre, trois à cinq.
		_verifier(tenues.call("habile") * 5 >= nuits * 3, "un habile tient la nuit le plus souvent (%d sur %d)" % [tenues.call("habile"), nuits])
		_verifier(_moyenne(bilans["habile"], "coups") > 40.0, "et il y a de quoi se battre (%.0f coups levés contre lui)" % _moyenne(bilans["habile"], "coups"))
	if bilans.has("moyen"):
		_verifier(tenues.call("moyen") * 5 <= nuits * 2, "un joueur moyen la tient rarement : une seule chute, et c'est fini (%d sur %d)" % [tenues.call("moyen"), nuits])
		_verifier(_moyenne(bilans["moyen"], "heure") > 420.0, "mais il a vu le mur tomber (%s en moyenne)" % _heure(_moyenne(bilans["moyen"], "heure")))
	if bilans.has("maladroit"):
		_verifier(tenues.call("maladroit") * 5 <= nuits, "un maladroit la perd presque toujours (%d tenue(s) sur %d)" % [tenues.call("maladroit"), nuits])
		_verifier(_moyenne(bilans["maladroit"], "heure") > 180.0, "mais il a eu le temps de jouer (%s en moyenne)" % _heure(_moyenne(bilans["maladroit"], "heure")))
	if bilans.has("moyen") and bilans.has("maladroit"):
		_verifier(tenues.call("maladroit") <= tenues.call("moyen") and _moyenne(bilans["maladroit"], "heure") < _moyenne(bilans["moyen"], "heure"), "et plus tôt que le moyen")
