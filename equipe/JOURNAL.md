# Journal

La plus récente en haut. Une entrée par passage : la date, le domaine, ce que le joueur verra, les chiffres de fluidité, ce qui n'est pas vérifié,
et ce que le passage suivant doit savoir.

## 1er janvier 2027 : 1.1.3, film d'ouverture et reflets vus d'en haut (hors passage)
- Domaine : `decor` et `boulots`.
- Pour le joueur : le film d'ouverture ne clignote plus dans les scènes sombres ; les reflets des lampes sur le sol mouillé ne s'étirent plus vus d'en haut ;
  au garage, la batterie à changer reste au milieu de l'image.
- Cause : la météo remet l'exposition toutes les 2,5 s, après le film dans la même image. Un film passe maintenant par `Weather.film_exposure` (0 : la météo décide).
  L'essai `ouverture` compte les images où la météo reprend la main. Aucun objet ajouté.
- Batterie : capot ouvert, elle reçoit ses câbles et le milieu de son maillage bouge ; `GarageScreen` la mesure maintenant une seule fois, capot fermé.
- À savoir : les essais sans image tournent dans une fenêtre carrée de 960 x 960, plus étroite qu'un vrai écran. Le boulot du jour qui paie moitié plus dépend de la
  plaque, tirée au hasard : un essai qui vérifie une paie doit en tenir compte (`JobBook.rush`).
- Pas vérifié : l'image sur un vrai Mac et un vrai iPhone.

## 1er janvier 2027 : 1.1.2, les regards et les visages dans les dialogues (passage de la semaine)
- Domaine : `personnages`.
- Pour le joueur : les gens le regardent dans les yeux (les yeux partent, la tête suit) et leur visage change selon ce qu'ils disent : content, amusé, étonné,
  inquiet, sérieux. La bouche suit des syllabes et des silences. Deux passants qui discutent se répondent. Les yeux des hommes ne divergent plus.
- Défaut corrigé : les expressions existaient depuis la 0.5, mais rien dans le jeu ne les demandait.
- Fluidité en « Équilibrée » (`poids3.sh`, en alternant) : 802 et 802 appels avant, 804 et 806 après (525,322) ; 1,21 M de triangles avant, 1,23 M après, l'écart
  venant de la voiture tirée au hasard. Aucun objet ajouté. Calcul : environ 0,01 ms de plus par personne proche qui parle (0,4 ms pour 40).
- Pas vérifié : le mouvement en vidéo, un dialogue de nuit dans le vrai monde, le regard des amis en ligne, la fluidité sur un vrai Mac.
- À savoir : pour faire parler quelqu'un, `NPC.converse(secondes, humeur)` et non `body.talk` ; humeurs dans `FaceLife.FEELINGS`. Essai : `regard` (« -- piege » doit
  échouer). Photos : `_dialogue.tscn`. `poids3.sh` demande cinq nombres par vue (x,z,cap,heure,vue) : avec deux, il attend sans rien dire jusqu'au bout.
  Sur une machine neuve, le premier `suivante.sh` a dépassé ses 280 s (images calculées à froid) et réussi au second essai : mettre `LIMITE=500` la première fois.

## 29 décembre 2026 : 1.1.1, défauts vus en filmant les vidéos (hors passage)
- Domaine : `decor` et `voitures`.
- Pour le joueur : voitures neuves sans taches claires à la concession ; flammes sans carré pâle dans la brume ; phares d'en face moins éblouissants sous la pluie en
  « Élevée » et « Ultra » ; plus de colonne de lumière dans le ciel au-dessus d'une lampe plus haute que l'œil ou d'une voiture retournée.
- À savoir : pour enlever les ombres d'un objet, passer par `Graphics.drop_shadows` : une coque « ombre seulement » (carrosserie, cheveux) à qui l'on
  enlève son ombre devient visible. Un shader additif ou sans éclairage a besoin de `fog_disabled`, sinon la brume dessine son carré.
- Pas vérifié : l'image sur un vrai Mac et un vrai iPhone.

## 29 décembre 2026 : 1.1.0, l'image (demande du joueur, hors passage)
- Domaine : `decor` et `voitures` (lumière, matières, reflets).
- Pour le joueur : couleurs étalonnées selon l'heure et le temps ; halo des lumières ; faisceaux des phares et des lampadaires ; vraie brume éclairée en « Élevée » et
  « Ultra » ; route, murs, trottoirs, toits, tôles et rochers avec relief, brillance et creux mesurés ; reflets des lampes et des feux sur le sol mouillé.
- Fluidité en « Équilibrée » (`poids3.sh`), avant puis après : 1 221 -> 1 018 appels (640,300), 990 -> 813 (525,322), 970 -> 842 (0,60), 785 -> 682 (440,202, mesuré de nuit après).
  Triangles : jusqu'à +0,13 M (0,97 -> 1,10 M sur la place du village). Mémoire vidéo : 1 281 -> 1 313 Mo. Les arbres partent en lots de 128 et 256 m, les routes en tronçons trois fois plus longs.
- Pas vérifié : la fluidité et la chauffe sur un vrai Mac et un vrai iPhone, surtout en « Élevée », où la brume éclairée s'ajoute.
- À savoir : `world/mood.gd` décide de l'étalonnage (cinq ambiances mélangées), du halo et de l'air ; la météo l'appelle. `world/beams.gd` dessine tous les lampadaires en
  un seul appel. `world/matter.gdshader` remplace la matière à trois projections : deux lectures de texture au lieu de six. Les cartes `_pbr.png` viennent de
  `outils/matieres_pbr.py` : rouge et vert le relief, bleu la rugosité, transparence les creux. Dans un shader additif, `pow` d'un nombre négatif donne un
  point invalide que le halo étale en boule blanche : toujours `clamp`. iPhone : les mises à jour portent des images pour ordinateur ;
  `outils/plateformes/images_iphone.py` prépare les siennes, à donner en dernier à `pack_unique.py`. Essai : `images`. Photos : `_images.gd` (heure et temps au choix), coût par famille : `_familles.gd`.

## 29 décembre 2026 : 1.0.0, trouver d'autres voitures (demande du joueur, hors passage)
- Domaine : `voitures`, `decor` et `boulots`.
- Pour le joueur : trois voitures récentes à la concession de Grandval (configurateur, essai, reprise, livraison) ; voitures d'occasion entre particuliers,
  avec vérifications, vices cachés et négociation, et vente de la sienne ; six voitures oubliées dans un autodrome, une concession fermée et un château ;
  boîte de vitesses qui s'use et casse derrière un moteur trop fort, avec deux montages plus solides.
- Fluidité (`poids3.sh`) : devant la concession 997 appels et 1,13 M de triangles, comme le reste de la ville ; dans le hall, les trois voitures sous les yeux, environ 1 060 à pied ;
  autodrome 1 081 appels et 0,85 M, château 665, ancienne concession 586. Mémoire vidéo : 1 281 Mo, au lieu de 1 222.
- Essais : `tout.sh` et `tout_pack.sh`, 0 échec ; `amis.sh` avec 60 ms de délai et 2 % de pertes. Les 35 moteurs donnent leur vraie puissance à 6 % près.
- Pas vérifié : le son à l'oreille, la fluidité et la chauffe sur un vrai Mac et un vrai iPhone.
- À savoir : `ONLINE` passe à 1.0.0. Le moteur n'accepte que huit zones de reflets dans tout le jeu : une neuvième le fait planter (`ruines.tscn` les compte).
  Tout l'achat de voitures est dans `scripts/dealer/` : `dealership`, `configurator`, `order`, `trial` (neuf), `private`, `sellers` (occasion), `finds` (ruines).
  Les lieux abandonnés sont bâtis par `world/ruins.gd`, leur terrain par `outils/monde.py` (`OUBLIES`). La boîte est dans `car/gearbox.gd`, gardée dans `look["box"]`.
  Photos : `_vente.gd`, `_hall.gd`, `_epaves.gd`, et `_pays.gd` pour tout paysage, sans lancer la partie : quelques secondes par vue.

## 28 décembre 2026 : 0.9.0, la grande ville (demande du joueur, hors passage)
- Domaine : `decor`, `boulots` et `courses`.
- Pour le joueur : Grandval, à l'est du village, sur 25 carrefours. Gratte-ciel jusqu'à 170 m, immeubles anciens, boutiques éclairées, place avec
  fontaine, parc, feux tricolores, circulation, passants et près de 190 voitures garées. Course de nuit « La Nuit de Grandval »,
  belvédère de la tour Horizon avec longues-vues, boulot de laveur de vitres en nacelle, arrêts de taxi et clients en ville.
- Fluidité (`poids3.sh`) : ville de 780 à 990 appels et de 0,92 à 1,24 M de triangles, contre 970 appels et 0,97 M au village. Vue du village, la ville
  ne coûte aucun appel. Mémoire vidéo : 1 222 Mo, au lieu d'environ 1 150.
- Essais : `tout.sh` et `tout_pack.sh`, 50 et 46 essais, 0 échec ; course de nuit à trois joueurs avec 60 ms de délai et 2 % de pertes (`epreuve_amis.sh`).
- Pas vérifié : le son à l'oreille, la fluidité et la chauffe sur un vrai Mac, la ville sur un vrai iPhone.
- À savoir : `ONLINE` passe à 0.9.0 (la carte a changé). Le plan des rues est dans `city_plan.gd` ; tout le reste le lit. Façades, vitrines et bureaux
  sont dessinés par `city_facade.gdshader` : une rue entière coûte quelques appels. Les feux suivent l'horloge partagée entre amis.
  Les vitrines se fabriquent avec `outils/pieces_ville.py`, les enseignes avec `outils/enseignes_ville.py`. Photos : `_ville.gd`.

## 28 décembre 2026 : 0.8.0, le téléphone et vingt petits boulots (demande du joueur, hors passage)
- Domaine : `boulots` et `reseau`.
- Pour le joueur : un téléphone (P) avec neuf applis. Amis par numéro, messages, présence et partie rejointe d'un bouton ; annonces de pièces ;
  taxi ; compte ; météo ; photos ; dépannage. Seize boulots de plus : fleurs, affiches, déchets, tonte, poubelles, vitrines, marché, pizzas,
  déménagement, bois, chantier, pompe, lavage, dépannage, taxi, colis urgents.
- Fluidité (`poids3.sh`, qui mesure maintenant la part des boulots) : 30 appels sur 874 au pire, sur la place ; 0 appel route du Lavoir.
  D'un lancement à l'autre, circulation et passants font varier le total de 100 appels : comparer avec et sans, dans la même image.
- Essais : `tout.sh` et `tout_pack.sh`, 45 essais, 0 échec ; `amis.sh`, `maisons.sh` et `vrai.sh` (rencontre par code) réussis. Les vingt boulots ont été photographiés.
- Pas vérifié : le son à l'oreille, la fluidité et la chauffe sur un vrai Mac, le courrier entre deux vraies maisons.
- À savoir : `ONLINE` passe à 0.8.0. Le courrier passe par ntfy.sh, chiffré, sans serveur à nous ; les essais utilisent `faux_courrier.gd`.
  Un nouveau boulot = une ligne dans `job_book.gd`, une dans `Jobs.kinds`, et une base à étendre (voir `CODE.md`). Photos : `_boulots2.gd`.

## 28 décembre 2026 : 0.7.0, le début de l'histoire (demande du joueur, hors passage)
- Domaine : `cinema` et `decor`.
- Pour le joueur : après la création du personnage, un film (40 s, on peut le passer) : le taxi, le village, la casse. Avec 800 €, il cherche
  parmi neuf voitures cachées entre les tas, les examine, essaie la clé, en prend une, répare ses trois petites pannes et la ramène dans son
  garage. Chaque joueur a une maison dans l'impasse des Tilleuls : dormir, se changer, prendre une autre voiture. Entre amis, chacun la sienne, avec son nom sur la boîte aux lettres.
- La casse a déménagé : 180 m sur 144, le long de l'avenue de la Gare (`scrapyard.gd`, plan vérifié par `outils/plan_casse.py`). Montagnes dessinées
  par paquets (`epave_tas.gdshader`), pièces à fouiller dans six tas. À sa place, au village : un petit stade.
- Les anciennes parties reçoivent une maison et gardent tout le reste.
- Fluidité (`poids3.sh`) : casse 955 appels et 1,27 M de triangles au pire en entrant, 1,38 M au milieu ; l'ancienne coûtait 841 appels et 1,50 M.
  Village (0,60,90) : 862 appels et 0,91 M, au lieu de 844 et 0,82 M.
- Essais : 38 sur les sources, 35 sur le fichier livré, partie entre amis deux fois avec 60 ms de délai et 2 % de pertes. 0 échec.
- Pas vérifié : le son à l'oreille, la fluidité et la chauffe sur un vrai Mac, la casse sur un vrai iPhone.
- À savoir : `ONLINE` passe à 0.7.0 (la carte a changé). Histoire : `scripts/story/`, étapes dans `State.story`. `_on_new_game` lance une partie
  sans histoire (essais). Maisons : `scripts/world/homes.gd`. Suite prévue : 0.8 smartphone et petits boulots, 0.9 grande ville, 1.0 voitures à
  trouver ou à acheter. L'équipe du vendredi ne commence pas ces chantiers : ils sont faits à part.

## 28 décembre 2026 : 0.6.0, construire son moteur (demande du joueur, hors passage)
- Domaine : `mecanique`.
- Pour le joueur : un établi chez Marcel. 32 vrais moteurs à monter pièce par pièce, régler, essayer au banc, puis poser dans sa voiture. Chacun a
  sa voix, calculée d'après ses cylindres, son allumage et son échappement. Records partagés entre amis.
- Fluidité (`poids3.sh`, 4 vues) : 1 à 2 appels de plus dehors, 17 de plus dans le garage, triangles égaux à 0,02 M près.
- Pas vérifié : le son à l'oreille, la fluidité et la chauffe sur un vrai Mac, l'établi sur un vrai iPhone.
- À savoir : voir « Le moteur construit » dans `CODE.md`. Un classement mondial demanderait un serveur : à faire avec Steam.

## 25 décembre 2026 : 0.5.4, des mises à jour sans rien faire (demande du joueur, hors passage)
- Pour le joueur : le jeu télécharge et installe tout seul les mises à jour de moins de 30 Mo, puis l'accueil rappelle ce qui est nouveau au
  lancement suivant. Menu pause, « Mises à jour » : il peut préférer qu'on lui demande.
- Défaut corrigé : quand le chargement durait plus de 12 secondes, le jeu renonçait à demander s'il y avait du nouveau. Un ordinateur lent
  n'aurait jamais rien reçu. Les 28 essais ne le voyaient pas : seul le vrai jeu, affiché, le montre. D'où le nouvel essai `suivante.sh`.
- Fluidité : rien n'a changé pendant la conduite.
- Pas vérifié : l'installation sur un vrai Mac et sur un vrai PC Windows.
- À savoir : ce qui est poussé dans `mises_a_jour/` arrive désormais chez tout le monde sans clic. La phrase des nouveautés est lue deux fois :
  quand la mise à jour est prête, et au lancement suivant. Essai : `mise_a_jour`. Images : `_accueil.tscn`.

## 25 décembre 2026 : 0.5.3, le garage de Marcel (premier passage de la semaine)
- Domaine : `decor`.
- Pour le joueur : étagères de pièces, râtelier et piles de pneus, compresseur, fûts, panneau d'outils, affiches de marques inventées, sol taché
  d'huile. Une voiture enregistrée là où se trouvent maintenant ces objets est reposée au milieu du garage.
- Fluidité en « Équilibrée » (`poids3.sh`, 6 vues, jour et nuit) : 20 à 36 appels de moins par vue ; triangles égaux à 0,02 M près, dans un sens
  ou dans l'autre. Garage seul, sans le village : moins d'appels, mais plus de triangles la nuit (jusqu'à 5 600).
- Pas vérifié : la fluidité sur un vrai Mac, le scintillement en mouvement, le garage sous la pluie.
- À savoir : tout tient dans `scripts/world/garage_decor.gd` et une image faite par `outils/garage_murs.py`, qui peint aussi l'ombre au pied des
  objets : en déplacer un, c'est refaire l'image. Essai : `garage` (« -- piege » doit échouer). Photos : `_garage_studio.tscn`.
- `mesh_builder.gd` : au village, le dessous des boîtes posées au sol n'est plus dessiné, et ce qui est plat ne porte plus d'ombre.

## 25 décembre 2026 : 0.5.2, l'accueil (demande du joueur, hors passage)
- Pour le joueur : l'accueil montre sa voiture, comme il l'a laissée, et son personnage, au lieu d'une épave neuve et d'un inconnu. Il peut s'y
  changer sans lancer la partie. « Nouvelle partie » garde le personnage et montre l'épave avant de demander confirmation.
- Fluidité : rien n'a changé pendant la conduite.
- Essai ajouté : `accueil`. Images : `_accueil_partie.tscn`.
- À savoir : `essai.sh` effaçait ce que la même commande avait affiché avant lui, c'est corrigé.

## 25 décembre 2026 : 0.5.1, le point de départ
- Domaine : la fabrication du jeu.
- Pour le joueur : le jeu trouve et installe lui-même ses mises à jour ; le film d'ouverture ne se rejoue plus après un changement de réglage.
- Fluidité en « Équilibrée » (MacBook Air M4, en conduite) : 60 images/s, carte graphique occupée à 87-91 %.
- Pas vérifié : les sons, une longue partie, un vrai PC Windows.
- Domaines travaillés pendant la nuit du 24 au 25 : tous. Commencer par `decor` ou `personnages`.
