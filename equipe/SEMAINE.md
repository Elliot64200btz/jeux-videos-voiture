# Le passage de la semaine

Une fois par semaine, une séance s'ouvre toute seule, améliore **une** chose que le joueur verra, la vérifie et la publie. Mieux vaut une petite
amélioration sûre qu'une grande à moitié finie. Compter deux heures, trois au plus : le joueur a besoin du reste de son forfait.

**La séance s'arrête dès que tu termines ton message** : commandes et agents se lancent au premier plan, avec des commandes de moins de
10 minutes. Enregistre souvent ton travail sur la branche `semaine` (`git push origin HEAD:semaine`). Ne pose pas de question : personne ne
répondra. Si une partie du travail est bloquée, publie ce qui est prêt et dis ce qui ne l'est pas.

## 1. Se mettre au travail
1. `git fetch origin main semaine`, puis `git log origin/main..origin/semaine`. S'il y a quelque chose, le passage précédent a été coupé : lis la
   première entrée du journal de cette branche et finis ce travail au lieu d'en choisir un autre. Sinon, pars de `origin/main`.
2. Lis `equipe/REGLES.md`, les trois dernières entrées de `equipe/JOURNAL.md` et `equipe/IDEES.md`.
3. `outils/dev/atelier.sh`, à relancer jusqu'à « PRÊT » (7 minutes environ).

## 2. Choisir
- Prends le domaine qui a été travaillé il y a le plus longtemps (voir le journal), dans la liste de `.claude/agents/`.
- Lance l'agent de ce domaine, **un seul à la fois, au premier plan** (s'il n'est pas dans ta liste d'agents, un agent général à qui tu donnes
  sa fiche), avec ce que tu attends de lui : regarder l'état actuel, choisir le défaut
  le plus visible ou l'idée la plus utile de `IDEES.md`, le corriger, le prouver par des images et un essai. Il travaille dans ce dossier.
- Tu juges : regarde toi-même les images avant et après. Si ce n'est pas nettement mieux, ne publie pas.

## 3. Vérifier
1. Lance ensuite l'agent `testeur` sur ce qui a changé. Un défaut trouvé se corrige avant d'aller plus loin.
2. `outils/dev/tout.sh` : la série complète (8 minutes environ, à lancer en deux fois avec des mots, par exemple `tout.sh partie ep_`).
3. Fluidité : compare `poids3.sh` avant et après. Plus d'appels ou de triangles en « Équilibrée » : on ne publie pas.

## 4. Publier
1. Augmente le numéro dans `projet/scripts/game_version.gd` (`NUMBER`) et `projet/project.godot` (`config/version`) : 0.5.1 devient 0.5.2.
2. `LISEZMOI.md` : une ligne ou deux dans « Les mises à jour ». `python3 outils/dev/plan.py` si des scripts ont changé.
3. `python3 outils/dev/maj.py prepare "Première nouveauté" "Deuxième"` : une à trois phrases courtes, que le joueur lira avant d'installer.
   S'il refuse, corrige ce qu'il indique. Vise moins de 20 Mo : ces fichiers restent pour toujours dans l'historique.
4. `python3 outils/dev/maj.py essai`, puis `outils/dev/tout_pack.sh <dossier indiqué>` : le jeu exactement comme chez un joueur. **0 échec,
   sinon on n'envoie rien.**
5. Écris l'entrée du journal, mets `IDEES.md` à jour, enregistre tout **en un seul envoi** sur `main` et pousse : c'est en ligne, les joueurs
   verront la carte « Mise à jour » à l'accueil.
6. `outils/dev/enligne.sh` télécharge la mise à jour depuis GitHub comme le ferait un joueur (GitHub met jusqu'à 5 minutes à la montrer).
   S'il échoue : `git revert` de cet envoi, pousse, et dis-le.

Pour retirer une mise à jour déjà publiée : `git revert` de son envoi, puis pousser. Chez ceux qui l'avaient, le jeu revient à la précédente.

## 5. Finir
- Rien de prêt à publier ? Laisse le travail sur la branche `semaine`, avec une entrée de journal qui dit où tu en es. Jamais de travail à moitié
  fini sur `main`.
- Après une publication, `git push origin --delete semaine`.
- Dernier message : en français simple, cinq lignes au plus. Ce qui change dans le jeu, comment l'avoir (ouvrir le jeu, cliquer sur
  « Installer » à droite de l'accueil), ce qui n'a pas pu être vérifié. Pas de jargon, pas de nom de fichier.

## Quand une mise à jour légère ne suffit plus
Nouveau réglage du moteur, plus de 95 Mo, ou plus de 15 mises à jour empilées : note-le dans `IDEES.md` sous « Avec une installation complète ».
Cela se fait avec le joueur, pas pendant ce passage.
