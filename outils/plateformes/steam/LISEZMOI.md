# Mettre le jeu sur Steam

## Ce qui est prêt

- `envoyer.sh` et les fichiers `.vdf` envoient les versions Windows, Mac et Linux en une fois.
- La Steam Deck est reconnue toute seule : réglages d'image, boutons et taille des textes.
- Le branchement des succès, du compte et des invitations est écrit dans `projet/scripts/platform/services/steam.gd`. Sans Steam, le jeu garde sa version locale.

Rien n'a encore été envoyé à Steam : les scripts ont seulement été vérifiés avec des numéros d'essai.

## Les étapes

1. Ouvre un compte sur https://partner.steamgames.com. Valve demande une pièce d'identité, un compte en banque et un questionnaire d'impôts.
2. Paie 100 $ pour le jeu. Ils ne sont pas remboursés, mais Valve te les rend avec le paiement qui suit les 1 000 premiers dollars de ventes.
3. Remplis la page du jeu et mets-la en ligne en « Bientôt disponible », au moins deux semaines avant la sortie.
4. Crée trois « dépôts » : Windows, Mac et Linux. Indique pour chacun le fichier à lancer.
5. Télécharge le kit de développement (SDK). Range-le hors du projet : il n'a pas le droit d'être redistribué.
6. Range les trois versions du jeu dans un même dossier, sous les noms `windows`, `mac` et `linux`.
7. Copie `numeros.exemple.txt` en `numeros.txt`, remplis-le, lance `./envoyer.sh essai`, puis `./envoyer.sh` quand tout va bien.
8. Sur le site, active la version envoyée, puis demande la vérification : Valve annonce 1 à 5 jours. La sortie est possible 21 jours après le paiement.

La version Mac doit être signée par Apple, ce qui demande le compte à 99 $ par an.

## Relier le jeu à Steam

1. Ajoute le module gratuit GodotSteam dans `projet/addons/`.
2. Écris le numéro du jeu dans `projet/project.godot`, à la ligne `steam/identifiant`.
3. Recopie dans Steamworks les 30 succès de `projet/scripts/platform/succes.gd`, avec les mêmes identifiants.

## Steam Deck et manettes

- Envoie la version Linux : c'est elle que la Steam Deck lance.
- Indique que tout le jeu se joue à la manette, clavier à l'écran compris.
- Dans « Steam Input », choisis le modèle le plus simple, celui d'une manette ordinaire : le jeu dessine lui-même les boutons. Ce réglage n'a pas encore été essayé.
- Valve essaie chaque jeu et lui donne sa propre note de compatibilité.

## Sauvegardes dans le nuage

Dans « Steam Cloud », ajoute les fichiers `*.json` de ces dossiers :

| Système | Dossier |
|---|---|
| Windows | `%APPDATA%\Godot\app_userdata\Rouille et Gomme` |
| Mac | `~/Library/Application Support/Godot/app_userdata/Rouille et Gomme` |
| Linux, Steam Deck | `~/.local/share/godot/app_userdata/Rouille et Gomme` |

## Images de la page, à dessiner

| Image | Taille |
|---|---|
| En-tête (Header Capsule) | 920 × 430 |
| Petite vignette (Small Capsule) | 462 × 174 |
| Grande vignette (Main Capsule) | 1232 × 706 |
| Vignette verticale (Vertical Capsule) | 748 × 896 |
| Captures d'écran | 1920 × 1080 au moins, en 16:9 |
| Bibliothèque, vignette (Library Capsule) | 600 × 900 |
| Bibliothèque, bandeau (Library Hero) | 3840 × 1240, en PNG |
| Bibliothèque, en-tête (Library Header Capsule) | 920 × 430 |
| Bibliothèque, logo (Library Logo) | À lire sur la page de Valve |

Sources, relues le 25 décembre 2026 : [étapes et délais](https://partner.steamgames.com/steamdirect), [les 100 $](https://partner.steamgames.com/doc/gettingstarted/appfee), [les images](https://partner.steamgames.com/doc/store/assets/standard).
