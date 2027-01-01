# Plan du code (fabriqué automatiquement par outils/dev/plan.py)


## scripts/camera_rig.gd (249 lignes)
Caméra : poursuite, capot, habitacle, 1re/3e personne à pied, vue menu.
- 40 `func _ready() -> void`
- 49 `func next_view() -> void`
- 57 `func _unhandled_input(event: InputEvent) -> void`
- 69 `func look_by(move: Vector2) -> void` : Tourne la tête, ou la vue autour de la voiture, comme le ferait la souris.
- 79 `func _ray(from: Vector3, to: Vector3) -> Vector3`
- 87 `func start_orbit(at: Vector3) -> void`
- 95 `func set_orbit(turn: float, height: float, distance: float) -> void`
- 99 `func turn_orbit(turn: float, height: float) -> void`
- 104 `func zoom_orbit(factor: float) -> void`
- 109 `func _clear_view() -> void` : Coupe la vue juste avant la voiture : ni pilier ni mur ne cache le travail.
- 121 `func goal_position() -> Vector3` : Où sera la caméra une fois le mouvement fini.
- 125 `func snap() -> void`
- 132 `func glide(seconds: float) -> void` : Quitte la vue actuelle en douceur : la prochaine image part d'ici et rejoint le nouveau point de vue.
- 140 `func gliding() -> bool`
- 144 `func _process(delta: float) -> void`
- 156 `func _follow(delta: float) -> void`
- 192 `func _update_car(delta: float) -> void`
- 234 `func _update_foot() -> void`

## scripts/car_entry.gd (213 lignes)
Monter en voiture et en descendre. Les gestes sont posés sur les mesures du modèle (Cockpit) : poignée, seuil, siège, volant ; la main suit vraiment la portière. Sert au joueur, aux amis en ligne et aux scènes de film. Tout est dans le repère de la voiture ; « who » est le personnage assis au volant (Humanoid.drive).
- 33 `func _init(person: Humanoid, car: CarModel, getting_in: bool, by_left: bool, ground_y := 0.0, from: Array = []) -> void`
- 52 `static func stand(car: CarModel, by_left: bool) -> Vector3` : Où il se tient debout à côté de la portière.
- 57 `func length() -> float`
- 61 `func done() -> bool`
- 66 `func heading() -> float` : Cap du personnage debout, par rapport à la voiture.
- 71 `func place() -> Vector3` : Verticale du bassin au sol : la caméra et les amis suivent ce point.
- 76 `func advance(delta: float) -> void`
- 88 `func _swing(open: bool) -> void`
- 101 `func settle() -> void` : Fin, ou abandon : il est au volant.
- 110 `func _aside(p: Vector3) -> Vector3`
- 116 `func pose(delta: float) -> void`
- 136 `func _follow_door() -> void` : La main gauche ne lâche pas la portière qu'elle ouvre, retient ou referme.
- 158 `func _way_in() -> Motion`
- 187 `func _way_out() -> Motion`

## scripts/chargement.gd (31 lignes)
Écran d'attente, affiché avant que le monde se construise : pendant ce temps, le jeu ne répond pas.
- 5 `func _ready() -> void` : Écran d'attente, affiché avant que le monde se construise : pendant ce temps, le jeu ne répond pas.

## scripts/controls.gd (78 lignes)
Actions clavier et manette. Les touches sont définies par leur position physique : sur un clavier AZERTY, les touches de déplacement sont donc Z Q S D.
- 29 `func _ready() -> void`
- 55 `func label(action: String) -> String` : Nom de la touche tel qu'il est écrit sur le clavier du joueur ; à la manette ou au doigt, le dessin du bouton.

## scripts/depart.gd (151 lignes)
Ouvre les fichiers de données avant tout le reste du jeu : jeu.pck                  le code et ce qui a changé depuis la dernière grosse livraison (lancé par l'icône) ; donnees.pck              à côté du programme : les images et les modèles déjà installés, qui passent après ; correctif-<version>.pck  facultatif, à côté de donnees.pck : une retouche, pour les essais et la vidéo de présentation ; user://maj/maj-….pck     les mises à jour que le jeu a téléchargées (updater.gd), dans l'ordre, devant tout le monde. Sans ces fichiers (dossier du projet), rien ne change. Ce script est lu avant les mises à jour, qui ne peuvent donc pas le changer. Il ne doit citer aucun autre script du jeu : c'est l'ancienne version de ce script-là qui resterait en mémoire.
- 34 `func _init() -> void`
- 55 `func _find() -> String` : Dossier du jeu : le premier, en remontant depuis le programme, qui contient les données (dans une application Mac d'un seul tenant, elles sont dans Contents/Resources).
- 72 `func _open_updates() -> void` : Ouvre les mises à jour. Une mise à jour ratée ne doit jamais empêcher de jouer : si le jeu n'est pas arrivé à l'accueil les deux dernières fois, la plus récente est écartée.
- 104 `func file_of(pack: Dictionary) -> String` : Le nom d'une mise à jour sur le disque. Une partie de l'empreinte en fait partie : deux envois différents ne se marchent pas dessus.
- 109 `func tidy(raw: Variant) -> Array[Dictionary]` : Une liste de mises à jour, relue sans lui faire confiance : elle vient d'un fichier ou d'Internet, et sert à fabriquer des noms de fichiers.
- 123 `func newer(a: String, b: String) -> bool` : Vrai si la version « a » est plus récente que « b ».
- 134 `func _process(_delta: float) -> void` : Le menu est à l'écran depuis une seconde : ce lancement est réussi, et le prochain n'aura plus rien à préparer.

## scripts/events.gd (649 lignes)
Les organisateurs d'épreuves : invitation, adversaires, grille, prix et pièces mises en jeu.
- 62 `func setup(game: Node) -> void`
- 94 `func _on_ground(p: Vector3) -> Vector3`
- 98 `func _slope(p: Vector3) -> Basis`
- 105 `static func look(id: String, paint: Color, tint := 0.4, deco := ["", 0]) -> Dictionary` : Apparence d'une voiture entretenue.
- 111 `func active() -> bool`
- 115 `func level(id: String) -> int`
- 122 `func offer(at: Vector3, reach: float) -> Array` : Ce que propose l'organisateur le plus proche : [texte, action] ou [].
- 130 `func _blocker(id: String) -> String`
- 140 `func _prize(id: String) -> Dictionary` : Pièce sport que l'organisateur met en jeu ; elle change à chaque victoire.
- 145 `func invite(id: String) -> void`
- 179 `static func ordinal(n: int) -> String`
- 183 `func _accept(m: Modal, id: String, part: Dictionary) -> void`
- 191 `func _curtain(to: float, seconds := 0.3) -> void`
- 198 `static func punch(id: String) -> float` : Chevaux par kilo.
- 203 `static func target_of(car: GameCar, difficulty: int) -> float` : Niveau visé par les pilotes : entre la voiture telle qu'elle est et le niveau de l'épreuve.
- 208 `func _pilot(title: String, person: Dictionary, event: String, n: int, target: float, taken: Array, paint: Variant = null) -> Dictionary` : Tire au sort un pilote et sa voiture, sans rien construire : ces lignes peuvent partir chez un ami.
- 233 `func cast_pilots(event: String, count: int, target: float, n: int) -> Array` : Les pilotes d'une épreuve ; l'organisateur part le dernier d'entre eux, avec sa propre couleur.
- 251 `func _build_pilot(p: Dictionary, where: Transform3D, remote := false) -> Dictionary` : Construit la voiture d'un pilote. "remote" : un autre ordinateur la conduit.
- 270 `func _put_ai(car: GameCar) -> AIDriver`
- 277 `func launch(id: String) -> void`
- 324 `func _nightfall(id: String) -> void` : La course de Grandval part toujours de nuit. Entre amis, l'heure appartient à celui qui a ouvert la partie.
- 331 `func _give_tips(id: String) -> void`
- 339 `func launch_together(contest: Contest) -> void` : La même grille chez tout le monde ; chacun amène sa voiture, l'arbitre conduit les pilotes.
- 412 `func take_pilots() -> void` : Ces pilotes n'ont plus d'arbitre : cet ordinateur les conduit à partir de maintenant.
- 419 `func _on_pilot_struck(at: Vector3, push: Vector3, strength: float, lost: Array, r: Race.Racer) -> void`
- 425 `func _finished_together(result: Dictionary) -> void` : Je suis arrivé (ou éliminé) : ma place est acquise, la fenêtre suit la fin de l'épreuve.
- 437 `static func pot_of(contest: Contest) -> int`
- 442 `func watch() -> void` : Regarder la fin de l'épreuve depuis la voiture des autres.
- 449 `func next_watched() -> void`
- 459 `func stop_watching() -> void`
- 469 `func _process(_delta: float) -> void`
- 479 `func update_hud() -> void`
- 508 `func rivals_on_map() -> Array`
- 514 `func _on_finished(result: Dictionary) -> void`
- 559 `func clear() -> void` : Range tout : adversaires, barrières, circulation.
- 614 `func _crowded(contest: Contest) -> bool` : Un ami s'est-il arrêté sur ma voiture ? S'il revient en même temps que moi, le plus petit numéro garde sa place.
- 623 `func _own_place(me: int) -> Variant` : Une place libre près d'ici. Le long du tracé, chacun a les siennes, une sur huit : deux amis qui se rangent au même instant ne tombent jamais au même endroit.
- 640 `func abandon() -> void`

## scripts/fire_care.gd (241 lignes)
Le joueur face au feu : alertes, fumée dans l'habitacle, sortie d'urgence, extincteur, et Marcel qui remorque la carcasse. Quitter la voiture en vitesse passe par _jump_out() : c'est le seul endroit à changer pour un geste d'évacuation plus vif.
- 23 `func setup(owner_: Node) -> void`
- 36 `func update(delta: float) -> void`
- 52 `func _follow(car: GameCar) -> void`
- 64 `func warnings() -> Array` : Témoins à côté du compteur.
- 79 `func _on_warned(id: String, text: String) -> void`
- 85 `func _on_started(why: String) -> void`
- 92 `func _on_grown(step: int) -> void`
- 99 `func _on_ended(lost: bool) -> void`
- 109 `func _breathe(delta: float) -> void`
- 125 `func _jump_out() -> void` : On ne reste jamais dans une voiture en feu : elle s'arrête et le conducteur en sort, sans une égratignure.
- 137 `func charge() -> float`
- 141 `func _near(pos: Vector3) -> bool`
- 146 `func offer(pos: Vector3) -> String` : Ce qu'on peut faire, à pied, devant sa voiture en feu.
- 154 `func _spray(delta: float) -> void`
- 167 `func aim(from: Vector3, to: Vector3, on: bool) -> void` : Jet de poudre d'un point à un autre ; il sert aussi aux vues d'essai.
- 186 `func _build_jet() -> void`

## scripts/game_data.gd (268 lignes)
Données fixes du jeu : voitures, pièces et outils. Les marques sont inventées. Mécanique et présentation. Les cotes viennent des fichiers assets/cars/<id>.json, écrits en même temps que les modèles 3D ; « from » dit de quelle vraie voiture chaque modèle reprend les chiffres.
- 223 `func _init() -> void`
- 240 `func car_slots(id: String) -> Array` : Emplacements de pièces présents sur un modèle (une trois portes n'a pas de portières arrière).
- 245 `func part_label(part: Dictionary) -> String`
- 251 `func part_price(type: String, tier: String, cond: float) -> int`
- 258 `func condition_word(cond: float) -> String`

## scripts/game_version.gd (10 lignes)
Les numéros de version. Ils sont dans un script parce qu'une mise à jour légère ne peut pas changer project.godot : le moteur l'a déjà lu quand elle s'ouvre. La version affichée à l'accueil. À augmenter à chaque mise à jour. Deux joueurs ne se rejoignent que s'ils ont le même. À changer seulement si ce que les ordinateurs s'envoient change, ou si la carte, les voitures ou les pièces ne sont plus les mêmes. 1.0.0 : trois voitures récentes et trois lieux abandonnés.

## scripts/graphics.gd (242 lignes)
Réglages d'image, du plus beau au plus léger. « Équilibrée » est pensé pour un MacBook Air ; « Ultra » pour un gros PC, une PS5, une Xbox Series et les vidéos ; « Mobile » pour un téléphone, une tablette ou une Switch. Niveau en cours, lisible de partout. Pour être prévenu d'un changement : entrer dans le groupe « qualite » et avoir une méthode set_quality(level).
- 20 `static func tier(l := level) -> int` : Rang 0 à 2 (élevé, équilibré, léger) pour les tableaux à trois valeurs.
- 25 `static func set_moving(node: Node) -> void` : Voitures et personnages bougent : ils vont sur le calque 2, ignoré par les reflets figés.
- 35 `static func set_inside(node: Node) -> void`
- 42 `static func drop_shadows(root: Node) -> void` : Enlève les ombres de tout un objet. Les coques qui ne servent qu'à l'ombre (carrosserie, cheveux) se cachent, sinon on les verrait.
- 54 `static func under_shadow(width: float, length: float) -> Decal` : Ombre douce sous la caisse, par tous les temps : elle pose la voiture sur la route.
- 90 `static func puddle(parent: Node, at: Vector3) -> Decal` : Flaque de liquide de refroidissement qui s'étale sous un radiateur percé. at : dans le monde.
- 130 `static func scorch(parent: Node, place: Transform3D, info: Dictionary) -> Decal` : Trace noire et cendres laissées sur la route par une voiture qui a brûlé.
- 166 `static func smoke_material() -> StandardMaterial3D` : Bouffée de fumée : une des quatre volutes de la planche, toujours face à la caméra.
- 188 `static func scale_of(l: int) -> float`
- 193 `static func set_screen_effects(env: Environment, l: int) -> void` : Effets calculés sur l'image affichée : recoins, reflets, lumière renvoyée. Rien en « Équilibrée » et en dessous.
- 210 `static func apply(new_level: int, view: View3D, env: Environment, sun: DirectionalLight3D) -> void`

## scripts/guide.gd (99 lignes)
GPS : le chemin le plus court par les routes, d'un point à un autre de la carte.
- 10 `func _init(world: World) -> void`
- 49 `func _yard(next: int) -> void` : Les allées de la casse, entre les tas, reliées à l'avenue par le portail.
- 80 `func way(from: Vector2, to: Vector2) -> PackedVector2Array`
- 94 `static func length(path: PackedVector2Array) -> float`

## scripts/main.gd (2152 lignes)
Chef d'orchestre : accueil, partie, à pied ou au volant, PNJ, boutiques, course, conseils.
- 104 `func _ready() -> void`
- 144 `func _watch_film() -> void` : Le film d'ouverture, puis l'accueil.
- 175 `func _exit_tree() -> void`
- 182 `func home() -> int` : Ma maison : celle de ma partie, ou la voisine si un ami y habite déjà.
- 186 `func _notification(what: int) -> void`
- 197 `func _step_back(away: bool) -> void` : Une autre application passe devant : pause et ralenti, pour ne pas chauffer l'ordinateur pour rien.
- 212 `func _on_update_changed() -> void` : Le téléchargement s'est terminé pendant la partie.
- 217 `func _open_menu() -> void`
- 242 `func _show_preview(id: String, look: Dictionary) -> void` : La voiture et le personnage de l'accueil. id vide : ma voiture, comme je l'ai laissée ; sinon une épave à choisir.
- 264 `func _edit_in_menu(look: Dictionary) -> void` : Éditeur de personnage depuis l'accueil.
- 275 `func _edit_person() -> void` : Se changer en cours de partie : dehors ou devant le miroir du garage, à pied.
- 300 `func _begin_story(look: Dictionary, after := Callable()) -> void` : Nouvelle partie : je crée mon personnage, puis le taxi me dépose à la casse.
- 311 `func _on_new_game(id: String, look: Dictionary) -> void` : Commence tout de suite, au volant d'une épave déjà en marche, sans histoire (essais).
- 316 `func _on_resume() -> void`
- 322 `func _on_with_friends(look: Dictionary) -> void` : « Jouer avec des amis » depuis l'accueil : ma partie s'ouvre (ou commence), puis l'écran des amis.
- 332 `func _appearance() -> Dictionary`
- 336 `func _saved_transform() -> Transform3D`
- 344 `func _make_car(id: String, slots: Dictionary, look: Dictionary, where: Transform3D, dents := []) -> GameCar`
- 355 `func _on_part_lost(_slot: String, part: Dictionary, body: RigidBody3D) -> void` : Une pièce arrachée reste sur la route : on peut descendre la ramasser.
- 367 `func _pick_up(entry: Dictionary) -> void`
- 378 `func _add_driver(target: GameCar, look: Dictionary) -> Humanoid`
- 388 `func _start_game(after := Callable()) -> void` : « after » est appelé quand le joueur a la main (après le film de l'arrivée s'il y en a un).
- 510 `func _put_player_car(where: Transform3D) -> void` : Met la voiture courante du joueur sur la carte, à la place de la précédente.
- 535 `func list_cars(rivals: Array = []) -> void` : Voitures dont les passants se méfient : la mienne, celles des amis, et mes adversaires pendant une épreuve.
- 546 `func change_car(index: int, where: Transform3D) -> void` : Prend une autre voiture du garage ; celle qu'on laisse y retourne.
- 557 `func _npc(title: String, look: Dictionary, pos: Vector3, angle: float) -> NPC`
- 566 `func _spawn_people() -> void`
- 584 `func _spawn_traffic() -> void`
- 596 `func _on_bumped(_other: TrafficCar, strength: float) -> void` : Accrochage avec un automobiliste : il descend la vitre, et le constat coûte cher.
- 611 `func _on_street_car(_who: Node3D, strength: float) -> void` : Une voiture garée vient d'être emboutie : un voisin a forcément tout vu.
- 624 `func _spawn_junk() -> void`
- 661 `func _unearth(entry: Dictionary) -> void`
- 669 `func _heap_near(pos: Vector3, reach: float) -> int` : Le tas de pièces à portée de main, -1 sinon.
- 677 `func _dig(heap: int) -> void`
- 700 `func _donor_mesh(part_name: String) -> MeshInstance3D`
- 714 `func _part_visual(part: Dictionary, price: int, room := 9.0) -> Node3D` : Une pièce à vendre et son étiquette. « room » : place disponible, en mètres (au-delà, la pièce est réduite).
- 762 `func _process(delta: float) -> void`
- 819 `func _physics_process(_delta: float) -> void`
- 824 `func _on_radio(text: String) -> void`
- 830 `func _update_lights() -> void` : Conducteurs prudents : feux allumés la nuit, sous la pluie et dans le brouillard.
- 841 `func _update_sound(delta: float) -> void`
- 848 `func _player_position() -> Vector3`
- 852 `func _car_in_garage() -> bool`
- 856 `func _find_interaction() -> Array`
- 958 `func _unhandled_input(event: InputEvent) -> void`
- 994 `func _capture_mouse() -> void`
- 1001 `func _toggle_vehicle() -> void`
- 1020 `func _hurry() -> void` : Nouvel appui pendant qu'il monte ou descend : il se dépêche.
- 1028 `func _door_side() -> Vector3` : Côté conducteur, à hauteur de poignée.
- 1033 `func _board() -> void` : Il va à la portière, l'ouvre, s'installe, referme et met le contact. Se rappelle depuis un script : await main._board().
- 1061 `func _jump_in() -> void` : Au volant tout de suite, sans gestes.
- 1068 `func _alight(fast := false) -> void` : Il ouvre, sort une jambe puis l'autre, se redresse et referme.
- 1088 `func leave_fast(away := 7.0) -> void` : Sortir en vitesse d'une voiture en flammes : portière laissée ouverte, puis il court se mettre à l'abri.
- 1103 `func _follow_entry(delta: float) -> void` : Fait avancer la montée ou la descente en cours.
- 1129 `func _step_out() -> void` : Debout dehors : le personnage à pied reprend exactement la pose du conducteur.
- 1142 `func _drop_entry() -> void` : La montée ou la descente s'arrête net : une épreuve commence, la voiture change.
- 1150 `func _free_side() -> int` : Côté par lequel on peut passer : -1 celui du conducteur, 1 l'autre, 0 aucun.
- 1166 `func _ground_beside(at: Vector3) -> float` : Hauteur du sol à côté de la voiture (repère de la voiture) : trottoir, bas-côté.
- 1173 `func _way_to(at: Vector3) -> Array[Vector3]` : Chemin à pied jusqu'à la portière, en contournant la voiture par le bout le plus proche.
- 1188 `func _exit_spot() -> Vector3`
- 1205 `func _set_driving(on: bool) -> void` : Tout de suite au volant ou à pied, sans gestes.
- 1210 `func _switch(on: bool, spot: Vector3) -> void`
- 1238 `func make_room(other: GameCar) -> void` : Deux voitures au même endroit quand un ami arrive : la mienne se range à côté.
- 1250 `func _free_spot(from: Transform3D) -> Transform3D` : La place libre la plus proche : d'abord à côté, puis devant et derrière.
- 1272 `func _taken(at: Vector3) -> bool` : Une autre voiture occupe-t-elle déjà cet endroit ?
- 1280 `func _reset_car(near := Vector3.INF) -> void` : Repose la voiture sur la route la plus proche ("near" : ailleurs que là où elle est, pour rejoindre un ami).
- 1346 `func hands_off() -> void` : Lâche les commandes sans s'arrêter : la voiture continue sur son élan.
- 1357 `func hands_on() -> void`
- 1364 `func _open_modal(m: Modal) -> void`
- 1379 `func _on_modal_closed(m: Modal) -> void`
- 1396 `func _open_bench() -> void` : L'établi des moteurs, chez Marcel.
- 1408 `func _open_workshop(first := "Moteur") -> void` : Atelier autour de la voiture : dehors avec ses outils, ou chez Marcel avec tout le matériel.
- 1419 `func _talk(walker: NPC) -> void`
- 1425 `func _buy_junk(entry: Dictionary) -> void`
- 1445 `func _open_garage() -> void`
- 1452 `func _garage_home(m: Modal) -> void`
- 1476 `func _rest_menu(m: Modal, words: String, back: Callable) -> void` : Le canapé de Marcel ou mon lit : on choisit l'heure du réveil.
- 1484 `func _rest(m: Modal, hour: float) -> void`
- 1492 `func _garage_shop(m: Modal) -> void`
- 1503 `func _settle_home() -> void` : Mon nom sur la boîte aux lettres, et celui des amis sur la leur.
- 1509 `func _mind_gates() -> void` : Les portes de garage se lèvent quand leur propriétaire arrive, et jamais ne se referment sur une voiture.
- 1520 `func _open_home() -> void`
- 1526 `func _home_page(m: Modal) -> void`
- 1540 `func _garage_cars(m: Modal, back: Callable, where: Transform3D) -> void` : Les autres voitures du joueur, rangées chez Marcel ou chez lui. « where » : où elle attend.
- 1553 `func _take_car(m: Modal, index: int, where: Transform3D) -> void`
- 1559 `func _sell_car(m: Modal, index: int, value: int) -> void`
- 1568 `func _tow(free := false) -> void` : Dépannage : Marcel ramène la voiture au garage, avec un fond d'essence.
- 1579 `func _garage_tools(m: Modal) -> void`
- 1591 `func _buy_tool(m: Modal, id: String) -> void`
- 1601 `func _sell_menu(m: Modal, rate: float, back: Callable) -> void`
- 1614 `func _sell(m: Modal, index: int, price: int, rate: float, back: Callable) -> void`
- 1623 `func _open_junk_dealer() -> void`
- 1630 `func _junk_home(m: Modal) -> void`
- 1649 `func _open_pause() -> void`
- 1656 `func _pause_home(m: Modal) -> void`
- 1681 `func _pause_action(m: Modal, action: Callable) -> void`
- 1686 `func _pause_controls(m: Modal) -> void`
- 1707 `func _toggle_fps(m: Modal) -> void`
- 1714 `func _next_quality(m: Modal) -> void`
- 1726 `func _next_aid(m: Modal) -> void`
- 1733 `func _next_volume(m: Modal) -> void`
- 1741 `func _toggle_alone(m: Modal) -> void`
- 1750 `func _apply_volume() -> void`
- 1756 `func _watch_fluidity(delta: float) -> void` : Si l'ordinateur peine pendant plusieurs secondes, on calcule une image un peu plus petite.
- 1779 `func _save_settings() -> void`
- 1792 `func _back_to_menu() -> void`
- 1800 `func _quit() -> void`
- 1808 `func _say_goodbye() -> void` : Avant de partir : les amis sont prévenus tout de suite, et mon code ne vaut plus rien.
- 1818 `func open_phone(first := "") -> void` : Le téléphone du joueur. first : l'appli à ouvrir.
- 1832 `func text_from(who: String, text: String) -> void` : Un message d'un habitant : il sonne, et reste dans le téléphone.
- 1837 `func _on_phone_news(title: String, text: String) -> void`
- 1844 `func together() -> bool`
- 1848 `func _open_online() -> void`
- 1854 `func open_contest(id := "", like := {}) -> void` : Proposer une épreuve à ses amis ("like" : les réglages d'une revanche).
- 1861 `func set_player_name(text: String) -> void` : Nom choisi dans l'écran des amis ; le numéro de cet ordinateur est tiré à ce moment-là.
- 1873 `func on_online(on: bool, text: String) -> void` : La partie commune commence ou s'arrête.
- 1885 `func doing() -> String` : Ce que mes amis peuvent lire au-dessus de moi quand je ne conduis pas.
- 1903 `func _on_struck(at: Vector3, push: Vector3, strength: float, lost: Array) -> void`
- 1908 `func _greet() -> void`
- 1914 `func go_to_friend(id: int) -> void` : Me poser sur la route, tout près d'un ami.
- 1927 `func _update_dash() -> void`
- 1956 `func _markers() -> Array`
- 1981 `func _friends_on_map(ids: Array) -> Array`
- 1989 `func _update_minimap() -> void`
- 2019 `func _target() -> Array` : Où mène le GPS : le lieu choisi sur la carte, sinon l'objectif du moment.
- 2043 `func _open_map() -> void`
- 2056 `func _on_place_chosen(place: Array) -> void`
- 2062 `func _tip_once(id: String, text: String) -> void`
- 2070 `func _welcome() -> void`
- 2075 `func _context_tips() -> void`
- 2093 `func _on_part_installed(slot: String) -> void`
- 2100 `func _on_tire_burst(wheel: int) -> void`
- 2105 `func _on_impact(_kind: String, strength: float) -> void`
- 2111 `func _update_objective() -> void`
- 2137 `func _pack() -> void` : Reporte l'état de la voiture conduite dans la sauvegarde.
- 2143 `func _save() -> void`

## scripts/meet.gd (513 lignes)
Rassemblement du soir au Relais 107 : belles autos et passionnés, garage ouvert à tous, bourse aux pièces et concours de la plus belle voiture. Places : position et cap (degrés). L'allée passe au milieu.
- 46 `func setup(game: Node) -> void`
- 50 `func hour_open() -> bool`
- 55 `func _process(_delta: float) -> void`
- 93 `func _arrive() -> void`
- 137 `func _leave() -> void`
- 148 `func _person(title: String, look: Dictionary, at: Vector3, turn: float) -> NPC`
- 160 `func _play_music(car: ParkedCar) -> void`
- 174 `func _invite() -> void` : Participants : des autos soignées, chacune à son goût. Tirés d'après le numéro de la soirée, donc les mêmes chez tous.
- 181 `func _choose() -> void`
- 224 `func _decor() -> void`
- 312 `func _solid(at: Vector3, size: Vector3) -> void`
- 327 `func has_car() -> bool`
- 335 `func offer(at: Vector3, driving: bool) -> Array` : Ce qu'on peut faire ici : [texte, action] ou [].
- 352 `func _open_host() -> void`
- 359 `func _host_home(m: Modal) -> void`
- 372 `func _open_owner(k: int) -> void`
- 384 `func _remark() -> String` : Avis sincère sur la voiture du joueur : utile avant le concours.
- 408 `func _near_car() -> bool`
- 412 `func _parked_here(car: GameCar) -> bool`
- 417 `func score(car: GameCar = main.car) -> Dictionary` : Note d'une voiture, sur 100 : celle du joueur, ou celle d'un ami garé là.
- 458 `func _contest(m: Modal) -> void`
- 488 `func _open_parts() -> void`
- 494 `func _parts_home(m: Modal) -> void`
- 504 `func _buy(m: Modal, row: Array) -> void`

## scripts/police.gd (390 lignes)
Radars fixes, contrôles de gendarmerie au bord des routes et permis à points. Pas de police partout : quelques endroits connus, annoncés par un panneau, et une patrouille qui change de place. Route, distance depuis son début, sens contrôlé, vitesse autorisée.
- 30 `func setup(game: Node) -> void`
- 74 `func _road_point(road_id: String, meters: float, forward: bool) -> Dictionary`
- 83 `func _wall(center: Vector3, size: Vector3, yaw: float) -> void`
- 96 `func _build_patrol() -> void`
- 157 `func _place_patrol(i: int) -> void`
- 191 `func _physics_process(_delta: float) -> void`
- 211 `func radar_ahead(car: GameCar) -> bool` : Un radar fixe devant la voiture, à moins de 170 m ?
- 220 `func _measure(car: GameCar, c: Dictionary) -> void`
- 240 `static func fine_for(kept: float, limit: int) -> Array`
- 253 `func _sanction(kmh: float, kept: float, limit: int, fled: bool) -> void`
- 262 `func _charge(money: int, points: int) -> String` : Prend l'argent et les points ; renvoie la phrase à afficher.
- 284 `func _process(delta: float) -> void`
- 309 `func _keep_safe() -> void` : Le gendarme saute de côté si on lui fonce dessus, et reprend sa place quand on est loin.
- 319 `func _blink() -> void`
- 330 `func calm() -> bool` : Personne ne me fait signe de m'arrêter ?
- 334 `func _follow_call(delta: float) -> void`
- 352 `func faults(car: GameCar) -> Array` : Ce qui ne va pas sur la voiture, dit comme un gendarme.
- 364 `func _talk() -> void`

## scripts/race.gd (1207 lignes)
Épreuves : course, montée, drift, endurance, survie par élimination, arène. Tracé, grille, décompte, classement, essence, pannes et arrivée.
- 104 `func _closest(points: PackedVector3Array, at: Vector3) -> int`
- 113 `func prepare(event_id: String, difficulty: int, count := 4) -> Array` : Prépare le tracé, le décor de l'épreuve et la grille. Renvoie les places de départ, joueur en dernier.
- 176 `func _place(k: int, count: int) -> Transform3D`
- 193 `func reset_spot() -> Transform3D` : Où replacer le joueur dans une épreuve sans tracé.
- 204 `func grid_offset(k: int) -> int`
- 209 `func _dress(used: Array) -> void` : Barrières, panneaux fléchés, arche de départ, bidons, plots.
- 249 `static func _paint(color: Color, glow := 0.0) -> StandardMaterial3D`
- 263 `func _solid(at: Transform3D, size: Vector3) -> void`
- 277 `func _ring(center: Vector3, radius: float) -> void` : Blocs de béton entre les pneus : personne ne sort de l'arène pendant l'épreuve.
- 299 `func _close_road(edge_id: String, node: String) -> void`
- 337 `func _arch(at_index: int, text: String) -> void`
- 369 `func _arrows() -> void` : Panneaux à chevrons à l'extérieur des virages serrés.
- 405 `func _can(at_index: int) -> void`
- 425 `func _cone(at: Vector3) -> void`
- 450 `func start(entries: Array) -> void` : racers : [{title, car, ai}], le joueur (sans ai) compris, dans l'ordre de la grille. Entre amis s'ajoutent : k (place sur la grille), who (joueur), remote (calculée ailleurs), power.
- 499 `func _instruct(r: Racer, cars: Array) -> void` : Donne ses consignes à un pilote : trajectoire, adhérence, arrêt au stand.
- 524 `func hand_over(r: Racer, ai: AIDriver) -> void` : L'ordinateur qui conduisait ce pilote est parti : il continue ici, d'où il en était.
- 533 `func abort() -> void`
- 557 `func _tell(key: String, text: String) -> void`
- 563 `func _follow(r: Racer) -> void`
- 596 `func _exact(r: Racer) -> float` : Avance exacte, pour départager deux voitures côte à côte.
- 606 `func standings() -> Array`
- 621 `func position_of_player() -> int`
- 625 `func lap() -> int`
- 629 `func alive() -> int`
- 637 `func _physics_process(delta: float) -> void`
- 668 `func _advance() -> void` : Où en est chacun, et qui vient de finir.
- 689 `func _pack() -> float` : Avance du joueur ; entre amis, la moyenne de ceux qui courent encore.
- 701 `func _run(delta: float) -> void`
- 728 `func _aftermath(delta: float) -> void` : J'ai fini, mais d'autres courent encore : leurs places continuent de se jouer.
- 746 `func learn(r: Racer, facts: Dictionary) -> void` : Un autre ordinateur annonce ce qui arrive à l'un de ses coureurs.
- 761 `func _thirst(delta: float, laps_per_tank: float) -> void`
- 779 `func _endurance(delta: float) -> void`
- 796 `func _pit_stops() -> void` : Les pilotes aussi doivent passer à la pompe.
- 803 `func _survive(delta: float) -> void`
- 819 `func _mishaps(delta: float) -> void` : Les pannes tombent au hasard.
- 830 `func _gates(delta: float) -> void` : Bornes : dès que tous les autres sont passés, le dernier est éliminé.
- 853 `func _knock_out(r: Racer) -> void` : Un coureur est éliminé. Entre amis, c'est l'arbitre qui fixe sa place.
- 862 `func knock(r: Racer, rank: int) -> void`
- 883 `func _break_down(r: Racer) -> void`
- 907 `func _repair(delta: float) -> void`
- 925 `func _on_hit(kind: String, strength: float, r: Racer) -> void`
- 945 `func _arena(delta: float) -> void`
- 971 `func _call_time() -> void` : Trois minutes : la voiture la moins abîmée gagne.
- 983 `func rival_scores() -> Array`
- 988 `func multiplier() -> float`
- 992 `func _drift(delta: float) -> void`
- 1031 `func _bank() -> void`
- 1043 `func _scores() -> Array` : Notes du drift, joueurs et pilotes, de la meilleure à la moins bonne : [nom, points, moi ?, joueur].
- 1057 `func first_player() -> int` : Le mieux classé des joueurs ; 0 tant que ce n'est pas joué.
- 1066 `func table() -> Array` : Classement du moment : [rang et nom, précision, moi ?, joueur (0 : pilote)].
- 1094 `func racing() -> bool` : Reste-t-il quelqu'un en piste ?
- 1102 `func _end() -> void`
- 1121 `static func clock(t: float) -> String`
- 1126 `func board() -> String` : Texte du panneau de course.
- 1159 `func _board_together() -> String` : Entre amis : le classement avec les noms.
- 1191 `func hint() -> String` : Consigne affichée en bas de l'écran.

## scripts/shops.gd (356 lignes)
Commerces hors du village : occasions et pièces sport à la zone, essence au Relais, voiture bâchée des Granges.
- 29 `func setup(game: Node) -> void`
- 36 `func _person(title: String, look: Dictionary, at: Vector3, turn: float) -> NPC`
- 49 `func refresh_market() -> void` : Le parc change toutes les quatre épreuves, ou quand une place se libère.
- 86 `static func spaced(n: int) -> String`
- 96 `func offer(at: Vector3, driving: bool) -> Array` : Ce qu'on peut faire ici : [texte, action] ou [].
- 111 `static func _mean(slots: Dictionary, names: Array) -> int`
- 123 `static func describe(m: Modal, entry: Dictionary) -> void`
- 139 `func _show_car(entry: Dictionary) -> void`
- 146 `func _car_sheet(m: Modal, entry: Dictionary) -> void`
- 157 `func _haggle(m: Modal, entry: Dictionary) -> void`
- 175 `func _buy(m: Modal, entry: Dictionary, take: bool) -> void`
- 198 `func _open_seller() -> void`
- 208 `func _seller_home(m: Modal) -> void`
- 219 `func _buy_extinguisher(m: Modal) -> void` : Il reste dans la voiture : à pied, près des flammes, on maintient la touche d'action.
- 231 `func parts_menu(m: Modal, group: String, tiers: Array, back: Callable) -> void` : Rayon de pièces neuves ; dit aussi si la tienne est fatiguée.
- 251 `func _buy_part(m: Modal, group: String, tiers: Array, back: Callable, slot: String, tier: String, price: int) -> void`
- 264 `func _open_barn() -> void`
- 281 `func _buy_barn(m: Modal) -> void`
- 303 `func _near_pump() -> bool`
- 311 `static func tank(car: GameCar) -> float`
- 315 `func _pump_offer() -> Array`
- 324 `func _start_fill() -> void`
- 339 `func _process(delta: float) -> void`

## scripts/sound.gd (244 lignes)
Sons du jeu : bruitages, ambiance selon l'heure et la pluie, boutons, autoradio.
- 35 `func _ready() -> void`
- 73 `func _low_pass(bus: String) -> AudioEffectLowPassFilter`
- 81 `func apply_volumes() -> void`
- 88 `func stream(n: String) -> AudioStream`
- 96 `func play(n: String, volume_db := 0.0, pitch := 1.0, bus := "Bruitages") -> void`
- 107 `func play_at(n: String, where: Vector3, volume_db := 0.0, pitch := 1.0) -> void`
- 118 `func step(ground: String, where: Vector3, running: bool) -> void`
- 123 `func _on_node_added(n: Node) -> void` : Tous les boutons du jeu cliquent.
- 130 `func _hover() -> void`
- 140 `func set_scene(inside: float, night: float, rain: float) -> void` : inside : 1 dans l'habitacle, 0 dehors. night et rain : 0 à 1.
- 151 `func _level(n: String, amount: float) -> void`
- 163 `func toggle_radio() -> void`
- 173 `func next_station() -> void`
- 182 `func _tune() -> void`
- 196 `func my_songs() -> Array` : Musiques du joueur : fichiers MP3, OGG ou WAV déposés dans son dossier.
- 205 `func _play_song() -> void`
- 225 `func _on_song_finished() -> void`
- 231 `func open_music_folder() -> void`
- 237 `func place_radio(driving: bool, distance: float, powered: bool, delta: float) -> void` : driving : on est dans la voiture ; sinon la musique s'entend étouffée, de près seulement.

## scripts/state.gd (496 lignes)
Progression du joueur : argent, pièces, état de la voiture. Sauvegardée dans user://save.json. slot -> {"type", "tier", "cond"} ou null
- 99 `func make_part(type: String, tier: String, cond: float) -> Dictionary`
- 104 `func stock_slots(id: String, cond: float, spread := 0.0) -> Dictionary` : Pièces d'une voiture entière, état moyen "cond".
- 116 `func wreck_slots(id := "citadine") -> Dictionary` : L'épave de départ : pièces disparues, panneaux dépareillés, tout le reste fatigué et envahi par les herbes.
- 146 `func wreck_look(id: String) -> Dictionary`
- 164 `func wreck_impacts(id: String) -> Array` : Coups déjà reçus par l'épave (repère de la voiture : x à droite, z vers l'arrière) : coin avant, flancs, arrière, et le toit enfoncé par une branche.
- 173 `func look() -> Dictionary`
- 180 `func set_look(values: Dictionary) -> void`
- 186 `func new_game(id: String, person: Dictionary) -> void`
- 225 `func take_wreck(id: String) -> void` : L'épave choisie à la casse devient ma voiture ; le reste de la partie ne bouge pas.
- 235 `func pack_car() -> Dictionary` : Range la voiture courante sous forme de données simples, et inversement.
- 243 `func unpack_car(d: Dictionary) -> void`
- 262 `func _leftovers() -> Array` : Souvenirs de l'ancien propriétaire, collés à l'arrière.
- 273 `func used_car(id: String, cond: float) -> Dictionary` : Une voiture d'occasion, sous la même forme que celles du garage, avec son prix.
- 299 `func car_value(entry: Dictionary) -> float` : Valeur d'une voiture : la cote du modèle, selon l'état des pièces et de la tôle.
- 320 `func entry_look(entry: Dictionary) -> Dictionary` : Apparence (avec de vraies couleurs) d'une voiture rangée ou à vendre.
- 331 `func switch_car(index: int) -> void` : Change de voiture : l'actuelle va au garage, l'autre en sort.
- 340 `func has_save() -> bool`
- 346 `func _aside(name_: String) -> String`
- 351 `func other_game() -> Dictionary` : Ce qu'il faut pour reconnaître la partie mise de côté ; vide s'il n'y en a pas.
- 362 `func set_aside() -> void` : Garde la partie enregistrée de côté avant d'en commencer une autre.
- 368 `func swap_games() -> bool` : Échange la partie en cours et celle mise de côté. Une copie de secours reste au cas où l'ordinateur s'éteindrait au milieu.
- 380 `func save_game() -> void`
- 389 `func load_game() -> bool`
- 441 `func give_back() -> void` : Le jeu s'est fermé pendant un essai : la voiture prêtée repart, la mienne revient où elle attendait.
- 455 `func _upgrade_v1(d: Dictionary) -> Dictionary` : Partie de la version 0.1 : une seule voiture, pas de tôlerie détachable.
- 481 `func add_money(amount: int, what := "Divers") -> void` : what : ce que dit le relevé du téléphone.
- 487 `func take_part(index: int) -> Dictionary`
- 493 `func add_to_inventory(part: Dictionary) -> void`

## scripts/street_cars.gd (192 lignes)
Voitures des habitants, garées dans le village. Immobiles tant qu'on les laisse tranquilles ; bousculées, elles glissent, se cabossent et leur alarme se déclenche. [x, z, cap en degrés, modèle, état]
- 24 `func setup(w: World) -> void`
- 34 `func _process(_delta: float) -> void`
- 50 `func _physics_process(delta: float) -> void`

## scripts/traffic.gd (1075 lignes)
Circulation de la région : un réseau de routes à deux sens, et des conducteurs qui gardent leurs distances, ralentissent avant les virages, cèdent le passage, doublent, s'impatientent.
- 41 `func setup(owner_world: World) -> void`
- 66 `func _node(id: String, at: Vector3) -> void`
- 70 `func _edge(id: String, a: String, b: String, points: PackedVector3Array, width: float, limit: float, rank: int, camber := PackedFloat32Array()) -> void`
- 85 `func _closest(points: PackedVector3Array, at: Vector3) -> int`
- 93 `func _slice_ring(from_at: Vector3, to_at: Vector3) -> PackedVector3Array`
- 105 `func _network() -> void`
- 159 `func _piece(id: String, a: String, b: String, road: Dictionary, from: int, to: int, limit: float) -> void`
- 164 `func _city(street: Callable) -> void` : Les rues de Grandval : « g<i><j> » est le carrefour de la rue i (ouest-est) et de la rue j (nord-sud).
- 179 `func _lane(edge_id: String, forward: bool) -> Dictionary` : File de droite d'une route dans un sens, avec la vitesse que permet chaque virage.
- 210 `func _trim(node: String) -> float` : Place que prend un carrefour. En ville, on s'arrête derrière le passage piéton, et les coins aussi se prennent large.
- 216 `func _speeds(points: PackedVector3Array, limit: float) -> PackedFloat32Array`
- 230 `func _link(from_key: String, to_key: String, a: Dictionary, b: Dictionary) -> Dictionary` : Trajectoire dans un carrefour : une courbe douce entre la file d'arrivée et la file de départ.
- 258 `func _choose(edge_id: String, forward: bool) -> Array`
- 281 `func circuit(steps: Array) -> PackedVector3Array` : Tracé fermé passant par plusieurs routes : [[tronçon, sens], …]. Points tous les 4 m, au milieu de la chaussée.
- 331 `func _random_model() -> String`
- 344 `static func today() -> int` : Numéro du jour : la distribution change chaque jour, mais elle est la même chez tous les joueurs.
- 348 `func add_car(cast: int) -> void`
- 370 `func _route(c: TrafficCar, edge_id: String, forward: bool, at_index: int) -> void` : Trace sa route à partir d'un point d'une file.
- 395 `func _start(c: TrafficCar, edge_id: String, forward: bool, at_index: int) -> void`
- 412 `func adopt(c: TrafficCar) -> void` : Prend la suite d'un ami : la voiture est quelque part, à une certaine vitesse ; on lui trouve sa file et elle continue.
- 449 `func _extend(c: TrafficCar) -> void` : Prolonge la file au-delà du prochain carrefour, et oublie ce qui est loin derrière.
- 484 `func _light_of(node: String, points: PackedVector3Array) -> Array` : Feu à respecter au bout d'une file : [i, j, axe nord-sud], vide s'il n'y en a pas.
- 491 `func _focus() -> Vector3`
- 496 `func _place(c: TrafficCar, near: float) -> bool` : Fait réapparaître une voiture plus loin sur la route, hors de la vue du joueur.
- 529 `func _reaches(e: Dictionary, here: Vector3) -> bool` : Cette route passe-t-elle assez près pour y faire apparaître quelqu'un ?
- 538 `func fill() -> void`
- 547 `func friends() -> Array` : Amis présents dans la partie : la circulation compte aussi avec eux.
- 551 `func set_open(on: bool) -> void`
- 564 `func _add_body(node: Node3D, speed: Vector3, w: float, h: float) -> void`
- 570 `func _watch() -> void`
- 591 `func _scan(c: TrafficCar, shift: float, start: float, reach: float, margin := 0.12) -> Array` : Premier obstacle sur la file, décalée de "shift" : [distance, vitesse dans mon sens, qui].
- 627 `func _must_yield(c: TrafficCar, mark: Dictionary) -> bool` : Quelqu'un arrive-t-il au carrefour avec la priorité ?
- 661 `func _decide(c: TrafficCar) -> void`
- 745 `func parked_lead(ahead: Array, gap: float) -> bool`
- 750 `func _overtake(c: TrafficCar, ahead: Array, gap: float, lead: float, line_gap: float) -> void` : Doubler : seulement en ligne droite, loin d'un carrefour, et si personne n'arrive en face.
- 816 `func _nobody_behind(c: TrafficCar) -> bool` : Avant de se rabattre : personne n'arrive plus vite par-derrière dans la file ?
- 833 `func _pass(c: TrafficCar, who: Node3D, shift: float) -> void`
- 842 `func _squeeze(c: TrafficCar, who: Node3D, gap: float) -> bool` : Route barrée par une voiture arrêtée : on se faufile du côté où il reste de la place.
- 861 `func _free_ground(c: TrafficCar, shift: float, reach: float) -> bool` : Pas de mur, d'arbre ni de poteau sur ce passage ?
- 878 `func _physics_process(delta: float) -> void`
- 926 `func _out_of_sight(c: TrafficCar, here: Vector3) -> bool`
- 936 `func _process(delta: float) -> void`
- 948 `func _light_road(here: Vector3) -> void` : Les phares des voitures les plus proches éclairent vraiment la route.
- 963 `func _drive(c: TrafficCar, delta: float) -> void`
- 984 `func _touched(c: TrafficCar) -> bool` : Le joueur va toucher cette voiture : elle devient un objet physique.
- 1000 `func _loose(c: TrafficCar, delta: float) -> void`
- 1015 `func _wrecked(c: TrafficCar, delta: float) -> void`
- 1025 `func _clear_to_rejoin(c: TrafficCar) -> bool` : On laisse passer ceux qui arrivent avant de revenir dans la file.
- 1038 `func _resume(c: TrafficCar) -> void` : Reprend sa file en douceur.
- 1066 `func _rejoin(c: TrafficCar, delta: float) -> void`

## scripts/traffic_car.gd (296 lignes)
Voiture de la circulation : guidée sur sa file tant que tout va bien, objet physique dès qu'on la touche.
- 75 `func setup(id: String, look: Dictionary, person: Dictionary) -> void`
- 132 `func _shape(shape: Shape3D, at: Vector3) -> void`
- 140 `func _voice(sound: String, unit: float, far: float) -> AudioStreamPlayer3D`
- 152 `func show_at(on: bool) -> void`
- 168 `func honk(seconds: float) -> void`
- 172 `func flash(seconds := 0.9) -> void`
- 176 `func honking() -> bool`
- 180 `func flashing() -> bool`
- 184 `func braking() -> bool`
- 189 `func point_at(at: float, shift: float, from_index := -1) -> Vector3` : Point de la file à la distance "at", décalé de "shift" vers la droite.
- 206 `func pose() -> Transform3D` : Place exacte sur la route : essieu avant et essieu arrière suivent la file.
- 215 `func advance(delta: float) -> void`
- 223 `func follow(t: Transform3D, speed: Vector3, delta: float) -> void` : Conduite par un ami : elle va où il le dit.
- 230 `func _settle(t: Transform3D, delta: float) -> void`
- 243 `func update_life(delta: float, listener: Vector3) -> void`
- 269 `func release() -> void` : Le joueur arrive au contact : la voiture devient un objet physique, à la même vitesse.
- 279 `func crash(dv: Vector3, other: Vector3) -> float`

## scripts/updater.gd (246 lignes)
Mises à jour : regarde sur Internet s'il en existe une, la télécharge, la vérifie et la range ; Depart l'ouvre au lancement suivant. Les petites s'installent toutes seules, sauf si le joueur préfère qu'on lui demande (menu pause). Rien de lui n'est envoyé : ce ne sont que des téléchargements. maj.json             les mises à jour publiées pour un programme donné, de la plus ancienne à la plus récente ; maj-<version>.pck    ce qui a changé depuis la précédente. Fabrication et envoi : outils/dev/maj.py.
- 36 `func _init() -> void`
- 42 `func check() -> void` : Y a-t-il du nouveau ? Sans Internet, il ne se passe rien. RG_MAJ : une autre adresse, pour les essais.
- 54 `func _ask() -> void` : Demande la liste. Au lancement, le monde se construit pendant la première image : elle peut durer plus que tout le délai accordé à la réponse, et la question ne partirait jamais. On attend donc que le jeu soit fluide ; et si personne ne répond (le Wi-Fi se réveille), on redemande un peu plus tard.
- 76 `func _calm() -> void` : Dix images de suite de moins d'une demi-seconde, ou quarante images sur un ordinateur très lent.
- 87 `func read(list: Variant) -> void` : Compare la liste publiée à ce qui est installé.
- 127 `static func megabytes(bytes: int) -> String` : « 4 Mo »
- 133 `func install() -> void`
- 147 `func _next() -> void`
- 167 `func _part() -> String`
- 171 `func _on_pack(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void`
- 186 `func _fail(why: String) -> void`
- 197 `func _store() -> bool` : Enregistre la liste que Depart ouvrira au prochain lancement.
- 209 `static func fresh_news() -> PackedStringArray` : Ce qu'apporte la mise à jour ouverte à ce lancement pour la première fois ; vide les autres fois.
- 220 `func _refused() -> String` : La mise à jour que Depart a écartée : inutile de la proposer de nouveau.
- 226 `func percent() -> int` : Avancement, de 0 à 100.
- 231 `func _process(_delta: float) -> void`
- 237 `func _go(next: int) -> void`
- 243 `func restart() -> void` : Ferme le jeu et le rouvre, mis à jour.

## scripts/view3d.gd (74 lignes)
L'image du monde, calculée à part puis posée sous l'interface. Un écran de portable affiche souvent moins de points que la fenêtre n'en demande : au-delà d'une certaine finesse, calculer plus ne se voit pas mais fait chauffer. L'interface reste à pleine finesse.
- 19 `func _ready() -> void`
- 46 `func _exit_tree() -> void`
- 52 `func resize() -> void` : Taille de l'image 3D : celle de la fenêtre, plafonnée.
- 61 `func _process(_delta: float) -> void` : La même caméra filme pour la fenêtre (visée, clics) et pour l'image 3D.

## scripts/car/ai_driver.gd (323 lignes)
Pilote adverse : trajectoire extérieur-corde-extérieur, freinage anticipé, dépassements, arrêts, et, dans l'arène, chasse aux autres voitures.
- 43 `func setup(game_car: GameCar, points: PackedVector3Array, start: int, loop := true, road := 8.0) -> void`
- 82 `func _at(j: int) -> int`
- 87 `func _right(j: int) -> Vector3`
- 92 `func point(j: int, offset: float) -> Vector3`
- 96 `func _track() -> void`
- 111 `func _watch(forward_speed: float) -> void` : Regarde autour : quelqu'un devant, quelqu'un à côté ?
- 139 `func _physics_process(delta: float) -> void`
- 214 `func _pedals(allowed: float, forward_speed: float, steer: float) -> void`
- 236 `func _fight(delta: float) -> void` : Arène : prend de l'élan, charge la voiture choisie, recule après le choc et recommence.
- 298 `func _pick_prey() -> void`
- 311 `func _start_move(kind: String, seconds: float) -> void`

## scripts/car/blaze.gd (182 lignes)
L'incendie d'une voiture du jeu : il naît sous le capot, gagne tout en une bonne minute, détruit les pièces, puis s'éteint. L'image et le son sont dans CarFire ; ici, seulement ce qui change pour la voiture et pour le joueur. Pièces qui fondent ou explosent : il n'en reste rien.
- 30 `func picture(car: GameCar) -> CarFire` : Le feu de cette voiture, fabriqué au premier besoin.
- 39 `func ignite(car: GameCar, reason := "", from := 0.16) -> void`
- 53 `func douse(car: GameCar, much: float) -> bool` : Poudre : un feu qui démarre recule vite, un embrasement ne s'éteint plus ainsi. Renvoie vrai s'il vient de s'éteindre.
- 63 `func step(car: GameCar, delta: float) -> void`
- 92 `func shown(car: GameCar) -> float` : Ce que les autres voient : le feu, ou la fumée qui l'annonce.
- 97 `func mirror(car: GameCar, much: float) -> void` : Voiture d'un ami : son feu, tel que son ordinateur le raconte.
- 104 `func _eat(car: GameCar, delta: float) -> void`
- 115 `func _on_popped(what: String, index: int, car: GameCar) -> void` : Vitres et pneus éclatent pendant le feu ; la voiture s'affaisse.
- 123 `func _finish(car: GameCar, lost: bool) -> void`
- 144 `static func char_out(slots: Dictionary, look: Dictionary) -> void` : Il ne reste que la carcasse : tôles nues, plus rien de mou ni de fragile. La voiture, elle, reste au joueur.
- 166 `static func rebuild(slots: Dictionary, look: Dictionary, poor: bool) -> bool` : Marcel refait la caisse : sablage, apprêt gris, fils neufs, vitres et sièges d'occasion. Le reste se remonte pièce par pièce. poor : pas assez d'argent pour repartir, il complète avec des pièces de casse. Renvoie vrai s'il a dû aider.

## scripts/car/car_detail.gd (361 lignes)
Modèles « de près » d'une voiture, chargés en tâche de fond : compartiment moteur quand le capot s'ouvre, habitacle quand on est au volant ou qu'une portière s'ouvre. Les maillages prennent la place de ceux du modèle simple, sur les mêmes nœuds : atelier, dégâts et pièces démontées n'y voient aucune différence. Capot et portières fermés, caméra dehors : rien n'est chargé ni dessiné de plus. Vitesse apparente des poulies : au-delà, l'image de chaque instant les ferait tourner à l'envers.
- 40 `func _init(car: CarModel) -> void`
- 47 `func open_hood(on: bool) -> void` : Le compartiment est-il visible ? Capot fermé, tout s'arrête.
- 55 `func open_cabin(on: bool) -> void` : Habitacle vu de près (au volant, portière ouverte) ou de loin : on échange les maillages.
- 64 `func _watch() -> void`
- 69 `func _process(delta: float) -> void` : Tant qu'un modèle détaillé manque : dès que l'œil est assez près, on le demande, puis on le pose une fois lu.
- 88 `func _fetch(path: String) -> PackedScene` : Lecture en tâche de fond : null tant que le fichier n'est pas prêt.
- 98 `func force_engine() -> void` : Le même, sans attendre une image de plus (atelier, photos).
- 103 `func force_cabin() -> void`
- 108 `static func has_cabin(id: String) -> bool`
- 112 `static func cabin_info() -> Dictionary`
- 118 `static func has_engine(id: String) -> bool`
- 122 `static func engine_info() -> Dictionary`
- 128 `static func _read(path: String) -> Dictionary`
- 133 `static func palette() -> Dictionary`
- 139 `func _place(scene: PackedScene) -> void`
- 160 `func _place_cabin(scene: PackedScene) -> void`
- 193 `func _cabin_look(source: Material) -> Material`
- 207 `func _add_card(door: String, mesh: Mesh, looks: Array[Material]) -> void` : Garniture d'une portière : elle suit la portière, et disparaît avec elle.
- 222 `func _swap_cabin() -> void`
- 244 `func light_dash(on: bool) -> void` : Éclairage de nuit des compteurs et des commandes.
- 250 `func gauges(fuel: float, heat: float) -> void` : Jauges du combiné : essence et température, de 0 à 1.
- 256 `static func make_material(own: Dictionary) -> ShaderMaterial` : Matière unique d'un compartiment ou d'un habitacle : la palette commune, avec les couleurs de la voiture.
- 283 `static func _four(a: Array) -> Vector4`
- 288 `func refresh() -> void` : Teinte de la tôle et des sièges, âge, déchirures : repris de l'état de la voiture.
- 307 `func animate(running: bool, rpm: float, idle: float, throttle: float, heat: float, rough: float, delta: float) -> void` : Chaque image, capot ouvert : poulies, courroies, ventilateur, balancement du bloc sur ses silentblocs. rough : tremblement dû à l'usure (0 à 1) ; heat : température du moteur (0 à 1).
- 335 `func _fan_drives() -> bool`
- 340 `func _show_haze(on: bool, heat: float) -> void` : Air chaud qui ondule au-dessus du moteur (jamais dessiné capot fermé).

## scripts/car/car_fire.gd (463 lignes)
Le feu d'une voiture, du premier filet de fumée sous le capot à l'embrasement : flammes, fumée, escarbilles, lumière, air qui ondule et bruits. Il se suffit à lui-même (voiture conduite, voiture d'un ami, cinématique) : var fire := CarFire.new();  voiture.add_child(fire);  fire.setup(modele);  fire.level = 0.7 level : 0 rien · 0,15 fumée sombre sous le capot · 0,35 premières flammes au bord du capot 0,7 l'avant brûle et l'habitacle s'enfume · 1 embrasement complet Si « chars » est vrai, la tôle noircit, les vitres et les pneus éclatent au fil du feu.
- 56 `func setup(car_model: CarModel) -> void` : À appeler une fois, quand le nœud est accroché à la voiture (ou au même endroit qu'elle).
- 73 `static func warm_up() -> void` : Prépare les images du feu sans rien montrer : le premier incendie démarre sans à-coup.
- 78 `func set_quality(quality: int) -> void`
- 87 `static func _texture(name_: String) -> Texture2D`
- 95 `func _cards() -> Array` : Panneaux de flammes : [place, taille en mètres, niveau où il naît, niveau où il est entier, planche, importance]. Planche : 0 grand feu, 1 frange ; + 2 : image retournée. Importance 0 : gardé même en qualité « Mobile ».
- 125 `func _build(quality: int) -> void`
- 234 `func _card_mesh(most: int) -> ArrayMesh` : Tous les panneaux en un seul objet : un seul appel d'affichage, et rien à calculer en GDScript.
- 263 `func _smoke(count: int, life: float, tint: Color, reach: float) -> CPUParticles3D`
- 307 `func _ready() -> void`
- 312 `func _wake() -> void`
- 321 `func snap() -> void` : Montre tout de suite le niveau demandé, avec une colonne de fumée déjà formée (photos, cinématique, ami qui arrive).
- 331 `func _process(delta: float) -> void`
- 354 `func _stand(local: Vector3, higher := 0.0) -> Transform3D` : Place d'un point de la voiture dans le monde, dans un repère tourné comme elle mais toujours debout : qu'elle soit sur ses roues, sur le flanc ou sur le toit, le feu et la fumée montent vers le ciel.
- 363 `func _tint(ink: ShaderMaterial, density: float, hearth: Vector3, glow: Vector3) -> void`
- 369 `func _show() -> void`
- 428 `func _list_windows() -> void`
- 438 `func _char(delta: float) -> void` : Le feu gagne la tôle de l'avant vers l'arrière ; les vitres puis les pneus éclatent l'un après l'autre.
- 454 `func _pop(what: String, index: int) -> void`

## scripts/car/car_model.gd (1203 lignes)
Apparence complète d'une voiture : panneaux, matières, optiques, ouvrants et chocs visibles. Sert à la fois aux voitures conduites, garées, exposées à l'atelier et aux épaves. Pièces extérieures : elles se froissent, rouillent et se salissent.
- 81 `func setup(id: String, car_slots: Dictionary, appearance: Dictionary, dents := []) -> void`
- 111 `func _notification(what: int) -> void`
- 120 `static func noise() -> Texture2D`
- 126 `static func _shader(name_: String) -> ShaderMaterial`
- 136 `static func _plain(source: Material) -> ShaderMaterial` : Matière simple reprise du modèle 3D (couleur, rugosité, métal).
- 153 `static func loose_paint() -> ShaderMaterial` : Peinture d'une pièce seule, posée sur un établi : sa teinte et sa rouille lui sont propres.
- 162 `static func loose(source: Material) -> ShaderMaterial` : Matière d'une pièce seule : le même métal, le même verre, la même fonte que montée sur la voiture.
- 186 `func _material(source: Material, outside: bool) -> Material`
- 234 `func _prepare(node_name: String, node: MeshInstance3D) -> void`
- 271 `static func silhouettes() -> Dictionary` : Silhouettes de toutes les voitures : « id », « id_fond » (très loin) et « id_ombre ».
- 281 `func _silhouettes() -> void` : Remplace le modèle lointain par deux silhouettes légères, roues comprises.
- 294 `func set_cockpit(on: bool) -> void` : Vue du conducteur : montants garnis de plastique, et le toit coupe la lumière des lampadaires.
- 306 `func _look_inside() -> void` : Habitacle détaillé au volant ou portière ouverte, modèle simple le reste du temps.
- 313 `func _plant() -> void` : Végétation : chargée seulement pour les voitures à l'abandon.
- 341 `func growth(slot: String) -> float` : Végétation d'une pièce : celle de la caisse, ou celle que la pièce portait en étant démontée.
- 349 `func burnt(slot: String) -> float` : Part brûlée d'une pièce, ou de la caisse avec son habitacle (« body ») : 0 intacte, 1 calcinée.
- 355 `func set_burnt(much: float) -> void` : Le feu a gagné toute la voiture jusque-là. Une pièce remplacée plus tard repart propre.
- 363 `func _show_burnt() -> void`
- 375 `func _char_wheel(wheel: Node3D) -> void`
- 381 `func blow(wind: Vector3, delta: float) -> void` : Vent de la route sur les herbes, dans le repère de la voiture ; à bonne allure les feuilles mortes s'envolent.
- 393 `func lighten(share: float, bias: float, wheels := [], sealed := true) -> void` : Voiture secondaire : le modèle simplifié prend le relais plus tôt. wheels : roues qui ne sont pas accrochées au modèle ; sealed : rien ne s'y démonte, la structure cachée ne sert pas.
- 410 `func _add_halos() -> void`
- 470 `static func _halo_material() -> ShaderMaterial`
- 478 `func _cast_shadow(source: MeshInstance3D) -> void` : L'ombre portée vient d'une seule coque simplifiée, un peu rentrée : cinquante fois moins de calcul.
- 491 `func mat(material_name: String) -> ShaderMaterial`
- 495 `func _set_all(parameter: String, value: Variant, names := []) -> void`
- 503 `func cond(slot: String) -> float`
- 508 `func has_part(slot: String) -> bool`
- 512 `func refresh() -> void`
- 518 `func refresh_look() -> void`
- 563 `func refresh_glass() -> void` : Vitres : étoiles du pare-brise feuilleté, vitres trempées tombées en miettes.
- 578 `func window_broken(id: int) -> bool`
- 583 `func has_window(id: int) -> bool`
- 587 `func break_window(id: int) -> void`
- 591 `func set_window(id: int, broken_: float) -> void`
- 601 `func window_of(slot: String) -> int` : Vitre portée par une pièce démontable : 0 s'il n'y en a pas.
- 609 `func star_windshield(at: Vector3, radius: float) -> void` : Impact sur le pare-brise ; un choc voisin agrandit l'étoile existante.
- 625 `func refresh_stickers() -> void` : Autocollants : dessinés une fois sur une image, qui sert ensuite de décor à la peinture.
- 654 `func _wear(texture: Texture2D) -> void`
- 659 `func refresh_parts() -> void`
- 730 `func _overgrow(slot: String) -> void`
- 739 `func _place_panels() -> void` : Un panneau abîmé ne tombe plus juste : pare-chocs qui pend, capot bâillant, porte affaissée.
- 781 `func _own_interior() -> void` : Toit ou flanc enfoncé : le ciel de toit, les pare-soleil, la planche de bord et les sièges suivent la tôle. Leurs matières sont communes à toutes les voitures ; celle-ci reçoit donc les siennes.
- 799 `func refresh_impacts() -> void`
- 840 `func _crumpled(node: MeshInstance3D) -> bool` : Un choc peut-il déformer cette pièce ? L'habitacle ne bouge que si ses matières lui sont propres.
- 858 `func crush_at(p: Vector3) -> Vector3` : Enfoncement ressenti en un point de la voiture : même calcul que dans car_deform.gdshaderinc.
- 878 `func add_impact(at: Vector3, toward: Vector3, depth: float, radius: float, wide := 0.0) -> void` : Ajoute un choc visible (repère de la voiture). Deux chocs voisins s'additionnent. wide : demi-largeur de ce qu'on a touché (0 : un poteau, 0,7 : un mur).
- 899 `func rattle(push: float, delta: float) -> void` : Pièces mal fixées qui battent en roulant. push : secousse latérale et longitudinale (m/s²).
- 910 `func scratch(at: Vector3, radius: float, toward := Vector3.ZERO, much := 0.12, way := Vector3.BACK) -> void` : Tôle râpée : le bitume (en tonneau) ou un mur emporte la peinture dans le sens de la glissade. much : force du passage, de 0 à 1 ; way : vitesse dans le repère de la voiture.
- 929 `static func _full(h: Array) -> Array` : Colonnes d'un choc : position, rayon, sens, profondeur, demi-largeur, tôle râpée, sens de la glissade. Les parties enregistrées avec une ancienne version en ont moins : on complète.
- 937 `func set_signals(lights: bool, brake: bool, reverse: bool) -> void`
- 946 `func lamp_works(slot: String) -> bool`
- 950 `func _update_glow() -> void`
- 979 `func _process(delta: float) -> void`
- 997 `func _show_blink(on: bool) -> void`
- 1004 `func blink_lit() -> bool` : Le clignotant est-il allumé à cet instant ?
- 1008 `func open_amount(n: String) -> float`
- 1013 `func closer() -> CarDetail` : Modèles détaillés de cette voiture (moteur, habitacle).
- 1021 `func rest_of(part: String) -> Transform3D` : Place d'une pièce montée et fermée, dans le repère de la voiture.
- 1026 `func animate_cockpit(steer: float, kmh: float, rpm: float, delta: float) -> void` : Volant et aiguilles des compteurs.
- 1039 `static func rim_mesh(style: String) -> Mesh`
- 1049 `func make_wheel(side: float, index := 0) -> Node3D` : Pneu et jante d'un côté (-1 gauche, 1 droite).
- 1075 `func make_caliper(side: float) -> MeshInstance3D`
- 1087 `func _paint_wheel(holder: Node3D) -> void`
- 1128 `func wheel_positions() -> Array` : Position des quatre roues, dans l'ordre avant gauche, avant droite, arrière gauche, arrière droite.
- 1136 `func tire_sag() -> float` : Affaissement des vieux pneus sous-gonflés, en mètres.
- 1141 `func add_static_wheels(steer := 0.0) -> void` : Roues posées au sol, pour une voiture immobile.
- 1152 `func static_wheels() -> Array`
- 1157 `func turn_static_wheels(angle: float, steer: float) -> void` : Fait tourner et braquer ces roues-là, pour une voiture qu'un script déplace.
- 1164 `func refresh_wheels(wheels: Array) -> void`
- 1172 `static func random_plate() -> String` : Numéro inventé, au format actuel.
- 1179 `func _build_plates(root: Node) -> void`
- 1193 `func set_plate(text: String) -> void`

## scripts/car/cockpit.gd (282 lignes)
Repères d'un modèle de voiture pour ceux qui s'y assoient : plancher, pédales, siège, volant, levier de vitesses, toit, portière. Mesurés une fois par modèle, par des rayons tirés dans ses propres maillages : l'habitacle peut être redessiné sans toucher aux personnages. Tout est dans le repère de la voiture (avant = -Z, conducteur à gauche).
- 40 `static func of(model: CarModel) -> Cockpit`
- 46 `func _init(model: CarModel) -> void`
- 64 `func hit(from: Vector3, to: Vector3) -> Vector3` : Premier point touché dans l'habitacle entre deux points, ou INF.
- 68 `func hit_door(from: Vector3, to: Vector3) -> Vector3`
- 72 `static func _cast(shapes: Array, from: Vector3, to: Vector3) -> Vector3`
- 88 `func seat_y(z: float) -> float` : Dessus de l'assise à une distance donnée (z), dossier à une hauteur donnée, garniture du toit au-dessus d'un point.
- 93 `func back_z(y: float) -> float`
- 98 `func roof_y(z: float) -> float`
- 108 `func board_z(at_x: float, y: float) -> float` : Tablier en face d'un pied : profondeur à une hauteur donnée.
- 116 `func _add_lining(model: CarModel) -> void` : Le ciel de toit et les garnitures fixes font partie de la caisse : on n'en prend que ces matières.
- 127 `func _measure_wheel(model: CarModel) -> void`
- 134 `func _measure_floor() -> void`
- 153 `func _measure_pedals() -> void` : Les pédales dépassent du tablier : trois reliefs côte à côte devant le conducteur.
- 199 `func _measure_knob() -> void`
- 219 `func _measure_door(model: CarModel) -> void`
- 275 `static func _middle(points: Array[Vector3], fallback: Vector3) -> Vector3`

## scripts/car/debris.gd (135 lignes)
Éclats semés par les chocs : dés de verre trempé, plastique des feux, écailles de peinture. Ils rebondissent, puis restent sur la route. Un seul appel de dessin pour tous. Taille mini et maxi (m), épaisseur relative, couleur (blanc : celle demandée).
- 22 `static func burst(parent: Node, at: Vector3, velocity: Vector3, kind: String, count: int, tint := Color.WHITE) -> void` : Projette des éclats. at et velocity : dans le monde.
- 31 `func _ready() -> void`
- 48 `func _shard() -> ArrayMesh` : Petit éclat anguleux : un prisme à base irrégulière, d'un mètre de côté avant mise à l'échelle.
- 72 `func _throw(at: Vector3, velocity: Vector3, kind: String, count: int, tint: Color) -> void`
- 95 `func _ground(at: Vector3) -> float`
- 101 `func _physics_process(delta: float) -> void`

## scripts/car/engine_audio.gd (222 lignes)
Sons d'une voiture : boucles moteur à plusieurs régimes fondues entre elles, pneus, vent, turbo, démarreur, chocs et klaxon.
- 35 `func _ready() -> void`
- 40 `func _player(sound: String, unit: float, far := 120.0) -> AudioStreamPlayer3D`
- 55 `func set_exhaust(kind: String) -> void`
- 63 `func set_built(b: Dictionary) -> void` : Moteur construit : sa voix se prépare dans un autre fil ; en attendant, on garde celle de la voiture.
- 71 `func _ask_voice() -> void`
- 81 `func _exit_tree() -> void`
- 85 `func _build_engine() -> void`
- 105 `func _speaker(what: AudioStream) -> AudioStreamPlayer3D`
- 112 `func _blend(voices: Array, rpm: float, gain: float) -> void` : Fond les deux boucles voisines du régime demandé.
- 125 `func _voice(p: AudioStreamPlayer3D, gain: float, pitch := 1.0) -> void`
- 136 `func _loop(sound: String, gain: float, pitch := 1.0, unit := 6.0) -> void`
- 144 `func update_car(car: GameCar, delta: float) -> void`
- 205 `func horn(on: bool) -> void`
- 209 `func crash(strength: float) -> void`
- 220 `func starter(tired: bool) -> void`

## scripts/car/engine_wear.gd (322 lignes)
Santé du moteur : réglages, chaleur, cliquetis, usure, fuite d'essence, et ce qui finit par y mettre le feu. Chaque voiture conduite en a un ; l'atelier s'en sert aussi pour annoncer l'effet d'un réglage avant de rouler. Le feu ne prend jamais par surprise en roulant : odeur, puis fumée, puis fumée noire, et il reste le temps de s'arrêter.
- 33 `static func tune(look: Dictionary, key: String) -> float`
- 39 `static func has_turbo(slots: Dictionary) -> bool`
- 44 `static func rev_limit(info: Dictionary, look: Dictionary) -> float` : Régime maximal autorisé par le limiteur.
- 49 `static func power(look: Dictionary, turbo: bool) -> float` : Effet des réglages sur la force du moteur (1 : comme à l'usine).
- 60 `static func thirst(look: Dictionary, turbo: bool) -> float`
- 66 `static func extra_heat(look: Dictionary, turbo: bool) -> float` : Degrés de plus au radiateur, pied au plancher.
- 77 `static func knocking(look: Dictionary, turbo: bool, engine: float, heat: float) -> float` : Cliquetis pied au plancher : le mélange s'enflamme trop tôt et cogne sur les pistons.
- 85 `static func missing(look: Dictionary) -> float` : Ratés : trop pauvre, il a des trous ; trop riche, il noie ses bougies ; trop de pression sur un moteur fatigué.
- 91 `static func forecast(info: Dictionary, slots: Dictionary, look: Dictionary) -> Dictionary` : Ce que ces réglages donneront sur la route, pour l'atelier : force et essence en pour cent, degrés, usure, risque.
- 106 `static func opinion(info: Dictionary, slots: Dictionary, look: Dictionary) -> String` : L'avis de Marcel sur ces réglages : une phrase simple, la plus importante d'abord.
- 134 `static func crash_odds(kind: String, strength: float, tired: float, tank: float) -> float` : Chances qu'un choc mette le feu tout de suite. strength : variation de vitesse encaissée, en m/s. tired : âge des durites et des fils (0 neuf, 1 épave).
- 140 `func hit(car: GameCar, kind: String, strength: float) -> void`
- 157 `func step(car: GameCar, delta: float) -> void`
- 180 `func _live(car: GameCar, dt: float) -> void` : Le moteur tourne : il s'use un peu, beaucoup s'il souffre, et ce qui souffre trop finit par brûler.
- 209 `func _push_built(car: GameCar, push: float, heat: float, dt: float) -> bool` : Moteur construit : le cliquetis vient de ses vrais réglages, et ce qui dépasse la limite d'une pièce finit par la casser. Vrai s'il vient de casser.
- 234 `func _push_box(car: GameCar, dt: float) -> void` : La boîte de vitesses, quand le moteur est trop fort pour elle.
- 246 `func _smoulder(car: GameCar, dt: float, engine: float, load: float, boost: float, heat: float) -> void`
- 274 `func _tell(car: GameCar, engine: float, heat: float) -> void`
- 295 `func _warn(id: String, text: String) -> void` : Une alerte ne se répète pas tant que le danger n'est pas passé.
- 303 `func stumble() -> float` : Trous à l'accélération d'un moteur mal réglé : 1 il tire, presque 0 il a un raté.
- 311 `func rest() -> void` : Pièces changées ou voiture réparée : on repart de zéro.
- 320 `func danger() -> bool`

## scripts/car/game_car.gd (1389 lignes)
Voiture du jeu : modèle 3D (CarModel), physique (module GEVP) réglée selon l'état des pièces, dégâts aux chocs, surchauffe, phares, fumées et sons.
- 105 `func configure(id: String, car_slots: Dictionary, appearance: Dictionary, dents := []) -> void` : A appeler avant add_child. "appearance" : paint, rim, seat, tint, rust, dirt, alignment…
- 113 `func _ready() -> void`
- 150 `func set_solid(on: bool) -> void` : Une voiture d'ami traverse le décor sans buter (c'est chez lui que ça se décide) ; elle devient un fantôme le temps de se séparer de celle sur laquelle elle vient d'apparaître.
- 156 `func set_ghost(on: bool) -> void` : Fantôme : elle roule encore, mais plus aucune voiture ne la touche (elle a fini, les autres courent toujours).
- 164 `func take_over() -> void` : Un autre ordinateur la conduisait ; à partir de maintenant, c'est celui-ci.
- 184 `func lighten() -> void` : Voiture d'un ami ou d'un adversaire : complète de près, allégée plus tôt en s'éloignant.
- 188 `func _build_wheels() -> void`
- 217 `func _build_collision() -> void` : Deux boîtes : la caisse, puis l'habitacle (pour les tonneaux).
- 231 `func _smoke(color: Color, scale_end: float) -> CPUParticles3D`
- 266 `func _build_effects() -> void`
- 303 `func _spark_shower() -> CPUParticles3D` : Gerbe d'étincelles quand la tôle racle un mur.
- 340 `func cond(slot: String) -> float`
- 345 `func has_part(slot: String) -> bool`
- 349 `func is_sport(slot: String) -> bool`
- 355 `func _curve(boosted: bool) -> Curve` : Courbe de couple tirée de la fiche : couple maxi à son régime, puis puissance maxi à la sienne.
- 375 `func engine_factor() -> float` : Puissance relative du moteur en fonction des pièces (1.0 = comme neuve).
- 400 `func grip_value() -> float` : Adhérence sur route sèche, en g : pneu lisse, pneu de série des années 90, pneu sport.
- 405 `func _tune() -> void`
- 481 `func lose_gears() -> void` : La boîte vient de casser en roulant : les grands rapports ont disparu.
- 490 `func _tune_built() -> void` : Le moteur construit à l'établi remplace la fiche de la voiture : sa courbe, son régime, son poids, son inertie.
- 503 `func _boost(delta: float) -> float` : Le turbo met un moment à se lancer : d'ici là, le moteur n'a que sa force sans lui.
- 511 `func calculate_brake_force() -> void`
- 519 `func process_motor(delta: float) -> void` : Moteur : couple selon le régime et l'accélérateur, frein moteur pied levé.
- 535 `func _ease_off() -> float` : Un bon conducteur dose l'accélérateur quand les roues patinent, et lève le pied si l'arrière décroche. Le frein à main coupe cette aide : c'est le geste qui lance un drift.
- 550 `func _slip_clutch() -> void` : Démarrage : l'embrayage patine jusqu'à ce que les roues suivent le moteur, comme un vrai conducteur.
- 562 `func process_transmission() -> void` : Passage des vitesses : tôt quand on roule tranquillement, à la zone rouge pied au plancher.
- 592 `func _after_tune() -> void`
- 612 `func _deflate() -> void` : Pneu crevé : la roue descend, le flanc s'étale sur la route.
- 626 `func burst(i: int) -> bool` : Pneu éclaté dans un choc (jusqu'à ce qu'on change la roue) : 0 et 1 devant, 2 et 3 derrière, la gauche d'abord.
- 630 `func fix_tires() -> void`
- 637 `func _bend_wheels() -> void` : Roues de travers ou reculées après un gros choc.
- 649 `func retune() -> void` : Recalcule la physique après un changement de pièce ou un choc.
- 664 `func _reset_memory() -> void`
- 678 `func teleport(t: Transform3D) -> void`
- 696 `func refresh_look() -> void`
- 703 `func refresh_parts() -> void`
- 710 `func _update_lights() -> void`
- 717 `func _braking() -> bool`
- 721 `func toggle_lights() -> void`
- 725 `func set_lights(on: bool) -> void`
- 735 `func start_engine() -> String` : Renvoie un message d'erreur, ou "" si le moteur démarre.
- 770 `func blink(side: int) -> void` : Clignotant : -1 à gauche, 1 à droite, 2 feux de détresse ; le même geste l'éteint.
- 775 `func blink_state(value: int) -> void`
- 781 `func _cancel_blinker() -> void` : Le clignotant s'arrête tout seul une fois le virage terminé, comme en vrai.
- 791 `func starting() -> bool`
- 795 `func steaming() -> bool`
- 800 `func scraping() -> bool` : Tôle qui frotte contre un mur ou une autre voiture.
- 804 `func _read_input(delta: float) -> void`
- 835 `func park() -> void`
- 843 `func _physics_process(delta: float) -> void`
- 878 `func _mimic(delta: float) -> void` : Voiture d'un ami : volant, régime, roues, feux et bruits d'après ses dernières nouvelles.
- 918 `func show_hit(at: Vector3, push: Vector3, strength: float, lost: Array) -> void` : Choc annoncé par un ami : on le voit et on l'entend ; la tôle froissée suit dans son message.
- 931 `func _update_battery(delta: float) -> void` : Sans alternateur en état, la batterie se vide en roulant et le moteur finit par caler.
- 942 `func _update_fuel(delta: float) -> void` : Consommation réaliste : ralenti, puis selon la puissance demandée (rendement moyen d'un essence).
- 951 `func _process(delta: float) -> void`
- 1008 `func _rattle_pistons() -> void` : Le cliquetis : des billes d'acier dans une boîte, d'autant plus fort que le moteur est mal réglé.
- 1023 `func _update_temperature(delta: float) -> void`
- 1049 `func _integrate_forces(state: PhysicsDirectBodyState3D) -> void`
- 1088 `func _detect_impacts(delta: float) -> void`
- 1135 `func rub(at: Vector3, radius: float, toward: Vector3, much: float, way: Vector3) -> void` : La voiture frotte contre un mur ou glisse sur le toit : la peinture s'en va et les panneaux touchés s'abîment un peu.
- 1147 `func rolled_over() -> bool` : Sur le toit ou couchée sur le flanc : c'est la carrosserie qui porte.
- 1152 `func _side_of(push: Vector3) -> String` : Côté touché, d'après le sens de la poussée.
- 1159 `func apply_damage(kind: String, strength: float) -> void` : Choc « type » sur une face (essais et événements).
- 1169 `func _panel_box(slot: String) -> AABB`
- 1176 `static func _distance_to_box(p: Vector3, box: AABB) -> float`
- 1182 `func hit_at(at: Vector3, push: Vector3, strength: float, wide := 0.0) -> void` : Choc à un endroit précis : la tôle se plie, les pièces proches souffrent, certaines s'arrachent. wide : demi-largeur de l'obstacle (0 : un poteau, 0,7 : un mur).
- 1263 `func _fold_panels(kind: String, strength: float) -> void` : Capot (ou malle) qui se plie en V dans un gros choc.
- 1273 `func _spill(slot: String, push: Vector3, strength: float) -> void` : Optique qui éclate : verre du phare, plastique orange ou rouge.
- 1283 `func _break_glass(at: Vector3, kind: String, strength: float) -> void` : Le pare-brise s'étoile, les vitres trempées tombent en miettes.
- 1310 `func _shatter(id: int) -> void`
- 1325 `func _hurt_wheels(at: Vector3, strength: float) -> void` : Un choc sur une roue la met de travers.
- 1350 `func _tear_off(slot: String, push: Vector3) -> void` : Une pièce s'arrache et finit sur la route ; on peut la ramasser.
- 1379 `func clear_impacts() -> void` : Remet la carrosserie d'aplomb (débosselage).

## scripts/car/game_wheel.gd (142 lignes)
Pneu réaliste : adhérence maximale vers 7 à 8° de dérive, décrochage progressif au-delà, partage entre virage et freinage (ellipse d'adhérence), perte d'adhérence quand la charge monte.
- 21 `func surface_grip() -> float`
- 29 `func rest(turning: float, slipping: float, delta: float) -> void` : Roue d'une voiture d'ami : elle épouse le sol d'ici et tourne comme chez lui, sans calculer de force.
- 46 `func process_torque(drive: float, drive_inertia: float, brake_torque: float, _allow_abs: bool, delta: float) -> float` : Freinage : un conducteur attentif relâche un peu quand la roue va se bloquer.
- 57 `func process_forces(opposite_compression: float, braking: bool, delta: float) -> float`
- 94 `func process_tires(_braking: bool, delta: float) -> void` : La force est cherchée en tenant compte de son propre effet sur la rotation de la roue : le calcul reste stable à toutes les vitesses, sans tremblement.
- 140 `func get_friction(normal_force: float, surface: String) -> float`

## scripts/car/gearbox.gd (83 lignes)
Embrayage et boîte de vitesses : ce qu'ils encaissent, ce qui les use, ce qui casse. Chaque voiture garde la sienne dans look["box"] : {"lvl": 0 à 2, "cond": 1 neuve, 0 cassée}. Vide : celle d'origine, en bon état. Montages : nom, couple tenu par rapport au moteur d'origine, temps de passage, prix fixe, prix par Nm du moteur d'origine.
- 14 `static func level(look: Dictionary) -> int`
- 19 `static func cond(look: Dictionary) -> float`
- 25 `static func holds(info: Dictionary, lvl: int) -> float` : Couple qu'elle tient sans s'abîmer, en Nm.
- 29 `static func price(info: Dictionary, lvl: int) -> int`
- 34 `static func given(car: GameCar) -> float` : Couple du moteur monté, au plus fort.
- 38 `static func shift_time(look: Dictionary) -> float`
- 42 `static func fit(look: Dictionary, lvl: int) -> void`
- 47 `static func strain(car: GameCar, dt: float) -> String` : Use la boîte tant que le couple dépasse ce qu'elle tient ; les petits rapports la font souffrir davantage. Rend l'étape franchie, ou rien.
- 74 `static func opinion(car: GameCar) -> String` : L'avis de Marcel sur l'accord entre la boîte et le moteur.

## scripts/car/livery.gd (324 lignes)
Autocollants d'une voiture, dessinés sur une grande image plaquée sur la carrosserie : flanc gauche, flanc droit et dessus (capot, toit, coffre). Tout est tracé par le jeu. Hauteurs couvertes sur les flancs (en mètres), et bandes de l'image : [haut, hauteur], en part de l'image.
- 65 `func setup(info: Dictionary, pixels: int) -> void`
- 83 `func show_stickers(list: Array) -> void`
- 91 `func bake() -> void` : Une fois dessinée, l'image est gardée telle quelle : plus rien à recalculer pendant la conduite.
- 95 `func _finish() -> void`
- 104 `func place(s: Dictionary, part: String) -> Transform2D` : Position d'un autocollant dans une des bandes : x vers l'arrière, y vers le haut (ou vers la droite sur le dessus).
- 120 `static func find(list: Array, side: String, x: float, y: float) -> int` : L'autocollant sous un point de la carrosserie (le dernier posé d'abord), ou -1.
- 135 `static func make(kind: String) -> Dictionary`
- 160 `static func preset(name_: String, number := 0) -> Array` : Décorations toutes faites (rivaux, habitués du rassemblement).
- 186 `static func font(id: String) -> Font`
- 192 `static func _run(text: String, id: String, height: float) -> float`
- 197 `static func width_of(s: Dictionary) -> float` : Largeur d'un motif, pour une hauteur de 1.
- 214 `static func _text(on: CanvasItem, base: Transform2D, text: String, id: String, height: float, at: Vector2, color: Color) -> void`
- 223 `static func _flame_shapes() -> Array` : Langues de feu : [départ en hauteur, longueur, dérive, largeur].
- 241 `static func _polygon(on: CanvasItem, points: Array, color: Color) -> void`
- 246 `static func paint(on: CanvasItem, base: Transform2D, s: Dictionary) -> void` : Trace un autocollant : les motifs sont décrits pour une hauteur de 1, centrés sur zéro.

## scripts/car/loose_parts.gd (139 lignes)
Pneus, freins et amortisseurs posés seuls, hors de la voiture : les modèles 3D n'ont pas de pièce toute prête pour eux.
- 10 `static func build(holder: Node3D, part: Dictionary, id: String, donor: Dictionary) -> void`
- 23 `static func _pick(key: String, source: Mesh, names: Array) -> ArrayMesh` : Garde seulement certaines matières d'un maillage.
- 35 `static func _metal(key: String, color: Color, metallic: float, rough: float, rusty: float) -> ShaderMaterial`
- 46 `static func _add(holder: Node3D, mesh: Mesh, mat: Material, at: Transform3D, worn: float, shift := 0.0) -> MeshInstance3D`
- 60 `static func _tires(holder: Node3D, id: String, tire: MeshInstance3D, cond: float, sport: bool) -> void` : Quatre pneus empilés à plat, plus ou moins lisses.
- 80 `static func _brakes(holder: Node3D, id: String, tire: MeshInstance3D, caliper: MeshInstance3D, cond: float, sport: bool) -> void` : Deux disques avec leur étrier, posés à plat.
- 93 `static func _struts(holder: Node3D, cond: float, sport: bool) -> void` : Deux combinés couchés : ressort, corps, tige et coupelle.
- 114 `static func _coil() -> ArrayMesh` : Ressort hélicoïdal : fil rond enroulé, spires serrées aux deux bouts.

## scripts/car/parked_car.gd (46 lignes)
Voiture garée : celle d'un organisateur, d'un habitant, ou une occasion à vendre.
- 10 `func setup(id: String, slots: Dictionary, look: Dictionary, dents := [], steer := 0.0) -> void`
- 31 `func dress(slots: Dictionary, look: Dictionary) -> void` : Change ses pièces et son apparence sans la refabriquer (essais de peinture à la concession).
- 39 `func _hull(size: Vector3, at: Vector3) -> void`

## scripts/car/puffs.gd (11 lignes)
Endort une fumée (ou des étincelles) qui n'a encore jamais servi. Sans cette précaution, le moteur dessine toutes ses bouffées avec ce qui traîne dans la mémoire de la carte graphique : taches de couleur, et même la moitié de l'image en noir. À appeler après chaque changement de « amount » ; elle se réveille toute seule dès qu'elle émet.
- 8 `static func asleep(p: CPUParticles3D) -> void` : Endort une fumée (ou des étincelles) qui n'a encore jamais servi. Sans cette précaution, le moteur dessine toutes ses bouffées avec ce qui traîne dans la mémoire de la carte graphique : taches de couleur, et même la moitié de l'image en noir. À appeler après chaque changement de « amount » ; elle se réveille toute seule dès qu'elle émet.

## scripts/car/tire_smoke.gd (85 lignes)
Fumée d'un pneu qui glisse : bouffées denses au ras du sol, emportées par l'élan de la voiture, qui gonflent, se mêlent en nuage et se dissipent. Même fumée simulée que le feu, en blanc, éclairée par le soleil. Bouffées selon la qualité de l'image, de « Ultra » à « Mobile ».
- 15 `func _init() -> void`
- 62 `func set_quality(quality: int) -> void`
- 69 `func smoke(slide: float, motion: Vector3, delta: float, up := Vector3.UP, ground := Vector3.INF) -> void` : slide : force du glissement (0 à 1) ; motion : vitesse du pneu dans le monde, qui entraîne la fumée ; up et ground : perpendiculaire à la route et point touché par le pneu, pour que la nappe s'y couche sans bord net.

## scripts/cine/cinema.gd (103 lignes)
Projette le film d'ouverture dans le jeu : prépare le plateau, lance la musique, laisse passer le film, puis rend la main.
- 19 `func _init(main: Node) -> void`
- 25 `func _ready() -> void`
- 63 `func _process(delta: float) -> void`
- 72 `func _input(event: InputEvent) -> void`
- 84 `func stop() -> void` : Fin ou passage du film : on remet le monde comme il était.

## scripts/cine/film.gd (497 lignes)
Rejoue des cascades enregistrées (CineTake) devant des caméras de cinéma : rails, travellings, vues embarquées, ralentis. Les voitures sont celles du jeu : mêmes modèles, mêmes dégâts, mêmes sons, même fumée. Le film avance en vraies secondes.  Un plan : {"act", "at" (instant de la cascade), "for" (secondes à l'écran), "speed" (1 normal, 0,2 ralenti, ou [début, fin]), "cam" (nom d'un mouvement ci-dessous) et ses réglages : "pos", "look", "fov", "on" (voiture visée), "shake"…} Une valeur donnée deux fois, [a, b], passe de l'une à l'autre pendant le plan.
- 45 `func setup(owner_world: World) -> void`
- 59 `func _projector(color: Color, reach: float) -> OmniLight3D`
- 77 `func load_cast() -> void` : Charge les cascades et construit les voitures, une par image pour que l'écran d'attente vive encore.
- 98 `func _build(c: Dictionary) -> GameCar`
- 116 `func _outfit(person: Dictionary, _place: int) -> Dictionary` : Tenue d'un conducteur, selon sa place dans la prise (0 : le héros). À changer par chaque film.
- 120 `func _seat(car: GameCar, person: Dictionary) -> Humanoid`
- 129 `func _show_car(car: GameCar, on: bool) -> void`
- 135 `func _smooth(take: CineTake) -> Array` : Trajectoires adoucies sur une demi-seconde : les caméras suivent sans trembler ni prendre de retard.
- 167 `static func _at(r: PackedFloat32Array, i: int) -> Vector3`
- 172 `static func _forward(r: PackedFloat32Array, i: int) -> Vector3`
- 179 `func length() -> float`
- 186 `func start_time(shot: int) -> float`
- 193 `func play(from := 0) -> void`
- 204 `func stop() -> void`
- 214 `func _begin(n: int) -> void`
- 235 `func _enter(name_: String) -> void` : Lumière, temps, voitures et décor d'un acte.
- 255 `func _dress(_name: String, _on: bool) -> void` : À compléter par chaque film : figurants, portiques, accessoires d'un acte.
- 260 `func _changed(_shot: Dictionary) -> void` : À compléter par chaque film : ce qui se passe au début d'un plan.
- 264 `static func between(v: Variant, k: float) -> Variant`
- 268 `func _process(delta: float) -> void`
- 312 `func _slow_sounds(rate: float) -> void` : Au ralenti, les bruits descendent dans les graves.
- 328 `func _exit_tree() -> void`
- 339 `func _pose_all(_delta: float) -> void`
- 353 `func _happen(car: GameCar, e: Array) -> void` : Rejoue un choc ou un frottement noté pendant la cascade.
- 367 `func _pose(car: GameCar, r: PackedFloat32Array, at: float) -> void`
- 410 `func car_of(k: int) -> GameCar`
- 414 `func driver_of(k: int) -> Humanoid`
- 421 `func _frame_of(k: int, at := -1.0) -> Transform3D` : Repère adouci d'une voiture : avance avec elle, sans ses secousses.
- 432 `func _film(u: float, real: float) -> void`
- 484 `func _projectors(s: Dictionary, on: int) -> void` : "rim" et "fill" d'un acte ou d'un plan : [place autour de la voiture, force].
- 495 `func _extra(_shot: Dictionary, _u: float, _real: float) -> void` : À compléter par chaque film : titres, fondus, personnages.

## scripts/cine/opening.gd (255 lignes)
Le film d'ouverture : une épave dans la brume, la course, le drift, la survie, l'accident… et le titre. Le montage tombe sur la musique : 126 temps par minute, une mesure dure 1,905 s.
- 22 `func _init() -> void`
- 82 `func prepare(_main: Node) -> void`
- 113 `func _veil(color: Color) -> ColorRect`
- 123 `func _outfit(person: Dictionary, place: int) -> Dictionary` : Tout le monde court en combinaison et casqué ; le héros garde la visière relevée pour qu'on voie ses yeux.
- 132 `func _people() -> void` : Les curieux au bord de la piste, et le pilote debout devant sa voiture en feu.
- 154 `func _dress(name_: String, on: bool) -> void`
- 171 `func _changed(s: Dictionary) -> void`
- 196 `func _light_fire() -> void` : Le feu vient de l'équipe « voitures qui brûlent » ; sans elle, une simple lueur.
- 207 `func _extra(s: Dictionary, u: float, _real: float) -> void`
- 252 `func _breathe(s: Dictionary) -> void`

## scripts/cine/stunt_car.gd (33 lignes)
Voiture de cascade : une voiture normale qui note tout ce qui l'abîme, pour qu'on puisse la rejouer à l'identique.
- 9 `func hit_at(at: Vector3, push: Vector3, strength: float, wide := 0.0) -> void`
- 16 `func rub(at: Vector3, radius: float, toward: Vector3, much: float, way: Vector3) -> void`
- 21 `func blow_tire(i: int) -> void`
- 26 `static func pop_tire(car: GameCar, i: int) -> void`

## scripts/cine/take.gd (51 lignes)
Une cascade enregistrée : la course de plusieurs voitures, calculée une fois avec la vraie physique, puis rejouée à l'identique. Une ligne par voiture et par pas de temps (voir ROW), et la liste des événements (chocs, frottements, pneus éclatés).
- 20 `func length() -> float`
- 24 `static func write(car: GameCar, into: PackedFloat32Array) -> void`
- 47 `static func wound(car: GameCar, list: Array) -> void` : Cicatrices d'avant la scène : [où, sens, force, largeur, tirage].

## scripts/cine/title.gd (119 lignes)
Le titre du jeu, en lettres de tôle rouillée, avec une trace de pneu dessous et des braises qui montent.
- 17 `func _init() -> void`
- 22 `func _ready() -> void`
- 37 `static func _iron() -> ShaderMaterial`
- 45 `static func plate(wide: float) -> Label` : Le même titre, immobile, pour l'accueil et l'écran d'attente.
- 58 `func _tall() -> float` : Hauteur des lettres : le titre prend les trois quarts de la largeur, sur un écran large comme sur un téléphone ou un iPad.
- 63 `func play_at(t: float) -> void` : Secondes depuis l'arrivée du titre.
- 72 `func _draw_letters() -> void`
- 85 `func _draw() -> void`

## scripts/dealer/configurator.gd (305 lignes)
Configurateur de la concession : on tourne autour de la voiture exposée, chaque choix se voit aussitôt, le prix suit.
- 22 `func _init(place: Node, id: String, rig: CameraRig, wanted := {}) -> void`
- 74 `func _ready() -> void`
- 88 `func _edges() -> void`
- 96 `func _process(delta: float) -> void`
- 101 `func _gui_input(event: InputEvent) -> void`
- 108 `func _unhandled_input(event: InputEvent) -> void`
- 118 `func close() -> void`
- 131 `func _dress(e: Dictionary) -> void`
- 137 `func _show() -> void` : Voiture et prix à jour.
- 143 `func _go(name_: String) -> void`
- 161 `func _choose(key: String, value: Variant) -> void`
- 168 `func _fill() -> void`
- 214 `func _toggle(p: String) -> void`
- 223 `func _head(text: String, note := "") -> void`
- 227 `func _option(key: String, value: Variant, text: String, cost: int) -> void`
- 235 `func _swatches(key: String, choices: Dictionary) -> void`
- 255 `func _try_out() -> void`
- 264 `func _checkout() -> void`
- 274 `static func _bill(m: Modal, place: Node, o: Dictionary, trade: int) -> void`
- 300 `static func _pay(m: Modal, place: Node, o: Dictionary, trade: int, drive: bool) -> void`

## scripts/dealer/dealership.gd (187 lignes)
La concession de Grandval : voitures exposées, Solène, commande, essai, reprise et livraison. Le bâtiment est dans world/city_showroom.gd. Voitures exposées : place et cap.
- 32 `func setup(owner_: Node, showroom: Showroom) -> void`
- 44 `func _process(delta: float) -> void`
- 66 `func _stock() -> void` : Une chose à la fois, préparée en arrière-plan : la voiture qui arrive ne doit pas saccader.
- 87 `func _put(id: String) -> void`
- 104 `func offer(at: Vector3) -> Array` : Ce qu'on peut faire ici, à pied : [texte, action] ou [].
- 115 `func _talk() -> void`
- 124 `func configure(id: String, order := {}) -> void`
- 133 `func try_out(o: Dictionary) -> void` : L'essai se fait avec la voiture de démonstration : aux couleurs du catalogue, avec les options choisies.
- 140 `func _back(bill: int, o: Dictionary) -> void`
- 152 `func trades() -> Array` : Voitures que la concession peut reprendre : [libellé, indice] ; -1 : celle avec laquelle on est venu.
- 163 `func buy(o: Dictionary, trade: int, drive: bool) -> String` : trade : indice de la voiture reprise, ou -2. drive : repartir avec ; sinon elle attend au garage. Renvoie un refus, ou "".

## scripts/dealer/finds.gd (322 lignes)
Les voitures oubliées dans les lieux abandonnés : une rumeur, une ruine sous les ronces, une carte grise dans la boîte à gants, un propriétaire à appeler ; puis on la remet en route sur place avec ses propres pièces, ou on fait venir la dépanneuse. L'avancement est dans State.finds : lieux connus (« lieux ») et, par voiture, son étape (« 0 » à « 5 »). Lieux : nom, centre, qui en parle, la rumeur.
- 46 `func setup(owner_: Node) -> void`
- 50 `static func step_of(i: int) -> int`
- 54 `static func known() -> Array`
- 60 `func _process(delta: float) -> void`
- 88 `func _rumour() -> void` : Une rumeur par jour à partir du deuxième, tant qu'il reste des lieux inconnus.
- 100 `static func entry(i: int) -> Dictionary` : L'épave telle qu'on la trouve ; toujours la même pour une partie donnée.
- 117 `func _put(i: int) -> void`
- 132 `func _brambles(car: ParkedCar, half: float) -> Node3D` : Un fouillis de ronces et de branches posé sur la voiture.
- 152 `func _remove(i: int) -> void`
- 158 `func offer(at: Vector3) -> Array`
- 176 `func markers() -> Array`
- 186 `func _work(i: int, kind: String, seconds: float, sound: String, done: Callable) -> void`
- 197 `func _cleared(i: int) -> void`
- 207 `func _examined(i: int) -> void`
- 215 `static func missing(i: int) -> Array`
- 220 `static func _best(slot: String) -> int` : La meilleure pièce du coffre pour cet emplacement, ou -1.
- 229 `func open(i: int, said := "") -> void`
- 251 `func _call(m: Modal, i: int) -> void`
- 264 `func _soften(m: Modal, i: int) -> void`
- 272 `func _pay(m: Modal, i: int, price: int) -> void`
- 283 `func _repair(m: Modal, i: int) -> void`
- 291 `func _started(i: int) -> void` : Mes pièces dans l'épave, un fond de jerrican, et elle repart.
- 311 `func _tow(m: Modal, i: int) -> void`

## scripts/dealer/order.gd (79 lignes)
Commande d'une voiture neuve : options, prix, fiche de la voiture livrée, et reprise d'une ancienne. Équipements posés à l'usine : [nom, prix, pièce].
- 20 `static func models() -> Array`
- 25 `static func plain(id: String) -> Dictionary` : La voiture telle qu'elle est au catalogue.
- 30 `static func packs(id: String) -> Array`
- 35 `static func lines(o: Dictionary) -> Array` : Lignes du bon de commande : [texte, prix].
- 57 `static func price(o: Dictionary) -> int`
- 65 `static func entry(o: Dictionary) -> Dictionary` : La voiture livrée, sous la forme que garde le garage.
- 77 `static func trade_value(old: Dictionary) -> int`

## scripts/dealer/private.gd (200 lignes)
Voitures vendues entre particuliers : annonces, vices cachés, vérifications, négociation, et vendre la sienne. Tout est gardé dans State.phone (« autos » : annonces, « autos_vente » : les miennes). Où la voiture attend : [x, z, cap, vendeur (0 homme, 1 femme), prénom, adresse].
- 37 `static func _list(key: String) -> Array`
- 45 `static func ads() -> Array` : Annonces en cours ; les places vides se remplissent, une fois par jour.
- 59 `static func make(spot: int, taken := []) -> Dictionary`
- 85 `static func _hurt(ad: Dictionary, fault: String) -> void` : Le vice est réel : la voiture roule, freine ou chauffe en conséquence.
- 116 `static func look(ad: Dictionary, check: String) -> Array` : Une vérification faite : les vices trouvés, sous forme de phrases.
- 128 `static func clue(ad: Dictionary, fault: String) -> String`
- 134 `static func fair(ad: Dictionary) -> int` : Ce qu'on peut raisonnablement faire baisser, à cause des vices trouvés.
- 142 `static func haggle(ad: Dictionary, offer: int) -> Array` : Une offre. Renvoie [acceptée, prix demandé ensuite].
- 154 `static func bought(ad: Dictionary) -> Dictionary` : La voiture achetée, avec son vrai kilométrage si on l'a découvert ; sinon, mauvaise surprise au premier contrôle.
- 167 `static func sales() -> Array`
- 171 `static func ask(entry: Dictionary, level: int) -> int`
- 175 `static func sell(index: int, level: int) -> void`
- 182 `static func take_back(sale: Dictionary) -> void`
- 188 `static func settle() -> Array` : Ventes arrivées à terme.

## scripts/dealer/sellers.gd (258 lignes)
Les vendeurs des annonces de voitures : ils attendent à côté de leur auto. On vérifie, on essaie, on discute, on achète.
- 14 `func setup(owner_: Node) -> void`
- 18 `static func place(spot: int) -> Vector3`
- 22 `func _process(delta: float) -> void`
- 40 `func _refresh() -> void` : Pose les voitures proches, retire celles qui sont vendues, parties ou lointaines.
- 56 `func _put(ad: Dictionary) -> Array`
- 81 `func _spot_of(spot: int) -> Transform3D`
- 86 `func offer(at: Vector3) -> Array`
- 97 `func markers() -> Array`
- 105 `func open(ad: Dictionary, said := "", mood := "content") -> void`
- 130 `static func _quoted(e: Dictionary) -> float` : La cote d'une voiture comme celle-là, si tout ce qui est annoncé était vrai.
- 139 `func _check(m: Modal, ad: Dictionary, what: String) -> void`
- 160 `func _found(ad: Dictionary, what: String, car: ParkedCar) -> void`
- 174 `func _try_out(m: Modal, ad: Dictionary) -> void`
- 187 `func _back(bill: int, ad: Dictionary) -> void`
- 211 `func _haggle_page(m: Modal, ad: Dictionary) -> void`
- 228 `func _propose(m: Modal, ad: Dictionary, sum: int) -> void`
- 242 `func _buy(m: Modal, ad: Dictionary) -> void`

## scripts/dealer/trial.gd (105 lignes)
Essai d'une voiture qui n'est pas à soi (concession, particulier). La mienne attend au garage de la sauvegarde : si le jeu se ferme en plein essai, State.give_back la rend au chargement suivant.
- 19 `func setup(owner_: Node) -> void`
- 23 `func active() -> bool`
- 28 `func begin(entry: Dictionary, title: String, where: Transform3D, feet: Transform3D, report: Callable) -> void` : entry : la voiture prêtée ; where : où elle attend ; feet : où l'on se retrouve à pied au retour.
- 55 `func _process(delta: float) -> void`
- 68 `func offer() -> Array` : Ce que propose la touche d'action pendant l'essai.
- 74 `func finish() -> void`
- 102 `static func damage(before: float, entry: Dictionary) -> int` : Dégâts à payer, à la dizaine : les petites rayures sont offertes.

## scripts/jobs/chore_job.gd (290 lignes)
Entretien du village : arroser les jardinières, coller les affiches de la fête, ramasser les déchets, laver les vitrines. Coins du village où le vent pousse les papiers.
- 16 `static func lesson(id: String) -> Array`
- 32 `static func hurdle(j: Jobs) -> String`
- 36 `func begin() -> void`
- 47 `func _hold_tool(what: String, weight: float) -> void`
- 53 `func _flowers() -> void`
- 75 `func _drops() -> CPUParticles3D`
- 97 `func _posters() -> void`
- 116 `func _litter() -> void`
- 137 `func _windows() -> void`
- 176 `static func _smears() -> ImageTexture` : Traces de doigts, poussière et coulures : du bruit, plus dense en bas.
- 194 `func label_of(i: int) -> String`
- 198 `func _trash(i: int) -> String`
- 205 `func working(i: int, _delta: float) -> void`
- 217 `func tick(delta: float) -> void`
- 223 `func completed(i: int) -> void`
- 241 `func refilled() -> void`
- 257 `func tasks() -> Array`
- 269 `func verdict(q: float) -> String`
- 278 `func doing() -> String`
- 282 `func tidy() -> void`

## scripts/jobs/delivery_job.gd (447 lignes)
Livraisons à pied dans le village : le pain et les journaux de Paulette (« bread »), les colis de Josiane (« parcels »). Trouver la bonne porte, sonner, donner ce qui a été commandé, sans courir comme un fou : tout tient dans les bras.
- 29 `static func lesson(id: String) -> Array`
- 37 `static func hurdle(_j: Jobs) -> String`
- 41 `func begin() -> void`
- 72 `func _angle(p: Vector3) -> float`
- 79 `func _number_doors() -> void` : Pose la plaque bleue à côté de chaque porte (voir Village : chaque habitant garde sa maison).
- 96 `func _address(door: Dictionary) -> String`
- 100 `func _stop_at(door: Dictionary) -> Dictionary`
- 109 `func _load_arms() -> void`
- 147 `func tick(delta: float) -> void`
- 163 `func _shake(delta: float) -> void` : Courir et tourner sec secoue tout ; marcher droit calme le jeu.
- 180 `func _left() -> int`
- 187 `func _drop_one() -> void`
- 200 `func _pick_up(i: int) -> void`
- 212 `func offer(at: Vector3) -> Array`
- 234 `func _ring(d: Dictionary) -> void`
- 252 `func _answer() -> void`
- 277 `func _give() -> void` : La fenêtre où l'on choisit ce qu'on donne.
- 309 `func _button(m: Modal, text: String) -> Button`
- 316 `func _list(pile: Dictionary) -> String`
- 324 `func _given(pile: Dictionary) -> void`
- 372 `func _shut() -> void`
- 381 `func tasks() -> Array`
- 389 `func note() -> String`
- 393 `func gauge() -> Array`
- 397 `func goals() -> Array`
- 407 `func _served() -> int`
- 411 `func _pay_each() -> float`
- 415 `func due() -> int`
- 419 `func doing() -> String`
- 423 `func _finish() -> void`

## scripts/jobs/door_scene.gd (35 lignes)
Une porte qui s'ouvre : le couloir sombre, le battant, et l'habitant sur le seuil. door : une porte de Village.doors (place du seuil et orientation) ; mood : l'humeur de l'habitant.
- 10 `func open(job: Job, door: Dictionary, look: Dictionary, mood := "content") -> void` : door : une porte de Village.doors (place du seuil et orientation) ; mood : l'humeur de l'habitant.
- 29 `func shut() -> void`

## scripts/jobs/drop_job.gd (207 lignes)
Livraisons en voiture : les pizzas de Lucien, qui refroidissent, et les colis urgents, qui n'aiment pas les chocs. Colis express : [nom, place, phrase]
- 27 `static func lesson(id: String) -> Array`
- 37 `static func hurdle(j: Jobs) -> String`
- 41 `func begin() -> void`
- 61 `func _pizza_doors() -> void` : Deux portes du village et deux voisins de l'impasse des Tilleuls.
- 70 `func tick(delta: float) -> void`
- 91 `func _next_stop(at: Vector3) -> Variant` : L'adresse toute proche où il reste à livrer, ou null.
- 98 `func offer(at: Vector3) -> Array`
- 107 `func _load_up() -> void`
- 117 `func bumped() -> void`
- 121 `func _deliver(s: Dictionary) -> void`
- 152 `func tasks() -> Array`
- 159 `func gauge() -> Array`
- 167 `func goals() -> Array`
- 177 `func _each() -> float`
- 181 `func _count() -> int`
- 185 `func due() -> int`
- 189 `func doing() -> String`
- 193 `func _finish() -> void`

## scripts/jobs/fix_job.gd (244 lignes)
Dépannage au bord de la route : trouver l'automobiliste en panne, écouter ce qu'il raconte, sortir le bon matériel. panne : [objet, ce qu'il faut faire, durée, geste, ce que dit le conducteur]
- 28 `static func lesson(_id: String) -> Array`
- 35 `static func hurdle(j: Jobs) -> String`
- 39 `func begin() -> void`
- 52 `func _roadside(from: Vector3, near: float, far: float) -> Transform3D` : Une place sur le bas-côté, à la bonne distance d'ici et sur une route droite et plate.
- 71 `func _call() -> void`
- 93 `func _work_place() -> Vector3`
- 103 `func offer(at: Vector3) -> Array`
- 120 `func _boot() -> Vector3`
- 124 `func _listen_to() -> void`
- 131 `func _open_boot() -> void`
- 143 `func _wrong() -> void`
- 151 `func _begin_work() -> void`
- 160 `func tick(delta: float) -> void`
- 183 `func _repaired() -> void`
- 202 `func _go_on() -> void`
- 212 `func tasks() -> Array`
- 218 `func gauge() -> Array`
- 222 `func goals() -> Array`
- 227 `func due() -> int`
- 231 `func doing() -> String`
- 235 `func tidy() -> void`
- 240 `func _finish() -> void`

## scripts/jobs/garage_job.gd (122 lignes)
Coup de main chez Marcel : la voiture d'un client est sur le pont. Roue, plaquettes, vidange ou batterie, avec les vrais gestes et dans le bon ordre. Payé selon la qualité.
- 29 `static func lesson(_id: String) -> Array`
- 37 `static func hurdle(j: Jobs) -> String`
- 41 `func begin() -> void`
- 53 `func _build_arms() -> void` : Quatre bras jaunes entre les colonnes et les bas de caisse.
- 72 `func raise(height: float) -> void`
- 78 `func due() -> int`
- 82 `func doing() -> String`
- 87 `func task_done(task: String) -> void` : Un des travaux est fini : il compte même si l'on s'arrête ensuite.
- 91 `func quality() -> float`
- 100 `func done() -> void`

## scripts/jobs/garage_screen.gd (1016 lignes)
L'écran du garage : une suite d'étapes, chacune avec son geste (clé, pont, piston, bac, bidon, brosse).
- 38 `func open() -> void`
- 51 `func _begin_order() -> void`
- 70 `func _wheel_off() -> Array`
- 79 `func _wheel_on() -> Array`
- 87 `func _pads() -> Array`
- 97 `func _oil_change() -> Array`
- 107 `func _battery() -> Array`
- 118 `func _next() -> void`
- 155 `func _rows() -> Array`
- 162 `func _mark(score: float, note := "") -> void`
- 168 `func _order_done() -> void`
- 187 `func _scold(id: String, text: String) -> void` : Une phrase de Marcel, une seule fois par travail.
- 195 `func _look(view: String) -> void`
- 225 `func _stand(at: Vector3, toward: Vector3) -> void` : Le joueur se tient là, tourné vers son travail (repère de la voiture, au sol).
- 234 `func _sump() -> Vector3`
- 239 `func _battery_box() -> AABB` : Mesurée une fois, avant que le capot s'ouvre : ensuite, la batterie a ses câbles, et leur milieu n'est plus le sien.
- 246 `func _count() -> int`
- 252 `func _add_nut(at: Vector3, axis: Vector3, goal: float, tight: bool, size := 1.0) -> JobNut`
- 260 `func _clear_nuts() -> void`
- 266 `func _make_wheel_nuts(tight: bool) -> void`
- 275 `func _clamp() -> Vector3` : Milieu de l'étrier, à cheval sur le bord du disque.
- 280 `func _make_caliper_nuts(tight: bool) -> void`
- 286 `func _make_plug() -> void`
- 302 `func _plug_back() -> void`
- 308 `func _make_terminals(tight: bool) -> void`
- 333 `func _terminal(k: int) -> Vector3` : Borne moins (0) ou plus (1), sur le dessus de la batterie.
- 338 `func _pending(i: int) -> bool`
- 347 `func _nearest() -> int`
- 363 `func _work_nuts() -> void`
- 384 `func _turn_nut(n: JobNut) -> void`
- 431 `func _star() -> float` : Étoile respectée : jamais deux vis voisines à la suite.
- 446 `func _nuts_done() -> void`
- 477 `func _spark(n: JobNut) -> void` : La clé touche la carrosserie : étincelle.
- 485 `func _flash(at: Vector3) -> void`
- 499 `func _work_lift(delta: float) -> void`
- 512 `func _work_press(delta: float) -> void` : Petite animation lancée par une pression : do(t) reçoit 0 à 1.
- 523 `func _wheel_node() -> Node3D`
- 527 `func _pull_wheel(t: float) -> void`
- 542 `func _new_wheel(t: float) -> void`
- 550 `func _spin_wheel(by: float) -> void`
- 558 `func _align_error() -> float`
- 563 `func _work_align(delta: float) -> void`
- 585 `func _open_caliper(t: float) -> void`
- 598 `func _shut_caliper(t: float) -> void`
- 605 `func _pad_at(k: int) -> Vector3`
- 610 `func _pad(mesh_name: String, k: int, right_way: bool) -> Node3D` : Une plaquette de part et d'autre du disque : k = 0 côté extérieur. right_way : garniture contre le disque.
- 623 `func _work_zone(delta: float) -> void`
- 640 `func _show_flip() -> void`
- 676 `func _flip_button(id: String) -> void`
- 713 `func _work_flip() -> void`
- 724 `func _lift_battery(t: float) -> void`
- 740 `func _work_rub() -> void`
- 759 `func by_keys() -> bool` : Le stick ou les touches poussent : le geste compte même si le repère bute au bord.
- 765 `func _begin_stream() -> void`
- 789 `func _work_stream(delta: float) -> void` : L'huile jaillit loin, puis de moins en moins : le bac doit suivre.
- 825 `func _draw_stream(flow: float) -> void`
- 846 `func _begin_pour() -> void`
- 855 `func _work_pour(delta: float) -> void`
- 867 `func second() -> void`
- 879 `func work(delta: float) -> void`
- 914 `func by_mouse() -> bool`
- 918 `func draw_on(on: Control) -> void`
- 946 `func _pointer(on: Control) -> void`
- 951 `func _draw_nuts(on: Control) -> void`
- 988 `func _draw_way(on: Control, left: bool) -> void` : Flèche ronde : le sens dans lequel tourner.
- 1001 `func _star_rank(i: int) -> int` : Ordre conseillé en étoile : 1, 3, 5, 2, 4 pour cinq vis ; en croix pour quatre.
- 1005 `func _draw_align(on: Control) -> void`

## scripts/jobs/glass_job.gd (239 lignes)
Laveur de vitres à la tour Horizon : une nacelle pendue sous la terrasse, trois étages, quatre vitres par étage, et le vide dessous.
- 25 `static func lesson(_id: String) -> Array`
- 31 `static func hurdle(j: Jobs) -> String`
- 36 `func begin() -> void`
- 59 `func _height(f: int) -> float`
- 63 `func _pane(f: int, z: float) -> void`
- 83 `func _build() -> void` : Plancher, garde-corps, moteurs et câbles ; le côté de la façade reste ouvert.
- 117 `func _climb() -> void`
- 130 `func _hold_tool() -> void`
- 134 `func _ready_for(i: int) -> bool`
- 138 `func _floor_done() -> bool`
- 142 `func offer(at: Vector3) -> Array`
- 152 `func _go_down() -> void`
- 158 `func tick(delta: float) -> void`
- 176 `func working(i: int, _delta: float) -> void`
- 180 `func completed(_i: int) -> void`
- 187 `func refilled() -> void`
- 194 `func all_done() -> void`
- 200 `func _return() -> void` : Retour sur le trottoir, à côté de Yanis.
- 211 `func _land() -> void`
- 217 `func goals() -> Array`
- 221 `func tasks() -> Array`
- 228 `func verdict(q: float) -> String`
- 232 `func doing() -> String`
- 236 `func tidy() -> void`

## scripts/jobs/haul_job.gd (366 lignes)
Porter des choses d'un endroit à un autre : déménagement, bois de chauffage, parpaings du chantier, étals du marché, poubelles à rouler. Ce qui est fragile n'aime ni la course ni les sauts. objet : [article et nom, poids de 0 à 1, fragile, bruit quand on le pose]
- 27 `static func lesson(id: String) -> Array`
- 47 `static func hurdle(_j: Jobs) -> String`
- 51 `func begin() -> void`
- 64 `func _load(what: String, from: Vector3, yaw: float, to: Vector3, to_yaw: float, inside := false) -> void`
- 68 `func _mark(at: Vector3) -> MeshInstance3D`
- 87 `func _moving() -> void`
- 103 `func _wood() -> void`
- 117 `func _site() -> void`
- 132 `func _market() -> void`
- 147 `func _bins() -> void`
- 162 `func offer(at: Vector3) -> Array`
- 181 `func _flat(a: Vector3, b: Vector3) -> float`
- 186 `func _arm(l: Dictionary) -> float` : Un étal ou un mur empêche d'approcher : la marque reste valable à bout de bras.
- 191 `func _place_of(l: Dictionary) -> Vector3` : À quel emplacement va cet objet : le premier libre de son espèce, pour monter les rangées dans l'ordre.
- 195 `func _slot_of(l: Dictionary) -> int`
- 202 `func _take(i: int) -> void`
- 220 `func _drop() -> void`
- 248 `func _rest() -> void`
- 253 `func _put_here() -> void`
- 269 `func _show_marks() -> void`
- 275 `func tick(delta: float) -> void`
- 284 `func _care(delta: float) -> void` : Courir ou sauter avec un objet fragile : la jauge monte, et au bout il est abîmé.
- 304 `func _arrived() -> int`
- 308 `func tasks() -> Array`
- 320 `func note() -> String`
- 324 `func gauge() -> Array`
- 328 `func goals() -> Array`
- 339 `func due() -> int`
- 343 `func doing() -> String`
- 347 `func _finish() -> void`

## scripts/jobs/hold_job.gd (222 lignes)
Base des travaux d'entretien : des endroits à traiter un par un en maintenant la touche, avec un outil qui s'épuise.
- 26 `func add_spot(at: Vector3, look: Vector3, more := {}) -> void`
- 34 `func working(_i: int, _delta: float) -> void`
- 38 `func completed(_i: int) -> void`
- 42 `func refilled() -> void`
- 47 `func verdict(_quality: float) -> String` : Phrase du patron à la fin, selon la qualité.
- 51 `func label_of(_i: int) -> String`
- 57 `func offer(at: Vector3) -> Array`
- 72 `func _flat(a: Vector3, b: Vector3) -> float`
- 76 `func _closest(at: Vector3) -> int`
- 89 `func _ready_for(_i: int) -> bool` : Cet endroit se fait-il maintenant ? (le lavage a un ordre)
- 93 `func _begin_spot(i: int) -> void`
- 100 `func tick(delta: float) -> void`
- 131 `func _needle() -> float` : Va-et-vient de 0 à 1 et retour.
- 135 `func _let_go() -> void`
- 145 `func _complete() -> void`
- 156 `func all_done() -> void`
- 161 `func _refill() -> void`
- 167 `func count_done() -> int`
- 173 `func note() -> String`
- 177 `func gauge() -> Array`
- 186 `func goals() -> Array`
- 198 `func due() -> int`
- 202 `func quality() -> float`
- 210 `func finish() -> void`
- 219 `func tidy() -> void`

## scripts/jobs/job.gd (192 lignes)
Un petit boulot en cours : base commune. Chaque boulot dit ce qu'on peut faire là où l'on est et ce qu'il reste à faire, compte ce qui est déjà gagné, et range le monde quand il s'arrête, quelle qu'en soit la raison.
- 23 `func setup(owner_: Jobs, job_id: String) -> void`
- 33 `func begin() -> void`
- 38 `func offer(_at: Vector3) -> Array` : Ce qu'on peut faire ici : [texte, action] ou [].
- 42 `func tick(_delta: float) -> void`
- 47 `func tasks() -> Array` : Liste affichée à droite : [texte, 0 à faire | 1 en cours | 2 fait].
- 51 `func note() -> String`
- 56 `func gauge() -> Array` : Une jauge sous la liste : [nom, valeur de 0 à 1, couleur] ou [].
- 61 `func goals() -> Array` : Points à montrer sur la carte : [place, nom].
- 66 `func due() -> int` : Ce qui est déjà gagné si l'on s'arrête maintenant.
- 71 `func doing() -> String` : Le mot envoyé aux amis pour dire ce qu'on fait (voir RemotePlayer.DOINGS).
- 76 `func tidy() -> void` : Range tout : appelé une seule fois, à la fin ou à l'abandon.
- 83 `func gesture(kind: String) -> void`
- 89 `func stop_gesture() -> void`
- 95 `func carry(what: String, weight: float) -> Node3D` : Prend un objet dans les bras : on le voit, et il ralentit selon son poids (0 : rien, 1 : tout ce qu'on peut porter).
- 111 `static func grip(m: MeshInstance3D) -> float` : Hauteur d'un objet tenu dans les mains : un carton par le bas, une chaise ou une plante par le milieu.
- 117 `func roll(at: Vector3, yaw: float) -> void` : Ce qu'on pousse devant soi (poubelle, tondeuse) : posé au sol, les mains sur la poignée.
- 124 `func put_down() -> void`
- 133 `func ground(x: float, z: float) -> Vector3`
- 137 `func pick(list: Array) -> Variant`
- 142 `func draw(list: Array, count: int) -> Array` : Tire "count" valeurs différentes de la liste.
- 151 `func client_car(at: Vector3, yaw: float, only: Array = []) -> ParkedCar` : La voiture d'un client : propre et entière, d'un modèle et d'une couleur tirés au sort.
- 174 `func person(title: String, look: Dictionary, at: Vector3, yaw: float) -> NPC` : Quelqu'un, avec son nom au-dessus de la tête.
- 186 `func random_look() -> Dictionary` : Une apparence tirée du hasard du jour : le même client a toujours la même tête.

## scripts/jobs/job_book.gd (196 lignes)
Carnet des petits boulots : réputation chez chaque patron, travail du jour et depuis le début. Tout tient dans State.jobs, enregistré avec la partie ; un champ absent ou abîmé reprend sa valeur de départ. Les patrons. place : où les trouver ; open, close : horaires ; cut : remise la plus forte sur leurs pièces.
- 69 `static func book() -> Dictionary`
- 80 `static func _number(group: String, id: String) -> float`
- 87 `static func rep(boss: String) -> float`
- 91 `static func add_rep(boss: String, amount: float) -> void`
- 96 `static func stars(boss: String) -> int` : De 0 à 5 étoiles.
- 100 `static func stars_text(boss: String) -> String`
- 106 `static func raise(boss: String) -> float` : Un patron content paie mieux : jusqu'à un quart de plus.
- 111 `static func discount(boss: String) -> float` : Remise sur les pièces achetées à ce patron, de 0 à une dizaine de pour cent.
- 115 `static func price(boss: String, full: int) -> int`
- 120 `static func by_car(job: String) -> bool` : Ce travail se fait-il avec sa voiture ?
- 126 `static func done(job: String) -> int`
- 130 `static func today(job: String) -> int`
- 134 `static func left(job: String) -> int`
- 139 `static func take(job: String) -> void` : Une place prise pour la journée, qu'on finisse ou non : on ne recommence pas le même client sans fin.
- 143 `static func note_done(job: String, quality: float, pay: int) -> void`
- 151 `static func help(job: String) -> int` : Aide donnée : 2 la première fois (tout est expliqué), 1 les deux suivantes (rappels), 0 ensuite.
- 157 `static func day() -> int`
- 161 `static func next_day() -> void`
- 168 `static func rush() -> String` : Le boulot qui paie moitié plus aujourd'hui.
- 174 `static func is_open(boss: String, hour: float) -> bool`
- 178 `static func hours_text(boss: String) -> String`
- 182 `static func clock(hour: float) -> String`
- 188 `static func dice(job: String, more := 0) -> RandomNumberGenerator` : Le hasard du jour : même journée, même client. On ne retire pas la carte en ressortant.
- 194 `static func euros(v: float) -> String`

## scripts/jobs/job_nut.gd (102 lignes)
Une vis que l'on tourne vraiment : elle cède d'un coup, se dévisse, se revisse à la main, puis se serre au couple. À gauche on dévisse, à droite on visse. Trop fort, elle casse ; pas assez, elle se desserrera.
- 20 `func setup(at: Vector3, direction: Vector3, target: float, tight: bool, size := 1.0) -> JobNut`
- 40 `func turn(by: float) -> String` : Tourne de "by" radians. Rend ce qui vient d'arriver : "cede", "sortie", "contact", "clic", "casse" ou "".
- 79 `func place() -> void`
- 86 `func grade() -> float` : De 0 à 1 : bien serrée, un peu mou, trop fort, cassée.
- 97 `func verdict() -> String`

## scripts/jobs/job_panel.gd (84 lignes)
Feuille de travail, à droite de l'écran, pendant les boulots où l'on marche : tâches, temps, jauge.
- 16 `func _init() -> void`
- 51 `func show_job(job: Job) -> void`
- 80 `static func line(text: String, state: int, size := 15) -> Label` : Une ligne de la feuille : à faire, en cours ou faite.

## scripts/jobs/job_props.gd (112 lignes)
Les objets des petits boulots (outils/objets_boulots.py et objets_boulots2.py), chargés une seule fois.
- 11 `static func _load() -> void`
- 19 `static func mesh(id: String) -> Mesh`
- 26 `static func title(words: String) -> String` : Majuscule au premier mot seulement (capitalize en met partout : « Caisse De Tomates »).
- 30 `static func has(id: String) -> bool`
- 37 `static func make(id: String, far := 45.0) -> MeshInstance3D` : Un objet prêt à poser. far : au-delà, il n'est plus dessiné.
- 47 `static func put(parent: Node3D, id: String, at: Vector3, yaw := 0.0, far := 45.0) -> MeshInstance3D`
- 56 `static func tint(m: MeshInstance3D, material_name: String, color: Color, rough := 0.45, metal := 0.0) -> void` : Change la couleur d'une matière de l'objet (bande d'une benne, peinture d'une trouvaille).
- 63 `static func paint(color: Color, rough := 0.5, metal := 0.0, glow := 0.0) -> StandardMaterial3D`
- 79 `static func text(parent: Node3D, words: String, at: Vector3, yaw := 0.0, size := 0.10, color := Color(0.95, 0.94, 0.90), far := 22.0, font := "") -> Label3D` : Écriteau en 3D, lisible de près seulement.
- 98 `static func solid(parent: Node3D, at: Vector3, size: Vector3, yaw := 0.0) -> StaticBody3D` : Obstacle simple, pour ne pas traverser ce qu'on a posé.

## scripts/jobs/job_screen.gd (356 lignes)
Travail de près : la caméra tourne autour de l'ouvrage et un repère suit la souris, le doigt ou le stick droit. Maintenir (clic, doigt ou touche d'action) fait travailler l'outil. Tout se fait aussi sans souris.
- 43 `func _init(for_job: Job) -> void`
- 97 `func _ready() -> void`
- 110 `func open() -> void` : À remplir par chaque boulot : mise en place, puis travail à chaque image.
- 114 `func work(_delta: float) -> void`
- 119 `func draw_on(_on: Control) -> void` : Dessins par-dessus l'image (repères, jauges) : on = la feuille où dessiner.
- 123 `func close() -> void`
- 131 `func _unhandled_input(event: InputEvent) -> void`
- 142 `func second() -> void` : Deuxième action (tremper l'éponge, passer à la suite…).
- 146 `func next_tool(_way: int) -> void`
- 152 `static func big_button(text: String, action: Callable, width := 150.0) -> Button`
- 159 `func who(text: String) -> void`
- 164 `func say(text: String) -> void` : Une phrase du patron.
- 168 `func hint(text: String) -> void`
- 174 `func steps(rows: Array) -> void`
- 186 `func set_tools(rows: Array, action: Callable) -> void` : Rangée de gros boutons en bas : [nom, texte].
- 197 `func mark_tool(id: String) -> void`
- 203 `func hum(sound: String, volume := -8.0, pitch := 1.0) -> void` : Bruit continu d'un outil : à redemander à chaque image, il s'arrête sinon.
- 216 `func aim(frame: Node3D, at: Vector3, from: Vector3, distance: float) -> void` : Vise un point de l'ouvrage. from : direction de la caméra dans le repère de frame.
- 222 `func seen(point: Vector3) -> Vector2`
- 227 `func on_plane(at: Vector3, normal: Vector3) -> Variant` : Où le repère touche le plan passant par "at", de normale "normal".
- 233 `func _gui_input(event: InputEvent) -> void`
- 254 `func _go(to: Vector2) -> void`
- 259 `static func stick(x: JoyAxis, y: JoyAxis) -> Vector2`
- 264 `func _process(delta: float) -> void`
- 319 `func _draw_all() -> void`
- 327 `static func dial(on: Control, at: Vector2, r: float, value: float, zone := Vector2.ZERO, color := UIKit.ORANGE) -> void` : Jauge ronde autour d'un point : value et zone de 0 à 1 sur les trois quarts d'un cercle.
- 340 `static func words(on: Control, at: Vector2, text: String, px := 17, color := UIKit.TEXT) -> void`
- 348 `static func bar(on: Control, box: Rect2, value: float, zone := Vector2.ZERO, color := UIKit.ORANGE) -> void` : Barre droite avec sa bonne zone.

## scripts/jobs/job_yard.gd (188 lignes)
Le décor permanent des petits boulots du village et du Relais : les patrons à leur poste, les jardinières de la place, les bacs verts, et le chantier de Bernard dont le mur grandit à chaque journée de travail. patron : [place, cap, nom affiché]
- 47 `func setup(owner_: Node) -> void`
- 64 `func _process(delta: float) -> void` : Un patron n'est là qu'à ses heures, et seulement si l'on est assez près pour le voir.
- 88 `func boss_near(at: Vector3) -> String` : Le patron devant lequel on est, ou "".
- 95 `func greet(id: String) -> void`
- 101 `func _flower_beds() -> void`
- 110 `func _batch(what: String, count: int, middle: Vector3, far: float) -> MultiMesh` : Plusieurs fois le même objet, dessinés d'un seul coup.
- 126 `func water(i: int, fresh: bool) -> void` : Une jardinière fleurie, ou desséchée en attendant qu'on l'arrose.
- 140 `func _building_site() -> void`
- 156 `static func brick(k: int) -> Transform3D` : Place du parpaing numéro k : trois côtés de la maison, rang par rang, en quinconce.
- 164 `func bricks() -> int` : Parpaings déjà posés : ceux de Bernard, puis tous les tiens.
- 168 `func add_brick() -> void`
- 173 `func _show_brick(k: int) -> void`
- 181 `func refresh() -> void` : Une autre partie, un autre mur.
- 186 `func _wall_body() -> void`

## scripts/jobs/jobs.gd (410 lignes)
Les petits boulots : gagner de l'argent à pied ou avec sa voiture. Tableau d'annonces devant le garage, patrons à leur poste, un boulot à la fois, arrêt propre quand on s'éloigne ou qu'une épreuve commence.
- 58 `func setup(owner_: Node) -> void`
- 75 `func _boss_at(title: String, look: Dictionary, at: Vector3, yaw: float) -> NPC`
- 85 `func hour() -> float`
- 91 `func _process(delta: float) -> void`
- 120 `func _day_check() -> void` : Minuit passé, ou une nuit sur le canapé de Marcel : une nouvelle journée, de nouveaux clients.
- 132 `func free_spot(at: Vector3, radius: float) -> bool` : Place libre au sol : ni ma voiture, ni celle d'un ami ou d'un habitant.
- 142 `func refusal(id: String) -> String` : Pourquoi on ne peut pas commencer ; vide si tout va bien.
- 153 `func start(id: String) -> void`
- 165 `func open_screen(s: JobScreen) -> void`
- 173 `func _on_screen_closed(s: JobScreen) -> void` : L'écran s'est fermé sans que le travail soit fini : on s'arrête là.
- 181 `func _screen_gone() -> void`
- 186 `func finish(quality: float, lines: Array, remark: String) -> void` : Fin normale. lines : [ligne de paie, euros] ; remark : l'avis du patron.
- 209 `func _result(job: Job, quality: float, lines: Array, total: int, remark: String, stars: int) -> Modal`
- 232 `func stop(reason: String) -> void` : Arrêt en route. Ce qui est déjà gagné est payé, et rien ne reste coincé.
- 251 `func _end() -> void`
- 269 `func offer(at: Vector3) -> Array` : À pied : [texte, action] ou [].
- 282 `func talk_to(who: String) -> void`
- 290 `static func place_of(id: String) -> Vector3` : L'endroit où l'on prend ce travail ; pour la centrale, le téléphone suffit.
- 294 `func talk() -> void`
- 303 `func boss_page(m: Modal, boss: String, back: Callable) -> void` : Page « petits boulots » dans la fenêtre d'un patron déjà ouverte (Marcel, Gérard).
- 310 `static func greeting(boss: String) -> String`
- 316 `func work_menu(m: Modal, boss: String) -> void` : Les boulots d'un patron, dans sa fenêtre à lui ou dans une fenêtre déjà ouverte (Marcel, Gérard).
- 333 `func brief(id: String) -> void` : La première fois, le patron explique tout ; ensuite on y va directement.
- 346 `func open_board() -> void`
- 361 `func _go_to(m: Modal, id: String) -> void`
- 370 `func markers() -> Array`
- 380 `func doing() -> String` : Ce que voient les amis au-dessus de ma tête.
- 385 `func pose() -> String` : Mon geste et ce que je porte, pour les amis : « porter:cagette ».
- 391 `static func show_on(body: Humanoid, text: String) -> void` : Le geste d'un ami au travail. Tout est contrôlé : rien d'inconnu n'est joué ni montré.

## scripts/jobs/mow_job.gd (222 lignes)
Tondre une pelouse : on pousse la tondeuse, l'herbe haute se couche derrière elle. Payé à la surface vraiment tondue.
- 23 `static func lesson(_id: String) -> Array`
- 29 `static func hurdle(j: Jobs) -> String`
- 33 `func begin() -> void`
- 46 `func _grow() -> void`
- 72 `static func _tuft(noise: Texture2D) -> ArrayMesh` : Touffe d'herbe haute : trois plans croisés avec la même image que l'herbe du pays.
- 97 `func offer(at: Vector3) -> Array`
- 109 `func _grab() -> void`
- 141 `func _let_go() -> void`
- 152 `func tick(delta: float) -> void`
- 162 `func _mow(_delta: float) -> void`
- 184 `func share() -> float`
- 188 `func tasks() -> Array`
- 192 `func note() -> String`
- 196 `func gauge() -> Array`
- 200 `func goals() -> Array`
- 207 `func due() -> int`
- 211 `func doing() -> String`
- 215 `func _finish() -> void`

## scripts/jobs/notice_board.gd (62 lignes)
Le tableau d'annonces du village : poteaux et planches en vieux bois, liège, petites annonces punaisées. La face regarde -Z.
- 8 `func _init() -> void`
- 53 `func _show(mesh: Mesh, shadow: bool) -> MeshInstance3D`

## scripts/jobs/pump_job.gd (349 lignes)
Pompiste au Relais 107 : les clients arrivent, disent ce qu'ils veulent ; on choisit le bon pistolet, on remplit, on lâche au bon montant. Le pare-brise en plus, c'est le pourboire.
- 37 `static func lesson(_id: String) -> Array`
- 44 `static func hurdle(j: Jobs) -> String`
- 51 `func begin() -> void`
- 71 `func _next() -> void`
- 87 `func _leave() -> void`
- 100 `func _roll(delta: float) -> bool`
- 118 `func _in_the_way(nose: Vector3) -> bool`
- 125 `func tick(delta: float) -> void`
- 149 `func _tail() -> Vector3`
- 154 `func _nose() -> Vector3`
- 158 `func offer(at: Vector3) -> Array`
- 170 `func _flat(a: Vector3, b: Vector3) -> float`
- 174 `func _start() -> void`
- 183 `func _wipe() -> void`
- 190 `func _face(at: Vector3) -> void`
- 195 `func _serve(delta: float) -> void`
- 229 `func _free_hands() -> void`
- 238 `func _show_hose() -> void` : Le tuyau, de la pompe au réservoir, avec le pistolet au bout.
- 273 `func _ruined() -> void` : Le mauvais carburant : on s'en aperçoit tout de suite à l'odeur, mais le mal est fait.
- 283 `func _cash() -> void`
- 296 `func tasks() -> Array`
- 305 `func note() -> String`
- 309 `func gauge() -> Array`
- 318 `func goals() -> Array`
- 322 `func due() -> int`
- 329 `func doing() -> String`
- 333 `func tidy() -> void`
- 338 `func _finish() -> void`

## scripts/jobs/ride_job.gd (214 lignes)
Taxi : un client attend, on s'arrête devant lui, il monte à côté. Il paie la course au kilomètre, et il juge la conduite. Où les gens attendent et où ils vont : [nom, place au bord de la route].
- 37 `static func lesson(_id: String) -> Array`
- 44 `static func hurdle(j: Jobs) -> String`
- 48 `func begin() -> void`
- 65 `func _closest_of(list: Array, at: Vector3) -> int`
- 73 `func _ride() -> Dictionary`
- 77 `func _wait_there() -> void`
- 85 `func _spot(i: int) -> Vector3`
- 90 `func tick(delta: float) -> void`
- 110 `func _climb_in() -> void`
- 131 `func jolted() -> void`
- 135 `func bumped() -> void`
- 139 `func _complain(kind: String) -> void`
- 145 `func _drop_off() -> void`
- 167 `func _get_out() -> void`
- 175 `func tasks() -> Array`
- 185 `func gauge() -> Array`
- 189 `func goals() -> Array`
- 195 `func due() -> int`
- 199 `func doing() -> String`
- 203 `func tidy() -> void`
- 210 `func _finish() -> void`

## scripts/jobs/road_job.gd (84 lignes)
Base des boulots en voiture : trajets, chocs, douceur de conduite et paiement au kilomètre. On travaille avec sa propre voiture : si elle tombe en panne, le boulot attend, l'heure tourne.
- 16 `func begin() -> void`
- 22 `func _listen() -> void`
- 32 `func tick(delta: float) -> void`
- 45 `func _on_impact(_kind: String, strength: float) -> void`
- 52 `func jolted() -> void` : Un virage ou un freinage trop fort ; un choc.
- 56 `func bumped() -> void`
- 60 `func car_stopped_near(at: Vector3, distance: float) -> bool`
- 64 `func _flat(a: Vector3, b: Vector3) -> float`
- 68 `static func road_length(a: Vector3, b: Vector3) -> float`
- 72 `func guide(title: String, at: Vector3) -> void`
- 76 `func note() -> String`
- 80 `func tidy() -> void`

## scripts/jobs/scrap_job.gd (372 lignes)
Tri chez Gérard : retrouver l'alu, le cuivre et l'acier dans la casse, les porter jusqu'aux bennes et bien viser. Payé au poids, au cours du jour. L'aimant dit si c'est de l'acier ; le plastique ne vaut rien. objet : nom, matière, poids en kilos, et ce que l'œil peut voir
- 44 `static func lesson(_id: String) -> Array`
- 51 `static func hurdle(_j: Jobs) -> String`
- 56 `static func rates() -> Dictionary` : Le cours du jour, en euros le kilo.
- 63 `static func dress(parent: Node3D) -> void` : Bennes et balance, à demeure près de l'entrée de la casse.
- 74 `func begin() -> void`
- 99 `func is_clear(at: Vector3) -> bool` : Rien dessus : ni voiture à vendre, ni carcasse, ni pièce posée.
- 109 `func offer(at: Vector3) -> Array`
- 128 `func _closest(at: Vector3) -> int`
- 140 `func _near_bin(at: Vector3) -> String`
- 149 `func _take(i: int) -> void`
- 160 `func _put() -> void`
- 169 `func _land(i: int, at: Vector3) -> void`
- 179 `func _start_swing(bin: String) -> void`
- 188 `func _aim() -> Vector2` : La bonne force dépend du poids : plus c'est lourd, plus il faut d'élan.
- 194 `func tick(delta: float) -> void`
- 211 `func _throw() -> void`
- 239 `func _arrive(i: int, good: bool, to: Vector3, short: bool) -> void`
- 261 `func _magnet() -> void`
- 271 `func _thrown() -> int`
- 278 `func _kilos(bin: String) -> float`
- 286 `func _show_weight() -> void`
- 295 `func tasks() -> Array`
- 303 `func note() -> String`
- 307 `func gauge() -> Array`
- 315 `func goals() -> Array`
- 324 `func due() -> int`
- 328 `func _pay() -> float`
- 335 `func doing() -> String`
- 339 `func tidy() -> void`
- 345 `func _weigh() -> void`

## scripts/jobs/village.gd (64 lignes)
Les habitants du village et leurs adresses : la même personne ouvre toujours la même porte. Les habitants : nom, femme ou non, âge, manie, et ce qu'ils disent en ouvrant (pain, puis colis).
- 26 `static func doors(world: World) -> Array` : Toutes les portes, rue par rue : {at : devant, sill : seuil, yaw, number, street, who}.
- 47 `static func address(door: Dictionary) -> String`
- 52 `static func face_of(who: Array) -> Dictionary` : Toujours le même visage pour le même habitant.

## scripts/jobs/wash_job.gd (148 lignes)
Station de lavage du Relais : rincer, savonner, rincer encore, essuyer. La voiture passe vraiment de la boue au brillant. [action, geste, outil, durée, ce que devient la saleté, conseil]
- 18 `static func lesson(_id: String) -> Array`
- 24 `static func hurdle(j: Jobs) -> String`
- 28 `func begin() -> void`
- 49 `func _ready_for(i: int) -> bool`
- 53 `func label_of(_i: int) -> String`
- 57 `func _take_tool() -> void`
- 70 `func _jet() -> CPUParticles3D`
- 91 `func working(_i: int, _delta: float) -> void`
- 104 `func tick(delta: float) -> void`
- 110 `func completed(_i: int) -> void`
- 121 `func all_done() -> void`
- 126 `func tasks() -> Array`
- 135 `func verdict(q: float) -> String`
- 139 `func doing() -> String`
- 143 `func tidy() -> void`

## scripts/motor/motor_advice.gd (119 lignes)
Ce que Marcel lit dans un passage au banc : ce qui force, ce qui manque, ce qui est bien. read() renvoie des lignes [gravité, texte, où aller]. Gravité : 2 danger, 1 à régler, 0 bien. Où : une pièce, ou « map:lam », « map:adv »… Pièce trop chargée -> ce qu'on peut y faire.
- 20 `static func _span(rows: Array, test: Callable) -> Array`
- 25 `static func _where(span: Array) -> String`
- 32 `static func read(b: Dictionary, last: Dictionary) -> Array` : last : {rows, worst, ch, ch_rpm, nm, nm_rpm}, tel que l'enregistre la page « Essayer ».
- 98 `static func _changed(b: Dictionary) -> bool`
- 106 `static func _assembly(b: Dictionary) -> Array` : Erreurs de montage qui s'entendent.

## scripts/motor/motor_air.gd (892 lignes)
Tout ce que traversent l'air et les gaz : filtre, turbos, échangeur, admission, collecteurs, ligne. _survey() décide d'abord de la place de chaque chose, d'après le moteur et les pièces choisies ; les _put_…() dessinent ensuite.
- 38 `static func spot(p: Vector3, k := 1.0) -> Transform3D`
- 43 `static func upright(p: Vector3, way: Vector3, front_ := Vector3.BACK) -> Transform3D` : Repère dont l'axe y suit way ; z reste le plus possible vers front_.
- 53 `static func facing(p: Vector3, way: Vector3, up := Vector3.UP) -> Transform3D` : Repère dont l'axe z suit way ; y reste le plus possible vers le haut.
- 62 `static func at3(a: Array, from := 0) -> Vector3`
- 67 `func opt(slot: String) -> String` : Pièce posée dans cet emplacement, ou « » s'il est vide.
- 71 `func lay(slot: String, p: Pipes, name_: String, bank := 0) -> MeshInstance3D`
- 75 `func anchors(what: String) -> Array`
- 81 `func _survey() -> void`
- 104 `func _plan_intake() -> void` : Admission : celle d'origine, ou des conduits refaits jusqu'à un plénum (tube le long du moteur, papillon devant).
- 153 `func _turbo(at: Vector3, s: float, m: float, up: float, way: float, clock: float) -> Dictionary` : Un turbo : at sa bride, s sa taille (1 pour 58 mm), m de quel côté tombe l'arbre, up 1 s'il est au-dessus de sa bride, way le sens du compresseur, clock l'orientation de la sortie d'air (0 : vers le haut, dans le sens inverse des aiguilles d'une montre vu de l'avant).
- 161 `func _front_turbo(side: float, s: float) -> Dictionary`
- 165 `func _plan_turbos() -> void`
- 205 `func _cooler() -> Dictionary`
- 216 `func _mouth_y() -> float`
- 221 `func _plan_air() -> void` : Le chemin de l'air comprimé : du compresseur à l'échangeur, puis au papillon.
- 304 `func _plan_gas() -> void` : Les lignes d'échappement : du dernier turbo, ou de la sortie de chaque collecteur, jusqu'au silencieux.
- 331 `func _header_end(i: int) -> Array` : Sortie du collecteur sans turbo : [point, direction].
- 339 `func _elbow(i: int) -> Vector3`
- 344 `func _merge(i: int) -> Array` : Où se rejoignent les tubes d'un collecteur soudé sans turbo : [point, direction].
- 357 `func _put_admission() -> void`
- 425 `func _stack_way(d: Vector3, _a: Vector3) -> Vector3` : Sens des conduits quand chaque cylindre a son papillon : vers le haut, sans se croiser entre rangées.
- 437 `static func _lathe_line(p: Pipes, line: PackedVector3Array, radii: Array, mat: String, heat := 0.0) -> void` : Tube à rayon variable dont les bouts sont fermés, au profil exact (sans étaler les rayons sur la longueur).
- 446 `func _throttle(p: Vector3, d: Vector3, k: float) -> void`
- 453 `func _put_filtre() -> void`
- 471 `func _filter(p: Pipes, m: Vector3, way: Vector3, r: float, o: String, side: float, turbo: bool) -> void` : Un filtre au bout d'une entrée d'air de rayon r : boîte d'origine, cône en coton, ou cornet nu.
- 493 `func _pancake(p: Pipes, o: String) -> void` : Filtre rond posé sur le carburateur.
- 512 `func _stack_filters(p: Pipes, o: String) -> void` : Un papillon par cylindre, sans turbo : cornets nus, petits filtres, ou longue boîte.
- 547 `func _put_turbo() -> void`
- 586 `func _compound(p: Pipes) -> void` : Montage composé : les gaz du petit entraînent le gros, l'air du gros gave le petit.
- 610 `func _foot(p: Pipes, t: Dictionary, heat: float) -> void` : Bride sous un turbo.
- 620 `func _put_echangeur() -> void`
- 646 `func _draw_air(p: Pipes) -> void`
- 653 `func _pipe(p: Pipes, line: PackedVector3Array, r0: float, r1: float, mat: String, sleeve: String, ends := [true, true]) -> void` : Tuyau d'air : tube cintré, un manchon souple et deux colliers à chaque bout.
- 669 `func _put_decharge() -> void` : Soupapes : l'une limite la pression (échappement), l'autre relâche l'air quand on lève le pied.
- 698 `func _wastegate(p: Pipes, t: Dictionary) -> void` : Grosse soupape de décharge, sur un piquage du collecteur, qui crache à l'air libre.
- 718 `func _put_collecteur() -> void`
- 748 `func _welded(p: Pipes, o: String, crossed: bool) -> void` : Collecteur soudé : un tube par cylindre jusqu'à la bride du turbo, ou jusqu'à une réunion.
- 774 `func _runners(p: Pipes, rows: Array, c: Vector3, way: Vector3, end: float, r: float) -> void`
- 804 `func _crossover(p: Pipes, o: String) -> void` : Moteurs en V ou à plat avec un turbo devant : les deux rangées se rejoignent sous la poulie de vilebrequin.
- 827 `func _put_ligne() -> void`
- 861 `func _muffler(side: float) -> Vector3`
- 866 `func exhausts() -> Array` : Par où sortent les gaz : [position, direction] de chaque bout, pour les flammes et la fumée.
- 880 `func _put_silencieux() -> void`

## scripts/motor/motor_build.gd (497 lignes)
Un moteur du joueur : ses pièces, leur usure, les jeux et serrages du montage, les réglages. Et la fiche chiffrée qu'on en tire pour le calcul. Tout tient dans un dictionnaire simple, enregistré avec la partie : code, parts {emplacement: {opt, cond, gap, nm, teeth, paint}}, map {lam, adv, boost, dose, limit, idle, launch}, cam, fuel, run (rodage), broken, wet [huile, eau] : 1 quand le plein est fait. Pièces du moteur qui sont aussi, dans la voiture, des pièces à part.
- 41 `static func spec(b: Dictionary) -> Dictionary`
- 45 `static func rotary(b: Dictionary) -> bool`
- 49 `static func diesel(b: Dictionary) -> bool`
- 54 `static func fresh(code: String, cond := 1.0) -> Dictionary` : Un moteur complet et d'origine, usé de façon égale. Les jeux et serrages sont ceux de l'usine.
- 65 `static func bare(code: String, cond := 1.0) -> Dictionary` : Un bloc nu : tout le reste est à trouver et à monter.
- 73 `static func spill(b: Dictionary, id: String) -> void`
- 83 `static func dry(b: Dictionary) -> Array` : Manque-t-il un plein ? [huile, eau]
- 88 `static func new_part(b: Dictionary, id: String, opt: String, cond := 1.0) -> Dictionary`
- 97 `static func gap_range(b: Dictionary, id: String, opt: String) -> Array` : Jeu conseillé pour cette pièce : [mini, maxi], ou rien si elle n'en a pas.
- 107 `static func slots(b: Dictionary) -> Array`
- 111 `static func slot(b: Dictionary, id: String) -> Dictionary`
- 119 `static func options(b: Dictionary, id: String) -> Array` : Pièces qui existent pour cet emplacement, sur ce moteur.
- 132 `static func option(b: Dictionary, id: String, opt: String) -> Dictionary`
- 139 `static func price(b: Dictionary, id: String, opt: String) -> int` : Prix neuf : plus de cylindres et un moteur plus rare, plus cher.
- 147 `static func has(b: Dictionary, id: String) -> bool`
- 151 `static func opt_of(b: Dictionary, id: String) -> String`
- 156 `static func needs(b: Dictionary, id: String) -> Array` : Ce qu'il faut monter avant cette pièce.
- 161 `static func above(b: Dictionary, id: String) -> Array` : Ce qu'il faut démonter avant de pouvoir la retirer, dans l'ordre.
- 174 `static func missing(b: Dictionary) -> Array` : Pièces sans lesquelles il ne peut pas tourner.
- 179 `static func condition(b: Dictionary) -> float` : État moyen, pour un prix ou une jauge.
- 192 `static func columns(s: Dictionary) -> Array` : Régimes des huit colonnes de réglage.
- 202 `static func stock(code: String) -> Dictionary` : Fiche d'un moteur d'origine et neuf, calculateur compris.
- 208 `static func make_stock(s: Dictionary, code := "") -> Dictionary`
- 272 `static func dose_at(mg: Array, low: float, top: float, red: float, rpm: float) -> float` : Gazole injecté par coup, en milligrammes : peu en bas (il fumerait), le maximum au couple maxi, puis un peu moins jusqu'à la coupure.
- 281 `static func expand(b: Dictionary) -> Dictionary` : Fiche du moteur tel qu'il est monté : pièces, usure, jeux, serrages et réglages.
- 325 `static func _fit_turbo(b: Dictionary, e: Dictionary, from: Dictionary) -> void`
- 361 `static func _apply_wear(b: Dictionary, e: Dictionary) -> void`
- 382 `static func _apply_assembly(b: Dictionary, e: Dictionary) -> void` : Jeux et serrages : bien réglés, ils ne changent rien. Mal réglés, la pièce tient moins bien ou le moteur perd sa force.
- 424 `static func _apply_absent(b: Dictionary, e: Dictionary) -> void` : Pièces qu'on peut laisser de côté, avec ce que ça coûte.
- 447 `static func _apply_map(b: Dictionary, e: Dictionary, from: Dictionary) -> void`
- 466 `static func base_map(b: Dictionary, spare := 2.5) -> Dictionary` : Réglages complets et prudents pour ce qui est monté : ce que ferait Marcel.
- 488 `static func safe_revs(e: Dictionary) -> float` : Régime que ce moteur ne devrait pas dépasser, vu ses pièces.
- 494 `static func result(b: Dictionary) -> Dictionary` : Puissance et couple au banc, sans rien abîmer.

## scripts/motor/motor_dyno.gd (94 lignes)
Un passage au banc : le moteur, accélérateur à fond, lance un gros rouleau du bas en haut du compte-tours. On note son couple tout du long.
- 22 `func _init(engine: Run) -> void`
- 26 `func begin() -> void`
- 45 `func tick(delta: float) -> void`
- 64 `func stop() -> void`
- 68 `func _end(how: String) -> void`
- 75 `func _note(delta: float) -> void`

## scripts/motor/motor_fit.gd (207 lignes)
Le moteur construit à l'établi, une fois dans une voiture. Il voyage dans la pièce « engine » de la voiture : slots["engine"]["build"]. Filtre, bougies, turbo, radiateur et échappement sont alors ceux du moteur ; les pièces de la voiture gardent "opt", le nom de la version montée, et sync() tient les deux d'accord quand l'une s'use ou change. Une voiture sans "build" garde son moteur simple, comme avant.
- 15 `static func built(slots: Dictionary) -> Dictionary`
- 23 `static func length(s: Dictionary) -> float` : Longueur du bloc, en millimètres.
- 29 `static func room(car_id: String) -> float`
- 34 `static func why_not(car_id: String, b: Dictionary) -> String` : Ce qui empêche de le monter dans cette voiture, ou rien.
- 51 `static func take_out(car_id: String, slots: Dictionary, look: Dictionary) -> Dictionary` : Sort le moteur de la voiture, avec tout ce qui tient dessus. Celui d'origine devient un vrai moteur en pièces, usé comme il l'était.
- 74 `static func put_in(slots: Dictionary, look: Dictionary, b: Dictionary) -> void`
- 86 `static func _sport(b: Dictionary, id: String) -> String`
- 94 `static func _from_car(b: Dictionary, id: String, p: Variant) -> void` : Reporte sur le moteur l'état d'une pièce de la voiture.
- 116 `static func sync(slots: Dictionary) -> void` : Remet d'accord la voiture et son moteur : pièces changées, usure de la route, choc, réparation.
- 137 `static func sheet(slots: Dictionary) -> Dictionary` : Tout ce que la voiture doit savoir de son moteur ; vide si elle garde le sien, simple. curve : couple relatif selon le régime ; thin : part de ce couple sans la pression du turbo ; strain, knock : pied au plancher.
- 182 `static func at(m: Dictionary, what: String, rpm: float) -> float`
- 186 `static func worst(m: Dictionary, rpm: float) -> String`
- 192 `static func break_part(slots: Dictionary, id: String) -> String` : Une pièce lâche en roulant.

## scripts/motor/motor_model.gd (483 lignes)
Moteur de l'établi, pièce par pièce (assets/moteurs, fabriqués par outils/moteurs_pieces.py) : mailles, matières, mouvement, coupe, éclaté. Repère : z vers l'avant (distribution), y vers le haut, le vilebrequin tourne autour de z.
- 58 `static func plans() -> Dictionary`
- 64 `func setup(engine: String) -> void`
- 97 `static func _library(path: String) -> Dictionary`
- 106 `static func shared(mesh: String) -> Mesh` : Pièce commune à tous les moteurs : turbo, radiateur, banc…
- 113 `func bank_frame(index: int) -> Transform3D` : Repère d'une rangée dans le moteur : u vers l'admission, v depuis le plan de joint (comme pose() dans outils/moteurs_haut.py).
- 121 `func _mirror(from: ArrayMesh) -> ArrayMesh` : La pièce de la seconde rangée : celle de la première, vue dans un miroir.
- 139 `func skin(swap: Dictionary, cut: bool) -> ShaderMaterial` : Matière du moteur où certaines en remplacent d'autres : {"forge": "titane", "courroie": [r, v, b]}. cut : celle de la vue en coupe (« coupe » dans swap : couleur de la tranche).
- 176 `static func _four(a: Array) -> Vector4`
- 181 `func dress(n: GeometryInstance3D, swap := {}) -> void` : Habille une pièce : swap change certaines de ses matières.
- 188 `func has(mesh: String) -> bool`
- 192 `func group(slot: String, bank := 0) -> Node3D`
- 206 `func put(slot: String, mesh: String, at := Transform3D.IDENTITY, bank := 0) -> MeshInstance3D` : Pose une maille du moteur dans un emplacement.
- 211 `func fit(slot: String, mesh: String, at := Transform3D.IDENTITY, bank := 0) -> MeshInstance3D` : Pose une pièce commune.
- 215 `func add(slot: String, mesh: Mesh, name_: String, at := Transform3D.IDENTITY, bank := 0) -> MeshInstance3D`
- 226 `func drive(n: Node3D, move: Move, value: Variant = 0) -> Node3D` : Dit à une pièce comment elle bouge quand le vilebrequin tourne.
- 232 `func put_many(slot: String, mesh: String, count: int, bank := 0, moving := true) -> MultiMesh` : La même maille en de nombreux exemplaires, dessinés d'un seul coup.
- 249 `func pieces(slot: String) -> Array[GeometryInstance3D]` : Toutes les pièces d'un emplacement.
- 259 `func clear(slot: String) -> void`
- 266 `func collect() -> void` : Refait la liste de ce qui bouge, après un montage ou un démontage.
- 283 `static func lean(degrees: float) -> Basis` : Repère d'une rangée : v le long des cylindres. angle en degrés, du haut vers la droite.
- 288 `func lift(kind: int, phase: float, alpha: float) -> float` : Levée d'une soupape pour un angle de vilebrequin en degrés.
- 297 `func turn(to: float) -> void` : Tourne le vilebrequin (radians, dans le sens de marche) : tout suit.
- 343 `func _rotor(n: Node3D, index: int, to: float, rest: Basis) -> void` : Rotor : son centre fait le tour de l'excentrique, et il tourne trois fois moins vite que l'arbre.
- 353 `func _valves(alpha: float) -> void`
- 380 `func _pushers(alpha: float) -> void` : Moteurs à un seul arbre : pontets et tiges de culbuteurs.
- 393 `func _phase(cylinder: int) -> float`
- 400 `func slice(planes: Array) -> void` : Vue en coupe : plans donnés par paires (voir moteur.gdshaderinc) ; tableau vide : moteur entier.
- 419 `func _aim(m: ShaderMaterial) -> void`
- 426 `func exit(slot: String, bank := 0) -> Vector3` : Trajet d'une pièce qu'on enlève, en mètres.
- 435 `func rank(k: int) -> float` : Rang des couches d'un moteur à rotors, compté depuis la flasque arrière : le carter du rotor k ; le rotor et ses segments sont un cran devant.
- 440 `func shift(slot: String, k: float) -> void` : Écarte une pièce de sa place : 0 posée, 1 à sa place dans la vue éclatée.
- 446 `func explode(k: float) -> void`
- 458 `func banks(mesh: String) -> Array[String]` : Toutes les mailles d'une même pièce : « culasse » ou « culasse_0 », « culasse_1 » quand il y a deux rangées.
- 467 `func only(mode: String) -> void` : Vues d'essai : « vilo », « train », « sans-a+b », « que-a+b ».
- 481 `func middle() -> Vector3`

## scripts/motor/motor_parts.gd (263 lignes)
Les emplacements d'un moteur et les pièces qu'on peut y monter. after : ce qui doit déjà être en place. vital : sans elle, il ne démarre pas. nm : couple de serrage. gap : jeu à régler au montage. Effets (fx) : un nombre multiplie la valeur du moteur ; une clé finissant par « + » s'y ajoute. Prix pour un quatre cylindres courant.
- 231 `static func slots_of(rotary: bool) -> Array` : Emplacements d'un moteur, dans l'ordre du montage.
- 236 `static func slot(id: String, rotary: bool, diesel: bool) -> Dictionary` : Fiche d'un emplacement, avec ce que ce genre de moteur y change.
- 246 `static func option(id: String, opt: String, rotary: bool, diesel: bool) -> Dictionary` : Fiche d'une pièce : son nom, son prix de base, ses effets.
- 260 `static func little(size: String) -> String` : Le petit turbo qui accompagne un gros, en composé.

## scripts/motor/motor_pipes.gd (378 lignes)
Tuyaux, collecteurs, durites et faisceaux de l'établi, dessinés sur place d'un point à l'autre. Mêmes sommets que assets/moteurs : couleur = (chaleur, lumière, -, numéro de matière), UV = (longueur en mètres, tour).
- 15 `static func table() -> Dictionary`
- 21 `static func number(mat: String) -> int`
- 29 `func empty() -> bool`
- 33 `func mesh() -> ArrayMesh`
- 49 `static func bends(points: Array, radius: float, step := 0.22) -> PackedVector3Array` : Tube cintré : droites et coudes de rayon constant, comme à la cintreuse.
- 83 `static func curve(a: Vector3, da: Vector3, b: Vector3, db: Vector3, pull := 0.5, n := 14) -> PackedVector3Array` : Courbe souple (câble, durite) qui part et arrive dans des directions données.
- 94 `static func smooth(points: Array, n := 7) -> PackedVector3Array` : Ligne passant par tous les points, arrondie (Catmull-Rom).
- 107 `static func length(line: PackedVector3Array) -> float`
- 115 `static func along(line: PackedVector3Array, far: float) -> Array` : Point et direction à une distance donnée le long d'une ligne.
- 127 `static func cut(line: PackedVector3Array, from: float, to: float) -> PackedVector3Array` : Morceau d'une ligne, entre deux distances.
- 141 `func tube(line: PackedVector3Array, radii: Variant, mat: String, sides := 16, heat := [0.0, 0.0], caps := true, light := 1.0) -> void` : Tube le long d'une ligne. radii : un rayon, ou une liste répartie sur la longueur. heat : [au départ, à l'arrivée].
- 180 `static func _at(list: Array, t: float) -> float`
- 186 `func _cap(center: Vector3, way: Vector3, ring: int, sides: int, heat: float, name_: float, light: float) -> void`
- 206 `func turned(at: Vector3, way: Vector3, profile: Array, mat: String, sides := 24, heat := 0.0, spin := 0.0) -> void` : Pièce tournée autour d'un axe : profil [[rayon, hauteur], …] du bas vers le haut. sides = 6 : écrou.
- 234 `func bolt(at: Vector3, way: Vector3, r := 0.006, mat := "zinc_jaune") -> void`
- 240 `func clamp_(at: Vector3, way: Vector3, r: float, mat := "zinc") -> void` : Collier à vis autour d'une durite.
- 250 `func bead(at: Vector3, way: Vector3, r: float, heat := 0.0, mat := "inox") -> void` : Cordon de soudure.
- 254 `func box(center: Vector3, basis: Basis, size: Vector3, mat: String, heat := 0.0) -> void`
- 279 `func flange(at: Vector3, way: Vector3, side: Vector3, half: Vector2, thick: float, hole: float, mat: String, heat: float, bolts: Array, bolt_mat := "bronze") -> void` : Bride plate : contour dans le plan de la face, percée d'un trou peint en sombre ; vis aux points donnés.
- 326 `func ribbon(line: PackedVector3Array, wide: float, thick: float, mat: String) -> void` : Ruban plat (courroie) le long d'une ligne du plan xy, large selon z.
- 351 `func hose(line: PackedVector3Array, r: float, mat := "durite", clamps := true, sides := 16) -> void` : Durite : gonflée aux bouts, serrée par des colliers.
- 361 `func duct(line: PackedVector3Array, r: float, mat: String, sleeve: String, sides := 20, ends := [true, true]) -> void` : Tuyau rigide raccordé aux deux bouts par un manchon souple et ses colliers.
- 376 `func loom(line: PackedVector3Array, r := 0.0055) -> void` : Faisceau de fils dans sa gaine annelée.

## scripts/motor/motor_rig.gd (969 lignes)
Le moteur du joueur sur son banc : chaque pièce choisie à sa place, avec ses tuyaux, ses fils, son usure et sa peinture. show_build() ne refait que ce qui a changé ; turn() et live() l'animent. Les autres pièces dont dépend la forme d'un emplacement : si elles changent, il faut le refaire.
- 29 `func view(mode: String) -> void` : Comment regarder le moteur : « » entier, « coupe » le long des cylindres, « face » à travers le premier, « eclate » pièces écartées.
- 51 `func _open_side() -> Vector3` : De quel côté on ouvre le moteur : perpendiculaire aux cylindres de la rangée de droite, vers l'extérieur ; vers le haut pour un moteur à plat.
- 60 `func _first_z() -> float`
- 65 `func show_build(b: Dictionary) -> Array[String]` : Montre ce moteur-là. Renvoie les emplacements refaits.
- 94 `func _signature(slot: String) -> String`
- 106 `func _age(slot: String) -> void` : Usure et couleur choisie.
- 119 `func mark(slot: String, force: float) -> void` : Fait briller une pièce (0 : normale).
- 126 `func heat_up(force: float) -> void` : Fait rougir ce que traversent les gaz (0 : froid, 1 : à blanc).
- 133 `func live(delta: float, rpm: float, gas_: float, puff: float, fans := true) -> void` : Ce qui ne suit pas le vilebrequin : turbines, ventilateurs, papillon des gaz.
- 149 `func pick(from: Vector3, way: Vector3) -> String` : La pièce sous le regard : emplacement, ou « ».
- 178 `func _rows(slot: String, mesh: String, swap := {}) -> void`
- 184 `func _tilt(bank: int) -> Basis`
- 189 `func _dress_all(slot: String, swap: Dictionary, only := "") -> void`
- 198 `func _layer(slot: String, mesh: String, z: float, order: float, back := false) -> MeshInstance3D` : Une couche d'un moteur à rotors, avec son rang dans la vue éclatée (voir rank) ; back : retournée, face vers l'arrière.
- 206 `func dress(n: GeometryInstance3D, swap := {}) -> void` : Dans la coupe d'un moteur à rotors, chaque pièce a sa teinte : sinon tout se confond.
- 219 `func _chambers() -> void` : Carters des rotors, flasque arrière et flasques du milieu : tout sauf la flasque avant, par où l'on voit et l'on monte le reste.
- 232 `func _put_bloc() -> void`
- 247 `func _put_coussinets() -> void`
- 257 `func _put_vilebrequin() -> void`
- 265 `func _put_bielles() -> void`
- 274 `func _put_pistons() -> void`
- 288 `func _put_segments() -> void`
- 302 `func _put_pompe_huile() -> void`
- 309 `func _put_carter() -> void`
- 339 `func _strap(p: Pipes, a: Vector3, ra: float, b: Vector3, rb: float, wide: float) -> void` : Courroie plate tendue entre deux poulies.
- 356 `func _put_joint() -> void`
- 372 `func _put_culasse() -> void`
- 381 `func _put_goujons() -> void`
- 393 `func _put_soupapes() -> void`
- 411 `func _spin_of(row: Array) -> Basis` : Moteurs en V : le second arbre est mené par engrenages, donc il tourne à l'envers.
- 422 `func _put_cames() -> void`
- 440 `func _put_distribution() -> void`
- 456 `func _put_cache() -> void`
- 463 `func _nozzles() -> Array` : Où se plantent les injecteurs : [pointe, direction, rangée]. Sur des conduits refaits, juste au-dessus de la bride.
- 483 `func _put_injecteurs() -> void`
- 527 `func _carburettor() -> void`
- 541 `func _diesel_nozzles(p: Pipes, rows: Array) -> void`
- 565 `func _rail_side(bank: int) -> float`
- 570 `func _rail_line(bank: int, rows: Array) -> PackedVector3Array` : Rampe commune d'un diesel moderne, à côté des injecteurs.
- 582 `func _pump_seat() -> Transform3D` : Où se fixe la pompe d'injection d'un diesel : [repère, longueur de ligne].
- 588 `func _put_pompe() -> void`
- 637 `func _injection_pump(p: Pipes, o: String) -> void`
- 672 `func _put_allumage() -> void`
- 702 `func _leads(p: Pipes, heads: Array, kind: String) -> void` : Fils de bougies, un par cylindre, du capuchon à l'allumeur ou au bloc de bobines, rangés côte à côte sans se croiser.
- 754 `static func seat_up(way: Vector3) -> bool`
- 758 `static func _nearest(posts: Array, _lane: Vector3, i: int, n: int) -> Array`
- 763 `func _distributor(bank: int) -> Transform3D` : Place de l'allumeur : au bout d'un arbre à cames, ou debout contre le bloc quand l'arbre est dedans.
- 773 `func _glow_plugs(p: Pipes, o: String) -> void`
- 793 `func _put_calculateur() -> void`
- 830 `func _coil_loom(p: Pipes, bank: int, from: Vector3) -> void` : Le faisceau des bobines, le long du couvre-culasse.
- 852 `func _put_poulies() -> void`
- 877 `func _put_refroidissement() -> void`
- 904 `func _put_volant() -> void`
- 932 `func _put_banc() -> void`

## scripts/motor/motor_run.gd (236 lignes)
Un moteur qui tourne pour de bon : régime, pression du turbo, températures, rupteur, et ce qui s'abîme quand on lui en demande trop. Sert à l'établi (accélérer à vide) et au banc de puissance.
- 39 `func _init(build: Dictionary) -> void`
- 45 `func take(build: Dictionary) -> void` : Reprend le moteur après un changement de pièce ou de réglage, sans l'arrêter.
- 53 `func why_not() -> String` : Raison pour laquelle il ne démarrera pas, ou rien.
- 62 `func start() -> bool`
- 69 `func stop() -> void`
- 74 `func limit() -> float`
- 78 `func tick(delta: float) -> void`
- 123 `func _catches() -> bool` : Le moteur prend-il ? Mélange, étincelle et distribution doivent être à peu près justes.
- 128 `func _drag() -> float`
- 133 `func _idle_help(delta: float) -> float` : Au ralenti, un filet d'air tient le régime.
- 146 `func _rough() -> float` : Arbres à cames pointus : il boite au ralenti.
- 150 `func _turbo(delta: float) -> void`
- 168 `func at_launch() -> float`
- 172 `func _heat(delta: float, watts: float) -> void`
- 181 `func _stress(delta: float) -> void` : Use et casse ce qui dépasse ses limites.
- 202 `func wear(id: String, amount: float) -> void`
- 207 `func break_part(id: String) -> void`
- 222 `func _pops(delta: float) -> void` : Pétarades : essence qui finit de brûler dans la ligne quand on lève le pied.

## scripts/motor/motor_sim.gd (287 lignes)
Le calcul d'un vrai moteur : l'air qu'il avale, l'essence, l'étincelle, les frottements, le turbo et ce que ses pièces supportent. « e » est la fiche chiffrée préparée par motor_build.gd (expand) : pièces montées, usure et réglages compris. Unités : régimes en tr/min, pressions en bars absolus (sauf « boost », en plus de l'air), débits en kg/s, couple en Nm. ron : résistance au cliquetis ; dose : air pour un kilo de carburant ; heat : énergie par kilo d'air ; cool : degrés gagnés en s'évaporant.
- 20 `static func at(table: Array, cols: Array, rpm: float) -> float` : Valeur d'un réglage à ce régime, entre les colonnes du tableau.
- 31 `static func breath(tune: float, choke: float, low: float, high: float, lobes: float, rpm: float) -> float` : Part du cylindre qui se remplit selon le régime : maximale là où cames et conduits s'accordent, puis l'air n'a plus le temps d'entrer.
- 45 `static func natural_flow(e: Dictionary, rpm: float) -> float` : Air avalé à pleine charge, sans turbo ni bouchon, en kg/s.
- 50 `static func puff_goal(e: Dictionary, rpm: float, gas: float, now: float) -> float` : Pression que le turbo peut donner quand ce débit le traverse (au-dessus de l'air). now : pression du moment.
- 61 `static func steady_puff(e: Dictionary, rpm: float, gas := 1.0) -> float` : Pression une fois le régime tenu quelques secondes.
- 71 `static func best_spark(e: Dictionary, rpm: float, dense: float) -> float` : Avance qui donne le plus de couple à ce régime.
- 78 `static func margin(e: Dictionary, rpm: float, dense: float, warm: float, lam: float) -> float` : Degrés d'avance en trop, ou en réserve, avant que le mélange s'enflamme tout seul (0 : juste à la limite de l'avance idéale).
- 87 `static func point(e: Dictionary, rpm: float, gas := 1.0, puff := -1.0) -> Dictionary` : Un point de fonctionnement complet. gas : accélérateur de 0 à 1 ; puff : pression du turbo à cet instant (-1 : la calculer).
- 203 `static func strain(e: Dictionary, p: Dictionary, water := 90.0) -> Dictionary` : Efforts rapportés à ce que chaque pièce supporte : au-dessus de 1, elle s'abîme.
- 227 `static func auto_map(e: Dictionary, spare := 2.0) -> Dictionary` : Réglages prudents pour ces pièces : le mélange, puis toute l'avance possible sans cliquetis. spare : degrés gardés en réserve.
- 262 `static func smoke_dose(e: Dictionary, lam: float) -> Array` : Gazole par coup, régime par régime, pour que l'air suffise à tout brûler (lam : 1,28 presque sans fumée).
- 270 `static func sweep(e: Dictionary, from: float, to: float, count := 24) -> Array` : Un passage complet au banc, sans la mise en température : une ligne par régime.
- 277 `static func peaks(rows: Array) -> Dictionary`

## scripts/motor/motor_sound.gd (186 lignes)
Fait entendre un moteur de l'établi : sa voix (motor_voice.gd), le démarreur, le turbo, les détonations, le cliquetis, la casse. follow() à chaque image ; la voix est refaite, dans un autre fil, dès qu'une pièce qui s'entend a changé.
- 26 `func _ready() -> void`
- 35 `func _exit_tree() -> void`
- 39 `func _player(what: AudioStream) -> AudioStreamPlayer3D`
- 52 `func prepare(b: Dictionary, now := false) -> void` : Prépare la voix de ce moteur. now : attendre qu'elle soit prête (essais).
- 65 `func _take(r: Dictionary, made: Dictionary) -> void`
- 77 `func quiet() -> void`
- 88 `func follow(run: RefCounted, b: Dictionary, delta: float) -> void` : run : motor_run.gd ; b : le moteur lui-même.
- 116 `func pop(force: float) -> void`
- 126 `func blow(force: float, flutter: bool) -> void` : Le turbo relâche son air : par sa soupape, ou en repassant à travers la roue si on l'a enlevée.
- 131 `func _shot(p: AudioStreamPlayer3D, db: float, pitch: float) -> void`
- 140 `func _blend(voices: Array[AudioStreamPlayer3D], rpm: float, gain: float) -> void` : Fond les deux boucles voisines du régime.
- 152 `func _play(p: AudioStreamPlayer3D, gain: float, pitch: float) -> void`
- 164 `static func _flutter() -> AudioStreamWAV` : L'air sous pression revient à travers la roue du compresseur, par à-coups de plus en plus lents.
- 179 `static func _top(x: PackedFloat32Array, to: float) -> PackedFloat32Array`

## scripts/motor/motor_specs.gd (196 lignes)
Fiches de vrais moteurs : cotes, puissance et couple annoncés à l'époque. Ni marque ni logo, seulement leur nom de code. ve et rc (remplissage, étranglement) sont calés par tests/_cale_moteurs.gd pour retomber sur ces chiffres.  layout : L en ligne, H à plat, V en V (angle), R à rotors. valves : soupapes par cylindre. cams : arbres à cames par rangée (0 : dans le bloc). bore, stroke, rod (bielle), pitch (entraxe) en mm. ch, nm : [valeur, régime]. red : rupteur. boost : pression du turbo, en bars. air : atmo, turbo, biturbo (deux petits en parallèle) ou sequentiel (l'un après l'autre). hold : couple que supporte le bas moteur d'origine, en Nm. recent : arbres à cames déphasables (il respire bien dès le bas) et essence injectée dans le cylindre (elle le refroidit : moins de cliquetis). lobes : régime où des cames plus pointues prennent le relais (0 : jamais). mass : kilos, moteur habillé. price : d'occasion, complet.
- 173 `static func spec(code: String) -> Dictionary`
- 177 `static func rotary(s: Dictionary) -> bool`
- 181 `static func diesel(s: Dictionary) -> bool`
- 186 `static func count(s: Dictionary) -> int` : Nombre de cylindres, ou de rotors.
- 191 `static func size(s: Dictionary, bore_add := 0.0, stroke_add := 0.0) -> float` : Cylindrée en cm³. Un rotor balaie 654 cm³ à chaque tour de l'arbre : autant qu'un quatre temps deux fois plus gros.

## scripts/motor/motor_stand.gd (382 lignes)
Le banc moteur de Marcel : le moteur du joueur posé sur son bâti. On l'y monte pièce par pièce, on l'y règle, on l'y fait hurler. show_engine() y pose un moteur ; tant que « busy » est faux, il dort et ne coûte presque rien.
- 47 `func _init() -> void`
- 51 `func _ready() -> void`
- 72 `func show_engine(build: Dictionary) -> void` : Pose ce moteur sur le banc (vide : le bâti seul).
- 91 `func refresh() -> void` : Après un changement de pièce ou de réglage.
- 100 `func look(view: String) -> void`
- 106 `func wake(on: bool) -> void` : Ouvre ou ferme l'établi : lampes de travail, moteur vivant ou endormi.
- 117 `func halt() -> void`
- 127 `func turning() -> bool`
- 132 `func start_engine() -> String` : Démarre. Renvoie ce qui l'en empêche, ou rien.
- 143 `func pull() -> void` : Lance un passage au banc, pied au plancher.
- 149 `func _process(delta: float) -> void`
- 165 `func _tick(delta: float) -> void`
- 181 `func _animate(delta: float) -> void`
- 218 `func _effects() -> void`
- 302 `func _light_up(on: bool) -> void` : Hors de l'établi, ses pièces ne portent pas d'ombre : le soleil n'entre pas jusque-là.
- 308 `func _on_blew_off(force: float) -> void`
- 313 `func _on_popped(force: float) -> void`
- 335 `func _on_broke(slot: String) -> void`
- 353 `func _fade(delta: float) -> void`

## scripts/motor/motor_voice.gd (346 lignes)
La voix d'un moteur, fabriquée d'après ses vraies pièces : ordre d'allumage, taille des cylindres, longueur des tubes, arbres à cames, turbo, silencieux. Une fois faite, ce sont de simples boucles à plusieurs régimes : elles ne coûtent rien à jouer. recipe() lit le moteur ; bake() calcule (une seconde environ, dans un autre fil) ; les voix déjà faites sont gardées.
- 21 `static func recipe(b: Dictionary) -> Dictionary` : Tout ce qui change le son, et rien d'autre : deux moteurs de même recette partagent leur voix.
- 33 `static func known(r: Dictionary) -> Dictionary` : Voix déjà faite, ou rien.
- 38 `static func ask(r: Dictionary, wait := false) -> Dictionary` : Demande une voix : la rend si elle est prête, sinon la fabrique dans un autre fil et ne rend rien. Redemander jusqu'à l'avoir.
- 51 `static func _collect(wait: bool) -> void`
- 60 `static func finish() -> void` : Avant de quitter : ne pas laisser un calcul en route.
- 64 `static func keep(r: Dictionary, voice: Dictionary) -> void`
- 73 `static func _hiss() -> PackedFloat32Array`
- 86 `static func bake(r: Dictionary) -> Dictionary` : {"steps": [[régime, boucle en charge, boucle pied levé]…], "pops": [détonations], "loud": force}
- 101 `static func _wav(x: PackedFloat32Array, looped: bool) -> AudioStreamWAV`
- 117 `static func puffs(r: Dictionary, rpm: float) -> Array` : Instants d'arrivée des bouffées à la sortie, en parts de cycle, et leur force.
- 148 `static func loop(r: Dictionary, rpm: float, loaded: bool) -> PackedFloat32Array` : Une boucle de quelques cycles, à ce régime.
- 241 `static func n_of(r: Dictionary) -> int`
- 246 `static func pop(r: Dictionary, seed_: int) -> PackedFloat32Array` : Détonation dans l'échappement : sèche et claquante sans silencieux, étouffée avec.
- 268 `static func _comb(x: PackedFloat32Array, meters: float, back: float, soft: float) -> PackedFloat32Array`
- 282 `static func _pass(x: PackedFloat32Array, a: float, b: float, leak: float, c: float, d: float) -> PackedFloat32Array` : Deux passe-bas (a, b), une fuite vers les aigus, deux passe-haut (c, d).
- 311 `static func _bell(x: PackedFloat32Array, f: float, q: float, gain: float) -> PackedFloat32Array` : Résonance : gain à cette fréquence.
- 339 `static func _level(x: PackedFloat32Array, to: float) -> void`

## scripts/motor/motor_yard.gd (318 lignes)
Les moteurs du joueur : celui qui est sur le banc, ceux qui attendent sur leur palette, les pièces de l'étagère, ce que tout ça vaut, et les records. Tout est rangé dans State.motor : own [moteurs], on (numéro de celui du banc, -1 : aucun), shelf [pièces démontées], best {catégorie: meilleur passage}, expert (sans les zones conseillées), done (moteurs déjà remontés en entier), gift (moteur offert par Marcel).
- 28 `static func book() -> Dictionary`
- 36 `static func own() -> Array`
- 40 `static func shelf() -> Array`
- 45 `static func current() -> Dictionary` : Le moteur posé sur le banc, ou un dictionnaire vide.
- 50 `static func put_on_stand(i: int) -> void`
- 54 `static func add_engine(b: Dictionary, on_stand := true) -> void`
- 60 `static func remove_engine(i: int) -> Dictionary`
- 71 `static func title(b: Dictionary) -> String`
- 79 `static func deal_price(code: String, kind: String) -> int` : Prix d'un moteur au catalogue de Marcel.
- 84 `static func make_deal(code: String, kind: String, luck := RandomNumberGenerator.new()) -> Dictionary` : Un moteur d'occasion : chaque pièce a sa propre usure. Le bloc nu n'a que lui-même.
- 95 `static func worth(b: Dictionary) -> int` : Ce qu'on en tirerait en le revendant : le moteur de base, plus une part de ce qu'on y a mis.
- 102 `static func part_price(b: Dictionary, id: String, part: Dictionary) -> int`
- 107 `static func shelf_value(part: Dictionary) -> int`
- 113 `static func _share(code: String, opt: String) -> float` : Part du prix neuf qu'on retrouve à la revente. Les pièces d'origine d'un moteur courant ne valent presque rien : on en trouve un entier pour le prix d'une culasse.
- 128 `static func spares(b: Dictionary, id: String) -> Array` : Pièces de l'étagère qui vont ici : leurs numéros, la meilleure d'abord.
- 138 `static func common(id: String, opt: String) -> bool`
- 142 `static func store(b: Dictionary, id: String, part: Dictionary) -> void`
- 159 `static func take(i: int) -> Dictionary`
- 167 `static func unmount(b: Dictionary, id: String) -> void` : Retire une pièce du moteur et la pose sur l'étagère. L'huile ou l'eau s'en va avec certaines.
- 179 `static func mount(b: Dictionary, id: String, part: Dictionary) -> void`
- 186 `static func ready_slots(b: Dictionary) -> Array` : Ce qu'on peut monter maintenant, dans l'ordre du montage.
- 191 `static func plan_rest(b: Dictionary, all := true) -> Array` : Ce que Marcel ferait pour finir le montage : [emplacement, numéro sur l'étagère ou -1 s'il faut l'acheter], dans l'ordre. all : même ce qui n'est pas indispensable.
- 212 `static func rest_price(b: Dictionary, rows: Array) -> int`
- 222 `static func do_rest(b: Dictionary, rows: Array) -> void` : Marcel remonte le reste, au bon jeu et au bon serrage.
- 241 `static func classes(b: Dictionary) -> Array` : Catégories où ce moteur concourt.
- 254 `static func note(b: Dictionary, peak: Dictionary) -> Array` : Retient un passage au banc. Renvoie les catégories battues : [catégorie, chevaux d'avant].
- 266 `static func hear(who: String, data: Dictionary) -> float` : Les records d'un ami, reçus par le réseau : on ne garde que ce qui a un sens. Renvoie son nouveau meilleur chiffre s'il vient de le battre, sinon 0.
- 284 `static func ranking(c: String) -> Array` : Classement d'une catégorie, le joueur et ses amis : [nom, chevaux, moteur], le meilleur d'abord. Le joueur s'appelle "".
- 297 `static func note_engine(b: Dictionary, peak: Dictionary, rows: Array) -> bool` : Meilleur passage de ce moteur-là : [chevaux, Nm].
- 308 `static func gift() -> Dictionary` : Celui que Marcel offre : un petit moteur entièrement démonté, toutes ses pièces sur l'étagère. Sur celui-là, sa main-d'œuvre est gratuite.

## scripts/net/car_follower.gd (98 lignes)
Conduit chez moi la voiture d'un ami : entre deux nouvelles, il devine sa trajectoire, puis corrige en douceur. La voiture reste un objet lourd : on peut la pousser, elle nous pousse, et son propriétaire a le dernier mot.
- 18 `func _init(owner: Object) -> void`
- 22 `func receive(s: CarState) -> void`
- 39 `func silence() -> float` : Secondes écoulées depuis la dernière nouvelle.
- 43 `static func _turned(spin: Vector3, seconds: float) -> Quaternion`
- 49 `func guess(hub: Vector3) -> Array` : Où elle devrait être maintenant : [centre de gravité, orientation, vitesse, rotation].
- 62 `func touched() -> void`
- 66 `func drive(car: GameCar, delta: float) -> void`
- 94 `func landed() -> bool` : Vrai une fois : la voiture vient d'être posée quelque part.

## scripts/net/car_state.gd (119 lignes)
Tout ce qu'il faut pour rejouer une voiture chez un ami, en 52 octets : place, vitesse, volant, régime, glisse, feux.
- 37 `static func _small(v: float, unit: float) -> int`
- 41 `static func write(car: GameCar, at: float, is_aboard: bool, is_absent: bool) -> PackedByteArray`
- 78 `static func read(b: PackedByteArray) -> CarState` : Lit un paquet reçu ; nul s'il est abîmé ou farfelu.

## scripts/net/contest.gd (658 lignes)
Une épreuve entre amis : l'un la propose, les autres acceptent, et tout le monde part au même instant. Chacun calcule sa voiture et annonce ce qui lui arrive (arrivée, points, état). Les pilotes sans joueur et les éliminations reviennent à l'arbitre : le plus petit numéro encore dans l'épreuve. S'il s'en va, le suivant prend sa place.
- 48 `func setup(owner: Online) -> void`
- 59 `func propose(id: String, stake: int, even: bool, fill: bool) -> void`
- 78 `func drop() -> void` : Renonce à ce qui était en attente ; une épreuve commencée, elle, continue.
- 89 `func seconds_left() -> int`
- 93 `func coming() -> Array`
- 98 `func start() -> void` : Tout le monde a répondu, ou le chef n'attend plus : la grille est tirée au sort et envoyée.
- 133 `func _cannot(d: Dictionary) -> String` : Ce qui m'empêche de venir ; vide si tout va bien.
- 140 `func _unfit(d: Dictionary) -> String`
- 153 `func _invited(from: int, data: Variant) -> void`
- 178 `func accept() -> void`
- 203 `func refuse(why := "ne vient pas") -> void`
- 211 `func _unhandled_input(event: InputEvent) -> void`
- 224 `func _begin(d: Dictionary) -> void`
- 242 `func _depart(from: int, data: Variant) -> void`
- 276 `func sweep() -> void` : Ma grille est installée : pendant ce temps, quelqu'un a pu partir ou être éliminé.
- 288 `func arrived() -> void` : Ma voiture est sur la grille.
- 293 `func now() -> float`
- 297 `func time_to_go() -> float`
- 301 `func race_time() -> float`
- 305 `func waiting_for() -> String`
- 311 `func my_power(car: GameCar) -> float` : Ma puissance dans cette épreuve : celle de ma voiture, ou la même pour tous.
- 318 `func keeper() -> int`
- 322 `func referee() -> bool`
- 326 `func _racers() -> Array`
- 330 `func _at(k: Variant) -> Race.Racer`
- 337 `func _of(id: int) -> Race.Racer`
- 345 `func ask_out(r: Race.Racer) -> void` : Un coureur ne peut plus continuer : l'arbitre fixe sa place, la même chez tout le monde.
- 355 `func declare(r: Race.Racer) -> void`
- 364 `func judge_gate(gate: int, delta: float) -> void` : Borne franchie par tous sauf un : on laisse arriver les nouvelles, puis le dernier passé est éliminé.
- 382 `func _send(kind: String, data: Variant = null) -> void`
- 390 `func tell(r: Race.Racer, facts: Dictionary) -> void`
- 394 `func tell_pilot_hit(r: Race.Racer, at: Vector3, push: Vector3, strength: float, lost: Array) -> void`
- 398 `func hear(from: int, kind: String, data: Variant) -> void`
- 424 `func _news(from: int, kind: String, data: Variant) -> void`
- 458 `func _owns(id: int, r: Race.Racer) -> bool`
- 463 `func _went(id: int) -> void` : Quelqu'un retourne sur la carte, ou quitte la partie : ses pilotes et l'arbitrage passent au suivant.
- 476 `func gone(id: int) -> void` : Un joueur a quitté la partie entre amis.
- 496 `func cut() -> void` : La connexion est coupée : je finis l'épreuve seul, et ma mise me revient.
- 521 `func leave() -> void` : Je retourne sur la carte : les autres continuent sans moi.
- 532 `func touches(id: int) -> bool` : Ma voiture et la sienne peuvent-elles se toucher ? Pas si l'un est en épreuve et l'autre non, ni pendant un drift.
- 546 `func _physics_process(delta: float) -> void`
- 564 `func _stream() -> void` : Les voitures des pilotes, calculées ici, pour tous les autres.
- 577 `func hear_pilots(from: int, b: PackedByteArray) -> void`
- 591 `func _report() -> void` : Ce qui change en continu : points et état des voitures dont je m'occupe.
- 607 `func _process(delta: float) -> void`
- 631 `static func terms(d: Dictionary) -> String`
- 635 `func _build_panel() -> void`

## scripts/net/lan_scout.gd (101 lignes)
Parties ouvertes à la maison, sur le même réseau : celui qui cherche appelle à la cantonade, les hôtes répondent. Aucun code à taper, et rien ne sort de la maison.
- 20 `func _init() -> void`
- 25 `func answer(card: Callable) -> void` : Hôte : répond à ceux qui cherchent.
- 36 `func search() -> void` : Invité : cherche tant que l'écran est ouvert.
- 46 `func stop() -> void`
- 57 `func _exit_tree() -> void`
- 61 `func _process(delta: float) -> void`

## scripts/net/net_link.gd (625 lignes)
Liaison entre amis : l'un héberge, les autres se connectent à lui (ENet, en UDP) et il relaie. Voie 0 : messages sûrs et dans l'ordre. Voie 1 : positions, une position perdue est simplement oubliée. Voie 2 : horloge commune et temps de réponse. Rien de ce qui arrive n'est exécuté : ce ne sont que des nombres, des textes et des listes, vérifiés ensuite.
- 56 `func _init() -> void`
- 64 `func online() -> bool`
- 68 `func hosting() -> bool`
- 73 `func others() -> Array` : Tous les joueurs présents sauf moi.
- 77 `func ping_of(id: int) -> int`
- 82 `func now() -> float` : Horloge commune à tous les joueurs, en millièmes de seconde.
- 89 `func host(card: Dictionary, wanted := PORT) -> Error` : Ouvre une partie. "wanted" : port déjà connu de la box, à reprendre tel quel.
- 105 `static func free_port(wanted: int, tries := 12) -> int` : Première prise libre à partir de ce numéro ; 0 si aucune.
- 114 `func _plug(local_port: int, peers: int) -> ENetConnection`
- 124 `func join(addresses: Array, pass_key: String, card: Dictionary, patience := WAIT) -> Error` : Appelle un hôte à toutes ses adresses connues à la fois : la première qui répond gagne. Une adresse est un texte, ou [texte, port local à employer, secondes à attendre avant d'appeler].
- 142 `func _dial(delta: float) -> void` : Rappelle sans se lasser : le passage ne s'ouvre parfois qu'au deuxième ou au troisième essai.
- 159 `func _hear_lines() -> void`
- 179 `func knock(address: String) -> void` : Petit paquet vide envoyé depuis le port du jeu : il ouvre le passage dans la box pour celui qui va répondre.
- 185 `func send_from_port(ip: String, to_port: int, bytes: PackedByteArray) -> void`
- 190 `static func split_address(address: String) -> Array`
- 201 `func leave() -> void`
- 209 `func _forget() -> void`
- 238 `func _drop(reason: String) -> void` : Tout s'arrête sans qu'on l'ait demandé.
- 244 `func kick(id: int) -> void` : L'hôte écarte un joueur ; il ne pourra pas revenir dans cette partie.
- 252 `func _exit_tree() -> void`
- 258 `static func pack(to: int, from: int, kind: String, data: Variant) -> PackedByteArray`
- 272 `static func unpack(bytes: PackedByteArray) -> Array`
- 290 `func send(kind: String, data: Variant = null, to := ALL) -> void` : Message sûr. Un invité passe par l'hôte, qui fait suivre.
- 297 `func stream(bytes: PackedByteArray, to := ALL) -> void` : Position ou état qui change sans cesse : le suivant remplacera celui-ci s'il se perd.
- 305 `func _post(bytes: PackedByteArray, to: int, channel: int, flags: int) -> void`
- 313 `func _give(peer: ENetPacketPeer, channel: int, bytes: PackedByteArray, flags: int) -> void` : Une connexion peut se couper entre deux instants : on n'envoie qu'à qui est encore là.
- 318 `func flush() -> void`
- 324 `func update_card(values: Dictionary) -> void` : Ma fiche a changé (nom, personnage) : l'hôte la garde pour ceux qui arriveront plus tard.
- 332 `func _process(delta: float) -> void`
- 382 `func _connected(peer: ENetPacketPeer) -> void`
- 398 `func _disconnected(peer: ENetPacketPeer, code: int) -> void`
- 417 `func _gone(id: int, reason: String) -> void`
- 427 `func _receive(peer: ENetPacketPeer, channel: int, bytes: PackedByteArray) -> void`
- 463 `func _welcome(peer: ENetPacketPeer, bytes: PackedByteArray) -> void` : Un inconnu se présente : même version du jeu, bon laissez-passer, et il reste de la place ?
- 497 `func _forget_ghost(badge: String) -> void` : Il revient après une coupure que je n'avais pas encore remarquée : son ancienne place se libère.
- 505 `func _told(from: int, kind: String, data: Variant) -> void`
- 544 `func _beat() -> void`
- 566 `func _clock(from: int, bytes: PackedByteArray) -> void`
- 601 `func _hold(peer: ENetPacketPeer, channel: int, bytes: PackedByteArray) -> void`
- 612 `func _release_late() -> void`

## scripts/net/net_tidy.gd (166 lignes)
Tout ce qui arrive d'un autre ordinateur passe par ici avant de servir : pièces connues, nombres raisonnables, textes courts. Un message abîmé ou malveillant donne au pire une voiture banale.
- 9 `static func same(v: Variant, wanted: String) -> bool`
- 13 `static func number(v: Variant, low: float, high: float, fallback := 0.0) -> float`
- 19 `static func whole(v: Variant, low: int, high: int, fallback := 0) -> int`
- 23 `static func yes(v: Variant) -> bool`
- 28 `static func text(v: Variant, most: int, fallback := "") -> String` : Texte sur une ligne, sans caractères de commande.
- 39 `static func player_name(v: Variant) -> String`
- 43 `static func color(v: Variant, fallback: Color) -> Color`
- 51 `static func point(v: Variant, most := 4000.0) -> Vector3`
- 58 `static func numbers(v: Variant, most: int, low: float, high: float) -> Array` : Liste de nombres bornés, au plus "most".
- 68 `static func car_id(v: Variant) -> String`
- 72 `static func slots(id: String, v: Variant) -> Dictionary`
- 90 `static func stickers(v: Variant) -> Array`
- 104 `static func look(id: String, v: Variant) -> Dictionary`
- 133 `static func impacts(v: Variant) -> Array`
- 153 `static func person(v: Variant) -> Dictionary`

## scripts/net/online.gd (653 lignes)
La partie entre amis : ouvrir ou rejoindre, dire ce que je fais, montrer ce que font les autres. Chacun garde sa sauvegarde, son argent et ses pièces ; le monde, l'heure et le temps qu'il fait sont partagés. Chaque ordinateur calcule sa propre voiture ; celles des amis suivent (voir CarFollower).
- 47 `func _init() -> void`
- 53 `func setup(owner: Node) -> void`
- 77 `func active() -> bool`
- 81 `func hosting() -> bool`
- 85 `func guest() -> bool`
- 89 `func code() -> String`
- 93 `func name_of(id: int) -> String`
- 99 `static func color_of(id: int) -> Color`
- 103 `func _card() -> Dictionary`
- 111 `func _share_homes() -> void` : Chacun la sienne. Tout le monde a les mêmes fiches et fait le même calcul : dans l'ordre d'arrivée, chacun garde sa maison ; si elle est déjà prise, il reçoit la première libre, le temps de la partie.
- 133 `static func home_of(card: Dictionary) -> int`
- 139 `func neighbours() -> Dictionary` : Maisons des amis : numéro -> nom.
- 149 `func open() -> void`
- 157 `func _on_probed(port: int) -> void`
- 168 `func call_code(typed: String) -> void`
- 182 `func call_room(room: Dictionary) -> void` : Partie trouvée à la maison, sur le même réseau.
- 193 `func quit() -> void`
- 203 `func _reset() -> void` : Remet tout à zéro, sans rien annoncer.
- 219 `func _give_up(reason: String) -> void`
- 225 `func _on_failed(reason: String) -> void`
- 236 `func _on_opened() -> void`
- 253 `func _on_closed(reason: String) -> void`
- 281 `func _call_again() -> void`
- 290 `func _dial_last() -> void`
- 298 `func _alone(text: String) -> void`
- 307 `func _on_player_in(id: int) -> void`
- 323 `func _on_player_out(id: int, reason: String) -> void`
- 336 `func _remove(id: int) -> void`
- 345 `func car_came(car: GameCar) -> void` : La voiture d'un ami entre dans le monde ou en sort : passants et circulation doivent la voir.
- 349 `func car_gone(car: GameCar) -> void`
- 353 `func friend_cars() -> Array`
- 362 `func tell_bench() -> void` : Un record au banc de puissance : les amis présents l'apprennent.
- 367 `func _hear_bench(p: RemotePlayer, data: Variant) -> void`
- 377 `func _introduce(id: int) -> void` : Tout ce qu'un nouveau venu doit savoir de moi.
- 390 `static func _plain(slots: Dictionary) -> Dictionary` : Les pièces d'une voiture sans le détail d'un moteur construit à l'établi : les amis n'en ont pas besoin pour la voir rouler.
- 399 `func _my_car() -> Dictionary`
- 406 `func _physics_process(delta: float) -> void`
- 435 `func _process(delta: float) -> void`
- 453 `func _share_changes() -> void` : Pièces, peinture, bosses : on n'envoie que ce qui a changé, au plus quatre fois par seconde.
- 486 `static func _mark(v: Variant) -> int` : Empreinte d'une valeur, insensible à l'usure minuscule de chaque seconde.
- 503 `func tell_hit(at: Vector3, push: Vector3, strength: float, lost: Array) -> void` : Choc : les amis le voient et l'entendent tout de suite ; la tôle froissée suit.
- 509 `func greet() -> void`
- 515 `func say(text: String) -> void` : Une phrase pour tout le monde.
- 524 `func _act_of(a: PlayerAvatar) -> int` : Ce que je fais à pied, en un octet (voir Moves.replay).
- 532 `func _calm(id: int) -> bool` : Six messages en cinq secondes, pas plus : personne ne noie l'écran des autres.
- 544 `func _my_sky() -> Dictionary`
- 549 `func _share_sky(delta: float) -> void`
- 558 `func sky_now() -> void`
- 562 `func _set_sky(d: Dictionary) -> void`
- 590 `func _on_state(from: int, bytes: PackedByteArray) -> void`
- 607 `func _on_message(from: int, kind: String, data: Variant) -> void`

## scripts/net/remote_player.gd (345 lignes)
Un ami dans la partie : sa voiture, lui-même au volant ou à pied, et son nom au-dessus de lui. Une couleur par joueur, loin de l'orangé qui veut dire « toi » dans le jeu.
- 44 `func setup(owner: Online, number: int, card: Dictionary) -> void`
- 52 `func rename(card: Dictionary) -> void`
- 57 `func place() -> Vector3` : Où il se trouve, en voiture ou à pied.
- 63 `func here() -> bool`
- 67 `func speed() -> float`
- 74 `func describe(d: Dictionary) -> void` : Sa voiture : modèle, pièces, peinture, bosses. Seules les parties qui ont changé arrivent.
- 96 `func _build(model: String, d: Dictionary) -> void`
- 117 `func dress(d: Dictionary) -> void`
- 132 `func _seat() -> void` : Assoit son personnage au volant de sa voiture.
- 147 `func _begin_entry(getting_in: bool) -> void` : Il monte ou descend : son conducteur fait les gestes, ses portières suivent les siennes.
- 159 `func hear_car(bytes: PackedByteArray) -> void`
- 179 `func _make_room() -> void` : Sa voiture vient d'apparaître, peut-être là où est garée la mienne.
- 186 `static func write_walk(at: float, where: Vector3, heading: float, pace: float, act := 0) -> PackedByteArray`
- 199 `func hear_walk(b: PackedByteArray) -> void`
- 215 `func hit(d: Variant) -> void`
- 222 `func open_doors(d: Variant) -> void`
- 230 `func wave() -> void`
- 237 `func _physics_process(_delta: float) -> void`
- 255 `func _overlaps(mine: GameCar, margin: float) -> bool`
- 268 `func _process(delta: float) -> void`
- 280 `func _walk(delta: float) -> void` : À pied : entre deux positions reçues, un peu en retard pour toujours savoir où il va.
- 324 `func shown() -> bool`
- 329 `func top() -> Vector3` : Juste au-dessus de sa tête ou de son toit.
- 336 `func note() -> String` : Ce qu'il vient de dire, ou ce qu'il fait quand il ne tient ni le volant ni ses jambes.
- 342 `func say(text: String) -> void`

## scripts/net/rendezvous.gd (597 lignes)
Fait se rencontrer deux box Internet grâce au code de la partie. Le jeu, lui, circule ensuite en direct entre joueurs. 1. Chacun demande à un service public (STUN) sous quelle adresse Internet sa box le montre. 2. L'hôte demande aussi à sa box d'ouvrir un port le temps de la partie (UPnP), si elle l'accepte. 3. Les adresses, chiffrées avec le code, sont déposées sur un service de messages gratuit (ntfy.sh) : sans le code, elles sont illisibles, et il les oublie au bout de quelques heures. 4. Les deux côtés s'appellent en même temps : chaque box croit alors que c'est elle qui a téléphoné.
- 68 `func _init() -> void`
- 73 `static func service() -> String` : Adresse du service de messages (les essais le remplacent par un faux).
- 78 `static func new_code() -> String`
- 86 `static func tidy(text: String) -> String` : Ce que le joueur a tapé, mis au propre ; "" si ça ne peut pas être un code.
- 94 `static func pretty(text: String) -> String`
- 99 `func _derive() -> void` : Du code naissent l'endroit du rendez-vous, la clé qui chiffre, celle qui signe et le laissez-passer.
- 104 `func pass_key() -> String` : Laissez-passer demandé par l'hôte à ceux qui se présentent ; vide sur le réseau local, où il n'y a pas de code.
- 111 `func open_room(wanted: int, known_code := "") -> void` : Prépare une partie : le port est sondé, puis rendu au jeu (signal probed) ; le code marche au signal published.
- 121 `func call_room(room_code: String) -> void`
- 132 `func second_try() -> bool` : Personne n'a répondu : nouvelle prise, nouvelle annonce, et cette fois on frappe le premier (voir calls_for). Renvoie faux quand tout a été essayé.
- 141 `func _start_probe(wanted: int) -> void`
- 172 `static func _has_ipv6() -> bool`
- 179 `static func _question() -> PackedByteArray`
- 186 `static func _answer(b: PackedByteArray) -> String` : Réponse d'un service STUN : l'adresse sous laquelle il nous a vus, ou "".
- 212 `func _probe(delta: float) -> void`
- 247 `func _probe_over() -> void`
- 275 `static func local_addresses() -> Array` : Adresses de cet ordinateur sur son réseau, celles d'un réseau privé virtuel comprises.
- 288 `func _open_box(p: int) -> Dictionary`
- 303 `func _box_answered() -> void`
- 319 `static func is_public(ip: String) -> bool`
- 329 `func _close_box() -> void` : Referme le port de la box. Appelé à la fin de la partie, et au plus tard quand le jeu se ferme.
- 343 `func _post(d: Dictionary, done: Callable) -> void`
- 361 `func _publish() -> void`
- 388 `func _look_up() -> void` : L'invité lit ce que l'hôte a déposé sous ce code.
- 430 `func _letter(line: String) -> Dictionary` : Une ligne du service : le message déposé, déchiffré ; vide si elle ne nous concerne pas.
- 438 `static func clean_addresses(list: Variant, most := 4) -> Array`
- 450 `func calls_for(theirs: Variant) -> Array` : Comment joindre l'hôte : à la maison, par sa box, ou par le passage percé avec le bon port local. Pour ce passage, l'hôte doit frapper le premier : une box qui reçoit un inconnu avant d'avoir appelé elle-même peut changer de port, et celui de l'hôte sert à tout le monde. Au second tour, on inverse.
- 465 `func _listen() -> void` : L'hôte garde la ligne ouverte : chaque ami qui arrive y dépose ses adresses.
- 515 `func _hang_up(wait: float) -> void`
- 524 `func _process(delta: float) -> void`
- 572 `func close() -> void` : Fin du rendez-vous : l'hôte prévient que le code ne vaut plus rien et referme sa box.
- 593 `func _exit_tree() -> void`

## scripts/net/traffic_share.gd (343 lignes)
La circulation entre amis : chaque voiture est conduite par un seul ordinateur, les autres la voient passer. Celui qui la touche la prend en main (« epoch » compte les changements de main ; à égalité, le plus petit numéro gagne). Celui qui s'éloigne la confie à un ami resté près d'elle.
- 24 `func setup(owner: Online, what: Traffic, garaged: StreetCars) -> void`
- 33 `func active() -> bool`
- 38 `func coming() -> int` : Voitures d'un ami que je suis en train de préparer : elles comptent déjà dans la circulation.
- 42 `func new_tag() -> int`
- 48 `func begin() -> void` : La partie commence : mes voitures prennent un numéro à moi.
- 56 `func end() -> void` : La partie s'arrête : je garde celles qui roulent autour de moi.
- 64 `func left(id: int) -> void` : Un ami s'en va : ses voitures passent à celui qui en est le plus près.
- 70 `func _nearest(at: Vector3, except := 0) -> int`
- 82 `func take(c: TrafficCar) -> void` : Je prends cette voiture en main, là où elle est.
- 91 `func give(c: TrafficCar) -> bool` : Je m'éloigne : un ami en est-il assez près pour la prendre ? Sinon elle disparaît.
- 106 `func given(from: int, data: Variant) -> void`
- 114 `func dented(from: int, data: Variant) -> void`
- 124 `func tell_dents(c: TrafficCar) -> void`
- 129 `func _find(tag: int) -> TrafficCar`
- 138 `func _physics_process(_delta: float) -> void`
- 149 `func _process(delta: float) -> void`
- 156 `func _send() -> void`
- 185 `static func _write_pose(b: PackedByteArray, at: int, t: Transform3D) -> void` : Place et orientation sur 18 octets.
- 192 `static func _read_pose(b: PackedByteArray, at: int) -> Transform3D`
- 203 `static func newer(a: int, b: int) -> bool`
- 208 `func hear(from: int, b: PackedByteArray) -> void`
- 252 `func _dress(cast: int, t: Transform3D) -> TrafficCar` : Une voiture d'un ami arrive près de moi : il me faut la même, sinon je la fabrique et elle apparaîtra au message suivant.
- 274 `func free_to_take(c: TrafficCar) -> bool` : Je la touche : puis-je la reprendre ? Pas si on vient de me la prendre, sinon elle passerait de main en main sans fin.
- 279 `func follow(c: TrafficCar, delta: float) -> bool` : Fait avancer chez moi une voiture conduite par un ami. Renvoie faux quand il n'en parle plus.
- 302 `func _send_street() -> void`
- 313 `func hear_street(b: PackedByteArray) -> void`
- 318 `func _on_street_settled(index: int) -> void`
- 323 `func _street_row(index: int) -> Array`
- 328 `func street_settled(data: Variant) -> void`
- 339 `func introduce(id: int) -> void` : À un nouveau venu : les voitures garées qui ont été bousculées.

## scripts/people/driving.gd (456 lignes)
Quelqu'un au volant. Cherche d'abord comment il s'assoit dans cette voiture selon sa taille et sa corpulence (avancé, redressé ou tassé : les pieds au plancher, la tête sous le toit, les mains au volant), puis suit la conduite : pédales, volant, levier de vitesses, virages et freinages.
- 37 `func _init(person: Humanoid, model: CarModel, driven: GameCar = null) -> void`
- 61 `static func settle(c: Cockpit, b: Dictionary, tall: float, fat: float) -> Dictionary` : Cherche la meilleure assise : [taille, avancée, dossier, dos rond, tête penchée, enfoncement], par petites retouches.
- 102 `static func _read(list: Array, at: float) -> float` : Valeur lue entre des mesures régulières.
- 108 `static func _seat(c: Cockpit, b: Dictionary, place: Dictionary, s: Array, fat: float) -> Dictionary` : Place des articulations pour des réglages donnés (hauteur, profondeur), dans le repère de la voiture.
- 139 `static func _worth(c: Cockpit, b: Dictionary, place: Dictionary, s: Array, tall: float, fat: float) -> float`
- 188 `func _on_pad(pad: Vector3, yaw: float) -> Transform3D` : Pied sur une pédale : talon au plancher, plante sur la face de la pédale. Reculé tant qu'il touche quelque chose.
- 196 `func _at_rest() -> Transform3D` : Pied gauche au repos : à plat sur le tablier s'il est à portée, sinon à plat sur le plancher.
- 213 `func _clear(at_x: float, pitch: float, heel: float, yaw: float) -> Transform3D` : Pose le talon et recule le pied jusqu'à ce que la semelle et le bout de la chaussure soient libres.
- 230 `func _settled(side: int, foot: Transform3D) -> Transform3D` : Monte ou descend le pied jusqu'à ce que sa chaussure touche juste le plancher.
- 247 `func _within(side: int, foot: Transform3D) -> Transform3D` : Ramène le pied à portée de jambe : un talon posé au plancher vaut mieux qu'un pied en l'air sur la pédale.
- 259 `func _raised(pose: Transform3D, angle: float) -> Transform3D` : Même appui, la pointe relevée autour du talon.
- 266 `func _between(a: Transform3D, b: Transform3D, t: float) -> Transform3D` : Va d'une pédale à l'autre en levant un peu le pied.
- 273 `func _spread(side: int, foot: Transform3D, plump: float) -> float` : Écartement du genou (0 : droit devant) qui laisse la jante passer entre les cuisses.
- 300 `func _knee(side: int, foot: Transform3D, spread: float) -> Vector3` : Point vers lequel plie le genou, plus ou moins écarté.
- 305 `func _limb(side: int, foot: Transform3D, s: float) -> Array` : Hanche, genou et cheville.
- 328 `func rim_hand(angle: float) -> Transform3D` : Main posée sur la jante, à un angle donné (0 : à droite, PI : à gauche).
- 338 `func _reach(side: int, lift: float) -> Transform3D` : Main sur la jante, ramenée vers 9 h 15 tant que le bras est trop court pour monter plus haut.
- 354 `static func _slide(turn: float, up: float, down: float) -> float` : Course de la main : suit la jante, puis la laisse glisser.
- 359 `func lever_hand() -> Transform3D`
- 367 `func _watch(delta: float) -> void` : Lit ce que fait la voiture.
- 392 `func update(delta: float) -> void` : Cibles de l'image : à donner au modificateur (Posture.before).
- 398 `func pose() -> void`
- 437 `func look_after(delta: float) -> void` : De loin, la posture reste figée : elle ne coûte plus rien.
- 451 `func place() -> void` : Place le personnage et son modificateur dans la voiture.

## scripts/people/face_life.gd (221 lignes)
Visage vivant : les yeux se posent sur ce que la personne regarde, une expression peut passer, et la bouche suit la parole. De près seulement. De combien bougent les curseurs du visage pour chaque expression.
- 51 `func _init() -> void`
- 57 `func setup(body: Node3D, skeleton: Skeleton3D, turn: Humanoid.HeadTurn) -> void` : À rappeler chaque fois que le personnage est reconstruit.
- 87 `func rest_here() -> void` : Le visage tel que les curseurs viennent de le régler : c'est là que reviennent les expressions. Celle en cours reste par-dessus.
- 100 `func feel(nom: String, seconds: float) -> void` : Une expression pendant « seconds », puis le visage revient au repos.
- 111 `func worn(which: int) -> float` : Ce que l'expression demande à la bouche ou au sourire (MOUTH, SMILE).
- 116 `func watch(point: Vector3) -> void` : Les yeux se posent sur ce point du monde, tant qu'on continue à le demander.
- 124 `func speak(delta: float) -> float` : Ouverture de la bouche en parlant : des syllabes inégales, puis un silence pour respirer.
- 143 `func _process(delta: float) -> void`
- 157 `func _look(delta: float) -> void`
- 171 `func _choose(fixed: bool) -> void` : Prochaine saccade. Face à quelqu'un : d'un œil à l'autre, parfois la bouche, et de temps en temps ailleurs, surtout en parlant.
- 188 `func _toward_point() -> Vector2` : Ce que la tête n'a pas encore rattrapé, les yeux le font.
- 201 `func _wear(delta: float) -> void`

## scripts/people/gait.gd (318 lignes)
À pied : marche, course et arrêts captés sur de vraies personnes, corrigés pour que les pieds restent plantés là où ils se posent (arrêts, demi-tours, pentes, trottoirs), que le corps penche dans les virages, et que sauts, franchissements et gestes se jouent par-dessus.
- 52 `func _init(person: Humanoid) -> void`
- 61 `func perform(m: Motion, fade_in := 0.12, fade_out := 0.22, looping := false, holding := false) -> void` : Joue un mouvement. « place » : repère fixe dans le monde (obstacle), sinon le personnage.
- 78 `func perform_at(m: Motion, place: Transform3D, fade_in := 0.10, fade_out := 0.18) -> void`
- 85 `func finish(fade := -1.0) -> void` : Rend la main à la marche.
- 92 `func link(from: Array, at: Transform3D, seconds: float) -> void` : Part d'une pose lue ailleurs (un autre mouvement, le siège d'une voiture) et la quitte en douceur.
- 101 `func gesture(what: String, seconds: float) -> void` : Geste de travail, pendant « seconds » ou jusqu'à ce qu'on l'arrête. Les pieds restent plantés.
- 115 `func drop() -> void` : Oublie tout (il s'assoit au volant).
- 124 `func busy() -> bool`
- 128 `func _wake() -> void`
- 134 `func rest() -> void` : Le modificateur s'endort quand il n'a rien à corriger.
- 141 `func feel(delta: float) -> void` : Vitesse au sol, à chaque pas : sert à pencher le corps.
- 160 `func pose(delta: float) -> void`
- 195 `static func moved(from: Array, by: Transform3D) -> Array` : Une pose lue dans un autre repère.
- 210 `func _play_fixed(t: float) -> void` : Mouvement posé sur un repère du monde : tout le corps y passe.
- 216 `func _play_over(t: float) -> void` : Mouvement dans le repère du personnage. Les pieds absents du mouvement restent plantés.
- 230 `func _plant(delta: float) -> void` : Pieds plantés, bassin abaissé au besoin, corps penché.

## scripts/people/hair_cards.gd (100 lignes)
Mèches de cheveux, barbe, sourcils et cils : de fins rubans plantés dans la peau, fabriqués par outils/cheveux.py. Un fichier par coiffure, chargé à la demande. De près, les mèches ; au loin, l'ancienne coque peinte, plus légère. Distances (m) selon la qualité, d'Ultra à Mobile : mèches fines, mèches moyennes, mèches en plus, poils du visage.
- 21 `static func temporal() -> bool` : MetalFX lisse l'image dans le temps : la transparence y est tramée. Ailleurs, elle se règle par échantillons (MSAA).
- 25 `static func parts(file: String, folder := DIR) -> Dictionary`
- 39 `static func _add(skeleton: Skeleton3D, source: Array, title: String, material: Material) -> MeshInstance3D`
- 52 `static func gear(skeleton: Skeleton3D, gender: String, wanted: Array) -> void` : Pièces rangées à part (combinaison de pilote, casque : outils/pilote.py) : ajoute au squelette celles qu'on veut garder.
- 61 `static func plant(skeleton: Skeleton3D, gender: String, style: String, brows: int, beard: int, hair: Material, face: Material) -> void` : Plante les mèches sur un personnage. « style » : nom de la coiffure (vide : crâne rasé).
- 79 `static func set_ranges(skeleton: Skeleton3D, level: int, zoom := 1.0) -> void` : Règle les distances. « zoom » : combien de fois plus loin on garde les détails (gros plans au téléobjectif).

## scripts/people/humanoid.gd (786 lignes)
Personnage réaliste (MakeHuman), animé par des mouvements captés sur de vraies personnes (base Carnegie Mellon). Il regarde vers -Z. Fabriqué par outils/make_people.py.
- 204 `static func known(who: String) -> Dictionary` : Apparence d'une personne connue, en gros plan possible.
- 209 `static func random_look() -> Dictionary`
- 226 `static func random_shapes(spread: float, age := 0.0) -> Dictionary` : Visage et silhouette au hasard : la plupart des gens sont proches de la moyenne.
- 236 `static func anim_speed(gender: String, clip: String) -> float`
- 246 `static func _texture(name: String) -> Texture2D`
- 250 `static func _base(albedo: String, rough: float, tint := Color.WHITE) -> StandardMaterial3D`
- 260 `static func _cutout(m: StandardMaterial3D, soft: bool) -> void`
- 269 `static func _shader(name: String, textures: Dictionary, values: Dictionary) -> ShaderMaterial`
- 281 `static func _density(gender: String, outfit: String, low: bool) -> float` : Mètres de tissu par unité de texture, mesurés à la fabrication.
- 290 `static func _material(role: String, gender: String, look: Dictionary, outfit: String) -> Material`
- 405 `static func _leather(colour: Color) -> Color` : Le cuir se teint plus sourd qu'un tissu : noir, brun, bordeaux, camel…
- 410 `static func racer(look: Dictionary, colour := -1, raised := false) -> Dictionary` : Habille quelqu'un en pilote : combinaison à sa couleur (TOPS), casque intégral, visière fermée ou relevée.
- 418 `static func age_of(look: Dictionary) -> float`
- 423 `static func _stubble(gender: String, look: Dictionary) -> String` : Poils dessinés sur la peau : barbe, ou cheveux très courts sous une casquette ou un crâne rasé.
- 432 `func build(look: Dictionary) -> void`
- 519 `func reshape(look: Dictionary) -> void` : Applique les curseurs du visage et du corps, sans rien reconstruire.
- 542 `func _ready() -> void`
- 547 `func set_quality(level: int) -> void` : Finesse des cheveux, du visage et du corps selon la qualité choisie.
- 556 `func close_up(zoom := 3.0) -> void` : Gros plan (éditeur de personnage, cinématique) : les détails restent, même vus de loin au téléobjectif.
- 562 `func expression(nom: String, seconds := 2.5) -> void` : Une expression passe sur le visage : « concentre », « etonne », « content », « inquiet », « serieux » ou « amuse » (voir FaceLife.FEELINGS).
- 570 `func _process(delta: float) -> void` : Clignements, lèvres qui bougent en parlant, sourire. Seulement de près : au-delà on ne le voit pas.
- 607 `func drive(model: CarModel, car: GameCar = null) -> void` : Assis au volant de cette voiture, dont il est l'enfant : pieds aux pédales, mains sur le volant, tête sous le toit. Avec « car », il suit la conduite image par image ; sinon la pose est calculée une fois et ne coûte plus rien.
- 627 `func eye_position() -> Vector3` : Position des yeux (repère du personnage).
- 634 `func posture() -> Posture`
- 639 `func fit_shoes() -> void` : Mesure la chaussure portée avec les formes de ce corps-là : les pieds se posent exactement dessus.
- 646 `func skeleton() -> Skeleton3D`
- 650 `func gender() -> String`
- 655 `func resize(size: float) -> void` : Échelle du corps, sans toucher au personnage lui-même.
- 662 `func eye_height() -> float` : Hauteur des yeux debout, selon le sexe et la taille.
- 666 `func wave() -> void`
- 675 `func talk(seconds: float) -> void`
- 686 `func gesture(kind: String, seconds := 0.0) -> void` : Geste de travail, joué jusqu'à stop_gesture() ou pendant « seconds » : « porter » (un objet dans les bras, en marchant aussi), « accroupi » (à genoux devant une roue), « penche » (les mains dans un moteur), « frotter » (éponge ou chiffon), « ramasser » (une fois, au sol), « pousser » (une voiture, un chariot), « arroser » (jet ou extincteur).
- 695 `func stop_gesture() -> void`
- 703 `func _show_phone(on: bool) -> void` : Le téléphone, dans la main droite, l'écran vers le visage.
- 723 `func animate(speed: float, delta: float) -> void`
- 754 `func leading_foot() -> int` : Pied qui passe devant en ce moment, pour partir du bon pied dans un saut.
- 761 `func land_on(foot: int) -> void` : Reprend la course juste après la pose de ce pied.
- 766 `func look_toward(world_point: Vector3, delta: float) -> void`
- 781 `func stand_still() -> void` : Pose calme et droite, pour l'éditeur de personnage.

## scripts/people/motion.gd (146 lignes)
Mouvement réglé à la main : chaque partie du corps passe par des positions à des instants donnés, reliées en douceur. Une partie absente reste à l'animation captée. Joué par-dessus elle, à travers Posture.  Parties : « bassin » [x, y, z, penché en avant, tourné à gauche, penché à gauche], « dos » [penché, tourné, penché de côté], « tete » [baissée, tournée à gauche], « pied_g » et « pied_d » [x, y, z, pointe levée, pointe à gauche] (semelle sous la cheville), « main_g » et « main_d » [x, y, z, doigts levés, doigts vers la gauche, paume tournée], « genou_g », « coude_g »… [x, y, z] : point vers lequel plie l'articulation, « prise_g » et « prise_d » [doigts fermés]. Avant = -Z, gauche = -X. Mètres pour un homme de taille moyenne (« unit » met à l'échelle), angles en radians.
- 18 `static func of(score: Dictionary) -> Motion`
- 26 `func key(part: String, t: float, v: Array) -> void`
- 34 `func at(part: String, t: float) -> Array` : Valeurs d'une partie à un instant : courbe douce, à plat entre deux positions égales.
- 59 `func turn_at(part: String, t: float) -> Basis` : Orientation d'un pied ou d'une main (à partir de la quatrième valeur), par le plus court chemin.
- 72 `static func _turned(v: Array) -> Basis`
- 77 `func mirrored() -> Motion` : Le même mouvement vu dans un miroir : l'autre portière.
- 92 `static func _pace(keys: Array, i: int, n: int) -> float` : Vitesse de passage à une position : nulle aux bouts et aux demi-tours, pour ne jamais dépasser.
- 102 `static func turned(pitch: float, yaw: float, roll := 0.0) -> Basis`
- 107 `func play(rig: Posture, t: float, w := 1.0, unit := 1.0) -> void` : Pose le corps à cet instant. « unit » : taille du personnage par rapport au modèle ; « w » : part du mouvement.

## scripts/people/moves.gd (246 lignes)
Mouvements réglés à la main (voir Motion) : saut, réception, franchissement d'un obstacle, et gestes de travail. Pose symétrique : les valeurs de gauche, puis leur reflet à droite.
- 11 `static func _both(m: Motion, part: String, keys: Array) -> void` : Pose symétrique : les valeurs de gauche, puis leur reflet à droite.
- 17 `static func mirror(part: String, v: Array) -> Array`
- 40 `static func crouch() -> Motion` : Appel : jambes fléchies, bras en arrière.
- 50 `static func hop() -> Motion` : Envol sur place : extension, genoux ramenés, jambes tendues vers le sol.
- 63 `static func stride(lead: int) -> Motion` : Saut en courant : grande foulée, bras opposés. « lead » : pied qui part devant.
- 86 `static func land(deep: float, moving: bool) -> Motion` : Réception fléchie : « deep » de 0 (petit saut) à 1 (grande chute).
- 102 `static func climb(h: float, z0: float, u: float) -> Motion` : Monte sur un obstacle de hauteur h en s'aidant des mains. Repère : l'arête (dessus en y = 0, obstacle vers -Z). « racine » : où se trouve le personnage. u : sa taille par rapport au modèle ; z0 : sa distance au départ.
- 118 `static func vault(h: float, z0: float, d: float, low: float, u: float) -> Motion` : Passe par-dessus un obstacle étroit : main gauche en appui, jambes sur le côté. d : épaisseur ; low : hauteur du sol derrière.
- 134 `static func crawl() -> Motion` : Se relève après s'être extrait en rampant : à plat ventre, à quatre pattes, puis debout.
- 149 `static func replay(h: Humanoid, code: int) -> void` : Rejoue ce que fait un joueur à pied : 1 saut, 2-3 grand saut, 4 réception, 5 se relève, 10+ gestes, 30-31 portière (voir RemotePlayer), 40+ grimpe, 80+ passe par-dessus (hauteur en vingtièmes de mètre). Autre chose : rien.
- 178 `static func gesture(kind: String) -> Array` : [mouvement, en boucle ?, tenir la dernière position ?]
- 184 `static func _gesture(kind: String) -> Array`

## scripts/people/npc.gd (191 lignes)
PNJ : passant qui se promène (avec pauses et réflexes) ou personnage à son poste.
- 33 `func setup(look: Dictionary, title := "") -> void`
- 53 `func start_at(i: int) -> void`
- 58 `func pause_for(seconds: float) -> void`
- 63 `func converse(seconds: float, mood := "") -> void` : Répond quand on lui parle : se tourne vers le joueur, fait des gestes, et son visage dit son humeur (voir FaceLife.FEELINGS).
- 71 `func _end_chat() -> void`
- 79 `func _meet() -> void` : Deux passants qui se croisent s'arrêtent parfois pour discuter.
- 99 `func _danger() -> Node3D`
- 112 `func _process(delta: float) -> void`

## scripts/people/player_avatar.gd (363 lignes)
Le joueur à pied : marche, course, saut, franchissement d'un obstacle en s'aidant des mains. Un script peut aussi le conduire (go_to, go_along, jump) : montée en voiture, scène de film, fuite.
- 39 `func _ready() -> void`
- 52 `func setup(look: Dictionary) -> void`
- 62 `func set_active(on: bool) -> void`
- 81 `func go_to(point: Vector3, running := false, seconds := 6.0) -> void` : Va jusqu'à ce point, en marchant ou en courant ; émet « arrived ». Le joueur qui touche au stick reprend la main.
- 85 `func go_along(points: Array[Vector3], running := false, seconds := 6.0) -> void`
- 91 `func going() -> bool`
- 95 `func stop(how := GAVE_UP) -> void`
- 102 `func jump() -> void` : Saute, ou franchit l'obstacle qui est devant.
- 107 `func crawl_out() -> void` : Se relève après s'être extrait d'une voiture retournée.
- 116 `func _physics_process(delta: float) -> void`
- 187 `func _wish(delta: float) -> Vector3` : Direction voulue, par le joueur ou par le chemin à suivre.
- 215 `func _take_off(dir: Vector3, pace: float) -> void`
- 229 `func _leave_ground(m: Motion, code: int) -> void`
- 239 `func _touch_down(pace: float) -> void`
- 258 `func _start_climb(forward: Vector3, pace: float) -> bool` : Cherche une arête à portée de main devant lui ; monte dessus, ou passe par-dessus si elle est étroite.
- 315 `func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary`
- 322 `func _free(at: Vector3) -> bool` : Y a-t-il la place de tenir debout ici ?
- 334 `func _follow_climb(delta: float) -> void`
- 354 `func _ground() -> String` : Nature du sol sous les pieds, pour le bruit des pas.

## scripts/people/posture.gd (417 lignes)
Corps entier posé par cinématique inverse : bassin, dos, tête, pieds et mains vont où on leur dit ; les genoux et les coudes suivent. S'applique par-dessus l'animation en cours, avec un poids par membre (0 : l'animation décide). Les cibles sont données dans un repère libre (« space » : le personnage lui-même, ou sa voiture), avant = -Z. Pied : le point de la semelle sous la cheville. Main : le creux de la paume, doigts vers -Z, dos de la main vers +Y.
- 53 `static func measure(s: Skeleton3D, gender: String) -> Dictionary` : Mesures du corps au repos : longueurs, numéros des os, orientation des mains.
- 82 `func setup(s: Skeleton3D, gender: String) -> void`
- 87 `func body() -> Dictionary`
- 92 `func wear(shoe: MeshInstance3D, exact: bool) -> void` : Chaussure portée : ses points d'appui donnent l'épaisseur de la semelle et l'arrière du talon.
- 116 `func _supports(shoe: MeshInstance3D, active: Array) -> PackedVector3Array` : Points d'une chaussure qui peuvent toucher le sol, autour de la cheville et dans les axes du squelette au repos : (vers la pointe, hauteur, part qui suit la jambe : l'arrière de certaines chaussures plie avec la cheville).
- 172 `func read(of: Transform3D) -> Array` : Pose actuelle des os, dite dans le repère des cibles : l'inverse de apply(). Sert à enchaîner sans saut.
- 198 `func targets() -> Array` : Les cibles en cours, au même format que read().
- 206 `func mix(from: Array, t: float) -> void` : Part d'une pose lue plus tôt vers les cibles en cours : t = 0, la pose lue ; t = 1, les cibles.
- 224 `func release() -> void` : Tout revient à l'animation.
- 236 `func _process_modification_with_delta(delta: float) -> void`
- 243 `func apply() -> void` : Pose les os. Appelée hors du modificateur, elle fige la pose dans le squelette.
- 259 `func _bone(bone: String) -> int`
- 263 `func _trunk(to: Transform3D, turn: Basis) -> void`
- 307 `static func bend(from: Vector3, to: Vector3, pole: Vector3, l1: float, l2: float) -> Array` : Deux segments de longueur l1 et l2, de « from » vers « to », pliés du côté de « pole » : [milieu, bout, côté].
- 319 `func _pose(bone: int, basis_: Basis, at: Vector3) -> void`
- 324 `static func _along(way: Vector3, hinge: Vector3) -> Basis` : Orientation d'un os dont Y va vers le suivant, X étant la charnière.
- 329 `func _leg(i: int, to: Transform3D, turn: Basis) -> void`
- 361 `func _arm(i: int, to: Transform3D, turn: Basis) -> void`

## scripts/people/riding.gd (48 lignes)
Quelqu'un assis à droite : même assise que le conducteur, de l'autre côté, les pieds à plat et les mains sur les cuisses.
- 8 `func _watch(_delta: float) -> void`
- 12 `func place() -> void`
- 18 `func pose() -> void`
- 39 `static func ride(person: Humanoid, model: CarModel) -> Driving` : Installe quelqu'un à la place du passager de cette voiture, dont il est l'enfant.

## scripts/phone/deals.gd (69 lignes)
Les affaires conclues au téléphone : on sonne chez le vendeur, on paie, la pièce va dans le coffre. Surveille aussi ce que le joueur a mis en vente.
- 14 `func setup(owner_: Node) -> void`
- 20 `func door_of(ad: Dictionary) -> Dictionary` : La porte du vendeur ; personne ne vend depuis une maison où l'on n'ouvre jamais.
- 25 `func address(ad: Dictionary) -> String`
- 29 `func offer(at: Vector3) -> Array`
- 39 `func _poor() -> void`
- 44 `func _buy(ad: Dictionary) -> void`
- 54 `func markers() -> Array`
- 60 `func _process(delta: float) -> void`

## scripts/phone/friend_post.gd (570 lignes)
Le carnet d'amis du téléphone et leur courrier, sans serveur à nous. Chacun a un numéro de huit lettres, tiré au hasard la première fois qu'il ouvre la page Amis : avant, rien n'est envoyé nulle part. 1. Une demande d'ami part, chiffrée, dans la boîte de ce numéro. L'autre doit l'accepter. 2. En acceptant, il tire un secret pour eux deux et le renvoie chiffré avec la clé de celui qui demande : connaître un numéro ne permet donc pas de lire les messages. 3. Chaque joueur annonce à ses seuls amis s'il joue, et le code de sa partie s'il en a ouvert une. Le service gratuit oublie tout au bout de douze heures : ce qui n'a pas été lu est renvoyé.
- 55 `func _init() -> void`
- 60 `func _ready() -> void`
- 64 `func _exit_tree() -> void`
- 71 `func awake() -> bool`
- 76 `func wake() -> void` : Première ouverture de la page Amis : numéro et clés, calculés à côté pour ne pas figer l'image.
- 85 `func _woken(what: Array) -> void`
- 95 `func now() -> float`
- 99 `func friend(of: String) -> Dictionary`
- 106 `func waiting() -> int`
- 114 `func shown(f: Dictionary) -> Dictionary` : Ce que mon ami annonce en ce moment ; vide s'il ne joue pas.
- 122 `func ask(typed: String) -> String` : Demande quelqu'un en ami. Renvoie ce qui ne va pas, ou "".
- 145 `func accept(from: String) -> void`
- 166 `func refuse(from: String, for_good := false) -> void`
- 174 `func cancel(to: String) -> void`
- 180 `func _befriend(of: String, title: String, secret: PackedByteArray) -> void`
- 192 `func remove(of: String, for_good := false) -> void` : Retirer un ami : il ne peut plus m'écrire, et mes annonces changent de secret.
- 208 `func _forget(of: String) -> void`
- 218 `func write(to: String, text: String) -> void`
- 227 `func read(from: String) -> void`
- 234 `func _keep(of: String, line: Dictionary) -> void`
- 243 `func _process(delta: float) -> void`
- 264 `func _send_due() -> void` : Une lettre à la fois, dans l'ordre : ce qui n'a pas eu de réponse repart avant que le service ne l'oublie.
- 301 `func _announce(on: bool) -> Dictionary`
- 306 `func goodbye() -> bool` : Je quitte le jeu : mes amis le voient tout de suite. Renvoie vrai si une lettre part.
- 314 `func _name() -> String`
- 318 `func _my_board() -> SealedBox`
- 325 `func _mailbox(of: String) -> SealedBox` : La boîte où déposer une demande ou une réponse pour ce numéro.
- 331 `func _send(to: SealedBox, d: Dictionary, mark: Dictionary, then := Callable()) -> void`
- 342 `func _post(to: SealedBox, d: Dictionary, done := Callable()) -> void`
- 363 `func _answered(result: int, code: int) -> bool`
- 374 `func _collect() -> void` : Relève d'un coup ma boîte, celles de mes amitiés et les annonces.
- 400 `func _open_all(text: String, places: Dictionary) -> void`
- 435 `func _on_mail(d: Dictionary) -> bool` : Dans ma boîte : une demande, ou la réponse à la mienne.
- 474 `func _on_letter(f: Dictionary, d: Dictionary) -> bool` : Dans le fil que nous partageons.
- 515 `func _on_board(f: Dictionary, d: Dictionary, at: int) -> bool` : Sur le tableau d'annonces d'un ami.
- 533 `func _save() -> void`
- 545 `func _load() -> void`

## scripts/phone/page_ads.gd (158 lignes)
Annonces : des pièces d'occasion chez les gens du village, et vendre les siennes.
- 9 `func build(page: VBoxContainer, topic: Variant) -> void`
- 28 `func _list(page: VBoxContainer) -> void`
- 44 `func _worn(part: Dictionary) -> String`
- 48 `func _where(ad: Dictionary) -> String`
- 53 `func _ad(page: VBoxContainer, ad: Dictionary) -> void`
- 74 `func _mine(page: VBoxContainer) -> void`
- 88 `func _price(page: VBoxContainer, index: int) -> void`
- 106 `func _cars(page: VBoxContainer) -> void`
- 116 `func _car(page: VBoxContainer, ad: Dictionary) -> void`
- 130 `func _my_cars(page: VBoxContainer) -> void`
- 145 `func _car_price(page: VBoxContainer, index: int) -> void`

## scripts/phone/page_friends.gd (119 lignes)
Amis : mon numéro, les demandes, qui joue en ce moment, et rejoindre d'un geste.
- 7 `func build(page: VBoxContainer, topic: Variant) -> void`
- 64 `func _mine(page: VBoxContainer) -> void`
- 80 `func _state(f: Dictionary) -> String`
- 90 `func _one(page: VBoxContainer, f: Dictionary) -> void`
- 109 `func _drop(number: String, for_good: bool) -> void`
- 114 `func _join(code: String) -> void`

## scripts/phone/page_help.gd (17 lignes)
Dépannage : Marcel vient chercher la voiture.
- 4 `func build(page: VBoxContainer, _topic: Variant) -> void` : Dépannage : Marcel vient chercher la voiture.

## scripts/phone/page_jobs.gd (53 lignes)
Boulots : tout ce qui embauche aujourd'hui, à pied ou en voiture.
- 4 `func build(page: VBoxContainer, topic: Variant) -> void` : Boulots : tout ce qui embauche aujourd'hui, à pied ou en voiture.
- 29 `func _one(page: VBoxContainer, id: String) -> void`
- 50 `func _take(id: String) -> void`

## scripts/phone/page_money.gd (22 lignes)
Mon compte : ce qu'il reste, et où est passé l'argent.
- 4 `func build(page: VBoxContainer, _topic: Variant) -> void` : Mon compte : ce qu'il reste, et où est passé l'argent.

## scripts/phone/page_photos.gd (56 lignes)
Photo : l'appareil, et les images prises.
- 10 `func build(page: VBoxContainer, topic: Variant) -> void`
- 35 `static func small(path: String) -> Texture2D`
- 45 `func _one(page: VBoxContainer, path: String) -> void`

## scripts/phone/page_places.gd (28 lignes)
Carte et taxi : les lieux utiles, le GPS, et une course quand on est à pied.
- 4 `func build(page: VBoxContainer, _topic: Variant) -> void` : Carte et taxi : les lieux utiles, le GPS, et une course quand on est à pied.

## scripts/phone/page_sky.gd (27 lignes)
Météo : maintenant, ensuite, et ce que ça change au volant.
- 9 `func build(page: VBoxContainer, _topic: Variant) -> void`

## scripts/phone/page_texts.gd (55 lignes)
Messages : les amis, et les gens du coin (Marcel, les patrons, les acheteurs).
- 4 `func build(page: VBoxContainer, topic: Variant) -> void` : Messages : les amis, et les gens du coin (Marcel, les patrons, les acheteurs).
- 13 `func _list(page: VBoxContainer) -> void`
- 26 `func _short(words: String) -> String`
- 30 `func _local(page: VBoxContainer, who: String) -> void`
- 38 `func _friend(page: VBoxContainer, f: Dictionary) -> void`
- 50 `func _bottom() -> void` : On ouvre une conversation sur ses derniers mots.

## scripts/phone/phone.gd (271 lignes)
Le téléphone du joueur : un écran d'accueil et neuf applis. Le jeu continue derrière. Les applis : nom, dessin, couleur, page.
- 38 `func _init(game_: Node, first := "") -> void`
- 50 `func _build() -> void`
- 94 `func _ready() -> void`
- 108 `func _exit_tree() -> void`
- 113 `func _place() -> void`
- 124 `func go(to: String, about: Variant = null) -> void`
- 132 `func back() -> void`
- 142 `func redraw() -> void` : Redessine la page à la prochaine image : plusieurs nouvelles d'un coup ne la refont qu'une fois.
- 146 `func _show() -> void`
- 171 `func _typing() -> bool`
- 177 `func _focus_first() -> void` : À la souris, rien n'est choisi d'avance : pas de cadre orange autour du premier bouton.
- 182 `func heading(words: String) -> void`
- 187 `func _time() -> void`
- 191 `func _process(delta: float) -> void`
- 202 `func _unhandled_input(event: InputEvent) -> void`
- 212 `func writing(into: Container, key: String, hint: String, most: int, word: String, send: Callable) -> void` : Ligne pour écrire, qui garde ce qu'on a tapé quand la page se redessine.
- 231 `func _home() -> void`
- 251 `func _app_button(id: String, count: int) -> Control`

## scripts/phone/phone_book.gd (132 lignes)
Ce que retient le téléphone d'une partie, dans State.phone : messages des gens du coin, relevé de compte, petites annonces. Un champ absent ou abîmé reprend sa valeur de départ. Prix demandé quand on vend : [nom, part de la valeur, heures d'attente au moins, au plus, chances de vendre].
- 11 `static func book() -> Dictionary`
- 19 `static func hour() -> float`
- 26 `static func note_text(who: String, text: String, fresh := true) -> void` : fresh : pas encore lu (un conseil déjà affiché à l'écran est lu d'avance).
- 34 `static func threads() -> Array` : Une ligne par personne, la plus récente d'abord : [nom, dernier message, non lus].
- 45 `static func texts_of(who: String) -> Array`
- 49 `static func read(who: String) -> void`
- 54 `static func unread() -> int`
- 63 `static func note_money(amount: int, what: String) -> void`
- 78 `static func ads() -> Array` : Les annonces du jour, toujours les mêmes jusqu'au lendemain : {id, part, price, new, door, why}.
- 95 `static func take_ad(ad: Dictionary) -> void`
- 102 `static func worth(part: Dictionary) -> int`
- 107 `static func sell(index: int, level: int) -> void` : Met une pièce du coffre en vente. level : numéro du prix (voir PRICES).
- 114 `static func take_back(sale: Dictionary) -> void`
- 120 `static func settle() -> Array` : Ventes arrivées à terme : [vente, vendue ?]. L'argent est versé, l'invendu revient dans le coffre.

## scripts/phone/phone_kit.gd (135 lignes)
Pièces de l'écran du téléphone : lignes, bulles, titres. Fond clair, comme une vraie appli.
- 14 `static func box(color: Color, radius := 14, x := 14, y := 10) -> StyleBoxFlat`
- 22 `static func text(words: String, size := 16, color := INK) -> Label`
- 26 `static func title(words: String) -> Label`
- 32 `static func _dress(b: Button, plain: Color, ink: Color, over: Color) -> void`
- 47 `static func action(words: String, call: Callable, enabled := true, color := BLUE) -> Button` : Gros bouton d'action.
- 55 `static func row(head: String, sub: String, right: String, call: Callable, enabled := true, tone := SOFT) -> Button` : Ligne qu'on touche : titre, détail dessous, et un mot à droite.
- 89 `static func card(color := WHITE) -> VBoxContainer`
- 98 `static func bubble(words: String, mine: bool, under := "") -> Control`
- 112 `static func field(hint: String, words: String, most: int) -> LineEdit`
- 130 `static func icon(name_: String, size: int, color := WHITE) -> Label`

## scripts/phone/phone_page.gd (26 lignes)
Une appli du téléphone : elle remplit la page, et on la redemande quand quelque chose change.
- 12 `func build(_page: VBoxContainer, _topic: Variant) -> void`
- 17 `func far(at: Vector2) -> String` : « à 240 m », « à 1,3 km ».
- 23 `func guide_to(title: String, at: Vector2) -> void`

## scripts/phone/photo_mode.gd (107 lignes)
L'appareil photo : on tourne la vue, on zoome, on déclenche. L'image est rangée sans l'affichage du jeu.
- 14 `func _init(game_: Node) -> void`
- 55 `func _ready() -> void`
- 61 `func _process(_delta: float) -> void`
- 65 `func _view() -> void`
- 69 `func _zoom(by: float) -> void`
- 73 `func _gui_input(event: InputEvent) -> void`
- 84 `func _shoot() -> void`
- 98 `static func shots() -> Array` : Les photos, la plus récente d'abord.

## scripts/phone/sealed_box.gd (70 lignes)
Boîte aux lettres chiffrée sur le service de messages : un lieu, une clé et un sceau tirés d'un même secret. Sans ce secret, on ne peut ni lire une lettre, ni en fabriquer une fausse.
- 16 `static func from_word(word: String, use: String) -> Box` : À partir d'un mot court (numéro d'ami) : long à calculer, exprès.
- 24 `static func from_key(h: PackedByteArray) -> Box` : À partir de 32 octets tirés au hasard.
- 33 `static func sha(b: PackedByteArray) -> PackedByteArray`
- 40 `func seal(d: Dictionary) -> String`
- 54 `func open(text: String) -> Dictionary` : Vide si la lettre est abîmée, ou écrite par quelqu'un qui n'a pas le secret.

## scripts/phone/taxi.gd (100 lignes)
Le taxi appelé du téléphone : quand on est à pied, il dépose devant les lieux utiles contre quelques euros. Où il dépose : [nom, place, cap].
- 26 `func setup(owner_: Node) -> void`
- 37 `func stops() -> Array`
- 45 `func fare(to: Vector3) -> int`
- 49 `func _km(to: Vector3) -> float`
- 55 `func refusal() -> String` : Pourquoi il ne vient pas ; vide si tout va bien.
- 68 `func darken() -> void` : Le noir entre deux endroits ; l'ascenseur de la tour Horizon s'en sert aussi.
- 73 `func lighten() -> void`
- 78 `func ride(stop: Array) -> void`

## scripts/platform/clavier_ecran.gd (136 lignes)
Clavier affiché par le jeu quand on joue à la manette : nom du joueur, code des amis, messages, texte des autocollants. La croix choisit une lettre, le bouton du bas la tape ; les boutons de tranche effacent et mettent une espace.
- 18 `func _init(target: LineEdit) -> void`
- 25 `func _ready() -> void`
- 70 `func _type(key: Button) -> void`
- 80 `func _space() -> void`
- 87 `func _rub() -> void`
- 93 `func _shift() -> void`
- 98 `func _write() -> void`
- 108 `func finish() -> void`
- 112 `func _leave(send: bool) -> void`
- 124 `func _input(event: InputEvent) -> void`

## scripts/platform/dessins.gd (59 lignes)
Numéros des dessins des polices « boutons » et « symboles ». Ce fichier est écrit par outils/plateformes/boutons.py : ne pas le modifier à la main. Premier dessin de chaque marque de manette ; les boutons suivent dans l'ordre de KEYS. Pictogrammes de l'écran tactile.
- 53 `static func button(brand: String, key: String) -> String` : Un bouton de manette, sous forme de texte à glisser dans une phrase.
- 57 `static func icon(name_: String) -> String`

## scripts/platform/manettes.gd (48 lignes)
Les manettes : leur marque, et le dessin du bouton qui sert à une action. Boutons et axes de Godot, dans les noms de Dessins.KEYS.
- 21 `static func brand_of(title: String, maker := 0) -> String` : Marque d'une manette, d'après son nom puis son fabricant ; une manette inconnue a presque toujours les lettres d'une Xbox.
- 30 `static func brand(device: int) -> String`
- 35 `static func key_of(action: String) -> String` : Le bouton (dans les noms de Dessins.KEYS) qui déclenche une action, ou "" si la manette n'en a pas.
- 46 `static func is_known(device: int) -> bool`

## scripts/platform/mots.gd (58 lignes)
Les phrases du jeu parlent de clavier et de souris. Ici, leur équivalent à la manette et au doigt. Chaque ligne : [ce qui est écrit, à la manette, au doigt]. {A} et {B} : les dessins des boutons qui valident et qui annulent.
- 29 `static func varies(text: String) -> bool` : Vrai si la phrase change selon qu'on joue au clavier, à la manette ou au doigt.
- 36 `static func say(text: String, kind: String, profile: Profil, brand: String) -> String`
- 52 `static func draw(text: String, brand: String, swap: bool) -> String` : Remplace {A}, {B}, {L1}… par les dessins de la manette.

## scripts/platform/plateforme.gd (586 lignes)
Reconnaît la machine, choisit son profil (dossier « profils ») et rassemble tout ce qui change d'une machine à l'autre : clavier, manette ou doigt, dessins des boutons, bords de l'écran, veille, sauvegardes, succès. Essais : la variable RG_PLATEFORME=ps5 (iphone, ipad, switch, steam_deck…) fait passer cet ordinateur pour une autre machine.
- 38 `func _ready() -> void`
- 57 `static func recognise() -> String` : Nom du profil. Les préréglages d'export de console portent une balise « profil_ps5 », « profil_switch »… : elle passe devant tout, car le nom que le portage donne à la machine dépend de la société qui le fabrique.
- 70 `static func from_system(system: String, model: String, deck: bool, inches: float) -> String` : Le même choix à partir de ce que dit le système. inches : diagonale de l'écran.
- 93 `static func is_steam_deck() -> bool` : Valve annonce sa console aux jeux par la variable SteamDeck, y compris quand c'est la version Windows qui tourne dessus.
- 99 `static func _screen_inches() -> float`
- 106 `func choose(id: String) -> void` : Prend le profil d'une machine (au lancement, ou en cours de route pendant les essais).
- 130 `func is_mobile() -> bool`
- 134 `func is_console() -> bool`
- 140 `func _use(kind: String, force := false) -> void`
- 153 `func _take_pad(device: int) -> void`
- 159 `func _on_pad_plugged(device: int, plugged: bool) -> void`
- 173 `func _input(event: InputEvent) -> void` : Bascule selon ce que le joueur touche, sans jamais consommer l'événement.
- 193 `func _give_focus(event: InputEvent) -> void` : À la manette, un écran ouvert a toujours un bouton choisi : sans cela, la croix ne mènerait nulle part.
- 206 `func _track(event: InputEvent) -> void` : Deux doigts posés : l'écart entre eux fait le zoom.
- 226 `func pinching() -> bool`
- 231 `func orbit(rig: CameraRig, delta: float) -> void` : Manche droit et gâchettes autour d'une voiture ou d'un personnage que l'on regarde (atelier, éditeur).
- 241 `static func tab_step(event: InputEvent) -> int` : Boutons de tranche : onglet précédent (-1) ou suivant (1) ; 0 pour tout autre événement.
- 252 `func axis(which: JoyAxis) -> float` : Position d'un manche ou d'une gâchette de la manette en cours.
- 257 `func _swap() -> void` : Sur une Switch, A (à droite) valide et B (en bas) annule : les deux boutons échangent leurs rôles partout.
- 285 `func label(action: String) -> String` : Dessin du bouton d'une action. "" au clavier : Controls.label écrit alors le nom de la touche.
- 296 `func brand() -> String`
- 301 `func say(text: String) -> String` : Une phrase du jeu, avec les mots de cette machine.
- 308 `func write(on: Control, text: String) -> void` : Écrit une phrase sur un élément ; elle sera reprise si le joueur passe du clavier à la manette.
- 315 `func _rewrite(before: String) -> void`
- 325 `func bare(text: String) -> String` : Une invite du jeu, « [E] Parler à Marcel » : les crochets n'entourent que des touches de clavier, pas des dessins.
- 336 `func help() -> Array` : Les commandes de la manette ou de l'écran tactile, pour le menu pause ; vide au clavier.
- 358 `func follow(what: Node) -> void` : Appelée par main.gd quand la partie commence.
- 368 `func covers(text: String) -> bool` : Vrai si l'écran tactile montre déjà cette phrase sous forme de bouton.
- 373 `func log_height() -> float` : Hauteur gardée libre sous les messages des amis.
- 378 `func fill_pause(m: Modal, back: Callable) -> void` : Lignes du menu pause propres à la machine : musiques, direction tactile, succès.
- 390 `func _music_help(m: Modal, back: Callable) -> void`
- 400 `func open_keyboard(line: LineEdit) -> void` : Une ligne à remplir vient d'être choisie à la manette : clavier de la machine, sinon celui du jeu.
- 419 `func _lift() -> void` : Le clavier d'un téléphone couvre le bas de l'écran : la fenêtre remonte pour que la ligne que l'on écrit reste visible.
- 440 `func _measure() -> void` : Taille de l'interface, d'après la finesse de l'écran : un bouton doit faire 44 points Apple, sur un petit téléphone comme sur une grande tablette.
- 463 `func borders() -> Vector4` : Ce qu'il faut laisser libre au bord de l'écran, en points d'interface : gauche, haut, droite, bas (encoche, barre du bas, télévision).
- 475 `func room() -> Vector2` : Place vraiment utilisable, bords déduits.
- 481 `func tight() -> bool` : Trop peu de hauteur pour les écrans prévus pour un ordinateur : téléphone, ou télévision avec de gros textes.
- 485 `func _on_node_added(node: Node) -> void`
- 493 `func set_quality(_level: int) -> void` : Appelée par Graphics.apply (groupe « qualite ») : la machine a le dernier mot.
- 502 `func next_quality(level: int) -> int`
- 507 `func scale_of(level: int) -> float` : Part de l'image vraiment calculée à un niveau donné : celle du profil passe devant celle du niveau.
- 511 `func allowed_fps(wanted: int) -> int`
- 515 `func next_fps(now: int) -> int`
- 521 `func _notification(what: int) -> void`
- 538 `func _sleep() -> void`
- 549 `func _keep() -> void` : Enregistre la partie tout de suite.
- 555 `func _wake() -> void`
- 566 `func tap(action: String) -> void` : Appuie sur une action du jeu puis la relâche, comme le ferait une touche.
- 571 `func press(action: String, on: bool, strength := 1.0) -> void`
- 581 `func _process(_delta: float) -> void`

## scripts/platform/profil.gd (78 lignes)
Réglages d'une machine : image, mémoire, commandes, interface, services. Les valeurs écrites ici sont celles d'un ordinateur ; chaque fichier du dossier « profils » ne change que ce qui est propre à sa machine.
- 60 `func tune(view: View3D, sun: DirectionalLight3D) -> void` : Retouche de l'image propre à cette machine, après chaque Graphics.apply.

## scripts/platform/retouche.gd (220 lignes)
Adapte les écrans du jeu à un doigt, à un petit écran ou à une télévision, sans que chaque écran ait à s'en occuper : Plateforme passe ici chaque élément d'interface au moment où il apparaît. Sur un ordinateur au clavier, rien n'est touché.
- 9 `static func adapt(on: Control) -> void`
- 42 `static func _chain(on: Control) -> void` : Dans une rangée, la croix va au bouton d'à côté, et non au réglage du dessous quand il est plus proche.
- 56 `static func _on_line_input(event: InputEvent, line: LineEdit) -> void` : À la manette, valider une ligne à remplir ouvre le clavier à l'écran.
- 63 `static func _mark(on: Button) -> void` : Le bouton choisi se voit de loin : fond orangé et cadre épais.
- 73 `static func _scrolls(on: Control) -> bool`
- 83 `static func _round_knob() -> ImageTexture` : Gros bouton de curseur, qu'un doigt attrape sans viser.
- 99 `static func inside(on: Control) -> void` : Garde un élément plein écran à l'intérieur des bords : encoche, barre du bas, télévision qui rogne l'image.
- 109 `static func fit(width: float, height: float, chrome := 170.0) -> Vector2` : Taille d'une fenêtre : celle prévue, ou ce que l'écran peut montrer. chrome : hauteur prise par le titre et les boutons fixes.
- 115 `static func corner(x: float, y: float) -> Vector2` : Coin d'un panneau posé en haut à gauche, hors de l'encoche.
- 121 `static func column(panel: Container, width: float, foot := 0.0) -> VBoxContainer` : Colonne d'un panneau posé sur le côté ; elle défile quand l'écran est trop petit. foot : hauteur gardée sous elle, pour un bouton fixe.
- 140 `static func rolling(panel: Container, box: Control) -> void` : Panneau dont le contenu défile quand il dépasse l'écran.
- 154 `static func strip(tabs: GridContainer, into: Container) -> void` : Onglets : une seule rangée qui défile sur le côté quand la hauteur manque.
- 167 `static func side_list(list: Control, row: Container, tall: float) -> void` : Liste posée à côté d'une carte : trop longue, elle défile seule et la carte reste en place.
- 177 `static func row_of(list: Container) -> Array` : Ligne choisie dans une liste : [numéro du bouton, début de son texte], ou rien.
- 187 `static func focus_again(list: Container, chosen: Array) -> bool` : À la manette, régler une ligne ne ramène pas en haut de la page : on retrouve la même ligne si elle existe encore.
- 199 `static func first_button(root: Node) -> Control` : Le premier bouton utilisable de l'écran posé devant les autres.
- 213 `static func _layer_of(on: Node) -> int`

## scripts/platform/succes.gd (220 lignes)
Les succès du jeu, comptés ici même : ils marchent sans Internet et sans compte. Quand la machine a les siens (Steam, Game Center, consoles), chaque succès gagné lui est transmis avec le même identifiant. identifiant -> [titre, ce qu'il faut faire, compteur suivi, but]
- 57 `func _ready() -> void`
- 61 `func load_file() -> void`
- 73 `func save_file() -> void`
- 83 `func add(key: String, amount := 1.0) -> void` : Ajoute à un compteur (pièces montées, kilomètres…).
- 88 `func value_of(id: String) -> int`
- 93 `func follow(what: Node) -> void` : Une partie commence. Les succès gagnés avant que la machine ait un compte lui sont transmis maintenant.
- 105 `func _process(delta: float) -> void` : Un regard par seconde suffit : rien n'est calculé à chaque image.
- 114 `func look() -> void`
- 120 `func look_without_game() -> void` : Compare les compteurs aux buts.
- 131 `func _drive() -> void` : Kilomètres : au total, de nuit, sous la pluie, et sans faute.
- 147 `func _values() -> Dictionary`
- 190 `func win(id: String) -> void`
- 204 `func page(m: Modal, back: Callable) -> void` : Page des succès, dans le menu pause.

## scripts/platform/profils/android.gd (15 lignes)
Téléphone Android. Les écrans changent d'une marque à l'autre : la vraie zone libre est lue sur l'appareil.
- 5 `func _init() -> void` : Téléphone Android. Les écrans changent d'une marque à l'autre : la vraie zone libre est lue sur l'appareil.

## scripts/platform/profils/android_tablette.gd (16 lignes)
Tablette Android.
- 5 `func _init() -> void` : Tablette Android.

## scripts/platform/profils/console.gd (20 lignes)
Ce que toutes les consoles ont en commun : une télévision regardée de loin, une manette et rien d'autre, un compte joueur, et une machine qui ferme elle-même le jeu.
- 6 `func _init() -> void` : Ce que toutes les consoles ont en commun : une télévision regardée de loin, une manette et rien d'autre, un compte joueur, et une machine qui ferme elle-même le jeu.

## scripts/platform/profils/ipad.gd (20 lignes)
iPad tenu en largeur. Écran de référence pour les essais : 2360 × 1640, soit 1180 × 820 points Apple.
- 5 `func _init() -> void` : iPad tenu en largeur. Écran de référence pour les essais : 2360 × 1640, soit 1180 × 820 points Apple.

## scripts/platform/profils/iphone.gd (33 lignes)
iPhone tenu en largeur. Écran de référence pour les essais : 2556 × 1179, soit 852 × 393 points Apple. Apple demande des boutons d'au moins 44 points ; l'encoche mange 59 points à gauche ou à droite et la barre du bas 21.
- 6 `func _init() -> void` : iPhone tenu en largeur. Écran de référence pour les essais : 2556 × 1179, soit 852 × 393 points Apple. Apple demande des boutons d'au moins 44 points ; l'encoche mange 59 points à gauche ou à droite et la barre du bas 21.

## scripts/platform/profils/linux.gd (10 lignes)
PC sous Linux. Rien ne change par rapport à l'ordinateur.
- 5 `func _init() -> void` : PC sous Linux. Rien ne change par rapport à l'ordinateur.

## scripts/platform/profils/mac.gd (8 lignes)
Mac : la machine de référence. Rien ne change par rapport à l'ordinateur.
- 5 `func _init() -> void` : Mac : la machine de référence. Rien ne change par rapport à l'ordinateur.

## scripts/platform/profils/ps4.gd (18 lignes)
PlayStation 4 : une machine de 2013. L'image est allégée et tourne à 30 images par seconde.
- 5 `func _init() -> void` : PlayStation 4 : une machine de 2013. L'image est allégée et tourne à 30 images par seconde.

## scripts/platform/profils/ps5.gd (14 lignes)
PlayStation 5.
- 5 `func _init() -> void` : PlayStation 5.

## scripts/platform/profils/steam_deck.gd (20 lignes)
Steam Deck : écran de 1280 × 800 tenu à 40 cm, manette intégrée, puce à 15 W partagée entre le processeur et l'image. Valve demande des textes d'au moins 9 points de haut et en conseille 12 : « smallest » y veille.
- 6 `func _init() -> void` : Steam Deck : écran de 1280 × 800 tenu à 40 cm, manette intégrée, puce à 15 W partagée entre le processeur et l'image. Valve demande des textes d'au moins 9 points de haut et en conseille 12 : « smallest » y veille.

## scripts/platform/profils/switch.gd (29 lignes)
Nintendo Switch : tenue en main (1280 × 720) ou posée devant la télévision (1920 × 1080). C'est la plus petite machine de la liste : image « Mobile » à 30 images par seconde. Le bouton A, à droite, valide ; B, en bas, annule.
- 6 `func _init() -> void` : Nintendo Switch : tenue en main (1280 × 720) ou posée devant la télévision (1920 × 1080). C'est la plus petite machine de la liste : image « Mobile » à 30 images par seconde. Le bouton A, à droite, valide ; B, en bas, annule.

## scripts/platform/profils/switch2.gd (20 lignes)
Nintendo Switch 2 : les mêmes commandes que la Switch, avec plus de puissance.
- 5 `func _init() -> void` : Nintendo Switch 2 : les mêmes commandes que la Switch, avec plus de puissance.

## scripts/platform/profils/windows.gd (10 lignes)
PC sous Windows. Rien ne change par rapport à l'ordinateur.
- 5 `func _init() -> void` : PC sous Windows. Rien ne change par rapport à l'ordinateur.

## scripts/platform/profils/xbox_one.gd (18 lignes)
Xbox One : même génération que la PS4, un peu moins puissante.
- 5 `func _init() -> void` : Xbox One : même génération que la PS4, un peu moins puissante.

## scripts/platform/profils/xbox_series.gd (25 lignes)
Xbox Series X et Series S. La S a moins de mémoire et de puissance : elle part d'un cran plus bas (voir « small »).
- 7 `func _init() -> void`
- 19 `func lighter() -> void` : La Series S se reconnaît à son nom de modèle, ou à la balise « profil_xbox_series_s » du préréglage d'export.

## scripts/platform/services/console.gd (94 lignes)
Ce que les trois consoles ont en commun. Le portage de Godot livre un module dont le nom et les fonctions ne sont pas publics : on écrit la correspondance dans un petit script privé, « pont », qui porte les mêmes noms de fonctions que Service. Ce script reste dans le dossier privé du constructeur ; son chemin se règle dans project.godot : rouille/console/pont.
- 12 `func available() -> bool`
- 20 `func _exit_tree() -> void`
- 26 `func _has(what: String) -> bool` : Le pont fait-il lui-même cette opération ?
- 30 `func player_name() -> String`
- 34 `func write(path: String, text: String) -> bool`
- 38 `func read(path: String) -> String`
- 42 `func exists(path: String) -> bool`
- 46 `func erase(path: String) -> void`
- 53 `func commit(path: String) -> void`
- 58 `func unlock(id: String) -> void`
- 63 `func progress(id: String, value: int, goal: int) -> void`
- 68 `func can_invite() -> bool`
- 72 `func invite(code: String) -> void`
- 77 `func presence(text: String) -> void`
- 82 `func ask_text(title_: String, text: String, most: int, done: Callable) -> bool`
- 86 `func sleep() -> void`
- 91 `func wake() -> void`

## scripts/platform/services/game_center.gd (40 lignes)
Game Center d'Apple, par le module officiel « GameCenter » des godot-ios-plugins (à compiler sur un Mac : voir outils/plateformes/iphone.md). Sans lui, le jeu compte les succès lui-même.
- 9 `func available() -> bool`
- 16 `func _ready() -> void`
- 20 `func title() -> String`
- 25 `func _process(_delta: float) -> void` : Le module répond par une file de messages, relevée une fois par image.
- 33 `func unlock(id: String) -> void`
- 37 `func progress(id: String, value: int, goal: int) -> void`

## scripts/platform/services/nintendo.gd (13 lignes)
Nintendo (Switch et Switch 2) : point de branchement. Les fonctions du constructeur sont couvertes par son accord de confidentialité : elles ne sont pas écrites ici. Le portage de Godot les fournit sous la forme d'un module ; on relie chacune à la nôtre dans « pont » (voir outils/plateformes/consoles.md).
- 7 `func _init() -> void` : Nintendo (Switch et Switch 2) : point de branchement. Les fonctions du constructeur sont couvertes par son accord de confidentialité : elles ne sont pas écrites ici. Le portage de Godot les fournit sous la forme d'un module ; on relie chacune à la nôtre dans « pont » (voir outils/plateformes/consoles.md).
- 11 `func title() -> String`

## scripts/platform/services/playstation.gd (13 lignes)
PlayStation (PS4 et PS5) : point de branchement. Les fonctions du constructeur sont couvertes par son accord de confidentialité : elles ne sont pas écrites ici. Le portage de Godot les fournit sous la forme d'un module ; on relie chacune à la nôtre dans « pont » (voir outils/plateformes/consoles.md).
- 7 `func _init() -> void` : PlayStation (PS4 et PS5) : point de branchement. Les fonctions du constructeur sont couvertes par son accord de confidentialité : elles ne sont pas écrites ici. Le portage de Godot les fournit sous la forme d'un module ; on relie chacune à la nôtre dans « pont » (voir outils/plateformes/consoles.md).
- 11 `func title() -> String`

## scripts/platform/services/service.gd (135 lignes)
Ce que chaque boutique ou console fait à sa façon : compte, sauvegardes, succès, invitations, clavier, veille. Cette version « locale » marche partout, sans compte ni Internet. Les autres fichiers du dossier (Steam, Game Center, PlayStation, Xbox, Nintendo) la complètent : ce qu'ils ne savent pas faire retombe ici.
- 16 `static func pick(store: String) -> Service` : Le service d'une boutique s'il répond, sinon la version locale.
- 26 `func available() -> bool` : Le service est-il là ? (sa bibliothèque est installée et la boutique est lancée)
- 30 `func title() -> String`
- 35 `func updates() -> bool` : La boutique installe-t-elle elle-même les mises à jour ? Le jeu ne s'en occupe alors pas.
- 42 `func player_name() -> String` : Nom du joueur sur son compte, "" s'il n'y en a pas : le jeu garde alors celui qu'il a tapé.
- 49 `func write(path: String, text: String) -> bool` : Écrit la partie sans jamais risquer de la perdre : d'abord un fichier provisoire, puis l'échange ; la précédente est gardée à côté.
- 67 `func _whole(path: String) -> bool` : Un enregistrement complet finit par une accolade : une coupure de courant laisse un fichier vide ou tronqué.
- 72 `func read(path: String) -> String` : Relit la partie ; si le dernier enregistrement a été coupé net, on reprend le précédent.
- 79 `func exists(path: String) -> bool`
- 83 `func erase(path: String) -> void`
- 90 `func commit(_path: String) -> void` : Appelée après chaque enregistrement : une console demande de valider l'écriture, une boutique de l'envoyer en ligne.
- 97 `func unlock(_id: String) -> void` : Un succès vient d'être gagné ; le jeu l'a déjà noté chez lui.
- 102 `func progress(_id: String, _value: int, _goal: int) -> void` : Avancement d'un succès qui se compte.
- 109 `func can_invite() -> bool` : La boutique sait-elle envoyer une invitation ? Sinon le jeu montre le code à donner soi-même.
- 113 `func invite(_code: String) -> void`
- 118 `func presence(_text: String) -> void` : Ce que les amis lisent à côté du nom du joueur.
- 125 `func ask_text(_title: String, _text: String, _most: int, _done: Callable) -> bool` : Clavier de la machine. Renvoie faux s'il n'y en a pas : le jeu affiche le sien. done reçoit le texte tapé.
- 129 `func sleep() -> void`
- 133 `func wake() -> void`

## scripts/platform/services/steam.gd (69 lignes)
Steam, par la bibliothèque libre GodotSteam (elle n'est pas livrée avec le jeu : voir outils/plateformes/steam/LISEZMOI.md). Sans elle, ou sans Steam lancé, le jeu garde sa version locale : rien d'autre ne change.
- 10 `func available() -> bool`
- 21 `func _ready() -> void`
- 26 `func title() -> String`
- 30 `func updates() -> bool`
- 34 `func player_name() -> String`
- 38 `func unlock(id: String) -> void`
- 43 `func progress(id: String, value: int, goal: int) -> void`
- 48 `func can_invite() -> bool`
- 53 `func invite(code: String) -> void` : Ouvre la liste d'amis de Steam ; l'invitation porte le code de la partie.
- 58 `func _on_join_requested(_friend: int, connect_string: String) -> void`
- 62 `func presence(text: String) -> void`
- 67 `func ask_text(_title: String, _text: String, _most: int, _done: Callable) -> bool` : Clavier flottant de Steam, sur le Steam Deck : il tape dans la ligne choisie, comme un vrai clavier.

## scripts/platform/services/xbox.gd (13 lignes)
Xbox (Xbox One et Xbox Series) : point de branchement. Les fonctions du constructeur sont couvertes par son accord de confidentialité : elles ne sont pas écrites ici. Le portage de Godot les fournit sous la forme d'un module ; on relie chacune à la nôtre dans « pont » (voir outils/plateformes/consoles.md).
- 7 `func _init() -> void` : Xbox (Xbox One et Xbox Series) : point de branchement. Les fonctions du constructeur sont couvertes par son accord de confidentialité : elles ne sont pas écrites ici. Le portage de Godot les fournit sous la forme d'un module ; on relie chacune à la nôtre dans « pont » (voir outils/plateformes/consoles.md).
- 11 `func title() -> String`

## scripts/platform/tactile/direction.gd (70 lignes)
La direction : une glissière sous le pouce (le point d'appui devient le milieu), ou un volant que l'on tourne.
- 15 `func _init() -> void`
- 20 `func _down(at: Vector2) -> void`
- 25 `func _move(at: Vector2) -> void`
- 36 `func _angle(at: Vector2) -> float`
- 41 `func rest(delta: float) -> void` : Le volant revient au milieu quand on le lâche.
- 47 `func _draw() -> void`

## scripts/platform/tactile/disposition.gd (53 lignes)
Range l'affichage du jeu (carte, argent, compteur, conseils) en haut de l'écran, pour laisser le bas aux pouces. x0, y0 : coin libre en haut à gauche ; right : bord gauche des boutons ronds ; foot : haut de la pédale de frein.
- 11 `static func arrange(hud: HUD, on: bool, x0: float, y0: float, right: float, foot: float) -> void` : x0, y0 : coin libre en haut à gauche ; right : bord gauche des boutons ronds ; foot : haut de la pédale de frein.
- 46 `static func _put(what: Control, at: Vector2, zoom: float) -> void`

## scripts/platform/tactile/manche.gd (45 lignes)
Manette virtuelle, à pied : elle se place sous le pouce, où qu'il se pose sur la moitié gauche. Poussée à fond, on court.
- 13 `func _init() -> void`
- 18 `func _down(at: Vector2) -> void`
- 23 `func _move(at: Vector2) -> void`
- 32 `func release(inside := false) -> void`
- 38 `func _draw() -> void`

## scripts/platform/tactile/pedale.gd (33 lignes)
Pédale d'accélérateur ou de frein : en haut on appuie à fond, plus bas on dose.
- 8 `func _init(of_action: String) -> void`
- 13 `func _down(at: Vector2) -> void`
- 17 `func _move(at: Vector2) -> void`
- 23 `func release(inside := false) -> void`
- 28 `func _draw() -> void`

## scripts/platform/tactile/regard.gd (27 lignes)
Tout ce qui n'est pas un bouton : le doigt y tourne la tête du personnage, ou la vue autour de la voiture.
- 9 `func _gui_input(event: InputEvent) -> void`
- 24 `func _notification(what: int) -> void`

## scripts/platform/tactile/tactile.gd (287 lignes)
Commandes à l'écran, pour iPhone, iPad et Android. Plateforme les crée quand la machine a un écran tactile ; elles s'effacent dès qu'une manette est branchée, et pendant qu'une fenêtre est ouverte. Les commandes moins fréquentes, sous le bouton « … ». Celles que le jeu n'a pas ne s'affichent pas.
- 41 `func _init(what: Node) -> void`
- 50 `func _ready() -> void`
- 97 `func _put(what: Control, x: float, y: float, w: float, h := 0.0) -> void`
- 104 `func arrange() -> void` : Place les commandes sous les pouces, à l'intérieur des bords, et range l'affichage du jeu autour.
- 146 `func next_way() -> void` : Prochaine façon de tourner le volant (menu pause).
- 155 `func _process(delta: float) -> void`
- 191 `func _near_car() -> bool`
- 195 `func _put_door(x: float, y: float) -> void`
- 200 `func _turn(delta: float) -> void`
- 212 `static func tilt(gravity: Vector3) -> float` : Angle de l'appareil tenu comme un volant, de -1 à 1. Couché sur une table, il ne tourne pas.
- 219 `func _walk() -> void`
- 230 `func _push(action: String, force: float) -> void`
- 238 `func _let_go() -> void` : Tout lâcher : une fenêtre s'ouvre, une manette arrive ou le jeu se met en veille.
- 249 `func _ask() -> void` : Ce qu'on peut faire ici, en toutes lettres : chaque phrase est un bouton.
- 285 `func covers(text: String) -> bool` : L'affichage du jeu montre lui-même les phrases qui ne sont pas des actions.

## scripts/platform/tactile/touche.gd (96 lignes)
Bouton rond de l'écran tactile. Chaque doigt est suivi séparément : on peut accélérer, tourner et klaxonner en même temps.
- 19 `func _init(of_action: String, picture := "", hold := true) -> void`
- 26 `func held() -> bool`
- 30 `func _gui_input(event: InputEvent) -> void`
- 45 `func _down(_at: Vector2) -> void`
- 53 `func _move(_at: Vector2) -> void`
- 58 `func release(inside := false) -> void` : Le doigt se lève (ou les commandes disparaissent sous lui) : inside, il est resté sur le bouton.
- 69 `func _notification(what: int) -> void`
- 74 `func _draw() -> void`
- 89 `func picture(text: String, at: Vector2, tall: float, color: Color) -> void` : Un pictogramme centré sur un point.

## scripts/story/arrival.gd (267 lignes)
Le film de l'arrivée : un taxi sur la nationale au petit matin, le village, la casse. Le joueur est à la place du passager, avec le visage et les vêtements qu'il vient de choisir. On peut passer à tout moment.
- 24 `func _init(main: Node, story: Node) -> void`
- 31 `func _ready() -> void`
- 71 `func _stage(on: bool) -> void` : Coupe ou rend le jeu : personne d'autre sur la route pendant le film.
- 82 `func _process(delta: float) -> void`
- 91 `func _input(event: InputEvent) -> void`
- 102 `func stop() -> void`

## scripts/story/story.gd (538 lignes)
Le début de l'histoire : le taxi me dépose à la casse. Je fouille entre les montagnes de carcasses, j'examine ce que je trouve, j'essaie la clé, j'en prends une, je la répare un peu, elle démarre, et je la ramène chez moi. L'étape est gardée dans State.story ; une partie sans histoire (anciennes parties, essais) n'a pas ce nœud. Les voitures encore réparables, dispersées dans la casse : modèle, prix, x, z, orientation, pannes, ce qu'en dit Gérard.
- 59 `func step() -> String`
- 63 `func _go(next: String) -> void`
- 69 `static func pending() -> bool`
- 74 `static func begin(look: Dictionary) -> void` : Une partie toute neuve : l'épave se choisira à la casse. En attendant, la voiture courante est l'une d'elles.
- 87 `static func _ruin(i: int) -> void` : Applique les pannes : aucune ne démarre toute seule.
- 98 `static func _place_of(i: int) -> Transform3D`
- 102 `func _todo() -> Array`
- 106 `func setup(main: Node) -> void`
- 121 `func _park(i: int) -> void`
- 134 `func _lay_goods() -> void` : Gérard apporte la batterie et le jerrican : posés à côté de ma voiture, là où il y a de la place.
- 152 `func _can() -> Node3D`
- 158 `func _battery_box() -> Node3D`
- 173 `func open(after := Callable()) -> void` : Le taxi, puis je me retrouve à pied devant la casse. « after » est appelé quand je peux jouer.
- 189 `func arrive() -> void`
- 197 `func _place() -> void` : À pied : au portail, ou près de ma voiture si je l'ai déjà choisie.
- 213 `func say(who: String, words: String) -> void`
- 220 `func offer(pos: Vector3, driving: bool) -> Array` : [texte, action], [] si l'histoire n'a rien à dire ici.
- 254 `func refusal() -> String` : Peut-on monter en voiture ? Sinon, pourquoi.
- 263 `func _in(list: String, i: int) -> bool`
- 267 `func _note(list: String, i: int) -> void`
- 273 `func _closest(pos: Vector3) -> int`
- 287 `func _examine(i: int) -> void`
- 294 `func _dead(k: int) -> void`
- 299 `func _show(i: int) -> void`
- 324 `static func _symptom(todo: Array) -> String` : Ce que répond la voiture au premier tour de clé : la première panne qui l'arrête.
- 331 `func _try_key(m: Modal, i: int) -> void`
- 345 `func _choose(m: Modal, i: int) -> void`
- 350 `func take(i: int) -> void`
- 375 `func _take(what: String) -> void`
- 389 `func _drop() -> void`
- 398 `func _work(kind: String, seconds: float, sound: String, done: Callable, at: Vector3) -> void` : Un geste qui prend quelques secondes, puis son effet.
- 413 `func _fixed(what: String) -> void` : Une panne de moins : son effet sur la voiture, puis la suivante.
- 442 `func _process(delta: float) -> void`
- 484 `func _alive() -> void` : Elle démarre dans un nuage de fumée.
- 502 `func finish() -> void`
- 514 `func target() -> Array` : Où mène le GPS.
- 525 `func objective() -> String`

## scripts/ui/big_map.gd (64 lignes)
Grande carte de la région. Un clic sur un lieu règle le GPS.
- 10 `func _init(world: World, markers: Array, here: Vector2, heading: float, status: String, target: Array, guide: Guide) -> void`
- 47 `func _on_touched(event: InputEvent) -> void` : Au doigt, on touche directement un lieu sur la carte.
- 61 `func _choose(place: Array) -> void`

## scripts/ui/character_editor.gd (366 lignes)
Éditeur de personnage : visage, yeux, nez, bouche, silhouette et tenue. La caméra s'approche du visage ou recule selon l'onglet ; on la tourne à la souris.
- 30 `func _init(start: Dictionary, person: Humanoid, camera: CameraRig) -> void` : `person` est le personnage affiché ; `camera` la caméra du jeu, rendue telle quelle à la fermeture.
- 42 `func _ready() -> void`
- 109 `func _exit_tree() -> void`
- 122 `func _process(delta: float) -> void`
- 134 `func _eyes() -> Vector3`
- 138 `func _go(name_: String) -> void`
- 180 `func _frame() -> void` : Place la caméra selon ce qu'on règle.
- 192 `func _aim() -> Vector3` : Point visé : le visage, ou le milieu du corps.
- 201 `func _gender() -> String`
- 205 `func _title(text: String) -> void`
- 209 `func _sliders(list: Dictionary) -> void`
- 240 `func _on_slider(value: float, key: String) -> void`
- 254 `func _stage() -> int`
- 260 `func _swatches(title: String, key: String, colors: Array, names: Array) -> void` : Pastilles de couleur.
- 282 `func _paint_swatch(b: Button, color: Color, on: bool) -> void`
- 291 `func _choice(title: String, key: String, names: Array, whole := false) -> void` : Choix qui défile : ◀ nom ▶.
- 313 `func _rebuild() -> void`
- 321 `func _random() -> void`
- 334 `func _restore() -> void`
- 340 `func _finish() -> void`
- 346 `func _gui_input(event: InputEvent) -> void`
- 358 `func _unhandled_input(event: InputEvent) -> void`

## scripts/ui/chat.gd (148 lignes)
Messages entre amis : une ligne à écrire, six phrases toutes prêtes, et les derniers messages en bas à gauche.
- 21 `func _init(what: Online) -> void`
- 69 `func _unhandled_input(event: InputEvent) -> void`
- 85 `func _input(event: InputEvent) -> void`
- 91 `func open(by_pad := false) -> void`
- 99 `func close() -> void`
- 108 `func send(text: String) -> void`
- 113 `func add(title: String, color: Color, text: String) -> void`
- 134 `func _process(delta: float) -> void`

## scripts/ui/contest_menu.gd (124 lignes)
Proposer une épreuve à ses amis : laquelle, avec quelle mise, puis qui vient.
- 11 `func _init(what: Contest, event_id := "", like := {}) -> void`
- 24 `func _exit_tree() -> void`
- 29 `func close() -> void` : Fermer la fenêtre pendant l'attente annule l'invitation.
- 35 `func _draw_page() -> void`
- 50 `func _choice() -> void`
- 56 `func _pick(id: String) -> void`
- 61 `func _settings() -> void`
- 89 `func _next_stake() -> void`
- 95 `func _flip(key: String) -> void`
- 100 `func _waiting() -> void`
- 121 `func _process(_delta: float) -> void`

## scripts/ui/contest_results.gd (81 lignes)
Résultat d'une épreuve entre amis. Le classement se met à jour tant que d'autres courent.
- 16 `func _init(what: Contest, of: Race, result: Dictionary) -> void` : "result" vide : la fenêtre revient après avoir regardé la fin, le gain a déjà été dit.
- 39 `func _again() -> void`
- 47 `func _process(_delta: float) -> void`
- 51 `func _refresh() -> void`

## scripts/ui/dash.gd (145 lignes)
Combiné de bord : compte-tours à aiguille, vitesse, rapport, essence, température et voyants.
- 28 `func _init() -> void`
- 33 `func _process(delta: float) -> void`
- 40 `func _dir(share: float) -> Vector2`
- 44 `func _text(at: Vector2, text: String, px: int, color: Color) -> void`
- 50 `func _draw() -> void`
- 103 `func _bar(at: Vector2, length: float, share: float, color: Color) -> void`
- 109 `func _icon(name_: String, p: Vector2, c: Color) -> void`

## scripts/ui/hud.gd (248 lignes)
Affichage en jeu : argent, objectif, compteur, invites, conseils, mini-carte.
- 34 `func _ready() -> void`
- 116 `func put_behind(what: Control) -> void` : Ajoute un élément sous tous les autres panneaux.
- 121 `func _anchor(node: Control, root: Control, preset: int, offset: Vector2, size: Vector2) -> void`
- 132 `func set_money(amount: int) -> void`
- 137 `func set_letters(count: int) -> void` : Messages à lire sur le téléphone.
- 144 `func set_objective(text: String) -> void`
- 148 `func set_prompt(text: String) -> void`
- 157 `func panels() -> Dictionary` : Panneaux de l'affichage, pour les écrans qui les rangent autrement (voir platform/tactile/disposition.gd).
- 162 `func set_center(text: String) -> void`
- 167 `func set_flash(text: String, color := UIKit.TEXT) -> void` : Grand texte sous le haut de l'écran : série de drift.
- 173 `func set_fuel(share: float, liters := -1.0) -> void` : Jauge d'essence : part du réservoir, et litres restants.
- 178 `func set_clock(text: String) -> void`
- 182 `func set_race(text: String) -> void`
- 188 `func set_dash(car: GameCar, warnings := "") -> void` : Tableau de bord d'une voiture ; "warnings" : ce qui ne va pas, en toutes lettres.
- 207 `func tip(text: String, who := "Marcel") -> void`
- 211 `func toast(text: String) -> void`
- 226 `func hold_tips(on: bool) -> void` : Le téléphone passe devant les conseils : ils attendent qu'on le range.
- 231 `func _process(delta: float) -> void`

## scripts/ui/modal.gd (110 lignes)
Fenêtre centrale (boutique, atelier, pause…).
- 16 `func _init(title: String, subtitle := "", width := 560.0, height := 430.0) -> void`
- 51 `func _ready() -> void`
- 60 `func squeeze() -> void` : Petit écran : la liste raccourcit pour que le titre et « Fermer » restent visibles.
- 68 `func _focus_first() -> void` : Permet de naviguer au clavier ou à la manette.
- 77 `func _unhandled_input(event: InputEvent) -> void`
- 83 `func set_subtitle(text: String) -> void`
- 89 `func clear() -> void`
- 99 `func add_button(text: String, callback: Callable, enabled := true) -> void`
- 103 `func add_text(text: String, color := UIKit.MUTED) -> void`
- 107 `func close() -> void`

## scripts/ui/motor_bench.gd (459 lignes)
L'établi des moteurs, chez Marcel : quatre pages autour du moteur posé sur le banc. On y monte les pièces une à une, on règle, on essaie au banc de puissance, on choisit un autre moteur.
- 50 `func _init(engine_stand: Stand, camera_rig: CameraRig, first := "Monter") -> void`
- 69 `func _ready() -> void`
- 86 `func _build_panels() -> void`
- 173 `func _edges() -> void` : Panneaux à l'intérieur des bords : encoche du téléphone, télévision.
- 186 `func _fit() -> void` : Le panneau de droite épouse son contenu ; celui du bas prend la place qui reste.
- 207 `func close() -> void`
- 225 `func go(name_: String) -> void`
- 239 `func lead_to(where: String) -> void` : Mène à une pièce, ou à un réglage (« map:adv »), depuis un conseil.
- 250 `func refresh() -> void`
- 269 `func show_money() -> void` : Seulement l'argent, sans refaire la page.
- 273 `func _focus_first() -> void`
- 285 `func _unhandled_input(event: InputEvent) -> void`
- 299 `func say(text: String, seconds := 7.0) -> void`
- 304 `func pay(price: int) -> bool`
- 317 `func rebuilt() -> void` : Le moteur a changé : le banc le reprend, la partie s'enregistre.
- 323 `func curtain(open: bool) -> void` : Panneaux cachés pendant un geste, sur un petit écran.
- 331 `func middle() -> Vector3`
- 336 `func look(view: String) -> void` : Change de vue : entier, éclaté, coupe, face.
- 367 `func look_at_slot(slot: String) -> void` : Approche la caméra d'une pièce, du côté par où elle se monte.
- 387 `func select(slot: String) -> void` : Choisit une pièce ; elle s'éclaire.
- 395 `func _pinch(factor: float) -> void`
- 401 `func holding() -> bool` : Le joueur maintient-il l'appui : souris ou doigt sur la vue, ou touche d'action ?
- 405 `func _gui_input(event: InputEvent) -> void`
- 438 `func _pick(at: Vector2) -> String`
- 444 `func _process(delta: float) -> void`

## scripts/ui/motor_chart.gd (114 lignes)
La feuille du banc de puissance : chevaux et Nm sur la même échelle, selon le régime. En plus pâle, le meilleur passage de ce moteur.
- 17 `func _init() -> void`
- 25 `func _gui_input(event: InputEvent) -> void`
- 31 `static func _nice(most: float) -> float`
- 38 `func _draw() -> void`

## scripts/ui/motor_curve.gd (146 lignes)
Courbe de réglage : huit points, un par régime, qu'on tire vers le haut ou vers le bas. Souris ou doigt sur la courbe ; au clavier et à la manette, gauche et droite changent de point, haut et bas le déplacent.
- 30 `func _init() -> void`
- 38 `func _room() -> Rect2`
- 42 `func _x(rpm: float) -> float`
- 47 `func _y(v: float) -> float`
- 52 `func set_point(k: int, to: float) -> void`
- 61 `func _gui_input(event: InputEvent) -> void`
- 92 `func _near(x: float) -> int`
- 100 `func _pull(y: float) -> void`
- 105 `func _draw() -> void`

## scripts/ui/motor_gauges.gd (66 lignes)
Le tableau du banc : compte-tours, puissance du moment, et ce que disent les sondes.
- 13 `func _init() -> void`
- 18 `func _draw() -> void`

## scripts/ui/motor_market.gd (212 lignes)
Page « Moteurs » : celui de la voiture, ceux du joueur, et le catalogue de Marcel. Celui qu'on regarde apparaît sur le banc.
- 11 `func open() -> void`
- 18 `func leave() -> void`
- 25 `func fill(left: VBoxContainer, right: VBoxContainer, _foot: VBoxContainer) -> void`
- 59 `func _sheet(box: VBoxContainer, code: String) -> void`
- 79 `func _offer(box: VBoxContainer, code: String) -> void`
- 91 `func _card(box: VBoxContainer, i: int) -> void`
- 111 `func _car_spec() -> Dictionary`
- 116 `func _show_car() -> void`
- 124 `func _car_card(box: VBoxContainer) -> void`
- 137 `func _fit_in(i: int) -> void` : Sort le moteur de la voiture et met à sa place le numéro i (-1 : rien). L'ancien va sur le banc.
- 164 `func _look_at(code: String) -> void`
- 171 `func _show_mine(i: int) -> void`
- 179 `func _choose(i: int) -> void`
- 185 `func _buy(code: String, kind: String) -> void`
- 199 `func _sell(i: int) -> void`

## scripts/ui/motor_mount.gd (756 lignes)
Page « Monter » : la liste des pièces du moteur, la fiche de celle qu'on choisit, et les gestes du montage (poser, serrer à la clé dynamométrique, caler la distribution, faire les pleins). Sons pendant qu'on pose ou retire une pièce.
- 22 `func _ready() -> void`
- 28 `func open() -> void`
- 36 `func leave() -> void`
- 41 `func busy() -> bool`
- 45 `func easy() -> bool`
- 49 `func _slot(id: String) -> Dictionary`
- 53 `func _choose_next() -> void`
- 60 `func fill(left: VBoxContainer, right: VBoxContainer, _foot: VBoxContainer) -> void`
- 73 `func _list(box: VBoxContainer) -> void`
- 118 `func _card(box: VBoxContainer, id: String) -> void`
- 128 `func _card_mounted(box: VBoxContainer, id: String, info: Dictionary) -> void`
- 145 `func _measures(box: VBoxContainer, id: String, info: Dictionary, part: Dictionary) -> void` : Jeu et serrage relevés sur une pièce montée.
- 166 `func _card_empty(box: VBoxContainer, id: String, info: Dictionary) -> void`
- 197 `func _first_step(id: String) -> String` : Première pièce à poser pour pouvoir monter celle-ci.
- 202 `func _names(ids: Array) -> String`
- 207 `func _mm(v: float) -> String`
- 211 `func _gap_slider(box: VBoxContainer, id: String, opt: String, value: float, change: Callable) -> void`
- 243 `func _paints(box: VBoxContainer, id: String, part: Dictionary) -> void`
- 267 `static func _same(a: Array, b: Array) -> bool`
- 271 `func _paint(id: String, c: Array) -> void`
- 285 `func _offers(box: VBoxContainer, id: String, mounted: String) -> void` : Pièces neuves qui vont à cet emplacement.
- 310 `func pick(id: String) -> void`
- 324 `func picked(id: String) -> void`
- 329 `func _toggle_help() -> void`
- 337 `func _pour(what: int) -> void`
- 359 `func _buy(id: String, opt: String, price: int) -> void`
- 365 `func _mount_spare(id: String, index: int) -> void`
- 370 `func _put_on(id: String, part: Dictionary) -> void` : Pose cette pièce, après avoir retiré celle qui y est et tout ce qui gêne.
- 381 `func _take_off(id: String, then: Callable) -> void`
- 389 `func _let_marcel() -> void`
- 414 `func _start_queue() -> void`
- 422 `func _begin(id: String, part: Dictionary) -> void` : Commence à monter une pièce à la main.
- 443 `func _show_part(id: String, part: Dictionary) -> void` : La pièce entre dans l'image, écartée de sa place.
- 450 `func _place(id: String, k: float) -> void`
- 455 `func tick(delta: float) -> void`
- 467 `func _run_queue(delta: float) -> void` : Enchaîne démontages et remontages rapides.
- 498 `func _end() -> void`
- 504 `func _run_job(delta: float) -> void`
- 526 `func _tighten(delta: float) -> void`
- 551 `func _judge() -> void`
- 573 `func _turn_belt(way: int) -> void`
- 578 `func _set_belt() -> void`
- 587 `func _done() -> void`
- 617 `func cancel() -> bool` : Abandonne le geste en cours : la pièce retourne sur l'étagère.
- 647 `func press(_at: Vector2, _down: bool) -> bool`
- 651 `func _job_card(box: VBoxContainer) -> void`
- 675 `func draw(on: Control) -> void`
- 686 `func _center(on: Control, up: float) -> Vector2` : Milieu de la vue, entre les panneaux.
- 691 `func _draw_wrench(on: Control) -> void`
- 719 `func _draw_belt(on: Control) -> void` : Deux poulies crantées et leurs repères : celle du haut est décalée de quelques dents.
- 750 `func _unhandled_input(event: InputEvent) -> void`

## scripts/ui/motor_page.gd (132 lignes)
Une page de l'établi des moteurs (voir motor_bench.gd) : ce qu'elle affiche à gauche, à droite et en bas, et ce qu'elle fait des gestes du joueur.
- 18 `func open() -> void`
- 22 `func leave() -> void`
- 27 `func fill(_left: VBoxContainer, _right: VBoxContainer, _foot: VBoxContainer) -> void` : Remplit les panneaux. foot reste caché tant qu'on n'y met rien.
- 31 `func tick(_delta: float) -> void`
- 36 `func draw(_on: Control) -> void` : Dessin par-dessus la vue.
- 41 `func press(_at: Vector2, _down: bool) -> bool` : Appui sur la vue. Vrai : la page garde le geste, la caméra ne tourne pas.
- 46 `func picked(_slot: String) -> void` : Pièce touchée dans la vue.
- 51 `func busy() -> bool` : Un travail est en cours : on ne change pas de page.
- 56 `func cancel() -> bool` : Échap : vrai si la page avait quelque chose à annuler.
- 62 `static func tint_of(cond: float) -> Color`
- 66 `static func money(price: int) -> String`
- 70 `static func title(box: Node, text: String, size := 15) -> Label`
- 77 `static func row(box: Node, text: String, tag: String, color: Color, action: Callable, enabled := true, chosen := false, size := 15) -> Button` : Bouton de liste : texte à gauche, mention à droite.
- 95 `static func choices(box: Node, all: Array, now: Variant, change: Callable, size := 14, columns := 0) -> GridContainer` : Rangée de choix exclusifs : [clé, texte]… ; renvoie les boutons.
- 113 `static func slider(box: Node, name_: String, low: float, high: float, step: float, value: float, write: Callable, change: Callable) -> HSlider` : Ligne de réglage : nom, valeur, curseur.

## scripts/ui/motor_test.gd (265 lignes)
Page « Essayer » : démarrer, accélérer, écouter, et passer au banc de puissance.
- 21 `func open() -> void`
- 31 `func leave() -> void`
- 38 `func busy() -> bool`
- 42 `func cancel() -> bool`
- 49 `func fill(left: VBoxContainer, right: VBoxContainer, foot: VBoxContainer) -> void`
- 109 `func _friends(box: VBoxContainer) -> void` : Le joueur et ses amis, tous moteurs confondus.
- 125 `func _records(box: VBoxContainer) -> void`
- 137 `func _result(box: VBoxContainer, b: Dictionary) -> void`
- 156 `func _switch() -> void`
- 164 `func _start() -> bool`
- 181 `func _pull() -> void`
- 188 `func _begin_pull() -> void`
- 197 `func _muffler(on: bool) -> void`
- 207 `func _pulled(dyno: Dyno) -> void`
- 237 `func _broke(slot: String) -> void`
- 247 `func tick(_delta: float) -> void`

## scripts/ui/motor_tune.gd (318 lignes)
Page « Régler » : le calculateur, régime par régime. Mélange, avance, pression, gazole, rupteur, ralenti, carburant.
- 23 `func open() -> void`
- 32 `func show_table(to: String) -> void` : Va droit à un réglage (« lam », « adv »… ou « limit »).
- 38 `func _sheet() -> Dictionary`
- 42 `func _tables(e: Dictionary) -> Array`
- 49 `static func write_of(name_: String, v: float) -> String`
- 60 `func fill(left: VBoxContainer, right: VBoxContainer, foot: VBoxContainer) -> void`
- 90 `func _fuel(box: VBoxContainer, b: Dictionary, e: Dictionary) -> void`
- 101 `func _fill_up(f: String) -> void`
- 109 `func _sliders(box: VBoxContainer, b: Dictionary, e: Dictionary, brain: int) -> void`
- 123 `func easy() -> bool`
- 128 `func _map() -> Dictionary` : Réglages du joueur ; au premier changement, on part de ce que le calculateur applique déjà.
- 141 `func _set_one(key: String, v: float) -> void`
- 149 `func _changed() -> void`
- 154 `func _marcel() -> void`
- 171 `func _factory() -> void`
- 178 `func _rims(key: String, now: Array, brain: int) -> Array` : Valeurs permises, par colonne : [[bas…], [haut…]].
- 190 `func _chart(foot: VBoxContainer, b: Dictionary, e: Dictionary, brain: int) -> void`
- 236 `func _advise() -> void` : Zone conseillée pour ce qui est monté.
- 261 `func _safe_boost(e: Dictionary) -> Array` : Plus forte pression que ces pièces supportent, colonne par colonne, avec une avance adaptée.
- 282 `func _notes(box: VBoxContainer, b: Dictionary) -> void`
- 295 `static func advice(box: VBoxContainer, bench_: Control, b: Dictionary, last: Dictionary) -> void` : Lignes de conseils, chacune avec un bouton qui mène au bon endroit.
- 304 `func _to_part(id: String) -> void`
- 308 `func tick(delta: float) -> void`

## scripts/ui/motor_zone.gd (15 lignes)
Curseur qui montre en vert la zone conseillée.
- 7 `func _draw() -> void`

## scripts/ui/name_tags.gd (65 lignes)
Le nom de chaque ami au-dessus de lui, écrit à pleine finesse par-dessus l'image du monde.
- 10 `func _init(what: Online) -> void`
- 17 `func _process(_delta: float) -> void`
- 22 `func _draw() -> void`
- 61 `func _line(font: Font, text: String, foot: Vector2, size_: int, color: Color) -> void`

## scripts/ui/online_menu.gd (212 lignes)
Écran « Jouer avec des amis » : ouvrir une partie, en rejoindre une avec un code, voir qui est là.
- 16 `func _init(what: Online, owner_game: Node) -> void`
- 25 `func _exit_tree() -> void`
- 32 `func _draw_page() -> void`
- 50 `func _field(text: String, hint: String, most: int) -> LineEdit`
- 63 `func _alone() -> void`
- 100 `func _draw_rooms() -> void` : Parties ouvertes sur le même réseau : un clic suffit, sans code.
- 120 `func _waiting() -> void`
- 130 `func _together() -> void`
- 146 `func _show_code() -> void`
- 171 `func _line(id: int, title: String, friend: bool) -> void`
- 188 `func _process(delta: float) -> void`
- 197 `func _refresh_lines() -> void`

## scripts/ui/road_map.gd (220 lignes)
Carte routière : petite (centrée sur le joueur, cap vers le haut) ou grande (toute la région, nord en haut).
- 51 `func _init(large := false) -> void`
- 67 `static func thin(points: PackedVector3Array, step := 9.0) -> PackedVector2Array` : Allège un tracé : un point tous les "step" mètres.
- 78 `func load_world(world: World) -> void`
- 101 `static func _hills(world: World) -> ImageTexture` : Relief vu du ciel : vert en plaine, brun puis gris en montagne, avec les ombres d'un soleil au nord-ouest.
- 123 `func to_map(p: Vector2) -> Vector2`
- 128 `func fit() -> void` : Grande carte : cadre toutes les routes.
- 138 `func _process(_delta: float) -> void`
- 150 `func _draw() -> void`
- 155 `func _label(at: Vector2, text: String, big_text: bool, taken: Array) -> void` : Nom d'un lieu : au-dessus, sinon à droite, à gauche ou dessous, là où rien d'autre n'est écrit.
- 174 `func _draw_over() -> void`

## scripts/ui/start_menu.gd (109 lignes)
Écran d'accueil : ma partie, ou une nouvelle, qui commence par la création du personnage.
- 29 `func _ready() -> void`
- 78 `func _edit() -> void`
- 84 `func set_look(edited: Dictionary) -> void` : Retour de l'éditeur de personnage.
- 95 `func _new_pressed() -> void`
- 105 `func _away() -> void` : Laisse la place à l'éditeur de personnage.

## scripts/ui/tune_panel.gd (153 lignes)
Onglet « Réglages moteur » de l'atelier : quelques vis, ce qu'elles changent, et l'avis de Marcel.
- 25 `func setup(of: GameCar, changed: Callable) -> void`
- 52 `func _gearbox() -> void` : Embrayage et boîte : ce que donne le moteur, ce qu'elle tient, et de quoi la changer.
- 60 `func _show_gearbox() -> void`
- 77 `func _change_gearbox(lvl: int, cost: int) -> void`
- 89 `func _row(key: String) -> void`
- 109 `func _turn(value: float, key: String) -> void`
- 117 `func _reset() -> void`
- 127 `static func value_text(info: Dictionary, look: Dictionary, key: String) -> String`
- 141 `func _show() -> void`

## scripts/ui/ui_kit.gd (56 lignes)
Petits éléments d'interface communs.
- 10 `static func style(color: Color, radius := 12, pad := 14) -> StyleBoxFlat`
- 18 `static func panel(color := Color(0.05, 0.06, 0.08, 0.84), pad := 14) -> PanelContainer`
- 24 `static func label(text: String, size := 18, color := TEXT) -> Label`
- 32 `static func wrapped(text: String, size := 16, color := MUTED) -> Label`
- 39 `static func button(text: String, callback: Callable, enabled := true, size := 17) -> Button`

## scripts/ui/update_card.gd (119 lignes)
Carte posée à droite de l'accueil quand il y a une mise à jour : ce qu'elle apporte, le bouton pour l'installer, puis l'avancement. Au premier lancement qui suit, elle rappelle ce qui est nouveau. Cachée le temps d'un autre écran.
- 22 `func _init(updater: Updater) -> void`
- 32 `func _ready() -> void`
- 41 `func reach_from(buttons: Array[Button], home: Button) -> void` : La croix de la manette passe de la colonne de gauche à cette carte, et en revient sur « home ».
- 47 `func _show() -> void`
- 106 `func _news(lines: PackedStringArray) -> void`
- 113 `func _title(text: String) -> void`
- 117 `func _line(text: String, color := UIKit.MUTED) -> void`

## scripts/ui/workshop.gd (1537 lignes)
Atelier en 3D : on tourne autour de la voiture, on choisit une pièce, on dévisse, on revisse, et au garage on repeint, on change les jantes, on redresse la tôle.
- 98 `func _init(game_car: GameCar, garage: bool, camera_rig: CameraRig = null, first := "Moteur") -> void`
- 116 `func _ready() -> void`
- 138 `func _pinch(factor: float) -> void` : Deux doigts qui s'écartent : on s'approche.
- 144 `func _edges() -> void` : Panneaux à l'intérieur des bords : encoche du téléphone, télévision.
- 161 `func _curtain(open: bool) -> void` : Petit écran : pendant le travail, les panneaux laissent toute la place aux vis.
- 167 `func _unhandled_input(event: InputEvent) -> void`
- 179 `func _build() -> void`
- 245 `func close() -> void`
- 263 `func _go(name_: String) -> void`
- 279 `func _look_at_tab() -> void`
- 300 `func _aim(at: Vector3, from: Vector3, distance: float) -> void` : Place la caméra : point visé et direction dans le repère de la voiture.
- 308 `func _center_of(slot: String) -> Vector3`
- 317 `func _in_car(node: Node3D) -> Transform3D`
- 321 `func _select(slot: String) -> void`
- 335 `func _look_at_slot(slot: String) -> void`
- 361 `func _color_for(cond: float) -> Color`
- 365 `func _has_tool(slot: String) -> bool`
- 370 `func summary() -> String`
- 378 `func _wipe(box: Node) -> void`
- 384 `func refresh() -> void`
- 414 `func _fit_right() -> void` : Le panneau de droite épouse son contenu, une fois les textes mis à la ligne.
- 422 `func _focus_first() -> void`
- 432 `func _part_list() -> void`
- 464 `func _part_card(slot: String) -> void`
- 506 `func _buy(slot: String, price: int) -> void`
- 516 `func say(text: String) -> void`
- 522 `func _gui_input(event: InputEvent) -> void`
- 558 `func _pick_tab(slot: String) -> void`
- 567 `func _light(slot: String, on: bool) -> void`
- 577 `func _pick(at: Vector2) -> String` : Pièce visible sous le pointeur.
- 612 `static func _hex() -> ArrayMesh`
- 638 `func _ghost(slot: String) -> Node3D` : Copie d'une pièce, que l'on peut approcher ou retirer sans toucher à la voiture.
- 656 `func _spots(slot: String) -> Array` : Emplacement des vis : [position, direction de sortie], dans le repère de la voiture.
- 712 `func _begin(slot: String, index: int) -> void` : index -1 : démontage ; sinon montage de cette pièce du coffre (la pièce en place sort d'abord).
- 731 `func _place_bolts() -> void`
- 753 `func _bolt_under(at: Vector2) -> int`
- 769 `func _process(delta: float) -> void`
- 786 `func _night() -> float`
- 791 `func _run_job(delta: float) -> void`
- 850 `func _part_out() -> void`
- 867 `func _part_in() -> void`
- 882 `func _cancel_job() -> void`
- 891 `func _install(index: int) -> void`
- 907 `func _remove(slot: String) -> void`
- 915 `func _keep_window(slot: String, part: Dictionary) -> void` : Une porte (ou un hayon) se démonte avec sa vitre, intacte ou brisée.
- 921 `func _fit_window(slot: String, part: Dictionary) -> void`
- 927 `func _apply() -> void`
- 934 `func _draw_overlay() -> void`
- 953 `func _try(key: String, value: Variant) -> void`
- 965 `func _drop_draft() -> void` : Remet la voiture comme avant l'essai.
- 975 `func _pay(price: int, sound: String, text: String) -> void`
- 1003 `func _title(box: Node, text: String) -> void`
- 1007 `func _swatches(box: Node, choices: Dictionary, key: String) -> void`
- 1027 `func _mixer(box: Node, key: String) -> void` : Trois curseurs : teinte, intensité, clarté. N'importe quelle couleur est possible.
- 1048 `func _choices(box: Node, names: Dictionary, key: String, columns := 2) -> void`
- 1064 `func _confirm(price: int, text: String, sound: String, done: String, note := "") -> void`
- 1069 `func _draw_quote() -> void`
- 1089 `func _paint_panel() -> void`
- 1109 `func _stickers() -> Array`
- 1113 `func _keep_stickers(list: Array, redraw := true) -> void`
- 1120 `func _set_sticker(key: String, value: Variant, redraw := false) -> void` : Change un réglage de l'autocollant choisi.
- 1127 `func _add_sticker(kind: String) -> void`
- 1140 `func _see_sticker() -> void`
- 1149 `func _touch(at: Vector2) -> Array` : Point de la carrosserie sous le pointeur : [côté, x vers l'arrière, y], ou rien.
- 1185 `func _seize(at: Vector2) -> bool` : Prend l'autocollant sous le pointeur : il suit la souris.
- 1200 `func _slide(at: Vector2) -> void`
- 1220 `func _drop_at(at: Vector2) -> void` : Clic sans glisser : l'autocollant choisi vient se poser là.
- 1229 `func _sticker_button(s: Dictionary, wide: float, action: Callable, chosen := false) -> Button`
- 1239 `func _flow(box: Node) -> HFlowContainer`
- 1247 `func _slider(box: Node, title: String, low: float, high: float, step: float, value: float, change: Callable) -> void`
- 1264 `func _sticker_panel() -> void`
- 1287 `func _sticker_settings(s: Dictionary, list: Array) -> void`
- 1359 `func _move_side(side: String) -> void`
- 1371 `func _rim_panel() -> void`
- 1383 `func _inside_panel() -> void`
- 1397 `func _care_panel() -> void`
- 1421 `func _broken_windows() -> int`
- 1429 `func _overgrown() -> bool`
- 1435 `func _service_price(id: String) -> int`
- 1443 `func _burnt_panels() -> Array`
- 1447 `func _serve(id: String) -> void`
- 1515 `func _fix_panel(slot: String) -> void`

## scripts/world/beams.gd (85 lignes)
Cônes de lumière et halos des lampadaires : tous dessinés en une seule fois (instancing), seulement quand ils sont allumés. En « Élevée » et « Ultra », la vraie brume éclairée les remplace ; le halo reste.
- 11 `func setup(world: World) -> void`
- 35 `static func _shape() -> ArrayMesh` : Un cône ouvert vers le bas, haut et large d'un mètre, puis le carré du halo (UV2.y = 1) et celui du reflet au sol (UV2.y = 2).
- 58 `func air(share: float) -> void` : Part de brume, d'eau ou de poussière que la lumière éclaire.
- 63 `func light(on: float) -> void`
- 69 `func roofed(share: float) -> void` : L'œil est-il sous un toit ? Le sol y est sec : pas de reflet de lampe tout près de lui.
- 74 `func set_quality(_level: int) -> void`
- 78 `func _show() -> void`

## scripts/world/city.gd (611 lignes)
Grandval, la grande ville : rues, trottoirs, feux, arbres, place et parc. Les immeubles sont dans city_block.gd, le plan (rues, îlots, feux) dans city_plan.gd. Tout est posé à l'altitude Plan.Y : ici, y = 0 est la chaussée.
- 39 `func build(w: World) -> void`
- 78 `func _materials() -> void`
- 101 `func _glowing(tone: Color) -> StandardMaterial3D`
- 112 `func set_night(on: float, dark: float, hour: float) -> void` : Fenêtres, enseignes, couronnes et balises, selon la nuit (0 à 1) et l'heure.
- 122 `func _process(delta: float) -> void`
- 129 `func solid(center: Vector3, size: Vector3, yaw := 0.0) -> void` : Boîte de collision ; center dans le repère de la ville.
- 141 `func _outer() -> Rect2`
- 147 `func _ground() -> void` : Collisions : une dalle pour les rues, un plateau par îlot avec un bord en pente douce que les roues montent.
- 169 `func _plateau(tris: PackedVector3Array, b: Rect2) -> void`
- 182 `func _streets() -> void` : Toutes les chaussées en un maillage : un ruban entre deux carrefours, une simple dalle dans les carrefours.
- 203 `func _strip(a: Array, from: Vector2, to: Vector2, h: float) -> void`
- 222 `func _slab(a: Array, r: Rect2, y: float) -> void`
- 232 `func _pavement(c: int, r: int) -> void`
- 250 `func _outside() -> void` : Le bord extérieur du boulevard : trottoir, puis une rangée d'arbres et une haie qui cachent la fin de la ville.
- 282 `func _tree(x: float, z: float, size: float, y := 0.0) -> void`
- 288 `func _crossings() -> void`
- 316 `func _arrives(i: int, j: int, way: Vector3) -> bool` : Y a-t-il une rue qui débouche dans ce carrefour en roulant dans ce sens ?
- 326 `func _quad_on_road(o: Vector3, a: Vector3, b: Vector3) -> void`
- 334 `func _zebra(m: Vector3, way: Vector3, right: Vector3, wide: float) -> void`
- 341 `func _signal(lamps: SurfaceTool, at: Vector3, way: Vector3, right: Vector3, i: int, j: int, north: bool) -> void` : Poteau, caisson et ses trois lampes, tourné vers ceux qui arrivent ; un petit rappel à hauteur d'yeux.
- 361 `func _lamp_disc(st: SurfaceTool, m: Vector3, right: Vector3, radius: float, tone: Color) -> void`
- 376 `func _along(step: float, clear: float, place: Callable) -> void` : Appelle place(point au bord du trottoir, vers l'îlot, sens de la rue) tous les « step » mètres, entre les carrefours.
- 389 `func _lamp_posts() -> void`
- 395 `func _lamp_post(at: Vector3, out: Vector3) -> void` : Mât de rue : une crosse au-dessus de la chaussée et une lanterne plate.
- 408 `func _avenue_trees() -> void` : Platanes des deux grandes avenues, chacun dans sa grille ; bancs entre les arbres.
- 429 `func shop_row(block: Node3D, o: Vector3, right: Vector3, out: Vector3, w: float, base: float, bay: float, id: int) -> void` : Enseignes des boutiques d'une façade ancienne : mêmes boutiques, mêmes métiers que dans city_facade.gdshader.
- 449 `func _sign_quad(st: SurfaceTool, m: Vector3, right: Vector3, half: float, cell: Vector2) -> void`
- 461 `func _awning(block: Node3D, m: Vector3, right: Vector3, out: Vector3, half: float) -> void` : Store de toile déplié au-dessus de la vitrine.
- 472 `func _finish_names(block: Node3D) -> void`
- 484 `func tower_sign(block: Node3D, text: String, at: Vector3, yaw: float, tall: float) -> void` : Grandes lettres au sommet d'une tour.
- 500 `func _lawn(r: Rect2, y: float) -> void`
- 505 `func garden(r: Rect2) -> void` : Pelouse, bordure et quelques arbres entre deux immeubles.
- 513 `func _square(p: Rect2) -> void` : Place de la République : fontaine, platanes, bancs, et la voiture dressée que la ville a offerte à ses mécaniciens.
- 534 `func _statue(foot: Vector3) -> void`
- 548 `func _park(p: Rect2) -> void` : Parc Pasteur : pelouses, allées de gravier, bassin.
- 573 `func _car_park(p: Rect2) -> void` : Parking Gambetta : une nappe d'enrobé, des places en épi, le point de rendez-vous des coureurs de nuit.
- 599 `func _probes() -> void` : Reflets du décor sur les carrosseries, au cœur de la ville. Pas plus de huit zones dans tout le jeu : au-delà, le moteur s'arrête net.

## scripts/world/city_block.gd (435 lignes)
Un îlot de Grandval : ses immeubles, leurs toits, leurs balcons et leurs enseignes. Les murs tiennent en un maillage, les volumes de pierre et de zinc en un autre, et les petits détails ne s'affichent que de près.
- 27 `func setup(owner_: Node3D, column: int, row: int) -> void`
- 53 `func _finish() -> void`
- 65 `func _mount(mesh: ArrayMesh, mat: Material, far: float) -> MeshInstance3D`
- 76 `func _pick(list: Array) -> Variant`
- 80 `func _next() -> int`
- 85 `func _look(style: int, bay: float, floor_: float, base: float, tint: Color) -> Dictionary`
- 92 `func _old_block(p: Rect2, skip := "") -> void` : Immeubles serrés tout autour d'une cour. skip : côtés laissés libres (« n », « s », « e », « o »).
- 112 `func _row(o: Vector3, right: Vector3, length: float, deep: float, ends: bool) -> void` : Une rangée d'immeubles, de gauche à droite vue de la rue. ends : ses deux bouts donnent aussi sur une rue.
- 123 `func _old_house(o: Vector3, right: Vector3, w: float, deep: float, left_street: bool, right_street: bool) -> void`
- 173 `func _roof(o: Vector3, right: Vector3, out: Vector3, w: float, deep: float, brick: bool) -> void` : Comble brisé : une pente raide d'ardoise ou de zinc percée de lucarnes, puis un toit presque plat et des cheminées.
- 219 `func _balcony(o: Vector3, right: Vector3, out: Vector3, x0: float, x1: float, tint: Color) -> void` : Balcon filant : dalle de pierre et garde-corps de fer.
- 234 `func _guard(o: Vector3, a: Vector3, tall: float) -> void` : Garde-corps : un panneau dont city_rail.gdshader découpe les barreaux.
- 245 `func _court(area: Rect2) -> void`
- 255 `func _volume(points: PackedVector2Array, low: float, high: float, look: Dictionary, solid := true, busy := true) -> void` : Volume droit, toit plat, acrotère et machines sur le toit.
- 279 `static func _bounds(points: PackedVector2Array) -> Rect2`
- 287 `func _machines(area: Rect2, y: float) -> void` : Climatisations, édicule d'ascenseur, antennes.
- 301 `static func _rect(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array`
- 306 `static func _cut(x0: float, z0: float, x1: float, z1: float, k: float) -> PackedVector2Array` : Rectangle aux angles coupés.
- 310 `static func _oval(m: Vector2, rx: float, rz: float, count: int) -> PackedVector2Array`
- 318 `func _offices(p: Rect2) -> void`
- 331 `func _flats(p: Rect2) -> void` : Deux barres d'habitation autour d'un jardin.
- 343 `func _crown(points: PackedVector2Array, y: float, mast: float, beacons := true) -> void` : Couronne lumineuse, balises rouges et flèche au sommet d'une tour.
- 364 `func _towers_a(p: Rect2) -> void` : La tour Horizon, la plus haute, sur son socle de boutiques.
- 383 `func _towers_b(p: Rect2) -> void` : Une tour ovale et une dalle de béton aux fenêtres profondes.
- 397 `func _walls_only(points: PackedVector2Array, low: float, high: float, look: Dictionary) -> void` : Tour ronde : sa collision est une boîte un peu plus petite que son tour.
- 405 `func _towers_c(p: Rect2) -> void` : La tour Magellan : deux lames sombres décalées ; à côté, un prisme de verre au sommet en biseau.
- 423 `func _hotel(p: Rect2) -> void`

## scripts/world/city_life.gd (214 lignes)
La vie de Grandval : des passants autour du joueur, qui traversent quand leur feu le permet, et les voitures garées.
- 26 `func setup(w: World) -> void`
- 32 `func populate(host: Node) -> Array` : Crée les passants ; ils restent cachés tant que personne n'est en ville.
- 43 `func _sleep(n: NPC, on: bool) -> void`
- 48 `func _process(_delta: float) -> void`
- 70 `func clear_streets(on: bool) -> void` : Pendant une course en ville, les passants restent sur leur trottoir ; ceux qui traversaient disparaissent sous le rideau.
- 78 `func _bring(n: NPC, eye: Vector3) -> void` : Fait apparaître un passant sur un trottoir voisin, hors de la vue.
- 104 `static func route(c: int, r: int, kind: int) -> PackedVector3Array` : Promenade : le tour d'un îlot, ou de deux îlots voisins en traversant la rue.
- 135 `func _may_cross(from: Vector3, to: Vector3, n: NPC) -> bool` : Avant de quitter le trottoir : le feu des voitures est-il rouge, et pour assez longtemps ?
- 156 `func _park_cars() -> void` : Deux silhouettes par voiture, détaillée de près et simple de loin, regroupées par îlot et par modèle.
- 202 `func _dressed(mesh: ArrayMesh) -> ArrayMesh` : Copie d'une silhouette, habillée de matières qui se dessinent par paquets.

## scripts/world/city_plan.gd (99 lignes)
Plan de Grandval : rues, carrefours, feux, îlots et immeubles. Que des chiffres, les mêmes pour tout le monde : la circulation, la carte, le GPS et les façades les lisent tous ici. Axes des rues nord-sud (x) et est-ouest (z). Les premiers et les derniers forment le boulevard qui fait le tour.
- 29 `static func half(axis: int) -> float`
- 34 `static func block(c: int, r: int) -> Rect2` : Îlot (colonne, rangée) de bordure à bordure.
- 41 `static func walks(c: int, r: int) -> Vector4` : Largeur des trottoirs d'un îlot : ouest, nord, est, sud. Les deux avenues du milieu ont les plus larges.
- 46 `static func plot(c: int, r: int) -> Rect2` : Terrain à bâtir de l'îlot, trottoirs retirés.
- 52 `static func use(c: int, r: int) -> String`
- 56 `static func inside(x: float, z: float) -> bool`
- 61 `static func has_lights(i: int, j: int) -> bool` : Le carrefour (i, j) a-t-il des feux ? Partout au centre, et aux trois portes de la ville.
- 66 `static func light(i: int, j: int, north: bool, clock: float) -> int` : Couleur du feu : 0 vert, 1 orange, 2 rouge. north : pour ceux qui roulent du nord au sud ou l'inverse.
- 74 `static func shift(i: int, j: int) -> float` : Décalage entre carrefours voisins : ils ne changent pas tous à la même seconde.
- 79 `static func crossing(p: Vector3) -> Vector2i` : Carrefour le plus proche d'un point : (i, j).
- 90 `static func street_at(x: float, z: float) -> String` : Nom de la rue où l'on se trouve, vide entre deux rues.

## scripts/world/city_showroom.gd (232 lignes)
Le hall de la concession de Grandval, à l'ouest du parking Gambetta : vitrines, plateau tournant, accueil, salon. Les voitures et la vendeuse sont dans deal/dealership.gd. Positions en altitude réelle.
- 26 `func _ready() -> void`
- 32 `func _shell() -> void`
- 99 `static func _pane() -> StandardMaterial3D`
- 106 `func _furnish() -> void`
- 188 `func _light() -> void`
- 217 `func _process(delta: float) -> void` : Les portes vitrées glissent dès qu'on approche.
- 228 `func _slide() -> void`

## scripts/world/city_tower.gd (221 lignes)
Le belvédère de la tour Horizon : l'entrée sur l'avenue, l'ascenseur, la terrasse à 170 mètres et ses longues-vues.
- 24 `func _ready() -> void`
- 29 `func _holder(far: float) -> Node3D`
- 36 `func _show(mb: MeshBuilder, holder: Node3D) -> void`
- 42 `func _entrance() -> void`
- 64 `func _edge() -> PackedVector2Array`
- 70 `func _terrace() -> void`
- 127 `func _slab(body: StaticBody3D, at: Vector3, size: Vector3, yaw: float) -> void`
- 137 `func _telescope(mb: MeshBuilder, at: Vector3, yaw: float) -> void`
- 152 `func offer(at: Vector3) -> Array` : Ce qu'on peut faire ici, à pied : [texte, action] ou [].
- 171 `func go(up: bool) -> void`
- 188 `func set_down(at: Vector3, yaw: float) -> void`
- 197 `func _look(g: Array) -> void`
- 207 `func stop_looking() -> void`
- 217 `func _process(_delta: float) -> void` : Un message, une épreuve, un pas de côté : on lâche la longue-vue.

## scripts/world/city_walls.gd (59 lignes)
Les murs de Grandval : de grands panneaux plats que city_facade.gdshader habille de fenêtres. Un seul maillage par îlot.
- 16 `func wall(o: Vector3, a: Vector3, tall: float, look: Dictionary) -> void` : Mur vu de face : o en bas à gauche, a vers la droite, haut de tall mètres. look : {style, bay, floor, base, tint, id}.
- 33 `func prism(points: PackedVector2Array, low: float, high: float, look: Dictionary) -> void` : Tous les murs d'un volume droit. points : le tour vu du ciel, du sud-ouest vers le sud-est, puis le nord.
- 40 `static func rect(r: Rect2) -> PackedVector2Array`
- 44 `func mesh() -> ArrayMesh`

## scripts/world/garage_decor.gd (443 lignes)
Le bazar du garage de Marcel : étagères, pneus, fûts, compresseur, affiches, sol taché. Un seul maillage, une seule matière. L'image vient de outils/garage_murs.py, qui peint aussi l'ombre au pied de chaque objet : déplacer un objet, c'est la refaire.
- 41 `func _init() -> void`
- 74 `static func blocks(where: Transform3D) -> bool` : Une voiture posée ici serait-elle dans un des gros objets ? Une partie enregistrée avant eux peut l'y avoir laissée.
- 90 `func _add(corners: Array, far: bool) -> void`
- 96 `func _vertex(p: Vector3, n: Vector3, uv: Vector2, tint: Color, metal: float, ground := 0.0) -> void`
- 105 `func _ink(c: Color, rough: float) -> Color` : Teinte telle qu'on la voit, avec la rugosité rangée dans l'alpha.
- 112 `func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, id := "plain", tint := Color.WHITE, rough := 0.75, metal := 0.0) -> void` : Quatre coins dans le sens inverse des aiguilles d'une montre, en partant du bas à gauche.
- 125 `func _box(foot: Vector3, size: Vector3, yaw: float, tint: Color, id := "plain", rough := 0.75, metal := 0.0, back := false) -> void` : Boîte posée sur "foot" : l'image devant (vers "yaw"), la teinte ailleurs. Le dessous et le dos ne se voient jamais.
- 139 `func _panel(at: Vector3, size: Vector2, yaw: float, id: String, lean := 0.0, rough := 0.8) -> void` : Panneau accroché au mur, à "lean" radians de l'horizontale.
- 147 `func _lathe(foot: Vector3, axis: Vector3, profile: Array, sides: int, id: String, tint: Color, rough := 0.7, metal := 0.0, turns := 1, spin := 0.0) -> void` : Forme tournée autour de "axis" : profil en (rayon, hauteur), image enroulée "turns" fois.
- 178 `func _disc(at: Vector3, axis: Vector3, radius: float, sides: int, tint: Color, rough := 0.7, metal := 0.0) -> void`
- 182 `func _tube(path: Array, radius: float, tint: Color, rough := 0.6, metal := 0.0, sides := 5) -> void`
- 204 `func _floor() -> void`
- 214 `func _shelves() -> void` : Trois travées de tôle grise contre le mur du fond, chargées de cartons, d'huile et de batteries.
- 235 `func _goods(what: int, at: Vector3, room: float) -> float` : Pose un article contre "at" (son bord gauche) et rend la place qu'il a prise.
- 258 `func _can(foot: Vector3, yaw: float, id: String) -> void`
- 268 `func _tyre(foot: Vector3, axis: Vector3, spin: float, open := false, sides := 12) -> void` : Un pneu ; "open" : celui du dessus, dont on voit l'intérieur et les flancs bombés.
- 275 `func _tyres() -> void`
- 298 `func _bench() -> void` : Sur l'établi et dessous. Le coffre à outils et l'étau sont posés par world.gd.
- 332 `func _rag(at: Vector3, yaw: float, tint: Color) -> void` : Un chiffon jeté : neuf points froissés.
- 344 `func _drum(foot: Vector3, tint: Color, spin: float) -> void`
- 350 `func _east_side() -> void`
- 388 `func _clock(at: Vector3, radius: float) -> void` : L'horloge est ronde : un panneau carré montrerait le fond de l'image dans ses coins.
- 402 `func _hung() -> void` : Ce qui est accroché aux murs.
- 437 `func _cabin() -> void` : Le cadre de la cabine de peinture et sa plaque, à la place d'un texte flottant.

## scripts/world/homes.gd (308 lignes)
L'impasse des Tilleuls : huit maisons avec leur garage, une par joueur. Les murs sont posés par le village (build, un seul maillage pour tous) ; ce fichier garde les portes de garage, l'intérieur de MA maison et son nom.  Repère d'une parcelle : l'origine au pied de la façade, +Z vers la rue, comme les autres maisons du village.
- 39 `static func plot(i: int) -> Transform3D` : Repère de la parcelle : les quatre premières au nord de l'impasse, les autres en face.
- 45 `static func bay(i: int) -> Transform3D` : La voiture rangée dans le garage, le nez vers le fond.
- 50 `static func drive(i: int) -> Transform3D` : Une voiture devant la porte du garage.
- 55 `static func doorstep(i: int) -> Vector3` : Devant la porte de la maison.
- 60 `static func inside(i: int, p: Vector3) -> bool` : Dans mon garage ou devant : [position dans le repère de la parcelle] est-elle chez moi ?
- 67 `static func around(i: int, p: Vector3) -> bool`
- 74 `static func address(i: int) -> String`
- 79 `static func number(i: int) -> int` : Pairs d'un côté, impairs de l'autre, comme dans toutes les rues de France.
- 85 `func build(village: Node3D) -> void`
- 108 `func _garage(_i: int, p: Transform3D, yaw: float, wall: String, mb: MeshBuilder, mats: Dictionary) -> void`
- 133 `func _yard(i: int, p: Transform3D, yaw: float, mb: MeshBuilder, mats: Dictionary) -> void`
- 158 `func _gate(i: int, p: Transform3D) -> void` : Porte basculante : elle se lève et se range sous le plafond.
- 180 `func _plaque(mb: MeshBuilder, mats: Dictionary) -> void`
- 192 `func settle(i: int, title := "") -> void` : Cette maison devient la mienne : mon nom sur la boîte, le garage aménagé.
- 204 `func _furnish(i: int) -> void`
- 258 `static func under_gate(i: int, p: Vector3, half: float) -> bool` : Une voiture sous la porte ? Elle ne doit pas se refermer dessus.
- 264 `func name_neighbours(names: Dictionary) -> void` : Les noms des amis sur leur boîte aux lettres : maison -> nom.
- 274 `static func _box_front(p: Transform3D) -> Vector3`
- 279 `func hold(wanted: Dictionary) -> void` : Portes à garder ouvertes, toutes à la fois.
- 284 `func hold_open(i: int, on: bool) -> void` : Garde ma porte ouverte (le joueur est tout près) ou la laisse redescendre.
- 288 `func is_open(i: int) -> bool`
- 292 `func _process(delta: float) -> void`

## scripts/world/houses.gd (938 lignes)
Les maisons : murs percés, encadrements, volets, portes, toits débordants, cheminées, et des vitres qui donnent sur une vraie pièce. Trois maillages par maison : le gros œuvre, les petits détails vus de près, une version simple au loin. Toutes les vitres tiennent en un seul maillage, et les ombres simplifiées en un autre. Selon la qualité : distance où la version simple prend le relais, puis celle des petits détails (tuiles de rive, chevrons, antennes). Teintes d'enduit, de volets et de portes, telles qu'on les voit à l'écran.
- 111 `func setup(noise: Texture2D) -> void`
- 124 `func wall_material() -> ShaderMaterial`
- 128 `func glass_material() -> ShaderMaterial`
- 133 `func set_night(dark: float, hour: float) -> void` : Fenêtres allumées : dark va de 0 le jour à 1 la nuit ; après minuit, la moitié du village dort.
- 141 `func _pick(list: Array) -> Variant`
- 145 `static func _lin(c: Color) -> Color`
- 150 `func style_of(center: Vector3, wall: String, shutter: String) -> Dictionary` : Caractère d'une maison : matières, couleurs et manies, tirés de sa place dans le village.
- 183 `func _other(what: String, list: Array) -> Variant` : Tire dans la liste autre chose que la maison précédente : deux voisines ne se ressemblent pas.
- 188 `func add(center: Vector3, width: float, depth: float, floors: int, yaw: float, wall: String, shutter: String, extra := {}) -> Node3D` : Bâtit une maison ; center au sol, façade vers +Z avant rotation. extra : ce qui est propre aux commerces et à la mairie.
- 234 `func _mount(root: Node3D, mesh: ArrayMesh, mat: Material) -> MeshInstance3D`
- 244 `func finish() -> void` : Une fois toutes les maisons posées : les vitres, puis les formes simples qui font l'ombre (village et hameau à part).
- 262 `func set_quality(level: int) -> void` : Distances de détail et finesse des ombres. L'ombre vient des formes simples, sauf dans les deux plus beaux niveaux.
- 279 `func _openings(k: int, side: Flank, floors: int, columns: int, style: Dictionary) -> Array` : Fenêtres et portes d'un côté : x0, x1, y0, y1 en mètres depuis le coin bas gauche.
- 318 `func _window(x: float, y: float, w: float, h: float, style: Dictionary) -> Dictionary`
- 334 `static func _dark(y: float, top: float, eaves: bool) -> float`
- 340 `func _facade(s: Shell, side: Flank, top: float, holes: Array, style: Dictionary, eaves: bool) -> void` : Mur percé : bandes horizontales entre les lignes des ouvertures, découpées autour d'elles.
- 388 `func _reveal(s: Shell, side: Flank, hole: Dictionary, style: Dictionary, deep: float) -> void` : Tableaux : l'épaisseur du mur autour de l'ouverture.
- 403 `func _fill(s: Shell, fine: Shell, far: Shell, glass: Panes, side: Flank, hole: Dictionary, style: Dictionary) -> void` : Remplit une ouverture : tableaux, encadrement, appui, volets, vitre ou porte.
- 424 `func _surround(s: Shell, side: Flank, hole: Dictionary, style: Dictionary) -> void`
- 458 `func _leaves(s: Shell, far: Shell, side: Flank, hole: Dictionary, style: Dictionary) -> void`
- 497 `func _door(s: Shell, fine: Shell, far: Shell, side: Flank, hole: Dictionary, style: Dictionary, deep: float) -> void`
- 524 `func _plate(fine: Shell, side: Flank, hole: Dictionary) -> void`
- 531 `func _dress(s: Shell, fine: Shell, far: Shell, side: Flank, h: float, floors: int, holes: Array, style: Dictionary) -> void` : Soubassement, bandeau, corniche, coffrets et câbles d'une grande façade.
- 570 `func _corners(s: Shell, sides: Array, h: float, style: Dictionary) -> void` : Chaînes d'angle : pierres longues et courtes en alternance.
- 593 `func _hall(s: Shell, fine: Shell, far: Shell, glass: Panes, front: Flank, h: float, style: Dictionary) -> void` : Avancée centrale de la mairie : perron, grande porte, balcon, fronton. L'horloge et les textes sont posés par le village.
- 652 `func _shop(s: Shell, fine: Shell, far: Shell, root: Node3D, front: Flank, style: Dictionary) -> void` : Devanture peinte : soubassement à panneaux, pilastres, bandeau de l'enseigne, vitres devant l'étalage.
- 699 `func _roof(s: Shell, fine: Shell, far: Shell, width: float, depth: float, h: float, style: Dictionary) -> void`
- 790 `func _slope_quad(s: Shell, p: Vector3, q: Vector3, r: Vector3, t: Vector3, at: Vector2) -> void`
- 801 `func _tile_ends(fine: Shell, x0: float, span: float, foot: Array, y: float, face: float, run: float, slope: float, tint: Color, pitch: float) -> void` : Bouts de tuiles arrondis au bord du toit.
- 824 `func _chimneys(s: Shell, fine: Shell, far: Shell, width: float, depth: float, h: float, style: Dictionary) -> void`
- 850 `func _aerial(fine: Shell, foot: Vector3) -> void` : Antenne râteau, tournée vers l'émetteur.
- 868 `func _dormers(s: Shell, far: Shell, glass: Panes, width: float, depth: float, h: float, columns: int, style: Dictionary) -> void` : Lucarnes sur le versant de la rue.
- 913 `func _gutters(s: Shell, fine: Shell, width: float, depth: float, h: float, style: Dictionary) -> void`

## scripts/world/mesh_builder.gd (114 lignes)
Regroupe la géométrie par matériau pour limiter le nombre d'objets à dessiner. Les faces sont données dans le sens inverse des aiguilles d'une montre vues de face.
- 12 `func _st(mat: Material) -> SurfaceTool`
- 20 `func tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void`
- 29 `func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void`
- 34 `func box(mat: Material, center: Vector3, size: Vector3, yaw := 0.0) -> void`
- 49 `func gable_roof(roof: Material, gable: Material, base: Vector3, width: float, depth: float, height: float, yaw := 0.0) -> void` : Toit à deux pentes : "base" est le centre au niveau du haut des murs.
- 64 `func cylinder(mat: Material, base: Vector3, radius: float, height: float, segments := 12) -> void`
- 76 `func ball(mat: Material, center: Vector3, r: float) -> void` : Petite boule (ampoules de guirlande).
- 89 `func beam(mat: Material, a: Vector3, b: Vector3, thickness: float) -> void` : Poutre droite entre deux points (fils, gouttières...).
- 102 `func commit(parent: Node3D) -> void`

## scripts/world/mood.gd (153 lignes)
Le « rendu cinéma » : étalonnage des couleurs, halo des lumières et air éclairé, accordés à l'heure et au temps qu'il fait. La météo appelle follow() quand la lumière change et step() à chaque image. Cinq ambiances. shadow : teinte ajoutée aux ombres ; high : multiplie les clartés ; curve : contraste ; sat : vivacité ; lift : noirs voilés.
- 29 `func setup(world: World) -> void`
- 52 `static func grade(c: Vector3, look: Dictionary) -> Vector3` : Une couleur affichée, vue à travers une ambiance.
- 69 `static func _table(look: Dictionary) -> Array[PackedFloat32Array]`
- 89 `static func shares(night: float, dusk: float, cover: float, fog: float) -> Dictionary` : Part de chaque ambiance ; leur somme fait toujours un.
- 102 `func follow(w: Weather, dusk: float) -> void` : La lumière a changé. rain, wet, cover, dusk, night : de 0 à 1.
- 130 `func step() -> void`
- 140 `func _mix(z: int) -> Image`

## scripts/world/pallet.gd (66 lignes)
Palette en bois de 120 x 80 cm, planche par planche : une seule forme pour toutes les piles de la casse.
- 11 `static func mesh() -> ArrayMesh`
- 29 `static func wood() -> ShaderMaterial`
- 38 `static func _board(st: SurfaceTool, rng: RandomNumberGenerator, center: Vector3, size: Vector3, along_x: bool) -> void` : Une planche : la texture suit le fil du bois (en mètres), la couleur porte sa teinte et marque les bouts sciés.
- 43 `static func plank(st: SurfaceTool, rng: RandomNumberGenerator, center: Vector3, size: Vector3, grain: int) -> void` : grain : l'axe que suit le fil du bois (0 = x, 1 = y, 2 = z).

## scripts/world/places.gd (604 lignes)
Les lieux de la région : zone d'activité, station-service, belvédère, carrière, hameau, panneaux routiers, affiches et bottes de paille.
- 28 `func setup(owner_world: World) -> void`
- 52 `func _place(label: String, builder: Callable) -> void` : Chaque lieu a sa propre géométrie : le moteur ne dessine que celui qu'on voit.
- 64 `func _mat(id: String) -> Material`
- 98 `func box(mat: String, center: Vector3, size: Vector3, yaw := 0.0, solid := true) -> void`
- 104 `func solid_box(center: Vector3, size: Vector3, yaw := 0.0) -> void`
- 114 `func slab(mat: String, x0: float, x1: float, z0: float, z1: float, y: float, soft := false) -> void`
- 132 `func disc(mat: String, center: Vector3, radius: float, soft := true, segments := 40) -> void`
- 140 `func line(x0: float, z0: float, x1: float, z1: float, y: float, width := 0.12) -> void`
- 147 `func image(id: String, at: Vector3, size: Vector2, yaw: float, lit := false, range_end := 500.0) -> MeshInstance3D`
- 175 `func sign_post(road_id: String, meters: float, forward: bool, images: Array, height := 1.5, out := 1.5) -> void` : Panneau routier au bord d'une route : "forward" = tourné vers ceux qui avancent dans le sens de la route.
- 188 `func post(at: Vector3, yaw: float, images: Array, height := 1.5) -> void`
- 204 `func mast(at: Vector3, height := 9.0, solid := true) -> void`
- 213 `func hall(center: Vector3, size: Vector3, wall: String, doors: int, sign_id := "", face := 1.0) -> void`
- 230 `func container(at: Vector3, yaw: float, color: String) -> void`
- 241 `func fence(a: Vector3, b: Vector3) -> void`
- 254 `func _activity_zone() -> void`
- 306 `func _station() -> void`
- 352 `func _belvedere() -> void`
- 374 `func _heap(at: Vector3, radius: float, height: float, mat := "gravel") -> void`
- 393 `func _boulder(at: Vector3, size: float) -> void`
- 409 `func _quarry() -> void`
- 443 `func _scrapyard() -> void`
- 451 `func _hamlet() -> void`
- 472 `func _bale(at: Vector3, yaw: float) -> void`
- 489 `func _hoarding(id: String, road_id: String, meters: float, forward: bool) -> void`
- 505 `func _length(road_id: String) -> float`
- 509 `func _roadside() -> void`
- 559 `func _chevrons(road_id: String) -> void` : Balises à chevrons dans les virages serrés, face aux conducteurs des deux sens.
- 583 `func _bales() -> void` : Bottes de paille rondes dans les prés fauchés.

## scripts/world/region.gd (634 lignes)
La région autour du village : relief, forêts, routes de campagne, col, horizon. Les données sont calculées à l'avance par outils/monde.py et lues telles quelles.
- 47 `func setup(owner_world: World) -> void`
- 79 `func inside_village(x: float, z: float) -> bool`
- 84 `func height(x: float, z: float) -> float` : Altitude du terrain naturel (sans la chaussée).
- 98 `func road_distance(x: float, z: float) -> float` : Distance au bord de la route la plus proche (négative sur la chaussée).
- 112 `func _raw(file: String, format: Image.Format) -> Texture2D`
- 116 `func _textures() -> void`
- 123 `func feed_grass(mat: ShaderMaterial) -> void` : Donne au matériau de l'herbe les cartes de la région.
- 130 `func _texture(path: String) -> Texture2D`
- 134 `func road_material(earth := false) -> ShaderMaterial`
- 148 `func verge_material() -> ShaderMaterial`
- 161 `func _grid(step: float) -> ArrayMesh`
- 198 `func _terrain() -> void`
- 238 `func _limits_walls() -> void`
- 245 `func _horizon() -> void`
- 271 `func _roads() -> void`
- 292 `func _rails(runs: Array) -> void` : Glissières de sécurité au bord des ravins.
- 356 `func _posts(list: Array) -> void` : Balises blanches à bande rouge au bord des virages et des lignes droites.
- 396 `func add_plant(kind: String, pos: Vector3, size: float, turn: float, shade: float) -> void` : Le village plante ses propres arbres dans les mêmes listes.
- 408 `func _case(i: int, j: int, kind: int) -> PackedFloat32Array`
- 416 `func _leaf_material(kind: int, level: int) -> ShaderMaterial`
- 429 `func _bark_material(level: int) -> ShaderMaterial`
- 438 `func _plant_mesh(kind: int, level: int) -> Mesh`
- 453 `func finish() -> void` : À appeler quand le village a planté ses arbres.
- 501 `func _crowd(mesh: Mesh, data: PackedFloat32Array) -> MultiMesh`
- 511 `func _box(i: int, j: int, span: int) -> AABB`
- 522 `func set_quality(level: int) -> void`
- 534 `func _process(_delta: float) -> void`
- 544 `static func _away(p: Vector3, x0: float, z0: float, size: float) -> float`
- 548 `func _refresh(p: Vector3) -> void`
- 610 `func track(p: Vector3) -> void` : Troncs solides autour du joueur (les autres arbres n'ont pas besoin d'exister pour la physique).

## scripts/world/road_mesh.gd (112 lignes)
Fabrique les routes : chaussée bombée ou relevée dans les virages, accotements, collisions. Le marquage au sol, l'usure et l'eau sont peints par road.gdshader. Vecteur vers la droite de la route, à chaque point.
- 12 `static func rights(points: PackedVector3Array, closed: bool) -> PackedVector3Array` : Vecteur vers la droite de la route, à chaque point.
- 24 `static func build(parent: Node3D, points: PackedVector3Array, width: float, style: int, closed: bool, surface: Material,` : Pose une route. "extra" : tableaux facultatifs camber, fade et curve (un nombre par point).
- 103 `static func _arrays() -> Array`

## scripts/world/ruins.gd (492 lignes)
Trois lieux abandonnés, où dorment des voitures oubliées : l'autodrome des Genêts, le château de Montrevel et l'ancienne concession Mizora. Le terrain est aplani par outils/monde.py (aires « autodrome », « chateau », « ancienne »).
- 19 `func setup(world: World, places: Places) -> void`
- 38 `func _wall(a: Vector3, b: Vector3, thick: float, tops: Array, holes := []) -> void` : Mur en ruine de a vers b (la face « avant » est celle qu'on voit avec a à gauche). tops : hauteurs réparties sur la longueur ; holes : ouvertures [x0, x1, bas, haut], de bas en haut. Là où le mur est tombé plus bas que son sommet, sa crête est irrégulière.
- 102 `func _part(a: Vector3, d: Vector3, n: Vector3, thick: float, x0: float, x1: float, low: float, h0: float, h1: float) -> void` : Un morceau de mur entre deux abscisses, au sommet en pente.
- 118 `func _stop(a: Vector3, d: Vector3, thick: float, x0: float, x1: float, top: float) -> void`
- 125 `func _block(center: Vector3, size: Vector3, yaw := 0.0, solid := true) -> void` : Bloc visible et solide, dans la matière courante.
- 132 `func _sheet(o: Vector3, a: Vector3, b: Vector3) -> void` : Pan de toit vu des deux côtés.
- 138 `func _ivy(foot: Vector3, along: Vector3, out: Vector3, top: float, leaves: int) -> void` : Lierre sur un mur : foot au pied, along le long du mur, out vers l'extérieur.
- 154 `func _bush(x: float, y: float, z: float, size: float) -> void`
- 159 `func _weeds(zone: Rect2, y: float, count: int, free: Array, low := 0.35, high := 0.9) -> void` : Mauvaises herbes semées dans un rectangle, hors des passages (rectangles à laisser libres).
- 167 `func _letters(text: String, at: Vector3, yaw: float, size: float, color: Color) -> void` : Enseigne aux lettres tombées : un « _ » laisse un trou.
- 173 `func _wreck(kind: String, at: Vector3, yaw: float) -> void`
- 185 `static func lap(s: float, off := 0.0) -> Vector3` : Point de l'anneau : s va de 0 à 1, off est l'écart au milieu de la piste (vers l'extérieur).
- 202 `func _autodrome() -> void`
- 293 `func _castle() -> void`
- 403 `func _tower(at: Vector3, radius: float, tops: Array, roofed: bool) -> void` : Tour ronde. tops : hauteurs autour du cercle ; avec son toit d'ardoise si elle est debout.
- 432 `func _dealer() -> void`

## scripts/world/scenery.gd (319 lignes)
Végétation, campagne lointaine et objets du décor. Tout est posé au chargement. Arbres : feuillage, largeur et hauteur en mètres. Herbe selon la qualité : [touffes par côté, écart en mètres] pour la grille proche puis la lointaine.
- 27 `func setup(owner_world: World) -> void`
- 32 `func noise() -> ImageTexture`
- 40 `func ground_material() -> ShaderMaterial`
- 52 `func footprint(points: Array) -> void` : Surface au sol où l'herbe ne pousse pas (route, dalle, maison...).
- 59 `func footprint_box(center: Vector3, size: Vector3, yaw := 0.0) -> void`
- 67 `func wild(points: Array) -> void` : Friche : l'herbe haute y repousse, même sur une surface où elle ne pousse pas.
- 74 `func _build_mask() -> Image`
- 84 `func _fill(img: Image, poly: PackedVector2Array, ink: Color) -> void`
- 110 `func _blocked(x: float, z: float, margin: float) -> bool`
- 122 `func finish() -> void` : À appeler quand tout le reste est construit.
- 141 `func _tuft_mesh() -> ArrayMesh` : Quatre volants penchés chacun vers l'extérieur : vus d'en haut, les brins s'ouvrent au lieu de dessiner une étoile. La normale des sommets du haut donne le côté où le volant penche (voir grass.gdshader).
- 162 `func _build_grass(mask: Texture2D, edges: Texture2D) -> void` : Deux grilles : une serrée autour de la caméra, une plus large et plus lâche au-delà.
- 188 `func _fill_grass() -> void`
- 204 `func set_quality(level: int) -> void`
- 213 `func _process(_delta: float) -> void`
- 238 `func _noise_texture(seed_value: int, frequency: float) -> ImageTexture`
- 248 `func tree(kind: String, pos: Vector3, size: float) -> void` : Un arbre avec son tronc infranchissable.
- 256 `func bush(pos: Vector3, size: float) -> void`
- 260 `func hedge(a: Vector3, b: Vector3, height := 1.15) -> void`
- 272 `func _wild_bushes() -> void` : Buissons semés au hasard dans les terrains vagues, loin des routes et des bâtiments.
- 289 `func prop(id: String, pos: Vector3, yaw := 0.0, tilt := Vector3.ZERO, size := 1.0, solid := false) -> Node3D` : Objet 3D prêt à poser (Poly Haven). "tilt" couche l'objet, "solid" le rend infranchissable.

## scripts/world/scrapyard.gd (557 lignes)
La casse de Gérard, à la sortie du village, le long de l'avenue de la Gare : des montagnes de carcasses, des épaves dispersées au milieu, de gros tas de pièces à fouiller. Le plan (outils/plan_casse.py) garantit qu'une voiture peut sortir de partout. Une carcasse ne demande que deux objets à la carte graphique (outils/carcasses.py) ; la voiture entière, cent cinquante.
- 54 `static func library() -> Dictionary`
- 63 `static func paint() -> ShaderMaterial`
- 73 `static func rest() -> ShaderMaterial`
- 84 `static func shell(kind: String, color: Color, rust: float, growth: float, shift: float) -> MeshInstance3D` : Une carcasse ou un tas de pièces, avec sa teinte, sa rouille et sa mousse à elle.
- 94 `static func _look(kind: String, color: Color, rust: float, growth: float, shift: float) -> MeshInstance3D`
- 109 `func setup(world: World, places: Places) -> void`
- 139 `static func open_at(x: float, z: float, room: float) -> bool` : Y a-t-il la place de se tenir ici, à « room » mètres de tout obstacle ?
- 156 `func _drive() -> void` : De la chaussée au portail.
- 169 `func _walls() -> void`
- 196 `func _office() -> void` : Le bureau : un conteneur bleu, sa porte et sa fenêtre côté cour.
- 220 `func _clutter() -> void` : Ce qui traîne : bidons, caisses, pneus, jantes, palettes, broussailles au pied de la clôture.
- 260 `static func piled(painted: bool) -> ShaderMaterial` : Matière commune à toutes les carcasses d'une montagne.
- 274 `static func _girth(r: float, h: float, y: float) -> float` : Rayon du tas à une hauteur donnée : raide au pied, arrondi en haut.
- 278 `func _hill(at: Vector3, r: float, h: float) -> void`
- 334 `func _layers(at: Vector3, r: float, h: float, kinds: Array, foot: Array, top: Array, near: float) -> void` : Trois niveaux de détail : tout le tas de loin, le haut et chaque part du pied de plus près, la part voisine en entier.
- 366 `func _crowd(kind: String, list: Array, at: Vector3, box: AABB, detail: float) -> MultiMeshInstance3D`
- 388 `static func _dressed(kind: String) -> Mesh` : Le même maillage avec les matières des montagnes : un MultiMesh n'a pas de matière par surface.
- 400 `func _core(at: Vector3, r: float, h: float) -> void` : Le cœur du tas : terre, rouille et ferraille tassées, qu'on devine entre les voitures. C'est lui qui porte l'ombre.
- 427 `static func _scrap() -> StandardMaterial3D`
- 441 `func _bulk(at: Vector3, r: float, h: float) -> void` : Obstacle : un cône à pied droit, qu'on ne peut ni traverser ni grimper.
- 456 `func _heap(i: int) -> void` : Un gros tas de pièces en vrac : moteurs, portières et capots jusqu'à hauteur d'homme.
- 490 `static func _shadow_material() -> StandardMaterial3D`
- 497 `func _next(prefix: String) -> String` : Prochaine sorte de carcasse : toutes passent avant qu'une revienne.
- 511 `func _put(kind: String, at: Vector3, yaw: float, growth: float, roll := 0.0) -> MeshInstance3D`
- 525 `func _stack(at: Vector3, yaw: float, height: int) -> void` : Une à trois épaves l'une sur l'autre, posées à même la terre, sans roues.
- 538 `func _pressed(at: Vector3, count: int) -> void` : Voitures aplaties, empilées le long de la clôture.
- 550 `func _palette(at: Vector3, count: int, yaw: float) -> float` : Empile des palettes, chacune un peu de travers. Rend la hauteur de la pile.

## scripts/world/shell.gd (153 lignes)
Assemble la géométrie d'une maison en un seul maillage. Chaque sommet dit quelle matière lire dans la planche assets/facades (voir outils/facades.py), sa teinte, son ombre propre et ce que le temps lui a fait. Nature : lisse (rien), mur (coulures, humidité), toit, pierre d'encadrement, métal, sol (taches, flaques). Taille réelle d'une couche, en mètres.
- 28 `func use(new_layer: int, new_tint: Color, new_kind := PLAIN, new_age := 0.0) -> Shell`
- 38 `func face(o: Vector3, a: Vector3, b: Vector3, at := Vector2.ZERO, shade := Vector4.ONE, drip := 0.0) -> void` : Parallélogramme : o en bas à gauche vu de face, a vers la droite, b vers le haut. at : position sur la façade (mètres). shade : ombre propre des quatre coins (bas gauche, bas droite, haut droite, haut gauche) ; drip : coulures sous le bord haut.
- 47 `func piece(o: Vector3, a: Vector3, b: Vector3, cell: Rect2, shade := Vector4.ONE) -> void` : Même chose avec un rectangle de la planche de menuiseries (en points sur 1024).
- 51 `func _corners(o: Vector3, a: Vector3, b: Vector3, uv: Rect2, spot: Rect2, shade: Vector4, drip: float) -> void`
- 64 `func triangle(p: Vector3, q: Vector3, r: Vector3, up := Vector3.UP, at := Vector2.ZERO, shade := Vector3.ONE) -> void`
- 85 `func block(frame: Basis, center: Vector3, size: Vector3, skip := "r", shade := 1.0) -> void` : Boîte dans le repère x (droite), y (haut), z (vers l'avant). skip : faces cachées, parmi « g d b h v r » (gauche, droite, bas, haut, avant, arrière).
- 107 `func tube(from: Vector3, to: Vector3, radius: float, sides := 6, shade := 1.0) -> void` : Tube droit à quelques pans ; from et to dans le repère de la maison.
- 121 `func molding(o: Vector3, a: Vector3, out: Vector3, profile: Array, at := Vector2.ZERO) -> void` : Moulure : profil (avancée, hauteur) étiré le long de a, à partir de o ; out pointe vers l'extérieur du mur.
- 131 `func join_shape(v: PackedVector3Array, i: PackedInt32Array, place: Transform3D) -> void` : Ajoute la seule forme (sommets et triangles) à une ombre commune.
- 138 `func mesh() -> ArrayMesh`

## scripts/world/skid_marks.gd (83 lignes)
Traces de gomme et sillons laissés par les pneus. Un seul objet pour tout le monde : les plus anciennes traces s'effacent d'abord.
- 15 `func _init() -> void`
- 34 `func _enter_tree() -> void`
- 38 `func _exit_tree() -> void`
- 44 `static func roll(wheel: Node3D, point: Vector3, up: Vector3, width: float, much: float, kind: String) -> void` : Appelé à chaque image pour chaque roue. "much" : 0 accroché, 1 pleine glisse.
- 53 `func _draw_on(key: int, point: Vector3, up: Vector3, width: float, much: float, kind: String) -> void`
- 79 `func wipe() -> void`

## scripts/world/streets.gd (132 lignes)
Trottoirs du village : enrobé rapiécé, bordures de granit, caniveau pavé, avaloirs, plaques d'égout, et les sols pavés devant les maisons. Tout tient en un seul maillage, avec le matériau des maisons (house.gdshader).
- 13 `func _init() -> void`
- 18 `func ground(layer: int, x0: float, x1: float, z0: float, z1: float, y: float, tint := Color.WHITE, age := 0.6) -> void` : Dalle vue de dessus ; age : usure et taches.
- 24 `func sidewalk(x0: float, x1: float, z0: float, z1: float, curb: String, road: float) -> void` : Trottoir ; curb : côté de la bordure, « n », « s », « e » ou « o » ; road : hauteur de la chaussée.
- 69 `func _curb(a: Vector3, along: Vector3, out: Vector3, length: float, road: float) -> void` : Pierres de bordure une à une, caniveau de deux rangs de pavés, avaloirs.
- 96 `func _patches(flat: Rect2, long_x: bool) -> void` : Saignées rebouchées, regards et chambres du téléphone.
- 119 `func low_wall(center: Vector3, size: Vector3, tint: Color) -> void` : Muret de pierre et sa tablette (sans collision : le village s'en charge).
- 126 `func finish(mat: Material) -> void`

## scripts/world/weather.gd (382 lignes)
L'heure et le temps qu'il fait : course du soleil, crépuscule, lune, nuages, brume, pluie, orage, routes mouillées, lampadaires et fenêtres allumées.
- 63 `func setup(owner_world: World) -> void`
- 95 `func _rain() -> void`
- 122 `func label() -> String`
- 126 `func clock_text() -> String`
- 131 `func change_hour() -> float` : Heure du prochain changement, au rythme du moment.
- 136 `func choose(what: String, at_once := false) -> void` : Change le temps, d'un coup ou progressivement.
- 151 `func set_hour(h: float) -> void`
- 156 `func _next_kind() -> String`
- 177 `func sun_height() -> float`
- 181 `func sun_direction() -> Vector3`
- 189 `func apply() -> void` : Met l'éclairage en accord avec l'heure et le temps.
- 269 `func _place_lights(here: Vector3) -> void` : Les vraies lumières suivent la caméra : seuls les lampadaires proches éclairent.
- 291 `func _renew_reflections(delta: float, here: Vector3) -> void` : Reprend le reflet figé le plus proche quand la lumière a changé : la nuit, la rue mouillée montre les fenêtres et les lampadaires allumés. En « Équilibrée », seulement à l'arrêt : le calcul ne se sent pas.
- 310 `func _under_roof(here: Vector3) -> bool`
- 315 `func _process(delta: float) -> void`
- 365 `func _storm(delta: float) -> void`

## scripts/world/world.gd (1167 lignes)
Le quartier : boucle de course, rues, maisons, place, garage, casse et décor. Repère : x vers l'est, z vers le sud.
- 57 `func build() -> void`
- 111 `func set_lamps(on: float, dark: float) -> void` : Lampadaires et fenêtres : 0 éteints, 1 allumés.
- 119 `func material(id: String) -> Material`
- 129 `func _textured(texture: String, scale: float, tint := Color.WHITE, rough := 0.9) -> Material`
- 158 `func _wall(texture: String, scale: float, tint := Color.WHITE, grime := 0.0, rough := 0.9) -> ShaderMaterial` : Mur ou toit : photo posée selon la pente, salissures ("grime") au pied et en coulures.
- 171 `func _shutter(color: Color, slats: bool) -> ShaderMaterial`
- 179 `func _shaded(shader: String) -> ShaderMaterial`
- 185 `func _shop_window(kind: int, paint: Color) -> ShaderMaterial`
- 192 `func _awning(stripe: Color) -> ShaderMaterial`
- 198 `func _ivy() -> ShaderMaterial`
- 204 `func _geranium(bloom: Color) -> ShaderMaterial`
- 211 `func _flat(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D`
- 219 `func _glowing(color: Color, energy: float) -> StandardMaterial3D`
- 227 `func _lamp() -> StandardMaterial3D`
- 235 `func _windows() -> ShaderMaterial`
- 241 `func _make_materials() -> void`
- 303 `func _sky_and_sun() -> void`
- 351 `func _reflections() -> void` : Reflets du décor sur les carrosseries et les vitres (calculés une seule fois au chargement).
- 378 `func _solid_box(center: Vector3, size: Vector3, yaw := 0.0) -> void`
- 388 `func _block(mat: String, center: Vector3, size: Vector3, yaw := 0.0, solid := true) -> void`
- 396 `func _surface_quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, collision := "road") -> void`
- 407 `func _slab(mat: String, x0: float, x1: float, z0: float, z1: float, y: float, collision := "road") -> void`
- 411 `func _commit_surface(tris: PackedVector3Array, group: String) -> void`
- 424 `func _ground() -> void`
- 437 `static func resample(points: PackedVector3Array, step: float) -> PackedVector3Array`
- 459 `static func smooth_loop(ctrl: Array, step: float) -> PackedVector3Array`
- 472 `func _ribbon(mat: String, points: PackedVector3Array, width: float, y: float, closed: bool, collision := "road") -> void`
- 489 `func _lane(points: PackedVector3Array, width: float, y: float, closed: bool, style: int) -> void` : Une rue du village, avec le même revêtement que les routes de la région.
- 499 `func _street(a: Vector3, b: Vector3, width: float, y: float, marked: bool) -> void`
- 508 `func _sidewalk(x0: float, x1: float, z0: float, z1: float, curb: String, road := 0.030) -> void`
- 514 `func _surface_quad_collision_only(x0: float, x1: float, z0: float, z1: float, y: float) -> void`
- 522 `func _roads() -> void`
- 573 `func _flat_quad(mat: String, x0: float, x1: float, z0: float, z1: float, y: float) -> void`
- 577 `func _street_details() -> void`
- 596 `func _house(center: Vector3, width: float, depth: float, floors: int, yaw: float, wall: String, shutter: String, sign := "") -> void`
- 629 `func _shop_front(center: Vector3, width: float, depth: float, yaw: float, basis: Basis, sign: String) -> void` : Enseigne peinte, store banne incliné et lambrequin.
- 664 `func _bistro(at: Vector3, turn: float) -> void` : Guéridon et deux chaises de terrasse.
- 682 `func _town_hall(center: Vector3, depth: float, h: float, yaw: float, basis: Basis) -> void` : Fronton avec horloge, devise et drapeaux.
- 727 `func _climb(foot: Vector3, out: Vector3, turned: Basis, top: float, depth: float) -> void` : Vigne vierge qui grimpe le long d'un mur.
- 741 `func _village() -> void`
- 772 `func _paving(x0: float, x1: float, z0: float, z1: float) -> void` : Sol pavé jusqu'au pied des façades, à la hauteur du trottoir.
- 781 `func _cobbles(x0: float, x1: float, z0: float, z1: float) -> void` : Pavés en éventail de la place.
- 788 `func _front(x0: float, x1: float, z0: float, z1: float, width: float, gap: float, paved: bool) -> void` : Devant une maison de la rue principale : pavés, ou petit jardin derrière un muret.
- 806 `func _low_wall(a: Vector3, b: Vector3) -> void`
- 817 `func _shrub(at: Vector3, r: float) -> void` : Buisson fleuri ou non, fait de rameaux droits.
- 834 `func _planter(at: Vector3) -> void` : Bac à fleurs en bois.
- 845 `func _square() -> void`
- 876 `func places_image(id: String, at: Vector3, size: Vector2, yaw: float) -> MeshInstance3D` : Affiche peinte directement sur un mur.
- 897 `func _sign_text(text: String, pos: Vector3, yaw: float, size := 0.01, color := Color(1.0, 0.85, 0.35)) -> void`
- 910 `func _garage() -> void`
- 973 `func _stadium() -> void` : Le stade municipal, à la place de l'ancienne casse : pelouse tondue en bandes, buts, tribune, vestiaires.
- 1042 `func _start_area() -> void`
- 1062 `func _trees() -> void`
- 1096 `func _tree(kind: String, at: Vector3, size: float) -> void` : Un arbre du village, sauf sur les parcelles de l'impasse.
- 1101 `func _some_tree() -> String`
- 1105 `func _lamps() -> void`
- 1118 `func _lamp_post(p: Vector3, yaw: float) -> void`
- 1130 `func _poles() -> void` : Poteaux électriques et leurs fils, le long de la boucle.
- 1162 `func ground_at(x: float, z: float) -> float` : Altitude du sol à cet endroit (chaussée comprise), mesurée par la physique.
