# Planets (Swift)

Réécriture en SwiftUI de **Planets**, le simulateur de planètes en orbite écrit en Objective-C / Cocoa en 2008
(versions 0.93 et 0.94). Une seule base de code pour **iPhone, iPad et Mac**.

## Ouvrir et lancer

1. Ouvrir `Planets.xcodeproj` avec **Xcode 16 ou plus récent**.
2. Dans *Signing & Capabilities*, choisir son équipe (Team) pour la signature.
3. Choisir la destination (un iPhone, un iPad, ou « My Mac ») puis ⌘R.

Cibles minimales : iOS / iPadOS 17, macOS 14.

## Fonctionnement

- Au lancement, un nombre défini de planètes est placé au hasard, chacune avec sa taille, sa masse
  (proportionnelle à la surface, donc définie par la taille) et un vecteur vitesse.
- Chaque planète est attirée par toutes les autres (gravitation de Newton).
- La vitesse d'une planète est inversement proportionnelle à sa taille : au-delà de la taille maximale
  du lancement, une planète deux fois plus grosse va deux fois moins vite, et les plus grosses bougent à peine.
- Lors d'un choc, la plus grosse absorbe la plus petite et grandit (masse et quantité de mouvement conservées).
- Quand une grosse planète (à partir de 40 % de la taille critique) est percutée, un bref éclair
  et une onde de choc apparaissent au point d'impact.
- Les plus grosses planètes (à partir de la moitié de la taille critique) se transforment peu à peu en **soleils** :
  halo qui pulse et surface animée.
- Au-delà de la **taille critique**, la planète explose en fragments plus petits, chacun avec sa taille,
  sa vitesse et sa direction.
- Un **clic / toucher** dans l'espace fait apparaître un **trou noir** : il attire et absorbe les planètes
  qui franchissent son horizon, tourne de plus en plus vite, puis, à la fin de sa durée de vie, explose en relâchant
  autant de masse de planètes qu'il en a avalé. Sa taille ne change pas. Un trou noir apparaît aussi tout seul
  à peu près toutes les 30 s (réglable, ou jamais).
- S'il ne reste qu'une planète, elle explose en autant de petites planètes que le
  « Nombre de planètes » des préférences (même masse totale) ; s'il n'en reste aucune, l'animation recommence depuis le début.
- Quand il ne reste que **5 planètes ou moins** (réglable dans les préférences), un **vaisseau ovni** entre par le bord
  gauche ou droit et traverse lentement l'écran. Il n'a aucune gravité, mais celle des planètes et des trous noirs dévie
  sa route : sa vitesse reste la même, la gravité ne fait que tourner sa trajectoire, progressivement
  (il ne touche jamais les planètes et passe au-dessus d'elles).
  Un trou noir peut l'avaler (il tournoie et disparaît dedans).
  Il tire au **laser** sur la planète la plus proche devant lui, qui éclate en une gerbe de toutes petites planètes
  (de la taille minimale des préférences) projetées dans toutes les directions, avec un petit bruit de blaster (désactivable). Purement décoratif.
- Plein écran sur iPhone ; fenêtre redimensionnable sur iPad (Split View, Stage Manager) et sur Mac.

## Mode jeu « Deviens un soleil »

Le bouton 🎮 (en haut à droite) passe du mode contemplation au mode jeu, et ✨ revient à la contemplation.

- Tu lances ta planète (entourée de bleu) comme avec une fronde : appuie avec le doigt (ou la souris),
  vise grâce à la ligne pointillée, puis relâche. Plus le trait est long, plus le lancer est rapide
  (bleu : petit coup, orange : pleine puissance) ; un trait très court permet de freiner.
  Comme une vraie planète, elle met environ une seconde à prendre cette
  direction, puis elle continue tout droit (la gravité la dévie toujours) jusqu'au lancer suivant.
  Elle devient plus lente en grossissant, mais reste pilotable.
- Absorbe les planètes plus petites pour grossir ; fuis celles entourées de rouge, plus grosses que toi.
- Tu gagnes en devenant un soleil (80 % de la taille critique). La barre en haut à gauche montre ta
  progression, avec le chrono ; le meilleur temps est enregistré.
- Les trous noirs pièges apparaissent tout seuls, loin de toi : minuscules, ils grandissent pendant
  2 secondes, puis attirent très fort tout ce qui passe près d'eux.
- Tu perds si une planète plus grosse te percute, si un trou noir t'avale,
  ou si tu dépasses la taille critique d'un coup et explose.
- De nouvelles petites planètes arrivent par les bords quand il en reste peu.
- Sur iPhone, chaque planète absorbée fait vibrer l'appareil (plus fort si elle était grosse).
- Victoire : onde dorée, vibration et jingle. Défaite : éclair rouge, l'espace tremble, vibration et
  jingle. Jingles et vibrations se désactivent dans les préférences (section « Jeu »).

## Préférences (bouton ⚙︎, ou ⌘, sur Mac)

Les tailles (planètes, taille critique, trou noir) sont données pour une fenêtre dont le petit côté
mesure 720 px, et sont adaptées en proportion à la fenêtre réelle : environ ×0,55 sur iPhone,
×1,1 sur iPad (bornées entre ×0,4 et ×2).

| Réglage | Défaut |
| --- | --- |
| Nombre de planètes au lancement | 80 |
| Taille minimale / maximale des planètes | 2 / 10 px |
| Vitesse initiale max. | 80 px/s |
| Gravité | × 3 |
| Taille critique avant explosion | 80 px |
| Puissance des explosions | 600 px/s |
| Bords de la fenêtre | Traverser (ou Rebondir) |
| Durée de vie du trou noir | 10 s |
| Taille / force du trou noir | 60 px / × 1 |
| Apparition automatique d'un trou noir (contemplation) | ≈ toutes les 30 s (0 : jamais) |
| Vaisseau ovni : apparaît à partir de / bruit du laser | 5 planètes (0 : jamais) / oui |
| Fond étoilé, couleur selon la taille, vecteurs vitesse | oui / oui / non |

Bouton **Réinitialiser l'animation** dans les préférences (et ⌘R sur Mac). Le nombre de planètes s'affiche
en haut à droite, à côté du bouton ⚙︎ (masquable dans les préférences).

## Widgets

L'extension `PlanetsWidget` ajoute un widget **Planets** disponible dans toutes les tailles
(la mise en page s'adapte à chacune) :

- **Petit (2×2)** : l'animation de contemplation (la vraie simulation de l'app : gravité, fusions,
  soleils, trous noirs, vaisseau). Un widget ne peut pas s'animer en continu : il calcule une image
  toutes les 2 secondes de simulation, en affiche une nouvelle chaque minute, et les planètes glissent
  pendant 2 secondes vers leur nouvelle position. Sur iPhone et iPad, entre deux images, les trous noirs
  et la surface des soleils tournent en continu, et les petites planètes proches d'un soleil tournent autour de lui
  (rotation des aiguilles d'horloge d'Apple, via la bibliothèque `Frameworks/ClockHandRotationKit.xcframework`,
  licence MIT, iOS seulement ; API non documentée, qui peut cesser de fonctionner avec une mise à jour d'iOS).
- **Moyen (4×2)** : la même animation, avec le meilleur temps du mode jeu « Deviens un soleil »,
  le mode en cours (jeu ou contemplation) et le nombre de planètes des préférences.
- **Grand (4×4)** : l'animation en grand, les statistiques sur une ligne en dessous.
- **Très grand (8×4, iPad et Mac)** : comme le moyen, en grands caractères.
- **Écran verrouillé (iPhone, iPad)** : rond (un petit système solaire), rectangulaire (record et mode)
  et une ligne (« Soleil en 42 s »).

L'app transmet ces valeurs au widget par le groupe d'apps `group.com.labourel.Planets`
(`WidgetBridge.swift`, entitlements dans `Entitlements/`). L'extension reprend les fichiers de la
simulation de l'app (`Simulation.swift`, `Bodies.swift`, `Vec2.swift`, `SimulationSettings.swift`, `SpaceView.swift`)
et son catalogue d'images.

## Organisation du code

| Fichier | Rôle | Équivalent Objective-C |
| --- | --- | --- |
| `PlanetsApp.swift` | Point d'entrée, fenêtre, menu Mac | `main.m`, `MainMenu.xib` |
| `ContentView.swift` | Fond, boutons, clic → trou noir | `Espace` (`mouseDown:`) |
| `SpaceView.swift` | Dessin des planètes, trous noirs et du vaisseau | `Espace` (`drawRect:`), `Planete draw:`, `TrouNoir draw:` |
| `Simulation.swift` | Gravité, chocs, explosions, trous noirs, vaisseau | `AppController calcul:`, `PlaneteArray` |
| `Bodies.swift` | Structures `Planet`, `BlackHole`, `Ship` et `Laser` | `Planete`, `TrouNoir` |
| `SimulationSettings.swift` | Préférences enregistrées | constantes de `Planets_Prefix.pch` |
| `PreferencesView.swift` | Écran des préférences | curseurs G / masse de `MainMenu.xib` |
| `WidgetBridge.swift` | Valeurs transmises aux widgets | — |
| `PlanetsWidget/` | Extension des widgets (toutes tailles) | — |
| `Vec2.swift` | Calcul vectoriel | `sommeVecteur:`, `multiplieVecteur:`… |

L'icône d'origine est reprise dans `Assets.xcassets`, avec les nouvelles images du fond (`fond.png`) et du trou noir (`blackhole.png`) et du vaisseau (`ufo.png`).
