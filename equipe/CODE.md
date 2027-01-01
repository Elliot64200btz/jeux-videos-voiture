# Comment le jeu est fait

`projet/` est le jeu (Godot 4.7.2 stable, Forward+, Jolt). Ses modèles, ses images et ses sons sont fabriqués par les scripts de `outils/`.
Liste des scripts et de leurs fonctions : `outils/dev/PLAN_DU_CODE.md`.

## Refaire tourner le projet
- Dans le cloud ou sur un Linux neuf : `outils/dev/atelier.sh`, jusqu'à « PRÊT ». Le dossier de travail est `$ATELIER` (`/home/user/atelier`).
- Sur un ordinateur avec écran : ouvrir `projet/` avec Godot 4.7.2.
- Le fichier de jeu : `godot --headless --path projet --export-pack "Mac" jeu.pck`, puis `godot --main-pack jeu.pck`. Le réglage « x86_64 » du
  préréglage ne choisit que la famille de textures (S3TC/BPTC), lue aussi par les Mac Apple Silicon.

## Les fichiers chez le joueur
- Le programme et son paquet : tout le jeu en un fichier, ou `jeu.pck` (le code et ce qui a changé) devant `donnees.pck` (les grosses images).
- `scripts/depart.gd`, premier script lancé, ouvre `donnees.pck`, un éventuel `correctif-<version>.pck`, puis les mises à jour téléchargées.
  Si le jeu n'arrive pas à l'accueil deux fois de suite, il écarte la dernière et le dit.
- `scripts/updater.gd` lit `mises_a_jour/maj.json` sur GitHub au lancement, une fois le jeu fluide, puis télécharge et vérifie l'empreinte. Sous
  30 Mo, il n'y a rien à cliquer (menu pause : « Mises à jour »). Rien du joueur n'est envoyé.
- `outils/dev/maj.py` fabrique ces mises à jour. `mises_a_jour/empreintes.txt` garde l'empreinte de chaque fichier publié. Deux importations du
  même modèle ne donnent pas les mêmes octets : pour ce qui est importé, c'est l'original qui dit s'il a changé.
- `GameVersion.NUMBER` est la version affichée, `GameVersion.ONLINE` celle que deux joueurs doivent avoir en commun, `rouille/maj/base` (dans
  `project.godot`) le programme auquel les mises à jour s'ajoutent.
- `outils/dev/pack_unique.py jeu.pck donnees.pck sortie.pck [correctif.pck…]` réunit plusieurs paquets en un seul, pour une version à donner.
- `outils/mac/entretien.py`, à lancer sur un Mac : `maj` installe les mises à jour en ligne sans ouvrir le jeu, `amis` refait les archives Windows
  et Mac à donner, mises à jour comprises.
- `RG_DOSSIER` : dossier des paquets pendant les essais. `RG_MAJ` : une autre adresse pour les mises à jour.

## Le jeu entre amis (`projet/scripts/net/`)
Un joueur ouvre la partie et relaie tout ; pas de serveur. Chacun calcule sa voiture, les autres en reçoivent l'état.
- `net_link.gd` : la liaison (ENet, UDP, port 24545). `send` pour les messages sûrs, `stream` pour les positions.
- `rendezvous.gd` : le code de partie. Adresses trouvées par STUN et UPnP, chiffrées avec le code, échangées par ntfy.sh,
  puis les deux box s'appellent en même temps. `lan_scout.gd` : parties ouvertes sur le même Wi-Fi.
- `online.gd` : état de la partie, joueurs, messages, heure et météo de l'hôte, reconnexion après une coupure.
- `car_state.gd` et `car_follower.gd` : l'état d'une voiture, et la copie qui le suit. `remote_player.gd` : un ami.
- `traffic_share.gd` : circulation commune, chaque voiture étant conduite par un seul ordinateur.
- `contest.gd` : les épreuves à plusieurs ; un arbitre fixe les places, les mêmes chez tout le monde.
- `net_tidy.gd` : rien de ce qui arrive du réseau n'est utilisé sans être vérifié.
- Limite connue : deux box très strictes ne se joignent pas. Pour une vraie sortie, brancher le relais de Steam ou d'Epic à la
  place de `net_link.gd` et `rendezvous.gd`.
- Essais : `lien.sh`, `amis.sh`, `epreuve_amis.sh` (2 à 8 joueurs, coupures, revanche), `amis_relais.sh` (délai irrégulier, perte entre 0 et 1),
  `reseau/` (fausses box). `RG_RETARD="ms,variation,pertes"` abîme la liaison ; `RG_RENDEZVOUS` et `RG_STUN` remplacent les services publics.
  `tests/internet.tscn` : à lancer sur un vrai ordinateur, dit si une partie ouverte là sera joignable.

## Windows, Linux et les autres
- Modèles d'export officiels 4.7.2, puis `godot --headless --path projet --export-debug "Windows" "Rouille et Gomme.exe"`.
  Le modèle « debug » est voulu : il supporte une erreur de script là où l'autre peut planter, pour 10 % de calcul en plus.
- Notices livrées avec chaque version : `outils/{mac,windows,linux}/LISEZMOI.txt`. iPhone, consoles, Steam : `outils/plateformes/`.
- Essais sans PC : Wine 11 de WineHQ (`win.sh`, `amis_mixte.sh`). Le Wine 9 d'Ubuntu plante dans les manettes.
- Sans Vulkan ni Direct3D 12, le moteur passe en OpenGL : image incomplète, l'accueil prévient.
- Mac : copie de l'application Godot officielle, exécutable et `Info.plist` à notre nom, paquet dans `Contents/Resources`, signature locale.

## L'image
- `scripts/view3d.gd` : le monde est calculé dans une image à part, plafonnée en finesse, puis agrandi sous l'interface.
  La caméra reste dans la fenêtre : visée et clics ne changent pas.
- `scripts/graphics.gd` : les qualités. `weather.gd` règle l'uniforme global `ground_light` (clarté du sol, qui éclaire les flancs à l'ombre et se
  reflète dans vernis, vitres et chromes).
- MacBook Air M4, fenêtre 3420 x 2082, « Équilibrée », conduite réelle (`tests/mac_perf.tscn`, 30 s) : 60 images/s, 1 image lente sur 1800,
  carte graphique occupée à 87-91 % (la fréquence s'adapte, ce n'est pas une mesure de chaleur).
- Bancs de mesure : le premier réglage mesuré après une pause est avantagé (fréquence plus haute). Comparer en alternance, A B A B dans la même
  minute. La passe de profondeur ne coûte rien et l'ombrage des recoins (SSAO) en dépend : la garder.
- Les voitures lointaines (30 à 80 m, puis au-delà) et les ombres viennent de `assets/cars/loin/loin.glb`, fabriqué par `voitures_loin.py` :
  le refaire quand un modèle de voiture change.
- Photos de nuit sous la pluie : 36 images au moins (`IMAGES=36 vues.sh …`), sinon le reflet du ciel n'est pas prêt et les flaques sont blanches.

## Outils (`outils/dev/`)
- `importe.sh`, `shaders.sh` : importer, puis vérifier que chaque script et chaque matière se charge.
- `essai.sh`, `essais.sh`, `epreuves.sh`, `trafic.sh`, `banc.sh` : un essai à la fois. `tout.sh [mots]` : toute la série, sur une copie figée.
  `tout_pack.sh <dossier> [mots]` : la même série depuis les paquets livrés.
- `photos.sh`, `vues.sh`, `photos_amis.sh`, `poids.sh`, `poids3.sh`, `poids_amis.sh` : photos et mesures sans carte graphique (xvfb et Mesa).
- Une photo ou une mesure s'arrête sans rien dire au bout de 3 minutes environ : mettre `LIMITE=300` (`poids3.sh`, `vues.sh`) pour plusieurs vues.
  `poids3.sh` tire toujours la même circulation ; il reste jusqu'à 30 appels d'écart, venus surtout de la voiture (regarder le total sans elle).
- Comparer avec l'ancienne version : copier `$ATELIER/banc2`, y remettre `projet/scripts` et `projet/shaders` par `git archive`, importer, puis
  lancer la même commande avec `PROJET=<copie>`.
- `_garage_studio.tscn -- <dossier> jour nuit` : le garage seul, 18 photos et leur coût en moins d'une minute. Un bon modèle de « studio ».
- `file.sh photo|calcul|lourd <commande>` : la file d'attente. `planche.py` : plusieurs images en une. `lit_pck.py` : le contenu d'un paquet.
- `projet/tests/` : un nom qui commence par « _ » est une scène de photo ou de mesure et ne part pas avec le jeu.
- Les scènes (`.tscn`) portent un `unique_id` : `maj.py` l'écrit tout seul s'il manque. Il faut l'enregistrer avec le reste, pour que deux
  machines fabriquent exactement les mêmes fichiers.

## Modèles
`outils/dev/atelier.sh modeles` télécharge ce qu'il faut (Blender, MakeHuman, mouvements CMU, écorces) dans `$ATELIER/{mh,cmu,amb}`.
- Voitures : `make_cars.py` (Blender, module bpy), puis `affine.py` ; végétation des épaves : `make_pousse.py`. Carcasses de la casse :
  `carcasses.py`.
- Personnages : `make_people.py <$ATELIER/mh/assets> <$ATELIER/cmu> <sortie>`, puis `dev/pose_gens.sh`.
  - Cheveux, barbes, sourcils, cils : `cheveux.py` plante de vraies mèches (rubans) ; `cheveux/<sexe>_<coiffure>.glb`, matière `hair_card`.
    De près « pres » (et « plus » en Élevée et Ultra), puis « moyen », puis l'ancienne coque. Sur Mac : `hair_card_temporal` (tramée).
  - Plis des vêtements : `plis.py` (tissu simulé dans Blender, puis cartes de relief et d'ombre). Il ajoute aussi à la peau les zones
    du visage (`zones_<sexe>.png`), l'avant-bras et la minceur (UV2), et les curseurs « fronce » et « inquiet ».
  - Combinaison de pilote et casque intégral : `pilote.py`, dans `tenues/`. `Humanoid.racer(look)` habille quelqu'un en pilote.
  - `Humanoid.expression(nom, secondes)` et le regard : `scripts/people/face_life.gd`. `look_toward` donne aussi le point que visent les yeux ;
    pour faire parler quelqu'un, `NPC.converse(secondes, humeur)`. Essais : `personnages`, `regard`. Photos : `_dialogue.tscn`.
- Arbres : `dev/pose_arbres.sh`. Région : `monde.py`. Sons et musiques : `sons.py`, `musique.py`.

## Moteurs et habitacles vus de près
- `scripts/car/car_detail.gd` (`CarModel.closer()`) échange les maillages du modèle simple contre ceux de `assets/cars/meca/<voiture>.glb`
  (capot ouvert, œil à moins de 9 m) et de `assets/cars/cabine/<voiture>.glb` (au volant ou portière ouverte). Mêmes nœuds, une seule matière
  (`shaders/car_meca.gdshader`, palette par sommet). Capot et portières fermés, rien n'est chargé. `force_engine()` et `force_cabin()` : sans
  attendre (photos).
- Fabrication, depuis `outils/` : `python3 etiquettes.py ../projet`, `python3 moteurs.py ../projet [--only a,b]`, `python3 cadrans.py ../projet`,
  `python3 cabines.py ../projet [--only a,b]` (environ 35 s par voiture), puis importer. Boîte à outils commune : `detail.py`.
- Volant, pédales, levier, frein à main, sièges et plancher gardent les places de `habitacle.py` ; `Cockpit.of()` est mesuré sur le modèle simple.
- Photos : `tests/_meca.tscn -- <dossier> "berline:neuve:mot,mot2,vol,combine,siege,tdb,volnuit,trois" …`

## Le moteur construit (`projet/scripts/motor/`, pages `scripts/ui/motor_*.gd`)
- `motor_specs.gd` : la fiche des vrais moteurs, et celui de chaque voiture (`OF_CAR`). Les noms affichés sont tous dans le champ « code ».
- `motor_parts.gd`, `motor_build.gd` : les pièces, leurs jeux, leurs serrages, et ce que donne un assemblage (`expand`).
- `motor_sim.gd` : la force à un régime donné, le cliquetis, l'effort sur chaque pièce. `motor_run.gd`, `motor_dyno.gd` : le moteur qui tourne, le banc.
- `motor_stand.gd`, `motor_model.gd` : le support et le moteur en 3D. `motor_voice.gd` fabrique sa voix, `motor_sound.gd` la joue.
- `motor_yard.gd` : les moteurs du joueur, l'étagère, les prix, les records. `motor_bench.gd` et ses quatre pages : l'établi.
- `motor_fit.gd` : le moteur dans la voiture. Il est rangé dans `slots["engine"]["build"]` ; sans lui, la voiture garde son moteur simple, comme
  avant. Filtre, bougies, turbo, radiateur et échappement existent des deux côtés : `sync` les tient d'accord.
- En ligne, `build` ne part pas : les amis reçoivent la puissance et l'état. Le message « banc » porte les records.
- Un moteur d'origine sorti d'une voiture est marqué `plain` : ses pièces se revendent 15 % du prix, sinon le moteur neuf à 600 € serait une combine.
- Pas fait : le moteur visible sous le capot reste celui de la voiture.
- Essais : `moteurs`, `moteurs_son`, `etabli_donnees`, `etabli_ecran`, `moteur_voiture` (« -- vite » : sans le monde). Images : `_etabli_photo.tscn`.

## Feu, fumée, boulots
- `scripts/car/car_fire.gd` (flammes, fumée simulée), `blaze` (départ et propagation), `engine_wear.gd` (réglages, chaleur, usure). Essai :
  `tests/feu.tscn`. Fumée des pneus : `tire_smoke.gd`, même matière (`shaders/feu_fumee.gdshader`) en blanc (`milk`), posée sur le plan de la
  route (`road`). Studio photo : `tests/_fumee.tscn`.
- Particules : au premier affichage, les tampons du moteur ne sont pas initialisés (bouffées aux couleurs folles). `Puffs.asleep(p)` les
  remplit : à appeler après chaque création ou changement de nombre.
- Petits boulots : `scripts/jobs/`. Liste, horaires et réputation dans `job_book.gd`, départ et fin dans `jobs.gd`, patrons et chantier dans
  `job_yard.gd`. Bases à étendre : `hold_job.gd` (maintenir la touche), `haul_job.gd` (porter), `road_job.gd` (en voiture). Objets :
  `outils/objets_boulots.py` et `objets_boulots2.py`. Affiches : `outils/annonces.py`.
- Acheter et trouver des voitures : `scripts/dealer/`. La concession (`dealership.gd`, hall dans `world/city_showroom.gd`), le bon de commande
  (`order.gd`), les annonces entre particuliers (`private.gd` : le tirage, l'état réel et le vice caché d'une voiture), et les six voitures oubliées
  (`finds.gd`, étapes gardées dans `State.finds`) dans les trois lieux abandonnés bâtis par `world/ruins.gd`.
- Boîte de vitesses : `scripts/car/gearbox.gd` (couple tenu, usure, casse), gardée dans `look["box"]`.
- Jamais plus de huit sondes de reflet (`ReflectionProbe`) dans tout le jeu : la neuvième arrête le programme. `tests/ruines.gd` les compte.
- Téléphone : `scripts/phone/`. Une appli par fichier `page_*.gd` ; amis et messages chiffrés dans `friend_post.gd` et `sealed_box.gd`, déposés
  sur ntfy.sh ; essais avec le faux service `tests/faux_courrier.gd`, jamais avec le vrai.
  Essais : `tests/boulots.tscn` (garage, tri, livraison).

## Film d'ouverture et vidéo de présentation
- `scripts/cine/` : `opening.gd` liste les 40 plans (cascade, instant, durée, caméra), `film.gd` les joue en suivant la musique, `take.gd` rejoue
  les cascades enregistrées (`assets/cine/*.res`, faites une fois avec la vraie physique par `StuntCar`). Aucune voiture du film ne prend feu par
  hasard (`wear.held`) : seul l'accident final brûle. Essai : `tests/ouverture.tscn`. Photos de plans précis : `vues_film.sh <dossier>
  "8:0.6,12:0.35"` (plan:part du plan). `place_camera.py` cherche une place de caméra qu'aucun arbre ne cache.
- Vidéo : `tests/_pub.gd` (gestes du jeu), `_pub_film.gd` (plans repris au film), `_carton.gd` (phrases). Sur un Mac : `pub/fabrique.py`, puis
  `pub/filmer.py`. Dans le cloud : `apercu_pub.sh` (planche en petit), `tournage.sh`, `pub.sh monter` ; un tournage prend jusqu'à 10 Go de
  mémoire, ne rien lancer à côté. Musique : `outils/musique_pub.py`.
