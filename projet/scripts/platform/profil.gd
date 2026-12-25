class_name Profil
extends RefCounted
## Réglages d'une machine : image, mémoire, commandes, interface, services. Les valeurs écrites ici sont celles d'un
## ordinateur ; chaque fichier du dossier « profils » ne change que ce qui est propre à sa machine.

const SOURIS := "clavier"                # clavier et souris
const MANETTE := "manette"
const DOIGT := "doigt"

var id := "ordinateur"
var title := "ordinateur"                # nom de la machine dans les phrases du jeu
var family := "ordinateur"               # ordinateur, mobile ou console

# --- Image ---------------------------------------------------------------------------------------
var quality := Graphics.DEFAULT          # niveau choisi au premier lancement
var qualities: Array = [Graphics.ULTRA, Graphics.HIGH, Graphics.BALANCED, Graphics.LIGHT, Graphics.MOBILE]
var fps := 60
var fps_choices: Array = [60, 30]
## Retouches appliquées après Graphics.apply ; 0 ou -1 : on garde ce que le niveau a choisi.
var pixels := 0.0                        # points de l'image 3D une fois agrandie
var scale := 0.0                         # part vraiment calculée
var upscale := -1                        # Viewport.SCALING_3D_MODE_…
var msaa := -1
var shadow_map := 0                      # côté de la carte des ombres du soleil
var shadow_reach := 0.0                  # mètres
var far_detail := 0.0                    # View3D.detail : plus petit, les formes lointaines se simplifient plus tôt
var probes := true                       # reflets figés du décor

# --- Mémoire -------------------------------------------------------------------------------------
var memory := 0                          # Mo à ne pas dépasser (image, sons et programme) ; 0 : pas de plafond
var texture_side := 0                    # côté maximal des images fabriquées pour cette machine ; 0 : taille d'origine

# --- Commandes -----------------------------------------------------------------------------------
var play := SOURIS                       # façon de jouer au lancement
var touch := false                       # il y a un écran tactile, et le jeu s'en sert
var pad := ""                            # marque des dessins de boutons ; "" : celle de la manette branchée
var pad_only := false                    # ni clavier ni souris : tout se fait à la manette
var swap := false                        # le bouton de droite valide, celui du bas annule
var system_keyboard := true              # la machine affiche elle-même un clavier pour écrire

# --- Interface -----------------------------------------------------------------------------------
var zoom := 1.0                          # taille de l'interface et des textes
var density := 0.0                       # points de l'écran par point Apple ou Android (écran tactile), pour les essais ici
var smallest := 0                        # plus petite taille de texte
var margins := Vector4.ZERO              # bords à laisser libres (gauche, haut, droite, bas), en part de l'écran
var can_quit := true                     # le jeu se ferme lui-même ; sinon c'est la machine qui s'en charge
var music := "dossier"                   # musiques du joueur : « dossier » à ouvrir, « fichiers » (app Fichiers), ou "" sans accès
var words := {}                          # mots remplacés dans les phrases du jeu

# --- Services ------------------------------------------------------------------------------------
var store := "local"                     # fichier de « services » à utiliser
var online := true                       # jeu entre amis par Internet, de box à box
var lan := true                          # parties trouvées sur le même Wi-Fi
var updates := true                      # le jeu télécharge lui-même ses mises à jour ; sinon, c'est la boutique
var saves_on_sleep := false              # la machine peut arrêter le jeu pendant sa veille : on enregistre avant
var screen := Vector2i(1280, 800)        # écran pris pour les essais


## Retouche de l'image propre à cette machine, après chaque Graphics.apply.
func tune(view: View3D, sun: DirectionalLight3D) -> void:
	var image := view.sub
	if pixels > 0.0:
		view.max_pixels = pixels
	if far_detail > 0.0:
		view.detail = far_detail
	if pixels > 0.0 or far_detail > 0.0:
		view.resize()
	if scale > 0.0:
		image.scaling_3d_scale = scale
	if upscale >= 0:
		image.scaling_3d_mode = upscale as Viewport.Scaling3DMode
	if msaa >= 0:
		image.msaa_3d = msaa as Viewport.MSAA
	if shadow_map > 0:
		RenderingServer.directional_shadow_atlas_set_size(shadow_map, true)
	if shadow_reach > 0.0:
		sun.directional_shadow_max_distance = shadow_reach
