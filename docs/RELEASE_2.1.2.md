## CraftPilot 2.1.2

- **Gildenabfrage, Ursache gefunden:** Der Server findet ein Rezept in den Rezeptlisten der Gilde nur, wenn es in den Spieldaten eine eigene Kennung dafür hat. In WoW Forever haben das nur die älteren Alchemie-Rezepte, allen anderen fehlt sie. CraftPilot fragt jetzt nur noch diese Rezepte ab und zeigt bei den übrigen „unbekannt“. Trägt Blizzard die Kennungen nach, übernimmt der tägliche Katalogabgleich sie, und die Abfrage funktioniert dort ohne neues Update.
