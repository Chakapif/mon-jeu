extends RefCounted
## =============================================================================
## reserve_allegee.gd — Godot ne fabrique plus les versions d'une matière dont personne ne se sert
## =============================================================================
## À la naissance d'une matière, Godot 4.8 fabrique d'office quatre versions « par défaut » (shader_gles3.cpp,
## « _initialize_version »), que le jeu ne dessine jamais, puis celles qu'il lui faut : plus de la moitié de l'attente pour
## rien. Mais s'il trouve la matière dans sa réserve sur le disque (user://shader_cache), il prend ce qu'il y a et ne
## fabrique ensuite que ce qui manque. On lui pose donc d'avance, pour chaque matière du jeu, une fiche de réserve vide, à son
## format : « GLSC », 3, le nombre de genres, et zéro version pour chacun.
##
## Le nom d'une fiche est l'empreinte du texte de la matière : la liste (data/matieres_empreintes.json) est relevée sur un
## vrai écran par outils/fluidite/empreintes.sh. Un nom absent ou changé ne casse rien : Godot fait alors comme avant. Une fiche déjà
## là, pleine ou vide, n'est jamais touchée, et rien ne s'efface.
##
## Ici, seule l'épreuve de la mesure à bouton s'en sert (scripts/mesure/), sur des matières qui ne sont qu'à elle.
## Fait maison : Godot 4.8 n'a aucun réglage pour éviter ces versions (projet, « rendering/shader_compiler/shader_cache »).

const LISTE := "res://scripts/bdd/data/matieres_empreintes.json"
const ENTETE := "GLSC"
const FORMAT := 3
const GENRES := 4  # couleur, couleur en nombre, profondeur, profondeur en nombre

static var dossier := "user://shader_cache/SceneShaderGLES3"  # un test met le sien
## {"la" : celles qui ont déjà leur fiche, pleine ou vide, "posees" : les nouvelles}.
static func poser(empreintes: Array) -> Dictionary:
	var etat := {"la": 0, "posees": 0}
	var vide := fiche_vide()
	for base in DirAccess.get_directories_at(dossier):  # une par carte graphique, pilote et réglage de Godot
		var la := {}
		for nom in DirAccess.get_files_at(dossier.path_join(base)):
			la[nom] = true
		for empreinte: String in empreintes:
			if la.has(empreinte + ".cache"):
				etat["la"] += 1
				continue
			var f := FileAccess.open(dossier.path_join(base).path_join(empreinte + ".cache"), FileAccess.WRITE)
			if f != null:
				f.store_buffer(vide)
				etat["posees"] += 1
	return etat


static func fiche_vide() -> PackedByteArray:
	var octets := ENTETE.to_ascii_buffer()
	for nombre in [FORMAT, GENRES] + range(GENRES).map(func(_i: int) -> int: return 0):
		var place := octets.size()
		octets.resize(place + 4)
		octets.encode_u32(place, nombre)
	return octets
