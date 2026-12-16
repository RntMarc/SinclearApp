# Design System – Beyond App

Diese Datei beschreibt **ausschließlich** das eigenständige, nicht auf
Material/Cupertino basierende Design-System der App. Alle Screens werden
Screen für Screen in dieses System überführt (siehe
[`doc/migration_plan.md`](doc/migration_plan.md)). Es gibt keine Material-`AppBar`,
kein `AppBarTheme` und keine `app_theme.dart` mehr – alles läuft über den
Widget-Katalog unter `lib/design/`.

## Typografie

### Schriftfamilie
Alle Titel und Überschriften nutzen **Chivo** via `google_fonts`.

### Textstile (Katalog)
Texte werden ausschließlich über `DesignText` + `DesignTextStyle` gerendert,
damit Font, Weight und Farbe aus den aktiven `DesignTokens` kommen:

| Style | Font | Weight | Size | Italic | Einsatz |
|---|---|---|---|---|---|
| `display` | Chivo | w900 | 30px | Nein | Große Hero-Überschriften |
| `title` | Chivo | w700 | 22px | Nein | Seitentitel (globale AppBar) **und** Subpage-Header |
| `subtitle` | Chivo | w700 | 18px | Nein | Abschnittsüberschriften, Formular-Header, Sheet-Titel |
| `body` | Chivo | w400 | 15px | Nein | Fließtext |
| `label` | Chivo | w600 | 13px | Nein | Labels, Badges, Kategorie-Tags |

### Regeln
- `title` für **beide** AppBar-Varianten (globale Shell-AppBar **und**
  `DesignSubpageHeader`) – siehe [AppBar-Regeln](#appbar-regeln).
- `subtitle` für alles andere: Abschnitts-Unterüberschriften, Content-Header,
  Formular-Überschriften, Bottom-Sheet-Titel.
- **Nie** `title`/`display` in Body-Inhalten oder Cards verwenden.
- Subpage-Titel immer in **normal case** (z.B. "Profil bearbeiten", nicht
  "PROFIL BEARBEITEN").
- Keine hardcoded Farben in Text-Styles – Farbe kommt aus
  `DesignTokens` (`tokens.textHigh` / `tokens.textLow`).
- Einzige Schrift-Ausnahme: Verborgene Minecraft-Erfolge im Spoiler-Modus
  nutzen `DesignText(fontFamily: 'Monocraft')` mit den Standard-Galactic-
  Alphabet-Glyphen (`assets/fonts/Monocraft.ttf`, SIL OFL); nach dem
  Aufdecken gilt wieder die normale Chivo-Schrift aus den Tokens.

### Links in Texten
- `DesignText` erkennt vollständige `http://`/`https://`-URLs und rendert sie
  als antippbare, unterstrichene Links; der Tap öffnet sie extern über
  `launchExternalUrl` (Web: neuer Tab).
- Verlinkt wird **nur Fließtext** (`DesignTextStyle.body`), also
  Beschreibungen, Nachrichten, Beiträge, Notizen. Titel (`title`, `display`,
  `subtitle`), Labels und Buttons bleiben Klartext. Body-gestylte Namen oder
  Werte in Controls (Listenzeilen, Picker, Datumsfelder, Optionen) setzen
  `linkify: false`.
- Linkfarbe über `linkColor` (Default `tokens.primary`). Auf gefüllten
  Flächen die Vordergrundfarbe übergeben, z. B. `tokens.textOnPrimary` in
  eigenen Chat-Blasen.
- Nicht erkannt werden `www.` ohne Schema, nackte Domains und `mailto:`.
  Satzzeichen am URL-Ende bleiben Klartext, balancierte Klammern gehören zur
  URL (`…/Alpha_(Begriff)`).

## Farben

### Strategie
- **Keine** hardcoded Farben in Widgets. Alle Werte kommen aus `DesignTokens`;
  pro Design (`Materia Pop`, `Aurora Glass`, `Liquid Pulse`) gibt es Light- und
  Dark-Instanzen.
- Kontrast: Text muss immer mindestens 4.5:1 Kontrast zum Hintergrund haben.
  Nie `Colors.white`/`Colors.black` für Text nutzen – immer
  `tokens.textHigh` oder `tokens.textLow`.

## Admin-Kennzeichnung

- Aktionen, die ein Nutzer **nur** als Administrator ausführen kann (normale
  Nutzer hätten an dieser Stelle keine solche Option), werden mit dem Emoji
  **👑** vor dem Text gekennzeichnet: `👑 Ort löschen`.
- Die Krone steht immer direkt vor dem Aktions-Label – in Menü-Einträgen,
  Sheet-Titeln und Dialog-Titeln. Ist die Aktion auch für normale Nutzer
  möglich (z.B. eigenes Objekt löschen), entfällt die Krone.
- Admins sehen neben ihren Admin-Aktionen immer auch die Optionen, die ein
  normaler Nutzer an dieser Stelle hätte (z.B. neben `👑 Ort löschen` auch
  `Löschung beantragen` bzw. `Ort melden`).

### Admin-Bereich

- Der Admin-Bereich (`/admin/*`) ist eine eigene Shell außerhalb der
  Hauptnavigation und nur für Nutzer mit `isAdmin` sichtbar. Direkte Links
  für Nicht-Admins leiten auf `/home`.
- Einstieg über die Einstellungen und ein gepinntes Home-Widget
  (`Admin-Aufgaben`); beide erscheinen nur bei offener Arbeit bzw. für Admins.
- Schreibaktionen innerhalb des Bereichs tragen `👑` (z.B.
  `👑 Status speichern`, `👑 Freigeben & übernehmen`, `👑 Ablehnen`).
- Schreibaktionen verlangen eine erneute E-Mail-Bestätigung (Step-up). Die
  UI bleibt bis dahin lesbar; der Guard öffnet das Entsperr-Sheet automatisch.

## Navigation

### Mobile (Bottom Navigation Bar)
Fest definierte Kategorien in fester Reihenfolge:

| Index | Kategorie | Icon | Enthält |
|---|---|---|---|
| 0 | Spiele | `sports_esports_rounded` | Karriere, Arcade |
| 1 | Gemeinschaft | `people_rounded` | Forum, Kritik, Rezepte, Fotos, Kontakte |
| 2 | Start | `home_rounded` | Home |
| 3 | Unterwegs | `explore_rounded` | Entdecken, Reisen, Standort |
| 4 | Organisation | `calendar_month_rounded` | Kalender, Umfrage, Abos |

- Jeder Kategorie-Tap öffnet ein Bottom-Sheet mit den Untereinträgen.
- Der aktive Tab wird per `_categoryForLocation()` anhand der Route bestimmt.
- **Einstellungen**, **Feedback** und **Mod-Anfragen** werden über den
  Zahnrad-Button auf der Startseite erreicht; dort ist keine Kategorie aktiv.
- **Karriere** und **Arcade** gehören zu **Spiele**.
- **Forum** und **Kontakte** gehören zu **Gemeinschaft**.

### Desktop (Seitenleiste)
- Gleiche Kategorien wie Mobile, aber als Kategorie-Überschriften in der Sidebar.
- **Start** steht oben, vor den Kategorien (eigener Eintrag, ohne Kategorie).
- Sidebar ist immer sichtbar (ausgeklappt).
- Kategorie-Labels: `label`-Style mit `tokens.primary`, `FontWeight.w600`,
  `letterSpacing: 0.5`.
- Reihenfolge: Start → Spiele → Gemeinschaft → Unterwegs → Organisation.
- Sub-Routes (z.B. `/einstellungen/profil`) heben die übergeordnete Seite hervor.

### Route-Zuordnung
Sub-Seiten gehören immer zur Kategorie ihrer übergeordneten Seite:
- `/karriere/*` → Spiele
- `/arcade` → Spiele
- `/einstellungen/*` → keine Kategorie aktiv
- `/feedback/*` → keine Kategorie aktiv
- `/mod-anfragen/*` → keine Kategorie aktiv
- `/forum/*` → Gemeinschaft
- `/fotos` → Gemeinschaft
- `/kontakte/*` → Gemeinschaft
- `/entdecken/*` → Unterwegs
- `/reisen/*` → Unterwegs
- `/standort/*` → Unterwegs
- `/kalender/*` → Organisation

## AppBar-Regeln

Es gibt **zwei getrennte** Komponenten. Sie dürfen nie verwechselt werden.

### 1. Globale AppBar – `DesignAppBar` (nur in der Shell)
- Wird **ausschließlich** von der Shell (`MainShell` → `_titleForLocation`)
  oberhalb des Screens gerendert.
- Die **einzige** echte AppBar der Seite. Sie ist eine
  `PreferredSizeWidget`, status-bar-sicher und rendert einen transparenten Strip;
  der parent Screen wickelt die gesamte Seite (AppBar + Body) in ein einziges
  `DesignSurface`, damit Gradient und Grain unterbrechungsfrei laufen.
- Hauptseiten (z.B. Rezepte, Forum) → Shell-AppBar zeigt den Titel aus
  `_titleForLocation`. **Kein** eigener Header im Screen nötig.

### 2. Subpage-Header – `DesignSubpageHeader` (In-Page)
- Sieht aus wie eine AppBar, ist aber **keine**: eine reine In-Page-Komponente
  unterhalb der globalen AppBar.
- Bewusst **ohne** `SafeArea`/Status-bar-Insets, damit kein doppelter
  Abstand zur globalen AppBar entsteht.
- Einsatz: Sub-Seiten, die einen lokalen Zurück-Button plus Titel und Aktionen
  brauchen (z.B. "Profil bearbeiten", "Neuer Beitrag", "Termin").
- Signatur: `leading` (zurück), `title` (`title`-Style, normal case),
  `actions` (Liste). Wird direkt in die Screen-`Column` unter dem
  `DesignSurface` gesetzt.

### Verbot
- **Nie** eine `DesignAppBar` (oder Material `AppBar`) **innerhalb** eines
  Screens einbauen. Das führt zu doppelten AppBars übereinander und falschen
  Abständen. Sub-Seiten nutzen `DesignSubpageHeader`.
- Ausnahme: Screens **ohne** Shell-Kontext (z.B. Login-Flow) dürfen
  `DesignAppBar` als einzige Top-Level-AppBar in einem eigenen `Scaffold`
  nutzen.

## Bottom Sheets

Modale Bottom Sheets laufen ausnahmslos über `showDesignSheet`
(`lib/design/widgets/composite/design_bottom_sheet.dart`). Es liefert den
Drag-Handle, das einheitliche Außen-Padding (`spaceLg`/`spaceMd`/`spaceXl`)
und die Glas- bzw. Solid-Oberfläche. Sheets bauen diesen Rahmen nie selbst
nach.

### Aufbau
- **Titel** im `subtitle`-Style (normal case), z. B. „Planung bearbeiten".
- Optional eine Zeile Objektbezug/Erklärung im `body`-Style mit `textLow`.
- Nach dem Titel folgt `spaceLg` vor dem Inhalt; Formularfelder untereinander
  mit `spaceMd`, Inhaltsgruppen mit `spaceLg`/`spaceXl`.
- Bei Texteingaben `Padding(bottom: MediaQuery.viewInsets.bottom)`, damit die
  Tastatur den Inhalt nicht verdeckt.

### Aktionen
- Unten eine `Row` aus `Expanded(DesignButton(...))`: `outlined`
  „Abbrechen" links, `filled` Primäraktion rechts, Abstand `spaceSm`.
  Ein einzelner Primär-Button nutzt `fullWidth`.
- **Terminierende oder gefährliche Aktionen** (z. B. „Reise aktivieren")
  stehen in einer eigenen, durch `DesignDivider` abgesetzten Sektion mit
  Hinweistext und sind bis zur Erfüllung ihrer Vorbedingung deaktiviert
  (`onPressed: null`, gefüllte Variante → sichtbarer grauer Zustand).

### Listen & Touch-Ziele
- **Antippbare Listenzeilen** (Personen, Unterkünfte, Menüeinträge) müssen auf
  Touchscreens sicher treffbar sein (Richtwert ≥ 48 px Zeilenhöhe).
- Selektierbare `DesignListTile` in Auswahl-/Picker-Listen erhalten dazu
  vertikales Innen-Padding:
  `padding: EdgeInsets.symmetric(vertical: tokens.spaceSm)`.
- `DesignListTile` bringt selbst bewusst **kein** vertikales Padding mit
  (Default `EdgeInsets.zero`), damit es in Containern mit eigenem Rhythmus
  (z. B. `DesignCard.list`, das bereits `spaceMd` zwischen Kindern setzt)
  nicht doppelt spaced wird. Den Abstand setzt der Aufrufer bewusst.

## Layout

### Abstände & vertikale Auflistungen

Alle Ränder und Abstände kommen aus den `DesignTokens` (`spaceXs` 4 ·
`spaceSm` 8 · `spaceMd` 12 · `spaceLg` 16 · `spaceXl` 24 · `spaceXxl` 32).
Nackte Pixelwerte in `SizedBox`/`EdgeInsets` sind verboten; für Feinausrichtung
(≤ 2 px) wird vom Token abgeleitet (z. B. `tokens.spaceXs / 2`).

- **Eigenständige Einträge untereinander** – Karten, Buttons oder Listenzeilen,
  die als gleichrangige Einträge vertikal gestapelt werden (z. B.
  Spiele-Auswahl im Karriere-Screen, Hub-Karten **Sessions | Erfolge |
  Statistiken | Server**, Hero-/Match-/Quellen-Karten, Spiele-Account-Karten),
  erhalten **`tokens.spaceMd`** (12 px) zwischen den Einträgen. Der letzte
  Eintrag bekommt keinen Abschlussabstand.
- **`DesignCard` nicht für vertikalen Abstand missbrauchen:** `DesignCard`
  bringt standardmäßig nur horizontalen Außenabstand (`margin` links/rechts,
  `spaceLg`) mit. Ohne expliziten Spacer im Parent kleben Karten vertikal
  direkt aneinander – das ist ein Verstoß. Ebenso dürfen Karten-Margin und
  Parent-Padding sich nicht horizontal doppeln: entweder den Default-Margin
  der Karte nutzen **oder** der Parent setzt das Padding und die Karte erhält
  `margin: EdgeInsets.zero`. Muster für Auflistungen:
  ```dart
  Column(
    children: [
      for (final (index, item) in items.indexed) ...[
        if (index > 0) SizedBox(height: tokens.spaceMd),
        CardItem(item: item),
      ],
    ],
  )
  ```
- **Abschnitte/Gruppen** – zwischen inhaltlich getrennten Blöcken bzw.
  Karten-Gruppen gilt **`tokens.spaceLg`** (16 px), z. B. Hub-Karten → nächste
  Statistik-Sektion.
- **Vertikale Button-Gruppen** – mindestens **`tokens.spaceMd`** zwischen den
  Buttons; **horizontale Button-Gruppen** (z. B. Sheet-Aktionen) nutzen
  **`tokens.spaceSm`** (8 px). Buttons dürfen nie ohne Spacer direkt
  übereinander liegen.
- **Innerhalb einer `DesignCard`** – Titel → Meta/Beschreibung `spaceXs`,
  Titel → Inhalt `spaceMd`, Inhaltsblöcke untereinander `spaceMd` bzw.
  `spaceLg` für größere Abschnitte.
- **`DesignCard.list`** setzt den vertikalen Abstand (`spaceMd`) zwischen
  seinen Kindern bereits selbst; dort keine zusätzlichen Spacer einfügen.
  Außerhalb davon liegt der Abstand immer in der Verantwortung des Aufrufers.
- **Chips/Filter** – `Wrap` mit `spacing: tokens.spaceXs`/`spaceSm` und
  `runSpacing: tokens.spaceXs`.
- **Scroll-Listen** – `ListView`/`CustomScrollView` enden mit
  `padding: EdgeInsets.only(bottom: tokens.spaceXl)`; zwischen Karten gilt
  `tokens.spaceMd`.

Die Regel gilt ausdrücklich für alle Screens, auch für die Karriere- und
Minecraft-Ansichten (Spiele-Auswahl, Spieler-Karten, Sessions-Karten,
Ranglisten).

### Breakpoint
- Desktop: `shortestSide >= 600` → Seitenleiste + Content.
- Mobile: Bottom Navigation Bar.

### Desktop-Sidebar
- Breite: 288px.
- Enthält Logo + "Beyond" Branding, dann Navigation.
- `VerticalDivider` zwischen Sidebar und Content.

### Kalender
- Desktop: Kalender-Widget links (360px) + Agenda rechts (flexible).
- Mobile: Kalender als `SliverPersistentHeader` (collapsible) + Agenda.
- **Keine** eigene "Kalender"-Überschrift im Body – die globale AppBar zeigt
  den Titel bereits.

### Chat
Die Chat-Darstellung folgt dem Messenger-Standard (Signal/WhatsApp/Telegram)
und darf dafür bewusst engere Abstände als der Card-Rhythmus verwenden:

- **Datums-Trenner:** oberhalb der ersten Nachricht eines Kalendertags
  (`DesignChatDateDivider`), ca. 88 % Breite, Linie in der Mitte durch das
  Tageslabel unterbrochen. Label: `Heute`, `Gestern`, Wochentag (letzte sechs
  Tage) oder vollständiges Datum.
- **Schwebendes Datum:** Beim Scrollen zeigt `DesignChatFloatingDate` direkt
  unter der Status-/Kopfzeile den Tag der obersten sichtbaren Nachricht; am
  Listenende (neueste Nachrichten) ist es ausgeblendet.
- **Bündelung:** Aufeinanderfolgende Nachrichten desselben Absenders mit
  höchstens zwei Minuten Abstand und ohne Datumswechsel bilden eine Gruppe.
  Innerhalb der Gruppe gilt `spaceXs` statt `spaceMd`; nur die letzte Bubble
  zeigt Uhrzeit und Lesestatus, der Absendername (Gruppenchat) steht nur an
  der ersten. Bildnachrichten und optimistische Pending-Bubbles durchlaufen
  dieselbe Regel.

---

# Eigenes Design-System

Nein, das ist **nicht** separat – das obige Design-System **ist** das
Produktions-Design.

## Grundprinzipien
1. **Ein Widget-Katalog** – alle Widgets leben unter `lib/design/` und werden
   von Screens nur zusammengesetzt, nie lokal neu definiert.
2. **Hierarchie & Vererbung** – Widgets bauen aufeinander auf (Foundation →
   Primitive → Composite). `DesignButton` erbt über eine
   `PressScale`-Basis; `DesignCard` nutzt `DesignGlass`/`DesignSurface`.
3. **Variablenbasiertes Farbschema** – keine hart codierten Farben. Alle Werte
   kommen aus `DesignTokens`; pro Design gibt es Light- und Dark-Instanzen.
4. **Effekte selbst gebaut** – Grain (CustomPaint/`ui.Image`, gecacht),
   Glas (`BackdropFilter`), Glow (`BoxShadow`). Keine externen Pakete.
5. **Punktuell, nicht als Füllfläche** – Grain/Blur/Glow nur auf Panels, nie
   über den ganzen Screen gestreckt.

## Die drei Designs
| | Materia Pop | Aurora Glass | Liquid Pulse |
|---|---|---|---|
| Charakter | Verspielt, Squircle, federnd | Luftig, Frosted Glass, Mesh | Dunkel, Spotify-artig, Neon-Glow |
| Radius LG | 26 px | 24 px | 26 px |
| Radius Pill | 999 px | 999 px | 999 px |
| Glass-Modus | aus | **an** | aus |
| Grain | 4 % | 5 % | 6 % |
| Glass-Blur | 6 px | **18 px** | 10 px |
| Glow-Blur | 26 px | 18 px | **32 px** |
| Primärfarbe (Light) | `#7C3AED` | `#2563EB` | `#16A34A` |
| Primärfarbe (Dark) | `#A78BFA` | `#60A5FA` | `#1ED760` |
| Font | Chivo | Chivo | Chivo |

Jeder Design-Wechsel ist **rein in-memory** innerhalb einer Session
(`ValueNotifier<DesignVariant>` in `SinclearApp`, verwaltet durch `DesignScope`).

**Persistenz:** Die gewählte Variante wird lokal auf dem Endgerät gespeichert
(`DesignController` + `DesignPreferences` via `shared_preferences`, egal ob
Android oder Web). Die Auswahl überlebt Logout/Login und App-Neustart und
bleibt bestehen, bis sie explizit geändert wird. Default ist `Materia Pop`,
wenn nichts gespeichert ist. Geladen wird in `main.dart`
(`DesignPreferences.load()`), gespeichert automatisch bei jeder Änderung des
`DesignController`.

**Auswahl in den Einstellungen:** Unter *Einstellungen → Erscheinungsbild*
kann der Nutzer die Variante über den Katalog-`DesignSegmentedSwitch` wählen;
die Änderung wird sofort persistiert und wirkt auf die migrierten Screens.

## Widget-Katalog (Struktur)
```
lib/design/
  design_variant.dart            # enum + Label/Tagline der 3 Designs
  theme/
    design_theme.dart            # DesignScope/DesignTheme (InheritedWidget)
    app_design.dart              # Resolver variant+brightness -> Tokens
  tokens/
    design_tokens.dart           # abstrakte Basisklasse (alle Werte variabel)
    materia_pop_tokens.dart      # Light + Dark
    aurora_glass_tokens.dart     # Light + Dark
    liquid_pulse_tokens.dart     # Light + Dark
  effects/
    grain_painter.dart           # GrainOverlay + Noise-Cache
  widgets/
    foundation/                  # Layer 0: DesignSurface, DesignText, DesignGlass
    primitives/                  # Layer 1: Button, Card, Chip, TextField,
                                 #          IconButton, Avatar, Badge, Divider,
                                 #          PressScale
    composite/                   # Layer 2: AppBar, SubpageHeader, BottomSheet,
                                  #          NavItem, SegmentedSwitch, ListTile,
                                  #          UserCard
```

## Token-Spezifikation (Beispiel Materia Pop, Light)
Alle Werte sind in `DesignTokens` als benannte Getter definiert und werden
pro Design/Modus neu belegt. Auszug:
- Farben: `background`, `surface`, `primary`, `secondary`, `accentA`,
  `accentB`, `textHigh`, `textLow`, `glow`, `success`, `warning`, `danger`
- Radien: `sm 14 · md 20 · lg 26 · xl 30 · pill 999` (px)
- Spacing: `xs 4 · sm 8 · md 12 · lg 16 · xl 24 · xxl 32` (px)
- Typografie: `display 30/w900 · title 22/w700 · subtitle 18/w700 ·
  body 15/w400 · label 13/w600` (Chivo)
- Effekte: `grainOpacity 0.04 · glassBlur 6 · glassOpacity 0.65 · glowBlur 26 · useGlass false`

## Zugriff in Widgets
```dart
final tokens = DesignTheme.of(context);          // aktive DesignTokens
final variant = DesignScope.variantOf(context);  // aktives Design
DesignScope.notifierOf(context).value = DesignVariant.auroraGlass; // umschalten
```

## Governance & Migrationsregeln
Ab der Migration der bestehenden Screens gilt zwingend:

1. **Ein einziger Katalog** – alle Widgets (grundlegend *und* spezialisiert)
   leben unter `lib/design/widgets/` und werden von Screens nur zusammengesetzt.
2. **Vererbung & Hierarchie** – jedes Widget basiert auf einem einheitlichen
   Grund-Widget des Katalogs (Foundation → Primitive → Composite). Komplexe
   Widgets werden komponentenartig aus grundlegenderen Katalog-Widgets gebaut.
3. **Keine lokalen Widgets** – keine ad-hoc Widget-Definitionen mehr in Screens;
   jede Spezialisierung bekommt ihren Platz im Katalog und wird hier dokumentiert.
4. **Dokumentation** – jedes neue/überführte Widget ist in dieser Datei und
   (bei abweichenden Specs) in `doc/migration_plan.md` erfasst.

### Spezialisierte Widgets & Feature-Adapter
Ein *spezialisiertes* Widget, das ein Feature-Modell (z.B. `UserBasePublic`)
kennt, darf nicht ins abhängigkeitsfreie `lib/design/`-Layer gezwungen werden.
Stattdessen gilt:
- Das eigentliche, modell-unabhängige Widget liegt als **Composite im Katalog**
  (z.B. `DesignUserCard` mit `imageUrl`/`name`/`subtitle`).
- Die Feature-Ebene stellt einen **dünnen Adapter** bereit, der das Modell auf
  die Katalog-Parameter abbildet (z.B. `UserCard` → `DesignUserCard`).
- Beide bauen ausschließlich auf Katalog-Primitives auf; keine lokalen
  Widget-Definitionen in Screens.

### Konsistenzregel: Keine AppBars doppelt
**Innerhalb eines Screens wird nie eine `DesignAppBar` eingebaut.** Die einzige
echte AppBar ist die globale `DesignAppBar` der Shell. Sub-Seiten, die einen
eigenen Zurück-Button/Titel/Aktionen brauchen, nutzen `DesignSubpageHeader`
(siehe [AppBar-Regeln](#appbar-regeln)). Ein Verstoß führt zu doppelten
AppBars übereinander und falschen Abständen.

### Konsistenzregel: Eingabefelder
**Jedes Texteingabefeld** in einem migrierten Screen verwendet `DesignTextField`
aus dem Katalog. Es gibt keine ad-hoc `TextField`- mit `OutlineInputBorder`-
oder `InputDecoration`-Kombinationen mehr auf Screen-Ebene.
- Einfache Felder → `DesignTextField` mit den Katalog-Parametern.
- Felder mit einer Sichtbarkeitsauswahl (wie `VisibilityBadge`) → `suffix`-
  Parameter am `DesignTextField`.
- Zwei zusammengehörige Felder nebeneinander (z.B. Benutzername + Server) →
  zwei `Expanded(DesignTextField(...))` in einem `Row`.
- Nur wenn ein `TextField` technisch nicht durch `DesignTextField` abbildbar
  ist (z.B. ein read-only-Date-Picker-Trigger), darf ein token-gestylter
  `TextField` mit `Material(type: MaterialType.transparency)`-Wrapper
  verwendet werden – aber auch nur, bis ein entsprechendes Katalog-Widget
  (z.B. `DesignPickerField`) existiert.

Diese Regel stellt sicher, dass **jeder Input denselben Fokus-Glow, dieselbe
Border, dieselbe Hintergrundfarbe und dieselbe Schrift** aus den aktiven
Design-Tokens bekommt.

### Konsistenzregel: Glas auf Karten
**Karten sind glas-first.** Feature-Screens setzen `useGlass` nicht selbst;
die Oberfläche kommt aus den aktiven Tokens (`tokens.useGlass`). Ein lokales
`useGlass: false` auf Inhaltskarten ist ein Verstoß, weil es Aurora Glass den
Charakter nimmt. Einzige Ausnahme sind **opake Sonderflächen**, bei denen Glas
technisch unsichtbar wäre (z. B. `DesignMapCard`, deren Kartenkacheln die
Fläche vollständig ausfüllen). Solche Fälle müssen im Katalog liegen und hier
dokumentiert sein.

### Ausnahme: Brand-Embeds (YouTube / Spotify)
Drittanbieter-Embeds dürfen ihre **Brand-Farben** behalten, weil sie sonst
nicht mehr als YouTube bzw. Spotify erkennbar wären:
- YouTube: `Colors.red` für das Badge, Schwarz/Weiß im Play-Overlay.
- Spotify: `#1DB954` für Badge, Icon-Fläche und Rahmen.

Die Ausnahme gilt **nur innerhalb der Embed-/Thumbnail-Adapter**
(`youtube_thumbnail.dart`, `youtube_player_embed.dart`,
`spotify_thumbnail.dart`, `spotify_player_embed.dart`). Brand-Farben dürfen
nie als allgemeine UI-Farbe (Buttons, Chips, Status) verwendet werden. Texte
außerhalb der Brand-Badges bleiben `DesignText`; Tap-Ziele bleiben ≥ 48 px.

### Bereits migrierte Katalog-Widgets
- **`DesignAvatar`** (`primitives`) – Kreis-Avatar mit Bild oder Initialen.
  Unterstützt HTTP(S)-, `data:`- und rohe Base64-Bilder (via
  `resolveImageProvider`) und ist damit vollwertiger Ersatz für das alte
  `UserAvatar` (core). Baut auf `DesignText` + Token-Palette.
- **`DesignUserCard`** (`composite`) – Personenzeile, komponiert aus
  `DesignCard` + `DesignAvatar` + `DesignText` + `DesignBadge`. Modell-frei
  (`imageUrl`, `name`, `subtitle?`, `isSelf`, `onTap`); Feature-Screens
  mappen ihr Modell darüber (Adapter: `UserCard`).
- **`DesignCard`** / **`DesignCard.list`** (`primitives`) – Erhöhte
  Oberflächen-Karte, glas-first über die aktiven Tokens (siehe
  [Konsistenzregel: Glas auf Karten](#konsistenzregel-glas-auf-karten)).
  `DesignCard.list` rendert vertikal gestapelte Kinder mit konsistentem
  horizontalem Padding (`spaceLg`) und vertikalem Abstand (`spaceMd`).
  Schatten (`surfaceShadow`) wird **sowohl in Solid- als auch in Glas-Mode**
  angewendet, sodass alle Designs konsistente Tiefe vermitteln.
  **`margin`** umgibt die gesamte Karte (inkl. Dekoration/Shadow) mit
  externem Abstand; Standard ist `EdgeInsets.symmetric(horizontal:
  tokens.spaceLg)` für einheitlichen Seitenabstand aller Karten.
  `EdgeInsets.zero` entfernt den Abstand (z.B. wenn der Parent-Container
  den Abstand steuert, wie bei `ListView`-Padding oder Screen-Padding).
- **`DesignTextField`** (`primitives`) – Katalog-Textfeld (ersetzt Material
  `TextField`). Parameter: `hint`, `controller`, `obscure`, `keyboardType`,
  `textAlign`, `maxLines` (default 1), `minLines`, `textCapitalization`,
  `maxLength` (blendet den Zähler via `counterText: ''` aus), `prefixIcon`,
  `suffix` (Widget, z.B. VisibilityBadge).
  Baut auf Token-Palette + `radiusMd`; Fokus zeigt Primärfarbe und Glow-Schatten.
- **`DesignChip`** (`primitives`) – Pill-Label für Tags, Kategorien und
  Status. Optionales `icon` (Emoji) steht vor dem Label, `selected` färbt den
  Chip in der Primärfarbe, `onTap` macht ihn interaktiv.
- **`CommentInput`** (`composite`) – Kommentarfeld mit Sende-Button und
  optionalem Antwort-Abbruch; wird von Forum und Feedback gemeinsam genutzt.
- **`DesignButton`** (`primitives`) – Katalog-Button mit den Varianten
  `filled` / `outlined` / `ghost` / `patterned` / `text`. `text` rendert einen
  reinen Text-Link (transparenter Hintergrund, Primärfarbe). `loading: true`
  blendet den Button aus und zeigt einen `CircularProgressIndicator` an Stelle
  des `icon` (kein lokaler Spinner nötig). `fullWidth` spannt den Button über
  die gesamte Breite.
- **`DesignFab`** (`primitives`) – Floating Action Button des Design-Systems:
  gefüllter Primärfarben-Kreis (56 px, Icon 28 px) mit `glowShadow` und
  `PressScale`-Feedback (Referenz: Explore-Screen). `DesignFabSize.small`
  (40 px, Icon 20 px) für sekundäre Aktionen, die über dem Haupt-FAB gestapelt
  werden (z.B. Entwürfe über „Neuer Beitrag"/„Neues Rezept"). `loading: true`
  ersetzt das Icon durch einen Spinner und sperrt Taps, solange eine Aktion
  läuft (z.B. „Weiter" im Notification-Setup).
- **`DesignSlider`** (`primitives`) – Katalog-Slider mit `label`,
  `valueText`-Readout (deutsch) und gradientfähiger Track. `min`/`max`/
  `onChanged` steuern den Wert; der Thumb ist ein token-typischer Glow-Kreis.
  Der Track-Gradient wird vom Aufrufer gesetzt, sodass nicht wählbare
  Bereiche ausgeblendet werden können (z.B. Near-White/Near-Black bei einer
  Helligkeitsrampe).
- **`DesignColorPicker`** (`composite`) – HSL-Farbwähler aus drei
  `DesignSlider` (Farbton · Sättigung · Helligkeit). Die Helligkeit ist auf
  `minLightness 0.28 … maxLightness 0.72` begrenzt, damit die gewählte
  Akzentfarbe nie fast weiß oder fast schwarz und damit unlesbar wird.
  Farbton und Sättigung sind frei wählbar; gemeldet wird die Farbe live über
  `onChanged`.
- **`DesignDateTimeField`** (`composite`) – Read-only Datum- bzw.
  Datum+Uhrzeit-Trigger im `DesignTextField`-Look (Border, Radius, Fokus-Glow
  folgen den aktiven Tokens). Öffnet `showDatePicker` und bei `showTime` auch
  `showTimePicker`; meldet die Wandzeit über `onChanged`. Einsatz in
  Formularen (z. B. Reise-/Event-Formulare).
- **`DesignAppBar`** (`composite`) – Globale, nicht-Material AppBar aus
  `DesignText`. Ist eine `PreferredSizeWidget`, status-bar-sicher und rendert
  einen transparenten Strip mit `kToolbarHeight` + Status-bar-Inset als Höhe;
  der parent Screen wickelt die gesamte Seite (AppBar + Body) in ein einziges
  `DesignSurface`, damit Gradient und Grain unterbrechungsfrei laufen. Wird
  **nur von der Shell** gerendert, nie innerhalb eines Screens.
- **`DesignSubpageHeader`** (`composite`) – In-Page-Header, der wie eine
  AppBar aussieht, aber **keine** ist. Reine Screen-Sektion unterhalb der
  globalen AppBar, bewusst ohne `SafeArea`/Status-bar-Insets (kein doppelter
  Abstand). Parameter: `title` (`title`-Style, normal case), `leading`
  (z.B. Zurück-Button), `actions` (Liste). Einsatz in Sub-Seiten, die einen
  eigenen Zurück-Button/Titel/Aktionen brauchen.
- **`DesignTabBar`** (`composite`) – Segmentierte Tab-Leiste im Pill-Stil
  (z.B. Dashboard | Chat oder Übersicht | Helden | Matches). Genau ein
  `DesignTabBarItem` (Icon, Label, optionaler Badge-Zähler) ist aktiv; die
  Einträge teilen sich die volle Breite. `padding` steuert den äußeren
  Abstand (Default wie im Home-Screen: `spaceMd` oben, `spaceLg` sonst).
  Für Sortier- oder Mehrfachfilter bleiben `DesignChip`s die richtige Wahl.
- **`DesignPulseDot`** (`primitives`) – Pulsierender Statuspunkt. Parameter:
  `size`, `color`, `semanticLabel`. Markiert ungelesene Aktivität (Standard-
  color `accentA`), dient aber auch als Online-Indikator (`success`, Label
  „Online"). Respektiert reduzierte Bewegung.
- **`DesignConversationTile`** (`composite`) – Chat-Listeneintrag aus
  `DesignCard` + `DesignAvatar` + `DesignText` + `DesignBadge`. Zeigt
  Ungelesen-Glow (`pulseColor`), Tippindikator und Presence: bei 1:1 einen
  grünen Online-Punkt auf dem Avatar (`isOnline`, `DesignPulseDot`), bei
  Gruppen `onlineCount`/`memberCount` als farbigen Punkt mit Zahl
  (grün = alle online, gelb = teilweise, grau = keiner).
- **`DesignMessageBubble`** (`composite`) – Chat-Sprechblase (eigene rechts,
  fremde links) aus Token-Palette + `DesignText`. Zeigt optional Absendername
  (Gruppen), Link-Vorschau, Bearbeitet-Hinweis, Zeitstempel und Lesestatus.
  **Bild-Anhänge:** modellfreie `DesignMessageImage`-Liste (`source` als
  Base64 oder `data:`-URI inkl. Low-Data-Vorschau, `width`/`height`) wird über
  dem Text gerendert: ein Bild in voller Blasenbreite (Seitenverhältnis auf
  0.8–1.9 geklemmt, max. 320 px hoch), 2–5 als Raster aus 150-px-Kacheln
  (`Wrap`). `onImageTap(index)` öffnet den Vollbild-Viewer im Feature;
  `pending` dimmt die Bilder und legt einen Spinner darüber (optimistisch
  gesendete Nachricht). Bild ohne Bildunterschrift erzeugt keine leere
  Textzeile; `replyAttachmentCount > 0` zeigt ein Bild-Symbol im Zitat.
  **Reaktionen:** model-freie `DesignReaction`-Liste (`emoji`, `count`,
  `selected`) wird als `Wrap` aus `DesignChip` unter der Blase gezeigt,
  `onReactionTap(emoji)` toggelt die eigene Reaktion, `selected` hebt sie
  hervor. Feature-Ebene mappt `MessageReaction` → `DesignReaction`.
  **Antwort-Zitat:** Über dem Text rendert die Blase optional ein antippbares
  Zitat (`replySenderName`, `replySnippet`, `replyDeleted`) mit Akzentbalken,
  Absender und max. zwei Zeilen (`onReplyTap` springt zur Originalnachricht).
  `highlighted` hebt die Blase kurz als Sprungziel hervor (Akzentrahmen).
  `firstInGroup`/`lastInGroup` (Default je `true`) steuern die Gruppenform:
  nur die erste Bubble ist oben voll gerundet, nur die letzte unten (inkl.
  asymmetrischem „Schwanz", Zeitstempel und Lesestatus). Angrenzende Kanten
  innenliegender Bubbles sind mit `radiusSm / 2` nur leicht gerundet, sodass
  die Gruppe zusammenhängt.
- **`DesignChatDateDivider`** (`composite`) – Sanfter Datums-Trenner im
  Chat-Verlauf. Eine in der Mitte unterbrochene Gradient-Linie (rund 88 % der
  verfügbaren Breite, außen transparent auslaufend) mit zentriertem
  Tageslabel (`label`-Style, `textLow`).
- **`DesignChatFloatingDate`** (`composite`) – Schwebende Datums-Pill am
  oberen Listenrand: `label` zeigt den Tag der obersten sichtbaren Nachricht,
  `null` blendet weich aus. Baut auf `DesignCard` (Glass/Solid je Design) und
  respektiert reduzierte Bewegung; `Semantics` meldet den Tag als Live-Region.
- **`DesignChatComposer`** (`composite`) – Eingabefeld mit Edit-, Antwort- und
  Anhang-Modus. Im Antwort-Modus (`replySenderName`, `replySnippet`,
  `replyAttachmentCount`, `onCancelReply`) erscheint ein Banner über dem Feld
  (analog Edit-Banner, beide Modi sind exklusiv; bei reinen Bildnachrichten
  zeigt das Banner Bild-Symbol und `Bild`/`n Bilder`). `onSend` liefert
  `Future<bool>`: nur bei Erfolg wird das Feld geleert, bei einem Fehlschlag
  bleiben Text, Modus und Banner stehen (erneutes Senden möglich). Beim
  Verlassen des Edit-Modus – Speichern wie Abbrechen – kehrt der vorherige
  Entwurf ins Feld zurück, damit der bearbeitete Text nicht versehentlich als
  neue Nachricht gesendet wird. Während des Sendens ersetzt ein Spinner den
  Senden-Button, die Abbrechen-Buttons der Banner sind sichtbar deaktiviert.
  **Bild-Anhänge:** `attachments` (model-freie `DesignComposerImage` mit
  `data:`-URI) erscheinen als 64-px-Vorschau-Leiste über dem Feld, einzeln
  entfernbar über `onRemoveAttachment(index)`; `onAttach` blendet den
  Anhang-Button ein (ausgeblendet im Edit-Modus, deaktiviert ab
  `maxAttachments`). Solange ein Anhang vorliegt – oder `allowEmptySend` gesetzt
  ist (Bildunterschrift leeren) – darf der Text leer sein.
- **`DesignPollCard`** (`composite`) – Modell-freier Listeneintrag einer
  Umfrage aus `DesignCard` + `DesignText` + `DesignBadge`: Typ-Label/Icon,
  Titel, Ersteller/Frist, Status; `pulseColor` für ungelesene Umfragen und
  `onTap`. Feature-Adapter: `PollCard` (mappt `Poll`).
- **`DesignQuestionField`** (`composite`) – rendert genau einen der 13
  Fragetypen aus einer model-freien `DesignQuestionSpec` (Typ, Titel,
  Pflicht, `config`, Optionen) mit `value`/`onChanged`. Baut auf
  `DesignTextField`, `DesignChip`, `DesignSlider` sowie einem internen
  Datum/Uhrzeit-Trigger im `DesignTextField`-Look auf. Feature-Adapter:
  `QuestionField` (mappt `PollQuestion` + `PollOption`).
- **`DesignQuestionEditor`** (`composite`) – Autoren-Pendant zum Feld:
  bearbeitet `DesignQuestionDraft` (Typ, Titel, Pflicht, typspezifische
  `config`, Optionsliste, `allowOther`) und meldet Änderungen über
  `onChanged`.
- **`DesignAvailabilityMatrix`** (`composite`) – Doodle-artige Matrix
  (Optionen × Ja/Vielleicht/Nein) aus `DesignCard` + `DesignChip`; im
  `readOnly`-Modus zeigt sie aggregierte Stimmen, sonst die eigene Auswahl
  über `onChanged(optionId, value)`.
- **`DesignPollResultBar`** (`composite`) – Ergebnisbalken aus `DesignCard` +
  `DesignText` mit Füllbreite aus `percentage`.
- **`DesignMetricBar`** (`composite`) – modellfreier Anteils-/Fortschrittsbalken
  (Label, Wert, Füllgrad 0…1) aus Token-Palette; Grundlage für Winrates und
  Helden-Anteile. Zeigt den Wert zusätzlich als Text und Semantik-Label.
- **`DesignStatTile`** (`composite`) – kompakte Kennzahl-Karte (Label, Wert,
  optionales Icon, `emphasis`) aus `DesignCard` + `DesignText`; der Aufrufer
  steuert das Raster (z. B. zwei Spalten mobil, drei auf Tablets).
- **`DesignBarChart`** (`composite`) – vertikales Balkendiagramm ohne externe
  Chart-Dependency. Parameter: `bars` (Liste aus `DesignBar {value, label,
  semanticLabel, color}`), `height`, `emptyLabel`. Jeder Balken erhält ein
  vollständiges Semantik-Label; Werte werden nicht nur über Höhe/Farbe
  transportiert.
- **`DesignComparisonTable`** (`composite`) – modellfreier Vergleich mehrerer
  Spalten. `rows` bestehen aus `DesignComparisonRow {label, values,
  sortValues?, higherIsBetter}`; der eindeutig bessere Wert wird mit einem
  Pokal-Icon und Primärfarbe markiert, Gleichstände bleiben unmarkiert.
- **`DesignOutcomeStrip`** (`composite`) – kompakte Ergebnis-Reihe (z. B. die
  letzten 20 Spiele) aus `DesignOutcomeItem {label, shortLabel?, tone}`. Die
  Information steht immer als Text („S“/„N“) **und** als Semantik-Label bereit;
  `DesignOutcomeTone` liefert die zusätzliche Farbcodierung.
- **`DesignPlanPhaseProgress`** (`composite`) – modellfreie Fortschrittsanzeige
  der Planungsphasen aus `DesignCard` + `DesignText` + `DesignBadge`. Parameter:
  `phases` (Liste aus `DesignPlanPhase {label, status}` mit
  `DesignPlanPhaseStatus` = `pending`/`inProgress`/`completed`/`skipped`).
  Jede Phase zeigt Icon **und** Status-Text (Status nie allein über Farbe).
  Feature-Adapter: `PlanTopic`/`topicStatus` → `DesignPlanPhase` in
  `lib/features/travel/widgets/planning_widgets.dart`.

Der fortschreitende Umstieg Screen für Screen ist in
[`doc/migration_plan.md`](doc/migration_plan.md) als abhakbare Liste
(Screens sortiert nach mobiler Menüposition, mit allen Widgets) hinterlegt.

### Feature-Adapter: Fotos

Die Seite **Fotos** (`lib/features/photos/`, Route `/fotos`) zeigt den
Unsplash-Foto-Feed im Masonry-Grid. Sie nutzt ausschließlich den Katalog
(`DesignSurface`, `DesignText`, `DesignButton`, `PressScale`, `DesignTheme`)
und hält nur zwei feature-spezifische Adapter:

- **`PhotoTile`** (`widgets/photo_tile.dart`) — Masonry-Kachel mit
  `cached_network_image` (bereits Projekt-Dependency) und dezenter
  Fotograf-Attribution unten.
- **`PhotoViewer`** (`widgets/photo_viewer.dart`) — schwarz hinterlegter
  Vollbild-Viewer (analog zum Story-Viewer) mit Wisch-Navigation,
  Pinch-Zoom und vollständiger Attribution (Autor + Unsplash-Link).

Das Masonry-Layout kommt ohne zusätzliche Dependency aus: die reine
Hilfsfunktion `distributeIntoColumns` (`utils/masonry.dart`) verteilt die
Kacheln greedy auf 2/3/4 Spalten (mobil/Tablet/Desktop).

### Feature-Adapter: Rezepte

Der Rezepte-Bereich (`lib/features/recipes/`, Routen `/rezepte`,
`/rezepte/alle`, `/rezepte/kategorie/:key`, `/rezepte/:id`,
`/rezepte/neu`, `/rezepte/:id/bearbeiten`) nutzt ausschließlich den Katalog
(`DesignSurface`, `DesignCard`, `DesignChip`, `DesignButton`, `DesignFab`,
`DesignTabBar`, `DesignTextField`, `DesignPickerField`,
`DesignSubpageHeader`, `showDesignSheet`). Feature-spezifisch bleiben:

- **`RecipeCard`** (`widgets/recipe_card.dart`) – einziger
  Rezept-Listeneintrag für Startseite, Katalog und Entwürfe. Baut auf
  `DesignCard` + `DesignAdaptiveImage` (HTTP/`data:`/Base64) + `DesignText`;
  `onTap` überschreibt die Standard-Navigation (Entwürfe → Bearbeiten).
- **`RecipeImageViewer`** (`widgets/recipe_detail_widgets.dart`) – schwarzer
  Vollbild-Viewer mit Pinch-Zoom (analog `PhotoViewer`).

Bewertungen laufen über `RecipeReviewsSection` / `RecipeReviewCard`; das
Formular ist ein `DesignTextField` in einem `showDesignSheet`.

### Feature-Adapter: Forum

Der Forum-Bereich (`lib/features/forum/`, Routen `/forum`, `/forum/:id`,
`/forum/:id/beitrag/:postId`, `/forum/:id/erstellen`,
`/forum/:id/bearbeiten/:postId`) nutzt ausschließlich den Katalog. Zusätzlich
gelten die Unread-Regeln aus [Notifications & Deep Links](#notifications--deep-links).

Feature-spezifisch bleiben:

- **`ForumCard`** (`widgets/forum_card.dart`) – Forenzeile mit
  `DesignPulseGlow` (`pulseColor`) für ungelesene Aktivität.
- **`PostCard`** / **`PostDetailCard`** – Beitragsdarstellung mit
  `DesignAvatar`, `DesignText` und Typ-Icon/-Label; die Vote-Aktion trägt
  Semantik-Label und `PressScale`. Löschen ist für eigene Beiträge und für
  Admins möglich; bei Admin-Löschung fremder Beiträge trägt der Sheet-Titel
  die Krone (`👑 Post löschen`).
- **`PostCommentTile`** – Kommentarzeile mit Melde-Flag, Antworten und
  Lösch-Menü (Admin-Krone wie oben).
- **`CommentInput`** – Katalog-Composite für neue Kommentare/Antworten.
- **`postTypeIcon` / `postTypeLabel`** (`widgets/post_type.dart`) – einzige
  Quelle für Typ-Icon und -Label (Text, Musik, Video, Web).
- **`MemberSheet`**, **`OgPreviewCard`**, **`YouTubeThumbnail` /
  `YouTubePlayerEmbed`**, **`SpotifyThumbnail` / `SpotifyPlayerEmbed`** –
  Medien-Adapter; für die Brand-Farben gilt die dokumentierte
  [Ausnahme](#ausnahme-brand-embeds-youtube--spotify).

### Feature-Adapter: Spiele

Der Spiele-Bereich (`lib/features/games/`, Routen `/karriere`,
`/karriere/:game`, `/karriere/:game/vergleich`,
`/karriere/:game/server/:serverId` und `/einstellungen/spiele`) nutzt
ausschließlich den Katalog (`DesignSurface`, `DesignCard`, `DesignChip`,
`DesignTabBar`, `DesignAvatar`, `DesignButton`, `DesignPickerField`,
`DesignSubpageHeader`, `showDesignSheet`) und ergänzt die Statistik-Widgets
`DesignStatTile`, `DesignMetricBar`, `DesignBarChart`,
`DesignComparisonTable` und `DesignOutcomeStrip`.
Feature-spezifisch bleiben nur die Datenmodelle (`GameAccount`,
`DeadlockStats`, `MinecraftStats`, `GameSummary`), der `GamesService`, das
Spiel-Logo (`widgets/game_logo.dart`, Asset aus `GameDefinition.logoAsset` mit
Icon-Fallback), `GameResultBadge` (`widgets/game_result_badge.dart`, mappt
`MatchOutcome` → `DesignBadge`) und die Tab-Inhalte (`game_overview_tab.dart`,
`game_heroes_tab.dart`, `game_matches_tab.dart`, `minecraft_overview_tab.dart`,
`minecraft_sources_tab.dart`).
Die Spieler-Auswahl (`player_picker_sheet.dart`) komponiert
`showDesignSheet` + `DesignTextField` + `DesignListTile` + `DesignAvatar`.

Der Karriere-Screen (`GamesScreen`) bündelt den Erklärungstext in einer
Hero-Karte mit dem Button **Spiele-Accounts verwalten**; die Spielkarten stehen
auf breiten Screens nebeneinander und zeigen statt UUID/Refresh-Details nur
Status, Kennzahlen und Datenstand.

Deadlock nutzt `DesignTabBar` mit **Übersicht | Helden | Matches** – die
Sortier-Chips im Helden-Tab bleiben `DesignChip`s, damit Tabs und Filter
visuell unterscheidbar sind. Minecraft nutzt stattdessen einen Hub
(`MinecraftHubTab`) mit vier anklickbaren `DesignCard`-Karten für
**Sessions | Erfolge | Statistiken | Server**. Mobil stehen sie untereinander,
ab 560 px Inhaltsbreite bilden sie ein 2×2-Raster mit `spaceMd`-Abstand und
gleich hohen Karten je Zeile. Die Karten öffnen Unterseiten mit
`DesignSubpageHeader` (Titel `Minecraft · <Bereich>`), die Zurück-Navigation
führt in die Übersicht zurück. Die Minecraft-Übersicht behält die
ausführliche Spieler-Karte (Badge, UUID, Weltenzahl, Datenstand, zuletzt online,
nächste Aktualisierung); alle Unterseiten nutzen dagegen einen kompakten
Spieler-Kopf mit Avatar, Name und einem knappen Aktualitäts-Hinweis sowie
Icon-Aktionen für **Spieler wechseln** und **Vergleichen**. Die
Erfolge-Unterseite (`MinecraftAchievementsView`) zeigt Filter-Chips, Fortschritt
und die Advancement-Liste, wobei Titel und Beschreibungen standardmäßig deutsch
sind und unter *Einstellungen → Spiele* (zusammen mit dem Minecraft-Account)
auf Englisch umgestellt werden können. Dort liegen auch die
Minecraft-Geheimnisse (Spoiler-Modus). Verborgene Erfolge werden im
Spoiler-Modus (Standard) in der Enchantment-Schrift dargestellt und lassen sich
per Tap aufdecken. Die Sessions-Unterseite (`MinecraftSessionsView`) zeigt die
neuesten abgeschlossenen Sessions inklusive „Zuletzt online“. Name und Avatar in
der Spieler-Infobox kommen aus dem verknüpften Spiele-Account
(`/user/{userId}/games`), nicht aus dem Beyond-Profil. Die Top-Helden der
Deadlock-Übersicht sind nach gespielter Zeit sortiert und öffnen beim Tipp den
Helden-Tab.

Helden- und Rang-Bilder kommen als URLs aus der API (Deadlock-Assets); fehlen
sie, greift der Client auf `Held #id` bzw. die lokale Rang-Tabelle zurück.
Minecraft-Statistiken werden je Server/Welt ausgeliefert; die Übersicht
aggregiert sie, der Server-Tab zeigt die Quellen einzeln und der
Statistiken-Tab listet alle Zähler durchsuchbar und lazy (`SliverList`) –
umschaltbar über `DesignChip`s zwischen **Gruppiert | Name | Wert ↓ | Wert ↑**
(bei globaler Sortierung steht die Kategorie als Unterzeile).
Ein eigenständiger, beschrifteter `DesignPickerField`-Filter (`Server-Filter`)
am Anfang des Inhalts filtert ausschließlich Übersicht und Statistiken auf einen
Server (Standard: Global). Sessions und Erfolge werden immer global geladen;
auf der Server-Unterseite gibt es keinen wirkungslosen Filter. Der Abstand
zwischen Spieler-Kopf und erstem Inhaltsblock beträgt zentral `spaceLg`, damit
auch die Serverliste auf der Server-Unterseite sauber anschließt. Jede
Server-Karte öffnet
`/karriere/minecraft/server/{serverId}` mit den über alle getrackten Spieler
summierten Zählern und der Rangliste (auch unverknüpfte Spieler, Daten aus
`GET /minecraft/sources`). Die Ranglisten (Spielzeit und Erfolge) zeigen
zusätzlich „Zuletzt online“ aus dem `endedAt` der letzten abgeschlossenen
Session im jeweiligen Server-Scope; dieselbe Angabe steht in der
Spieler-Kopfkarte und der Sessions-Unterseite. Liefert die API eine öffentliche
Serveradresse (`MINECRAFT_SERVER_ADDRESSES`), zeigt der Client dort und im
Server-Tab den Live-Status (online/Spielerzahl) und markiert online Spieler in
der Rangliste mit `DesignPulseDot`; die Status-Requests gehen direkt an
`mcstatus.io`, nie über die Sinclear-API. Der Spieler-Vergleich gilt für beide Spiele:
Deadlock über Rang/Helden, Minecraft über aggregierte Kennzahlen plus eine
Tabelle der gemeinsamen Server/Welten sowie die vollständige, durchsuch- und
sortierbare Liste aller Zähler beider Spieler (lazy `SliverList`). Dafür
werden Ticks (20 Ticks = 1 s) und
Zentimeter über die Helfer in `utils/game_format.dart` in Dauer bzw.
Meter/Kilometer umgerechnet.
Spielzeiten und Match-Daten werden in der effektiven Nutzer-Zeitzone
(`TimeZoneService.effective`) angezeigt.

Die Account-Eingabe unterscheidet sich pro Spiel (`utils/game_account.dart`):
Deadlock akzeptiert SteamID3/SteamID64, Minecraft eine UUID (mit/ohne
Bindestriche) oder einen Mojang-Username. Die jeweilige Bezeichnung
(„Steam-ID“/„UUID“) kommt aus `gameAccountIdLabel`. Logos liegen unter
`assets/games/deadlock.png` und `assets/games/minecraft.png`.

Die Einstellungen sind in folgende Gruppen gegliedert: **Profil & Konto**
(Profil bearbeiten, Social Media, Kontaktmöglichkeiten, E-Mail ändern),
**Erscheinungsbild** (Design, Modus, Grain), **Präferenzen**
(Benachrichtigungen, Karten-App, Bildqualität, Zeitzone, Standort teilen),
**Verknüpfte Konten** (Spiele, Discord), **Integrationen & Tokens**
(Kalender/DAV, MCP, LaMetric), **Support** (Feedback, Mod-Anfragen, Admin) und
**App** (Version, Update, API-Instanz). Einzelne Menüpunkte bilden keine eigene
Kategorie; das Erscheinungsbild bleibt als Karte mit mehreren Steuerelementen
eine eigene Gruppe.

