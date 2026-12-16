<div align="center">

<img src="media/Nexus-Header.jpg" alt="Bannière Netrunner VR" width="100%" />

# Netrunner VR — Improve UI Netrunner

**Piratage rapide à la main, visée et fiche de scanner en 3D, lien personnel physique au poignet et protocole d’intrusion tactile pour Cyberpunk 2077 VR.**

[🇬🇧 English README](../README.md) · [🌐 Page Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/39733) · [📥 Téléchargements (Releases)](https://github.com/Inturio/Cyberpunk---Netrunner-VR/releases)

<br/>

<img src="media/Nexus-Main-Image.jpg" alt="Aperçu Netrunner VR" width="90%" />

</div>

---

## ✨ Présentation

**Netrunner VR** transpose l’interface de netrunner hors des menus plats, directement dans l’espace 3D autour de V. Conçu comme mod compagnon du [port VR de dariulone](https://github.com/dariulone/cyberpunk-vr-port), il combine **Lua**, **REDscript**, **ArchiveXL** et des passerelles natives **RED4ext C++20** (`NetrunnerVRBreachInput` et le pont OpenXR expérimental `eye_gaze`), tout en laissant au jeu de base le contrôle total des règles, du coût en RAM, des chronos, des pièges et des récompenses.

### 1. Roue de quickhacks à la main
<p align="center">
  <img src="media/quickhack-wheel.gif" alt="Roue radiale de quickhacks" width="760" />
</p>

1. Ouvrez le scanner et regardez une cible piratable.
2. Cliquez sur le **grip de la main de soutien** (par défaut devant la poitrine) pour ouvrir la roue.
3. Déplacez la main vers une case (jusqu’à 8 tuiles) : chaque cran produit une vibration. Cliquez pour envoyer le hack ; la roue reste ouverte pour enchaîner.
4. Ramenez la main au centre et cliquez pour fermer.
5. **Changement de cible :** roue ouverte, poussez le **stick gauche vers le bas** pour passer à la cible à droite, ou **vers le haut** pour celle à gauche.

- **Jauge de RAM et recharge :** RAM libre en cyan, coût du hack sélectionné clignotant en rouge, RAM dépensée en rouge sombre, secteur de recharge sur chaque tuile.
- **File de hacks au-dessus de la cible :** le hack en cours se remplit pendant l’envoi, avec jusqu’à trois hacks en attente à côté, comme dans le jeu d’origine. Elle reste visible après la fermeture du scanner.
- **Carte télémétrique :** coût RAM/PV, état d’Overclock, motif de blocage, risque/progression du traçage et file d’attente.
- **Roue automatique & scanner classique compact :** option de roue automatique à hauteur réglable à l’acquisition d’une cible piratable, et option **Scanner classique compact** (liste native à 62 %, activée automatiquement en prise de contrôle d’une caméra ou d’une tourelle avec masquage anti-clipping des maillages de l’appareil).
- **Mode gaucher :** suit automatiquement le réglage gaucher du port VR.

### 2. Visée du scanner & fiche de cible en 3D
<p align="center">
  <img src="media/scanner-dossier.gif" alt="Fiche de scanner 3D à côté de la cible" width="760" />
</p>

- **Visée alignée sur le regard & suivi oculaire expérimental :** compense le décalage d’environ 13° dû à la projection asymétrique (`xr_asym_projection=1`) grâce à une sélection sur l’axe réel de la caméra avec aimantation légère et contrôle de ligne de vue. Avec le pont OpenXR `eye_gaze` et un casque compatible, le suivi oculaire optionnel pilote le surlignage dans le scanner (et la fixation ~300 ms en roue automatique), avec repli immédiat sur la visée au casque.
- **Contour stéréo :** affiché sur la couche dédiée du port VR (séparée du filtre vert du décor), avec pulsation blanc/bleu et distinction civils, police, hostiles, appareils et véhicules.
- **Fiche complète 3D :** nom, rôle, rareté, menace, affiliation, santé, primes NCPD, capacités avec icônes, résistances/vulnérabilités, état d’appareil ou fiche technique de véhicule (constructeur, années, puissance, masse, transmission). Compatible avec *Night City Nemesis*.

### 3. Câble du lien personnel physique
<p align="center">
  <img src="media/personal-link.gif" alt="Prise et branchement du câble du lien personnel" width="760" />
</p>

1. Main droite libre, approchez la paume du poignet gauche de V et serrez le **grip droit** pour saisir la fiche entre le pouce et l’index.
2. Approchez la fiche de la prise scintillante d’un terminal compatible ; maintenez brièvement quand elle s’aligne et vibre pour lancer la connexion.
3. Après fermeture du panneau, saisissez la fiche exposée et **tirez-la dans son axe** pour débrancher, puis relâchez pour qu’elle s’enroule dans le poignet.
4. *(Optionnel)* Relais expérimental vers *Personal Link Cable 1.9.0* pour les appareils compatibles dépourvus de protocole d’intrusion standard.

### 4. Protocole d’intrusion tactile en scène
<p align="center">
  <img src="media/touch-breach.gif" alt="Intrusion tactile directe avec l'index" width="760" />
</p>

- **Saisie directe à l’index :** le panneau rouge Kiroshi s’ouvre en 3D à portée de main sans voile plein écran. Touchez une case éclairée avec l’index de V, puis reculez le doigt avant la suivante.
- **Poignées et opacité :** saisissez un **bord** au grip pour déplacer le panneau, un **coin** pour le redimensionner, ou glissez le doigt sur le curseur **Fond** pour régler l’opacité par crans de 10 %.
- **Option « Figer le monde » :** disponible dans **Mod Settings** pour mettre la simulation environnante en pause pendant le mini-jeu tout en gardant le suivi des mains et le chrono actifs.

<p align="center">
  <img src="media/panel-opacity.gif" alt="Réglage de l'opacité du panneau" width="760" />
</p>

---

## 📦 Installation

Choisissez **une seule archive** depuis [GitHub Releases](https://github.com/Inturio/Cyberpunk---Netrunner-VR/releases) ou la [page Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/39733) :

| Archive | Port VR ciblé | Chemin Lua | Notes |
| :--- | :--- | :--- | :--- |
| **`Netrunner-VR-1.3.0.zip`** *(Principale)* | **Port VR `0.3.0`** | `bin/x64/plugins/cyber_engine_tweaks/mods/NetrunnerVR/` | Pour Cyberpunk 2077 **2.51**. Nécessite **Cyber Engine Tweaks**. |
| **Version `1.2.0`** | **Port VR `0.2.8.5`** | `bin/x64/plugins/cyber_engine_tweaks/mods/NetrunnerVR/` | Pour Cyberpunk 2077 **2.50**. Disponible sur [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/39733?tab=files). |

### Prérequis
- **Cyberpunk 2077 (PC) v2.51** (`NetrunnerVRBreachInput.dll` cible `2.51` par défaut depuis les sources ou `2.50` avec `-DNETRUNNER_GAME_PATCH=2.50`).
- **[Cyberpunk VR Port](https://www.nexusmods.com/cyberpunk2077/mods/30093)** (testé avec la `0.3.0`).
- **[Cyber Engine Tweaks](https://github.com/maximegmd/CyberEngineTweaks/releases/tag/v1.39.2)** `1.39.2` ou plus récent.
- **RED4ext** `1.32.0` ou plus récent, **redscript**, **ArchiveXL** `1.29.0` ou plus récent et **Codeware** `1.22.0` ou plus récent. Sans Codeware, la compilation redscript échoue.
- **[Mod Settings](https://www.nexusmods.com/cyberpunk2077/mods/4885)** *(facultatif)* pour régler les options en jeu (**Réglages → Mods → Netrunner VR**).

### Étapes
1. Vérifiez que Cyberpunk 2077 démarre correctement en VR.
2. **Fermez complètement le jeu.**
3. Extrayez l’archive choisie à la racine du dossier du jeu (contenant `bin`, `r6`, `red4ext`).
4. Dans la configuration du port VR, `xr_mono_mode=0` et `xr_engine_stereo=1` activent la couche stéréo pour le cadran et les contours.
5. Relancez le jeu.

> **Passage de Legacy (`0.2.45`) vers CET :** sauvegardez vos réglages personnalisés et supprimez l’ancien dossier `red4ext/plugins/cyberpunkvrport/lua/NetrunnerVR/`, ainsi que les anciens fichiers `port_fixes.reds` / `port_fixes.lua` s’ils sont présents.

---

## 🌍 Langues & Compilation

- **19 langues supportées** automatiquement selon la langue d’affichage du jeu (`en-us`, `fr-fr`, `ar-ar`, `cz-cz`, `de-de`, `es-es`, `es-mx`, `hu-hu`, `it-it`, `jp-jp`, `kr-kr`, `pl-pl`, `pt-br`, `ru-ru`, `th-th`, `tr-tr`, `ua-ua`, `zh-cn`, `zh-tw`).
- Les instructions de compilation C++ (`native/breach_input/` et `native/eye_gaze/`) et d’exécution des 13 suites de tests Lua (`tests/`) sont détaillées dans le [README principal](../README.md#-building-from-source).

---

## 🙏 Crédits

Merci à **dariulone** pour [Cyberpunk VR Port](https://github.com/dariulone/cyberpunk-vr-port), à **CD PROJEKT RED** pour Cyberpunk 2077 et aux auteurs de **RED4ext**, **redscript**, **ArchiveXL**, **CET** et **Mod Settings**.
Distribué sous licence [MIT](../LICENSE).
