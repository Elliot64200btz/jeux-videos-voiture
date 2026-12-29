"""Découpage des vidéos de présentation : quelles scènes, dans quel ordre, avec quelle musique. Lu par filmer.py et par outils/dev/pub2.sh."""
BAR = 60 / 126 * 4                       # une mesure de musique, en secondes

# Longueur de chaque scène, en mesures (projet/tests/_pub2.gd et _pub_film.gd).
MESURES = {"arrivee": 4.5, "oubliee": 1.25, "moteur": 3.0, "moteurs": 1.5, "coupe": 1.5, "banc": 3.0, "vitres": 1.25, "hall": 1.25,
    "transfo": 3.5, "horizon": 2.0, "nuit": 7.0, "glisse": 4.0, "choc": 11.0, "casse": 2.0, "ruine_film": 3.5, "logo": 2.5}

# Une scène peut être un extrait : « nuit:4:5 » garde la quatrième mesure de la course de nuit.
VIDEOS = {
    "premiere": {"scene": "_pub", "taille": "1920x1080", "musique": "pub", "parties": "epave atelier peinture tetes route boulots livraison amis fin".split()},
    "bande-annonce": {"scene": "_pub2", "taille": "1920x1080", "musique": "bande-annonce",
        "parties": "arrivee oubliee moteur moteurs banc vitres hall transfo horizon nuit glisse choc".split()},
    "nuit": {"scene": "_pub2", "taille": "1080x1920", "musique": "nuit", "parties": "horizon nuit logo".split()},
    "epave": {"scene": "_pub2", "taille": "1080x1920", "musique": "epave", "parties": "casse ruine_film transfo nuit:4:5 logo".split()},
    "moteur": {"scene": "_pub2", "taille": "1080x1920", "musique": "moteur", "parties": "moteur moteurs coupe banc logo".split()},
}
