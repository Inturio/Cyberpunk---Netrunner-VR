# Sonde du lien personnel

Diagnostic temporaire pour le câble et la fiche réels du jeu. La sonde lit les composants du lien, le rig du câble et les prises proches. Elle n'agit sur le jeu que pendant les deux essais que tu déclenches.

## Fichiers installés

- `r6/scripts/NetrunnerVRLinkProbe/link_probe.reds`
- `red4ext/plugins/cyberpunkvrport/lua/NetrunnerVRLinkProbe/init.lua` et `probe.lua`

Le journal s'écrit dans `red4ext/plugins/cyberpunkvrport/lua/NetrunnerVRLinkProbe/NetrunnerVRLinkProbe.log`.

## Procédure en casque

Prévois environ cinq minutes. Garde les mains libres, sans arme dégainée.

1. Charge une partie près d'un point d'accès standard que tu peux pirater avec le lien personnel.
2. Reste immobile une dizaine de secondes. La sonde fait son relevé huit secondes après ton arrivée en jeu.
3. **Essai d'écriture.** Approche la paume droite à moins de 20 cm de la main gauche. Serre le grip droit pendant trois ou quatre secondes, puis relâche. Une vibration marque le début de l'essai. Regarde ton poignet gauche : la fiche ou le câble de V bougent-ils ?
4. **Copie du lien.** Deux secondes après le relâchement, une copie apparaît à environ 80 cm devant toi, au sol ou à hauteur de taille. Elle évolue en trois étapes :
   - de 0 à 6 s, la main et le lien sont entiers ;
   - de 6 à 12 s, seuls la fiche et le câble restent visibles ;
   - de 12 à 24 s, déplace la main droite et regarde si la fiche la suit.

   La copie disparaît ensuite.
5. **Connexion native.** Connecte-toi au point d'accès avec l'interaction habituelle, laisse le mini-jeu s'ouvrir, puis termine-le ou quitte-le. Attends la déconnexion.
6. Quitte le jeu et envoie le journal avec tes réponses à ces trois questions :
   - À l'étape 3, la fiche ou le câble de ton poignet ont-ils bougé ?
   - À l'étape 4, as-tu vu la copie ? Le masquage a-t-il gardé seulement la fiche et le câble ? La fiche a-t-elle suivi ta main ?
   - Pendant la connexion native, as-tu vu le câble entre ton poignet et la prise ?

## Désinstallation

Supprime les deux dossiers `NetrunnerVRLinkProbe`. Si une erreur redscript citant `link_probe.reds` apparaît au démarrage, supprime `r6/scripts/NetrunnerVRLinkProbe` et relance.

## Test hors jeu

```powershell
node "$env:TEMP\NetrunnerVR-LuaTools\node_modules\fengari-node-cli\src\lua-cli.js" tests/personal_link_probe_test.lua prototypes/personal-link-probe/red4ext/plugins/cyberpunkvrport/lua/NetrunnerVRLinkProbe
```
