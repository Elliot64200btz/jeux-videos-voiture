# Rouille et Gomme sur toutes les machines

Ce dossier dit, machine par machine, ce qui marche déjà, ce qu'il reste à faire, combien ça coûte et à qui s'adresser.

Les prix et les règles viennent des pages officielles, relues le 25 décembre 2026 (liens en bas). Quand une information n'est pas publique, c'est écrit. Les prix sont en dollars, comme sur ces pages.

## En un coup d'œil

**Marche déjà**

| Machine | Ce qui est fait | Ce qu'il reste à faire | Prix |
|---|---|---|---|
| Mac | Le jeu actuel, sans changement | Le faire signer par Apple, pour que tes amis l'ouvrent sans message d'alerte | 0 €, ou 99 $ par an pour la signature |
| Windows | Le jeu actuel, sans changement | L'essayer sur plusieurs PC | 0 € |
| Linux | La version se fabrique et démarre sans erreur, essayée sans écran | L'essayer sur un vrai PC sous Linux | 0 € |
| Steam Deck | La version Linux, avec ses réglages et ses boutons ; tout se fait à la manette | L'essayer sur une vraie Steam Deck | 0 € |

**Prêt, mais à fabriquer**

| Machine | Ce qui est fait | Ce qu'il reste à faire | Prix |
|---|---|---|---|
| iPhone et iPad | Commandes au doigt, place laissée à l'encoche, projet Xcode écrit | Le compiler sur ton Mac et l'essayer : [iphone.md](iphone.md) | 0 € sur tes appareils, 99 $ par an pour l'App Store |
| Android | Les mêmes commandes au doigt, réglages d'export écrits | Le fabriquer : [android.md](android.md) | 0 € sur ton téléphone, 25 $ une seule fois pour Google Play |
| Steam (la boutique) | Scripts d'envoi écrits | Ouvrir un compte : [steam/LISEZMOI.md](steam/LISEZMOI.md) | 100 $ par jeu |

**Demande un accord et du matériel**

| Machine | Ce qui est fait | Ce qu'il manque | Prix |
|---|---|---|---|
| Switch et Switch 2 | Réglages, boutons Nintendo, clavier à l'écran, sauvegarde, mise en veille | L'accord de Nintendo et le reste : [switch.md](switch.md) | Inscription gratuite, prix du matériel non public |
| PS4 et PS5 | La même chose, avec les boutons PlayStation | L'accord de Sony et le reste : [playstation.md](playstation.md) | Prix non publics ; Sony dit prêter le matériel PS5 aux nouveaux inscrits, sous conditions |
| Xbox One et Xbox Series | La même chose, avec les boutons Xbox | L'accord de Microsoft et le reste : [xbox.md](xbox.md) | Pas de frais de dossier ni de publication ; une petite somme unique pour ouvrir le compte |

## Ce qui est impossible sans contrat

Fabriquer un jeu de Switch, de PlayStation ou de Xbox demande trois choses. Aucune ne se remplace par du code.

1. **L'accord du constructeur** : un compte accepté et un contrat signé à ton nom ou à celui de ton entreprise.
2. **Une console de développement** : celle du magasin n'ouvre que les jeux approuvés par son constructeur.
3. **Une version de Godot pour cette console** : Godot n'a pas le droit de la publier, car les outils des constructeurs sont confidentiels.

La bonne nouvelle date du 4 décembre 2026 : la fondation Godot a reçu cette technologie de la société W4 Games. Elle sera gratuite pour les développeurs acceptés par le constructeur. PS5 et Xbox Series sont annoncées « dans un avenir proche », la Switch est en cours sans date, et l'ouverture se fera « au cours de 2027 ». En attendant, des sociétés portent les jeux Godot contre paiement : la liste est dans [consoles.md](consoles.md).

## Dans quel ordre s'y prendre

1. **iPhone et iPad, pour toi** : dès que Xcode est installé, tu peux essayer le jeu sur ton téléphone sans rien payer.
2. **Steam** : Windows, Mac, Linux et Steam Deck d'un seul coup. Compte au moins trois semaines : c'est le délai imposé entre le paiement et la sortie.
3. **Consoles** : inscris-toi chez les constructeurs quand ta page Steam est en ligne. Microsoft demande à voir un site et des vidéos du jeu. Leurs délais de réponse ne sont pas publics.

## Voir une machine sans l'avoir

Dans le Terminal du Mac, depuis le dossier du jeu :

    RG_PLATEFORME=ps5 /Applications/Godot.app/Contents/MacOS/Godot --path projet

Le jeu s'ouvre avec les réglages et les boutons de cette machine. Pour un téléphone, la souris remplace le doigt. Les noms possibles : `iphone`, `ipad`, `android`, `android_tablette`, `steam_deck`, `switch`, `switch2`, `ps4`, `ps5`, `xbox_one`, `xbox_series`, `linux`, `windows`, `mac`. On voit ainsi les écrans et les commandes, pas la vitesse de la vraie machine.

## Réglages de départ

| Machine | Niveau d'image | Images par seconde visées |
|---|---|---|
| iPhone, téléphone Android | Mobile | 60, ou 30 pour ménager la batterie |
| iPad | Légère | 60 |
| Steam Deck | Légère | 60, 40 ou 30 |
| Switch | Mobile | 30 |
| Switch 2 | Légère | 60 |
| PS4, Xbox One | Légère | 30 |
| Xbox Series S | Équilibrée | 60 |
| PS5, Xbox Series X | Ultra | 60 |

Ce sont des objectifs. Aucune de ces machines n'a encore été mesurée.

## Où est le code

- `projet/scripts/platform/plateforme.gd` reconnaît la machine et choisit son profil.
- `projet/scripts/platform/profils/` : un fichier par machine (image, commandes, marges, taille des textes).
- `projet/scripts/platform/tactile/` : les commandes au doigt.
- `projet/scripts/platform/services/` : sauvegarde, succès, compte, invitations et mise en veille, avec un fichier par boutique. Sans boutique, la version locale fait tout le travail.
- `projet/scripts/platform/succes.gd` : les 30 succès et leurs textes, à recopier dans chaque boutique.
- `projet/tests/plateformes.tscn` : l'essai qui passe toutes les machines en revue, au doigt et à la manette.

## Sources

- Apple : [inscription et prix](https://developer.apple.com/programs/enroll/), [ce que permet un compte gratuit](https://developer.apple.com/support/compare-memberships/)
- Steam : [étapes et délais](https://partner.steamgames.com/steamdirect), [les 100 $](https://partner.steamgames.com/doc/gettingstarted/appfee), [images de la page](https://partner.steamgames.com/doc/store/assets/standard)
- Google Play : [les 25 $](https://support.google.com/googleplay/android-developer/answer/6112435?hl=en), [les 12 testeurs](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en)
- Nintendo : [inscription](https://developer.nintendo.com/register), [questions fréquentes](https://developer.nintendo.com/faq)
- PlayStation : [devenir partenaire](https://partners.playstation.net), [matériel prêté](https://sonyinteractive.com/en/news/blog/complimentary-development-hardware/)
- Xbox : [ID@Xbox](https://developer.microsoft.com/en-US/games/publish/id), [les étapes](https://devdocs.xbox.com/publishing/game-publishing/onboarding/onboarding-join-id-at-xbox)
- Godot : [annonce du 4 décembre 2026](https://godotengine.org/article/godot-foundation-receives-donation-of-console-porting-technology-from-w4-games), [consoles et sociétés de portage](https://godotengine.org/consoles/index.html)
