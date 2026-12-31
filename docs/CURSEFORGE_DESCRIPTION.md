# CraftPilot

**Level your professions the cheapest way – and keep using them after 300.** CraftPilot plans every skill point with your own auction house prices, includes the recipes you still have to learn, shows where to get them, builds the shopping list and tells you what is worth crafting once you are done.

🇩🇪 Deutsche Beschreibung weiter unten · 💬 [Discord](https://discord.gg/39QMDEuZAk) · 📦 [GitHub](https://github.com/Necrite82/CraftPilot)

### 🆕 New in 2.3 – the cockpit
CraftPilot opens as a **cockpit**, matching GearPilot and HunterPilot: **large keys** lead to the areas, on the right you see your **skill** and switch between your professions with one click. One clear font makes everything easier to read, on the map and in the small windows as well. When you first open it, CraftPilot asks once whether the cockpit should stay; you can change it any time under Settings > Window layout.

### New in 2.1 – Endgame
The **Endgame** area with six pages: **epic recipes** with the whole material path, **craftable BiS items** for your class, **long cooldowns** of all your characters and your guild, **key materials**, your **guild** and the **wishlist**. Every material shows who makes it, its cooldown and how many you have; hover it for bags, bank and alts. The guild page lists every member with profession, specialization and skill – also members without CraftPilot.

2.0 brought the Basket as one shopping list and the reagents of 221 recipes from Blizzard's December hotfixes.

### 🌍 Languages
English · German · Spanish

### 💬 Feedback, bugs & ideas
Our Discord **Pilot Addons** has a help and bug forum, just pick the addon's tag – no GitHub account needed. Or use **Report a bug** in the addon, or open an [issue on GitHub](https://github.com/Necrite82/CraftPilot/issues).

## ✨ Features

### Skilling – Now, Route, Details
- **Cheapest path to the cap,** point by point, from your auction house prices – cheapest, reliable colours, orange and yellow only, or fastest.
- **Recipes you still have to learn** from trainers and vendors are part of the plan, with the required skill and the one-time cost. Each step shows where to learn it, with a map.
- **Now:** the next step and its action on top, with recipe icons, skill chance and cost per point.
- **Honest costs:** what you buy now and what the whole path costs. Only what a vendor surely pays is offset – possible auction sales are shown, never counted.
- **Compare ways:** least gold, fewest crafts or fewest trips side by side – one click picks the way.
- **Companion at the profession window:** what to craft next, how many, what is missing – with a craft button.
- **Missing tools** are named right at the recipe – a higher runed rod counts for the lower ones, the Gnomish Army Knife for spanner, hammer, pick and knife.
- **Budget:** how far your gold gets you, with a warning when a step costs more.
- **Two professions together:** make intermediates with your second profession, like smelting your own bars.
- **Cooking, First Aid and Fishing** from 1 to 300, with their trainers and books above 150.

### Goals – projects, raid stock, camping
- **Production projects:** skill goals and items in one flow – "Engineering to 225, then 20 bombs". Type in the amount you need.
- **From GearPilot and HunterPilot:** a craftable gear goal or your ammo target becomes a project with one click. Sending it again updates the amount.
- **Raid ammo:** Swiftfeather Arrow and Swiftstrike Shot compare buying the materials with the auction house price, and show which of your characters knows the recipe.
- Projects reserve their materials and go into the Auctionator shopping list.

### Basket, trainers & alts
- **Basket:** one shopping list for every plan, goal and your own list, split by bags, bank, alts and what to buy. Turn sources on and off, then send it all to Auctionator in one click – or follow the shopping round.
- **Trainers and vendors on a map,** with waypoints, rank and level requirements and the specialization quests.
- **Vendor memory:** a recipe was sold out? CraftPilot sends you to a vendor who has it.
- **Cheap now:** materials of your path that are clearly below their usual price today.
- **Farm or buy** by your own measured gathering pace.
- **Alts and bank:** stock across your characters, and a **mail packer** that fills the mail to your alt with exactly what is missing – you just click Send.
- **Item protection:** reserved materials are marked in your bags and warn before you sell, destroy or mail them.

### Recipes
- **Every recipe of a profession:** learned and missing, searchable, filtered by source or by the zone you are in.
- **Map for every source:** vendors, drops, quest givers and dungeon entrances – one click sets the waypoint.
- **Collection tour** through your zone, and recipes without a confirmed source listed apart.
- **Recipe wishlist** with trainer, vendor, Merchant's Favor, quest or boss – bosses show your wished recipe in their tooltip.

### Items
- **Item database:** every item with all recipes it goes into and who makes it – recipe chain, price, your stock and where it drops.
- **Craftable now:** everything you can make right away from bags, bank, mail and alts.
- **Watchlist** with auction alarm, and **keep or sell** right in the tooltip.

### Endgame – after 300
- **Epic recipes:** every epic with its materials, which profession makes each one and how long its cooldown takes, where to learn the recipe, a map with every source and who in your guild can make it.
- **Craftable BiS:** crafted items among the best three of their slot, pre-raid and with raid loot, for your class or all classes – ranks from GearPilot's data (WoWSims Forever).
- **Long cooldowns** like Mooncloth and transmutes for all your characters and guild members with CraftPilot, plus the **key materials** of the epics and which profession needs which.
- **Guild:** every member with profession, specialization and skill, filtered by profession and sorted by skill or name, with their recipe list and a "Who can make …?" search. CraftPilot asks the server in the background who knows which recipe (from skill 200, not from the trainer), so this works for members without CraftPilot too; members with it share their exact skill, cooldowns and full list.
  - *Note:* the WoW Forever server currently answers "Who can make …?" for the older Alchemy recipes only; the others lack the required ID in the game data. For those CraftPilot shows the recipes of members who use CraftPilot, and picks the rest up by itself once Blizzard adds the data.
- **Profit per craft** for your recipes – with bought materials and with your own.
- **Raid stock:** flasks, potions and food with target amounts – craft (also on alts) or buy.
- **Camping:** campfires, camp features and their buffs by level, with a shared shopping list.

## 🧭 Getting started
1. Open CraftPilot with the **minimap button** or `/cpp`.
2. Scan the auction house once with Auctionator.
3. Pick a profession and follow **Skilling > Now** – or open the profession window and let the companion guide you.

## ⌨️ Commands
| Command | What it does |
|---|---|
| `/cpp` | Open or close CraftPilot |
| `/cpp help` | Help inside the addon |
| `/cpp <profession>` | Open a profession, e.g. `/cpp cooking` |
| `/cpp plan` | Plan and shopping list |
| `/cpp trainer` | Waypoint to the right trainer |
| `/cpp item <name>` | Look an item up in the item database |
| `/cpp discord` | Show the Discord link |
| `/cpp resetpos` | Reset the window position |
| `/cpp speicher` | 60-second memory check: what in CraftPilot uses how much |

## 📦 Requirements
| Addon | | What for |
|---|---|---|
| **QuestieDB** (Forever) | recommended | All trainers, vendor places, gathering zones and bosses as recipe source |
| **Auctionator** | recommended | Auction house prices – TradeSkillMaster or Auctioneer work too |
| **TomTom** | optional | An arrow for every waypoint |
| **GearPilot** | optional | Crafted gear and gear goals as production projects |
| **HunterPilot** | optional | Your ammo target as a production project |

## 🛡️ Fair play
- **Never buys, learns or crafts on its own** – only when you click.
- **Never writes in chat** and needs no internet: all data ships with the addon or comes from your game. Over the hidden addon channel CraftPilot only checks versions with your group and guild and, in the guild, shares your professions, cooldowns and recipe list – everything, only cooldowns or nothing, as you choose on the guild page.
- **Only Blizzard's addon interface** – no automation, nothing that bends the rules.

## 📚 Data & license
Recipe data built from the WoW Forever client's tables, QuestieDB, CMaNGOS and [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings), refreshed daily. Prices are your own saved auction scans, not live offers. CraftPilot itself: GPL-3.0, source on [GitHub](https://github.com/Necrite82/CraftPilot).

## 🧩 Pilot Addons
**[GearPilot Forever](https://www.curseforge.com/wow/addons/gearpilot-forever)** – better gear while leveling and at 60, and the quests worth your time. **[LegacyPilot](https://www.curseforge.com/wow/addons/legacypilot)** – Legacy challenges, rewards and an exploration map. **[HunterPilot](https://github.com/Necrite82/HunterPilot)** – beast journal, pet HUD and ammo for hunters. Same look, and they work together.

---

# 🇩🇪 CraftPilot

**Berufe am günstigsten skillen – und danach weiter nutzen.** CraftPilot plant jeden Skillpunkt mit deinen eigenen Auktionshauspreisen, bezieht noch zu lernende Rezepte mit ein, zeigt, wo du sie bekommst, erstellt die Einkaufsliste und sagt dir nach dem Skillen, was sich zu bauen lohnt.

### 🆕 Neu in 2.3 – das Cockpit
CraftPilot öffnet sich als **Cockpit**, passend zu GearPilot und HunterPilot: **Große Tasten** führen in die Bereiche, rechts siehst du deinen **Skill** und wechselst mit einem Klick zwischen deinen Berufen. Eine klare Schrift macht alles besser lesbar, auch auf der Karte und in den kleinen Fenstern. Beim ersten Öffnen fragt CraftPilot einmal, ob das Cockpit bleiben soll; später wechselst du jederzeit unter Einstellungen > Fensteraufbau.

### Neu in 2.1 – Endgame
Der Bereich **Endgame** mit sechs Seiten: **epische Rezepte** mit dem ganzen Materialweg, **herstellbare BiS-Teile** für deine Klasse, **lange Cooldowns** aller deiner Charaktere und deiner Gilde, **Schlüsselmaterialien**, deine **Gilde** und die **Wunschliste**. Jedes Material zeigt, wer es herstellt, die Abklingzeit und wie viel du hast; beim Drüberfahren Taschen, Bank und Twinks. Die Gildenseite zeigt alle Mitglieder mit Beruf, Spezialisierung und Skill – auch die ohne CraftPilot.

2.0 brachte den Korb als eine Einkaufsliste und die Materialien von 221 Rezepten aus Blizzards Dezember-Hotfixes.

### 🌍 Sprachen
Deutsch · Englisch · Spanisch

### 💬 Feedback, Fehler & Ideen
Auf unserem Discord **Pilot Addons** gibt es ein Forum für Hilfe und Fehler, einfach den Tag des Addons wählen – auch ohne GitHub-Konto. Oder über **Fehler melden** im Addon, oder als [Issue auf GitHub](https://github.com/Necrite82/CraftPilot/issues).

## ✨ Funktionen

### Skillen – Jetzt, Route, Details
- **Günstigster Weg zum Maximum,** Punkt für Punkt nach deinen AH-Preisen – günstigst, verlässliche Farben, nur Orange und Gelb oder am schnellsten.
- **Noch zu lernende Rezepte** von Lehrern und Händlern gehören zum Plan, mit nötigem Skill und einmaligen Kosten. Jeder Schritt zeigt, wo du das Rezept lernst, mit Karte.
- **Jetzt:** der nächste Schritt und seine Aktion oben, mit Rezept-Icons, Skillchance und Kosten pro Punkt.
- **Ehrliche Kosten:** was du jetzt kaufst und was der ganze Weg kostet. Verrechnet wird nur, was ein Händler sicher zahlt – mögliche AH-Verkäufe werden gezeigt, nie gezählt.
- **Wege vergleichen:** wenigste Gold, wenigste Herstellungen oder wenigste Wege nebeneinander – ein Klick wählt.
- **Begleiter am Berufsfenster:** was als Nächstes, wie viele, was fehlt – mit Herstellen-Knopf.
- **Fehlendes Werkzeug** steht direkt am Rezept – eine höhere Runenrute zählt auch für die niedrigeren, das Gnomische Armeemesser für Schraubenschlüssel, Hammer, Spitzhacke und Messer.
- **Budget:** wie weit dein Gold reicht, mit Warnung, wenn ein Schritt mehr kostet.
- **Zwei Berufe zusammen:** Zwischenprodukte mit dem zweiten Beruf herstellen, etwa Barren selbst schmelzen.
- **Kochen, Erste Hilfe und Angeln** von 1 bis 300, mit Lehrern und Büchern über 150.

### Ziele – Projekte, Raid-Vorrat, Camping
- **Produktionsprojekte:** Skillziele und Gegenstände in einem Ablauf – „Ingenieurskunst auf 225, dann 20 Bomben“. Die Menge gibst du direkt ein.
- **Aus GearPilot und HunterPilot:** ein herstellbares Ausrüstungsziel oder dein Munitionsziel wird per Klick zum Projekt. Erneutes Übergeben aktualisiert die Menge.
- **Raid-Munition:** Swiftfeather Arrow und Swiftstrike Shot vergleichen Materialzukauf und AH-Preis und zeigen, welcher deiner Charaktere das Rezept kann.
- Projekte reservieren ihr Material und landen in der Auctionator-Einkaufsliste.

### Korb, Lehrer & Twinks
- **Korb:** eine Einkaufsliste für jeden Plan, jedes Ziel und deine eigene Liste, getrennt nach Tasche, Bank, Twink und Zukauf. Quellen ein- und ausschalten, dann alles per Klick an Auctionator – oder der Einkaufsrunde folgen.
- **Lehrer und Händler auf der Karte,** mit Wegpunkten, Rang- und Stufenanforderungen und den Spezialisierungsquests.
- **Händler-Gedächtnis:** Rezept ausverkauft? CraftPilot schickt dich zu einem Händler, der es hat.
- **Jetzt günstig:** Materialien deines Wegs, die heute deutlich unter ihrem üblichen Preis liegen.
- **Farmen oder kaufen** nach deinem eigenen gemessenen Sammeltempo.
- **Twinks und Bank:** Vorrat über alle Charaktere und ein **Post-Packer**, der die Post an den Twink mit genau dem Fehlenden füllt – du klickst nur Senden.
- **Gegenstandsschutz:** reservierte Materialien sind in den Taschen markiert und warnen vor Verkaufen, Zerstören oder Verschicken.

### Rezepte
- **Alle Rezepte eines Berufs:** gelernte und fehlende, durchsuchbar, gefiltert nach Bezugsquelle oder dem Gebiet, in dem du bist.
- **Karte für jede Quelle:** Händler, Drops, Questgeber und Instanzeingänge – ein Klick setzt den Wegpunkt.
- **Sammeltour** durch dein Gebiet, und Rezepte ohne bestätigte Quelle stehen gesondert.
- **Rezept-Wunschliste** mit Lehrer, Händler, Merchant's Favor, Quest oder Boss – Bosse zeigen dein Wunschrezept im Tooltip.

### Gegenstände
- **Gegenstands-Datenbank:** jeder Gegenstand mit allen Rezepten, in denen er steckt, und wer ihn herstellt – Rezeptkette, Preis, Vorrat und Drops.
- **Jetzt herstellbar:** alles, was du sofort aus Taschen, Bank, Post und Twinks bauen kannst.
- **Merkliste** mit AH-Alarm und **behalten oder verkaufen** direkt im Tooltip.

### Endgame – nach 300
- **Epische Rezepte:** jedes Epic mit seinen Materialien, welcher Beruf sie herstellt und wie lange die Abklingzeit dauert, wo du das Rezept lernst, eine Karte mit allen Quellen und wer in deiner Gilde es herstellen kann.
- **Herstellbare BiS-Teile:** hergestellte Teile unter den besten drei ihres Platzes, Pre-Raid und mit Raid-Beute, für deine Klasse oder alle Klassen – Ränge aus GearPilots Daten (WoWSims Forever).
- **Lange Cooldowns** wie Mondstoff und Transmutationen für alle deine Charaktere und Gildenmitglieder mit CraftPilot, dazu die **Schlüsselmaterialien** der Epics und welcher Beruf welchen braucht.
- **Gilde:** alle Mitglieder mit Beruf, Spezialisierung und Skill, filterbar nach Beruf und sortierbar nach Skill oder Name, mit ihrer Rezeptliste und der Suche „Wer kann …?“. CraftPilot fragt den Server im Hintergrund, wer welches Rezept kennt (ab Skill 200, nicht vom Lehrer) – das klappt auch bei Mitgliedern ohne CraftPilot; wer es hat, teilt genauen Skill, Cooldowns und die ganze Liste.
  - *Hinweis:* Der Server von WoW Forever beantwortet „Wer kann …?“ zurzeit nur für die älteren Alchemie-Rezepte, den anderen fehlt in den Spieldaten die nötige Kennung. Für sie zeigt CraftPilot Rezepte von Mitgliedern mit CraftPilot, und schaltet den Rest von selbst frei, sobald Blizzard die Daten nachträgt.
- **Gewinn je Herstellung** für deine Rezepte – mit gekauften und mit eigenen Materialien.
- **Raid-Vorrat:** Fläschchen, Tränke und Essen mit Zielmengen – herstellen (auch auf Twinks) oder kaufen.
- **Camping:** Lagerfeuer, Lager-Ausbauten und ihre Buffs nach Stufe, mit gemeinsamer Einkaufsliste.

## 🧭 Loslegen
1. CraftPilot über den **Minimap-Button** oder `/cpp` öffnen.
2. Einmal das Auktionshaus mit Auctionator scannen.
3. Beruf wählen und **Skillen > Jetzt** folgen – oder das Berufsfenster öffnen und den Begleiter führen lassen.

## ⌨️ Befehle
| Befehl | Was er macht |
|---|---|
| `/cpp` | CraftPilot öffnen oder schließen |
| `/cpp hilfe` | Hilfe im Addon |
| `/cpp <Beruf>` | Einen Beruf öffnen, z. B. `/cpp kochen` |
| `/cpp plan` | Plan und Einkaufsliste |
| `/cpp trainer` | Wegpunkt zum passenden Lehrer |
| `/cpp item <Name>` | Gegenstand in der Datenbank nachschlagen |
| `/cpp discord` | Discord-Link anzeigen |
| `/cpp resetpos` | Fensterposition zurücksetzen |
| `/cpp speicher` | 60-Sekunden-Speichermessung: was in CraftPilot wie viel braucht |

## 📦 Voraussetzungen
| Addon | | Wofür |
|---|---|---|
| **QuestieDB** (Forever) | empfohlen | Alle Lehrer, Händlerorte, Sammelgebiete und Bosse als Rezeptquelle |
| **Auctionator** | empfohlen | Auktionshauspreise – TradeSkillMaster oder Auctioneer gehen auch |
| **TomTom** | optional | Ein Pfeil für jeden Wegpunkt |
| **GearPilot** | optional | Herstellbare Ausrüstung und Ausrüstungsziele als Produktionsprojekt |
| **HunterPilot** | optional | Dein Munitionsziel als Produktionsprojekt |

## 🛡️ Fair Play
- **Kauft, lernt und stellt nie selbst her** – nur, wenn du klickst.
- **Schreibt nie in den Chat** und braucht kein Internet: alle Daten kommen mit dem Addon oder aus deinem Spiel. Über den unsichtbaren Addon-Kanal gleicht CraftPilot nur Versionen mit Gruppe und Gilde ab und teilt in der Gilde deine Berufe, Cooldowns und Rezeptliste – alles, nur Cooldowns oder nichts, wie du es auf der Gildenseite wählst.
- **Nur Blizzards Addon-Schnittstelle** – keine Automatisierung, nichts, was die Regeln biegt.

## 📚 Daten & Lizenz
Rezeptdaten aus den Tabellen des WoW-Forever-Clients, QuestieDB, CMaNGOS und [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings), täglich aktualisiert. Preise sind deine eigenen gespeicherten AH-Scans, keine Live-Angebote. CraftPilot selbst: GPL-3.0, Quellcode auf [GitHub](https://github.com/Necrite82/CraftPilot).

## 🧩 Pilot Addons
**[GearPilot Forever](https://www.curseforge.com/wow/addons/gearpilot-forever)** – bessere Ausrüstung beim Leveln und auf 60, und die Quests, die sich lohnen. **[LegacyPilot](https://www.curseforge.com/wow/addons/legacypilot)** – Legacy-Herausforderungen, Belohnungen und Erkundungskarte. **[HunterPilot](https://github.com/Necrite82/HunterPilot)** – Wildtier-Journal, Begleiter-HUD und Munition für Jäger. Gleicher Look, und sie arbeiten zusammen.
