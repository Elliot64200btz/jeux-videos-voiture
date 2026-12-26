# iPhone et iPad

## Ce qui est prêt

- Les commandes au doigt. Au volant : direction, pédales, frein à main, vue et phares. À pied : déplacement, regard, courir, sauter, agir et monter en voiture. Elles s'effacent dès qu'une manette est branchée.
- Les menus, la carte, l'atelier et le personnage s'utilisent au doigt. La place de l'encoche est laissée libre.
- Le préréglage d'export « iPhone et iPad » : icône, écran d'accueil, paysage seulement, manette, autorisation en français. Toutes les données du jeu sont dedans.

Tout cela a été vérifié avec un écran tactile simulé. Le jeu n'a encore jamais été compilé ni essayé sur un vrai appareil.

Il faut un iPhone XS, XR ou plus récent, ou un iPad avec une puce A12 ou plus récente, et iOS 15 au moins.

## L'installer sur ton iPhone ou ton iPad

1. Installe Xcode depuis l'App Store du Mac (gratuit). Ouvre-le une fois et ajoute ton compte Apple dans ses réglages, page des comptes.
2. Dans Godot : Éditeur, Gérer les modèles d'exportation, Télécharger. À faire une seule fois.
3. Écris le projet Xcode. Dans le Terminal, depuis le dossier du jeu :

       mkdir -p ~/Desktop/RouilleIOS
       /Applications/Godot.app/Contents/MacOS/Godot --headless --path projet --export-release "iPhone et iPad" ~/Desktop/RouilleIOS/RouilleEtGomme.ipa

4. Prépare-le pour un compte Apple gratuit, puis allège ses images, faites pour un grand écran :

       python3 outils/plateformes/iphone.py ~/Desktop/RouilleIOS
       python3 outils/plateformes/allege_images.py ~/Desktop/RouilleIOS/RouilleEtGomme.pck ~/Desktop/RouilleIOS/leger.pck
       mv ~/Desktop/RouilleIOS/leger.pck ~/Desktop/RouilleIOS/RouilleEtGomme.pck

   Dans l'atelier (Linux), `outils/plateformes/iphone.sh <dossier>` fait les étapes 3 et 4 en une fois.

5. Ouvre `RouilleEtGomme.xcodeproj` d'un double-clic. Garde tout le dossier ensemble : le projet a besoin des fichiers posés à côté (1 Go environ).
6. Dans Xcode, clique sur RouilleEtGomme en haut à gauche, puis « Signing & Capabilities ». Dans « Team », choisis ton compte. Si le nom `fr.rouilleetgomme.jeu` est refusé, ajoute quelque chose à la fin.
7. Branche l'appareil avec un câble. Sur l'appareil : Réglages, Confidentialité et sécurité, Mode développeur, puis laisse-le redémarrer.
8. En haut de Xcode, choisis ton appareil et appuie sur ▶.
9. La première fois, sur l'appareil : Réglages, Général, VPN et gestion de l'appareil, puis fais confiance à ton compte.

Avec un compte Apple gratuit, le jeu marche 7 jours, sur 3 appareils au plus. Refais ensuite l'étape 8.

## Le publier sur l'App Store

1. Inscris-toi au programme développeur d'Apple : 99 $ par an. Il faut être majeur et avoir un compte Apple protégé par la validation en deux étapes. Apple vérifie ton identité sans annoncer de délai ; sur son forum, des développeurs parlent de deux à trois semaines.
2. Fais essayer le jeu à tes amis avec TestFlight, l'application d'essai d'Apple.
3. Remplis la fiche du jeu : images, âge conseillé, vie privée. Le projet déclare aussi que le jeu n'utilise pas de chiffrement particulier : c'est le réglage d'origine de Godot, relis cette réponse avant l'envoi.

## Bon à savoir

- **Jouer avec tes amis** : avec le code de partie, tout passe par Internet. Trouver tout seul les parties de la même box demande en plus une autorisation d'Apple (« multicast »), à demander sur son site une fois inscrit au programme.
- **Vitesse** : 60 images par seconde visées, ou 30 au choix dans le menu. C'est un objectif, à mesurer sur ton appareil.
- **Game Center** : les 30 succès sont comptés dans le jeu. Pour les envoyer à Game Center, il faut ajouter le module « GameCenter » de [godot-ios-plugins](https://github.com/godotengine/godot-ios-plugins), à compiler sur un Mac, puis recopier les succès dans le site d'Apple.
