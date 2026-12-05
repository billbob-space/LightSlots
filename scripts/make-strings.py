#!/usr/bin/env python3
"""Writes the string catalog. English is the key; French is below."""
import json, os

FR = {
"Live control": "Contrôle manuel", "Set the lamps by hand": "Régler les lampes à la main",
"%@ follows the sliders, then goes back to its program when you stop.": "%@ suit les curseurs, puis reprend son mode quand vous arrêtez.",
"Take Control": "Prendre la main", "Hand Back": "Rendre la main", "All Off": "Tout éteindre", "All at Maximum": "Tout au maximum",
"%@ cannot be reached at %@.": "%1$@ est injoignable à %2$@.", "%@ cannot be reached.": "%@ est injoignable.",
"%@ confirmed every program.": "%@ a confirmé tous les modes.",
"%@ did not answer after 3 attempts.": "%@ n’a pas répondu après 3 essais.",
"%@ did not confirm the end of the preview.": "%@ n’a pas confirmé la fin de l’aperçu.",
"%@ hidden in the curves: the values can still be edited and will be sent.": "%@ : masqué dans les courbes, mais ses valeurs restent modifiables et seront envoyées.",
"%@ is not accepted": "%@ n’est pas accepté",
"%@ will join this network and leave the current one.": "%@ rejoindra ce réseau et quittera le réseau actuel.",
"%lld of %lld": "%1$lld sur %2$lld", "%lld slots · %@ → %@": "%1$lld créneaux · %2$@ → %3$@", "1 slot · %@": "1 créneau · %@",
"20 programs at most.": "20 modes au plus.", "30-minute steps · read only": "Paliers de 30 min · lecture seule",
"A channel goes from 0 to 100 %%. Correct the value, or Esc to keep %u.": "Un canal va de 0 à 100 %%. Corrigez la valeur, ou Échap pour garder %u.",
"A program is a day of light, in 48 half-hour slots.": "Un mode est une journée de lumière, en 48 créneaux d’une demi-heure.",
"About LightSlots": "À propos de LightSlots", "Add a program": "Ajouter un mode",
"Another application uses the port LightSlots needs to talk to controllers. Quit it, then search again.": "Une autre application occupe le port dont LightSlots a besoin pour parler aux contrôleurs. Quittez-la, puis relancez la recherche.",
"Aquarium": "Aquarium", "Arrows, Tab, Return · ⇧-click to extend": "Flèches, Tab, Entrée · ⇧-clic pour étendre",
"Bedroom": "Chambre", "Box": "Boîtier", "Cancel": "Annuler", "Change the device icon": "Changer l’icône de l’appareil",
"Channel %lld": "Canal %lld",
"Check that it is on and on the same network as this Mac, then try again.": "Vérifiez qu’il est allumé et sur le même réseau que ce Mac, puis réessayez.",
"Check that the controller is on and connected to the same network as this Mac, then search again.": "Vérifiez que le contrôleur est allumé et relié au même réseau que ce Mac, puis relancez la recherche.",
"Clock": "Horloge", "Close": "Fermer", "Cloud": "Nuage",
"Community project, not affiliated with any lamp or controller maker.": "Projet communautaire, sans lien avec un fabricant de lampes ou de contrôleurs.",
"Connect": "Raccorder", "Connect %@ to Wi-Fi": "Raccorder %@ au Wi-Fi",
"Connect it to the Wi-Fi or wired network of your controller, then search again.": "Connectez-le au Wi-Fi ou au réseau filaire de votre contrôleur, puis relancez la recherche.",
"Copy": "Copier", "Curves in 30-minute Steps": "Courbes en paliers de 30 minutes",
"Curves of the program, 5 channels over 24 hours. Selection: %@": "Courbes du mode, 5 canaux sur 24 heures. Sélection : %@",
"Delete": "Supprimer", "Delete %@?": "Supprimer %@ ?", "Delete…": "Supprimer…", "Device name": "Nom de l’appareil",
"Device time": "Heure de l’appareil", "Devices": "Appareils", "Dismiss": "Masquer", "Done": "Terminé", "Drop": "Goutte",
"Duplicate": "Dupliquer", "Move Up": "Monter", "Move Down": "Descendre", "Encryption": "Chiffrement",
"Entry refused: the previous value is kept.": "Saisie refusée : la valeur précédente est conservée.",
"Erase": "Effacer", "Erase the programs of %@?": "Effacer les modes de %@ ?", "Erase the programs of the device": "Effacer les modes de l’appareil",
"Erased": "Effacé", "Erase…": "Effacer…", "Erasing…": "Effacement en cours…",
"Every value is 0 %. Type them in the table, or paste rows copied from a spreadsheet (⌘V).": "Toutes les valeurs sont à 0 %. Saisissez-les dans le tableau, ou collez des lignes copiées depuis un tableur (⌘V).",
"Export…": "Exporter…",
"Fills the rows in between evenly, channel by channel, from the first row to the last.": "Remplit les lignes intermédiaires de façon régulière, canal par canal, entre la première et la dernière ligne.",
"House": "Maison", "IP address": "Adresse IP", "Identifier": "Identifiant",
"If the name or password is wrong, %@ will not be able to join the network and cannot be reached from this Mac any more.": "Si le nom ou le mot de passe est faux, %@ ne pourra pas rejoindre le réseau et deviendra injoignable depuis ce Mac.",
"Import": "Importation", "Import…": "Importer…",
"It may be off, or on another address or network. Search again to find it.": "Il est peut-être éteint, ou a changé d’adresse ou de réseau. Relancez la recherche pour le retrouver.",
"It may still be playing it: start a preview again and stop it, or restart the device.": "Il le joue peut-être encore : relancez un aperçu puis arrêtez-le, ou redémarrez l’appareil.",
"Join a Wi-Fi network": "Raccorder au Wi-Fi", "Joining…": "Raccordement en cours…", "Join…": "Raccorder…",
"Keep Running": "Continuer", "Keep the device on until the end.": "Laissez l’appareil allumé jusqu’à la fin.", "Lamp": "Lampe",
"LightSlots is asking the local network. This takes one or two seconds.": "LightSlots interroge le réseau local. Cela prend une à deux secondes.",
"Living room": "Salon", "Local network access denied": "Accès au réseau local refusé",
"Makes %@ join another Wi-Fi network.": "Fait rejoindre un autre réseau Wi-Fi à %@.", "Moon": "Lune",
"Name and Icon": "Nom et icône", "Name and Icon…": "Nom et icône…", "Network": "Réseau", "Network name": "Nom du réseau",
"Network port already in use": "Port réseau déjà utilisé", "Network type": "Type de réseau", "New Program": "Nouveau mode",
"Program": "Mode", "No device": "Aucun appareil", "No device found": "Aucun appareil trouvé", "No device.": "Aucun appareil.",
"No program yet": "Aucun mode", "Not saved: the file cannot be written": "Non enregistré : le fichier ne peut pas être écrit",
"Nothing pasted: 5 values from 0 to 100 are needed on each line.": "Rien n’a été collé : chaque ligne doit contenir 5 valeurs de 0 à 100.",
"Nothing pasted: there are more rows than slots left in the day.": "Rien n’a été collé : il y a plus de lignes que de créneaux restants.",
"OK": "OK", "Office": "Bureau",
"One operation at a time: the other actions wait for the current one to end.": "Une seule opération à la fois : les autres actions attendent la fin de celle en cours.",
"Open Network Settings…": "Ouvrir les réglages Réseau…", "Open System Settings…": "Ouvrir les Réglages Système…", "Open network": "Réseau ouvert",
"Password": "Mot de passe", "Paste": "Coller", "Plants": "Plantes", "Preview": "Aperçu", "Preview: %@": "Aperçu : %@",
"Program %lld of %lld": "Mode %1$lld sur %2$lld", "Program name": "Nom du mode", "Programs": "Modes", "Protected network": "Réseau protégé",
"Quit": "Quitter", "Quit the other application that uses it, then try again.": "Quittez l’autre application qui l’utilise, puis réessayez.",
"Quit while an operation is running?": "Quitter pendant une opération ?", "Ramp": "Rampe", "Ramp %@ → %@": "Rampe %1$@ → %2$@", "Redo": "Rétablir",
"Remember the password on this Mac": "Mémoriser le mot de passe sur ce Mac", "Save": "Enregistrer", "Saved": "Enregistré",
"Saved automatically · ⌘Z to undo": "Enregistrement automatique · ⌘Z pour annuler", "Search": "Rechercher", "Searching": "Recherche en cours",
"Searching for controllers…": "Recherche des contrôleurs…", "Searching the local network…": "Recherche sur le réseau local…", "Security": "Sécurité",
"Select at least 2 rows (⇧-click) to make a ramp.": "Sélectionnez au moins 2 lignes (⇧-clic) pour créer une rampe.", "Selection": "Sélection",
"Send": "Envoyer", "Send Again": "Renvoyer", "Send the programs": "Envoyer les modes", "Send the programs to %@?": "Envoyer les modes à %@ ?",
"Sending stopped %@.": "L’envoi s’est arrêté %@.", "Sending to %@": "Envoi à %@", "Sends the time of this Mac to %@.": "Envoie l’heure de ce Mac à %@.",
"Send…": "Envoyer…", "Sent": "Envoyé", "Set Time": "Régler l’heure", "Settings received": "Réglages reçus", "Setting…": "Réglage en cours…",
"Smooth · read only": "Lissées · lecture seule", "Spark": "Étincelle", "Star": "Étoile", "Start": "Début", "Stop": "Stop", "Stopping…": "Arrêt en cours…",
"Sun": "Soleil", "Sunrise": "Aube", "Sunset": "Crépuscule", "Table of slots, 48 rows, 5 channels": "Tableau des créneaux, 48 lignes, 5 canaux",
"Target device": "Appareil visé", "The device may be left with an incomplete operation.": "L’appareil peut rester sur une opération inachevée.",
"The device may hold only part of the programs. Send everything again from the start.": "L’appareil n’a peut-être qu’une partie des modes. Renvoyez tout depuis le début.",
"The file was set aside and LightSlots starts empty. It is kept here: %@": "Le fichier a été mis de côté et LightSlots démarre à vide. Il est conservé ici : %@",
"The list is rebuilt at each launch; names and icons are remembered.": "La liste est refaite à chaque lancement ; noms et icônes sont mémorisés.",
"The name and icon are stored on this Mac only; the device knows nothing about them.": "Le nom et l’icône sont enregistrés sur ce Mac uniquement ; l’appareil n’en sait rien.",
"The network port is already in use.": "Le port réseau est déjà utilisé.", "The operation failed.": "L’opération a échoué.",
"The programs of this Mac are kept.": "Les modes de ce Mac sont conservés.", "The programs were not all sent": "Tous les modes n’ont pas été envoyés",
"The search could not be made": "La recherche n’a pas pu se faire", "The search could not be made.": "La recherche n’a pas pu se faire.",
"This Mac is not connected to any network": "Ce Mac n’est relié à aucun réseau",
"This cannot be undone. The device is not changed.": "Cette action est définitive. L’appareil n’est pas modifié.",
"This file comes from a newer version of LightSlots. Nothing was imported.": "Ce fichier vient d’une version plus récente de LightSlots. Rien n’a été importé.",
"This file holds too many programs: %lld can still be added. Nothing was imported.": "Ce fichier contient trop de modes : il reste %lld place(s). Rien n’a été importé.",
"This is not a valid LightSlots file. Nothing was imported.": "Ce fichier LightSlots n’est pas valide. Rien n’a été importé.",
"This program is empty": "Ce mode est vide", "Time set: %@": "Heure réglée : %@", "Try Again": "Réessayer", "Undo": "Annuler",
"Without this permission, LightSlots cannot find your controllers. Allow it in System Settings › Privacy & Security › Local Network, then search again.": "Sans cette autorisation, LightSlots ne peut pas trouver vos contrôleurs. Autorisez-la dans Réglages Système › Confidentialité et sécurité › Réseau local, puis relancez la recherche.",
"Your programs could not be read": "Vos modes n’ont pas pu être lus",
"at %@ (slot %lld of 48) in program %lld": "à %1$@ (créneau %2$lld sur 48), mode %3$lld", "at the end of program %lld": "à la fin du mode %lld",
"at the final frame": "à la trame finale", "at the start of program %lld": "au début du mode %lld", "hidden": "masqué", "max": "max", "shown": "affiché",
"slot %lld of 48": "créneau %lld sur 48", "spaces count": "les espaces comptent",
"“%@” takes %lld bytes, %lld left: not accepted.": "« %1$@ » compte %2$lld octet(s), il en reste %3$lld : refusé.",
"Too long, bytes left: %lld; not accepted.": "Trop long, il reste %lld octet(s) : refusé.",
"“%@” is not accepted: letters without accents, digits and punctuation only.": "« %@ » refusé : lettres sans accent, chiffres et ponctuation seulement.",
"the device shows the first 7": "l’appareil n’affiche que les 7 premiers",
"The name of program %lld cannot be sent.": "Le nom du mode %lld ne peut pas être envoyé.",
"The device accepts up to 9 characters, without accents or emoji. Rename the program, then send again.": "L’appareil accepte 9 caractères au plus, sans accents ni emoji. Renommez le mode, puis renvoyez.",
"%@ refused the name %@.": "%1$@ a refusé le nom %2$@.",
"The upload is incomplete. Use at most 9 characters, without accents or emoji, then send again from the start.": "L’envoi est incomplet. Utilisez 9 caractères au plus, sans accents ni emoji, puis renvoyez depuis le début.",
"The device would refuse: %@.": "L’appareil refuserait : %@.",
"It accepts up to 9 characters, without accents or emoji. Rename these programs, then send.": "Il accepte 9 caractères au plus, sans accents ni emoji. Renommez ces modes, puis envoyez.",
"Nothing was sent": "Rien n’a été envoyé",
}
# key: (English one, English other, French one, French other)
PLURAL = {
"%lld devices on the network": ("%lld device on the network", "%lld devices on the network", "%lld appareil sur le réseau", "%lld appareils sur le réseau"),
"Sends the %lld programs of this Mac to the device.": ("Sends the %lld program of this Mac to the device.", "Sends the %lld programs of this Mac to the device.", "Envoie à l’appareil le mode de ce Mac (%lld).", "Envoie à l’appareil les %lld modes de ce Mac."),
"The %lld programs of this Mac will be sent. Those already on the device may be replaced.": ("The %lld program of this Mac will be sent. Those already on the device may be replaced.", "The %lld programs of this Mac will be sent. Those already on the device may be replaced.", "Le mode de ce Mac sera envoyé (%lld). Ceux déjà présents sur l’appareil peuvent être remplacés.", "Les %lld modes de ce Mac seront envoyés. Ceux déjà présents sur l’appareil peuvent être remplacés."),
"Every program stored on the device will be deleted. The %lld programs of this Mac are kept: you can send them again.": ("Every program stored on the device will be deleted. The %lld program of this Mac is kept: you can send it again.", "Every program stored on the device will be deleted. The %lld programs of this Mac are kept: you can send them again.", "Tous les modes enregistrés sur l’appareil seront supprimés. Le mode de ce Mac est conservé (%lld) : vous pourrez le renvoyer.", "Tous les modes enregistrés sur l’appareil seront supprimés. Les %lld modes de ce Mac sont conservés : vous pourrez les renvoyer."),
}
BYTES = "%lld bytes left of %lld"
SAME = ["%@", "%@ · %@", "%@, %@", "%lld %%", "AES", "TKIP", "WPA", "WPA2", "LightSlots", ""]

def unit(value): return {"stringUnit": {"state": "translated", "value": value}}
def plural(one, other): return {"variations": {"plural": {"one": unit(one), "other": unit(other)}}}
def bytes_left(tail, one, other):
    return {**unit("%#@n@ " + tail), "substitutions": {"n": {"argNum": 1, "formatSpecifier": "lld", **plural(one, other)}}}

strings = {key: {"shouldTranslate": False} for key in SAME}
strings |= {key: {"localizations": {"fr": unit(value)}} for key, value in FR.items()}
strings |= {key: {"localizations": {"en": plural(a, b), "fr": plural(c, d)}} for key, (a, b, c, d) in PLURAL.items()}
strings[BYTES] = {"localizations": {
    "en": bytes_left("left of %2$lld", "%arg byte", "%arg bytes"),
    "fr": bytes_left("sur %2$lld", "%arg octet restant", "%arg octets restants")}}
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "App", "Support", "Localizable.xcstrings")
with open(path, "w") as file:
    json.dump({"sourceLanguage": "en", "version": "1.0", "strings": strings}, file, ensure_ascii=False, indent=1, sort_keys=True)
