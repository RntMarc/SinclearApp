# Design System – Beyond App

Diese Datei beschreibt **ausschließlich** das eigenständige, nicht auf
Material/Cupertino basierende Design-System der App. Alle Screens nutzen den
Widget-Katalog unter `lib/design/`. Es gibt keine Material-`AppBar`, kein
`AppBarTheme`, kein `cupertino_icons` und keine sichtbaren Material-Widgets in
Screens oder Features.

### Architektur-Grenze zu `material_ui`
`material_ui` darf ausschließlich als **Low-Level-Infrastruktur** genutzt werden
(`MaterialApp.router`, `Icons.*`, `Scaffold`/Cold-Start-Host, der ungestylte
`TextField`-Textselektionskern innerhalb von `DesignTextField` /
`DesignChatComposer`, `RefreshIndicator` hinter `DesignRefreshIndicator` sowie
`showDatePicker`/`showTimePicker` hinter `DesignDateTimeField` /
`DesignQuestionField`).

**Verboten in Screens und Features:** `AppBar`, `ElevatedButton`, `TextButton`,
`OutlinedButton`, `IconButton`, `Switch`, `SwitchListTile`, `Checkbox`,
`Slider`, `TabBar`, `Chip`, `ListTile`, `Divider`, `VerticalDivider`,
`AlertDialog`, `showDialog`, `showModalBottomSheet`, `SnackBar`,
`CircularProgressIndicator`, `LinearProgressIndicator`, `InkWell`,
`OutlineInputBorder` sowie `Theme.of(context)`. `DesignScope.of(context)`
ermittelt Light/Dark ausschließlich über `themeMode` und
`MediaQuery.platformBrightnessOf(context)`.

## Typografie

### Schriftfamilie
Alle Texte nutzen die lokal gebündelte Variable-Font **Chivo**
(`assets/fonts/Chivo-VariableFont_wght.ttf` und
`assets/fonts/Chivo-Italic-VariableFont_wght.ttf`, deklariert in
`pubspec.yaml`). `DesignTokens._style` setzt zusätzlich `FontVariation('wght',
...)`, damit alle Gewichte (`w400`, `w600`, `w700`, `w900`) offline-sicher und
auf allen Plattformen exakt gerendert werden.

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
  Flächen die Vordergrundfarbe übergeben, z. B. `tokens.onPrimary` in
  eigenen Chat-Blasen.
- Nicht erkannt werden `www.` ohne Schema, nackte Domains und `mailto:`.
  Satzzeichen am URL-Ende bleiben Klartext, balancierte Klammern gehören zur
  URL (`…/Alpha_(Begriff)`).

## Farben

### Strategie
- **Keine** hardcoded Farben in Widgets. Alle Werte kommen aus `DesignTokens`;
  pro Design (`Materia Pop`, `Aurora Glass`, `Liquid Pulse`, `Solstice`,
  `Eigene Farbe`) gibt es Light- und Dark-Instanzen.
- **Kontrast (WCAG AA ≥ 4,5:1):** Alle Text-/Flächen-Paare in allen Themes
  müssen mindestens 4,5:1 Kontrast erreichen (automatisch geprüft durch
  `test/design_tokens_contrast_test.dart`). Nie `Colors.white`/`Colors.black`
  für Text nutzen – immer `tokens.textHigh`, `tokens.textLow`,
  `tokens.onPrimary`, `tokens.onSecondary` oder
  `DesignTokens.contrastForeground(color)`.
- **Dunkle Medien-Viewer-Palette:** Vollbild-Medien-Viewer (`DesignMediaViewer`,
  `PhotoViewer`, `ChatImageViewer`, `RecipeImageViewer`, `TicketPreviewPage`,
  `StoryViewerScreen`, `StoryComposerScreen`) nutzen die dedizierten
  Media-Overlay-Tokens aus `DesignTokens`
  (`mediaBackdrop`, `mediaScrim`, `mediaForeground`, `mediaForegroundMuted`,
  `mediaForegroundSubtle`) statt hardcoded `Colors.black`/`Colors.white*`.

## Fokus, Hover, Tastatur & Accessibility (A11Y)
- **Zentrale Interaktionsbasis (`PressScale`):** Alle interaktiven Katalog-
  Komponenten nutzen `PressScale`. Es liefert einheitlich:
  - Press-Scale-Feedback (`tokens.durationFast`, aus bei `disableAnimations`
    und im Disabled-Zustand `onTap == null`)
  - Pointer-Cursor (`SystemMouseCursors.click`) und subtilen Hover-Tint
    (`tokens.hoverOverlay`) für Web/Desktop
  - Tastaturfokus-Ring (`tokens.focusRing`, 2 px) und Aktivierung per
    `Enter`/`Space` (`FocusableActionDetector`)
  - `Semantics` (`button`, `enabled`, `selected`, `label`)
- **Touch-Ziele:** Interaktive Controls erreichen mindestens `44×44` logische
  Pixel (Formularfelder und auswählbare Listenzeilen `≥ 48 px`).
- **Textskalierung & Narrow Viewports:** Alle Katalog-Komponenten müssen bei
  `320 px` Breite und `TextScaler.linear(2.0)` ohne `RenderFlex overflowed`
  rendern (abgesichert in `test/design_catalog_widgets_test.dart`).
- **Reduzierte Bewegung:** Jede Animation prüft
  `MediaQuery.disableAnimationsOf(context)` und schaltet auf `Duration.zero`
  bzw. statische Darstellung um.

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

### Schatten- & Glow-Schutz (Kein Clipping)
`tokens.surfaceShadow` (`blurRadius: 18`, `offset: (0, 8)` → ~26 px unten /
~18 px seitlich), `tokens.glowShadow` (`blurRadius: 18–32`, `offset: (0, 6)` →
bis ~38 px unten / ~32 px seitlich) und `DesignPulseGlow` malen über die
Layout-Bounds des Widgets hinaus. Jedes Scroll- oder Clip-Widget dazwischen
schneidet diese Effekte hart ab, wenn die folgenden Regeln nicht eingehalten
werden:

1. **Horizontale Scroll-Container (`scrollDirection: Axis.horizontal`):**
   Sobald Kinder Schatten oder Glow tragen (`DesignCard`, `PlaceCard`,
   `DesignTabBar(scrollable: true)`, `DesignCardChipGroup`, `DesignChip`,
   `DesignButton`, `DesignAvatar`, Stories-Leiste), MUSS
   `clipBehavior: Clip.none` gesetzt werden. Horizontales Außen-Padding
   (`tokens.spaceLg`) gehört **in** das `padding` des Scroll-Views (Full-Bleed),
   nie als äußerer `Padding`-Wrapper – sonst werden Karten und Schatten 16 px
   vor dem Bildschirmrand abgeschnitten.
2. **Padding *auf* statt *um* Scroll-Views:** Ein `Padding` *außerhalb* eines
   `SingleChildScrollView`, `ListView` oder `GridView` zieht dessen
   `Clip.hardEdge`-Kante direkt an die Kinder (0 px Spielraum) und kappt
   Button-/Input-Glows sowie Karten-Schatten. Das Padding (inkl.
   `bottom: ≥ tokens.spaceXl`, `top: ≥ tokens.spaceSm`) wird immer direkt über
   den `padding`-Parameter des Scroll-Views gesetzt (siehe `showDesignSheet`
   und `showDesignDialog`).
3. **Verschachtelte Listen (`shrinkWrap: true`, `NeverScrollableScrollPhysics`):**
   Müssen `clipBehavior: Clip.none` setzen, damit der äußere Scroll-Container
   clippt und nicht die innere Liste die erste/letzte Karte abschneidet.
4. **Keine engen Boxen oder `ClipRRect` um Schatten-Elemente:** Dekorative
   Clipping-Ebenen (z. B. Wellenmuster, Bilder) gehören *in* das Widget, nie
   *um* einen Container mit `boxShadow`. Scrollbare Tab-Leisten nutzen immer
   `DesignTabBar(scrollable: true)` (legt den Pill-Container *in* einen
   `SingleChildScrollView(clipBehavior: Clip.none)`).

Die Regel gilt ausdrücklich für alle Screens, auch für die Karriere- und
Minecraft-Ansichten (Spiele-Auswahl, Spieler-Karten, Sessions-Karten,
Ranglisten).

### Breakpoint
- Desktop: `shortestSide >= 600` → Seitenleiste + Content.
- Mobile: Bottom Navigation Bar.

### Desktop-Sidebar
- Breite: 288px.
- Enthält Logo + "Beyond" Branding, dann Navigation.
- `DesignDivider(axis: Axis.vertical)` zwischen Sidebar und Content.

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

## Die fünf Designs
| | Materia Pop | Aurora Glass | Liquid Pulse | Solstice | Eigene Farbe (`Custom`) |
|---|---|---|---|---|---|
| Charakter | Verspielt, Squircle, federnd | Luftig, Frosted Glass, Mesh | Dunkel, Spotify-artig, Neon-Glow | Warm, Gold, glänzend | Nutzer-Akzent auf neutraler Fläche |
| Radius LG | 26 px | 24 px | 26 px | 26 px | 26 px |
| Radius Pill | 999 px | 999 px | 999 px | 999 px | 999 px |
| Glass-Modus | aus | **an** | aus | aus | aus |
| Grain | 4 % | 5 % | 6 % | 4 % | 4 % |
| Glass-Blur | 6 px | **18 px** | 10 px | 8 px | 8 px |
| Glow-Blur | 26 px | 18 px | **32 px** | 28 px | 26 px |
| Primärfarbe (Light) | `#7C3AED` | `#2563EB` | `#15803D` | `#B85000` | frei wählbar (Default `#0064EA`) |
| Primärfarbe (Dark) | `#A78BFA` | `#60A5FA` | `#1ED760` | `#FFCA28` | frei wählbar (Default `#0064EA`) |
| `onPrimary` (Light/Dark) | `#FFF` / `#1A0F2E` | `#FFF` / `#081833` | `#FFF` / `#04130A` | `#FFF` / `#1A1408` | auto ≥ 4,5:1 (`contrastForeground`) |
| Font | Chivo | Chivo | Chivo | Chivo | Chivo |

Jeder Design-Wechsel ist **rein in-memory** innerhalb einer Session
(`ValueNotifier<DesignVariant>` in `SinclearApp`, verwaltet durch `DesignScope`).

**Persistenz:** Variante, Theme-Modus (`system`/`light`/`dark`), Grain-Stärke
(`0..1`) und Custom-Akzentfarbe werden lokal auf dem Endgerät gespeichert
(`DesignController`, `ThemeModeController`, `GrainController`,
`CustomAccentController` via `DesignPreferences` / `shared_preferences`, Android
und Web). Die Auswahl überlebt Logout/Login und App-Neustart. Default ist
`Materia Pop` mit `DesignTokens.defaultCustomAccent` (`#0064EA`).

**Auswahl in den Einstellungen:** Unter *Einstellungen → Erscheinungsbild*
wählt der Nutzer Variante (`DesignSegmentedSwitch`), Modus (`DesignTabBar`),
Grain (`DesignSlider`) und ggf. Akzentfarbe (`DesignColorPicker`).

## Widget-Katalog (Struktur)
```
lib/design/
  design_variant.dart            # enum + Label/ShortLabel/Tagline der 5 Designs
  theme/
    design_theme.dart            # DesignScope / DesignTheme (InheritedWidget + mediaLoader)
    app_design.dart              # Resolver variant + brightness (+ customAccent) -> Tokens
    design_preferences.dart      # Persistenz + Controller (Variant, Grain, ThemeMode, Accent)
  tokens/
    design_tokens.dart           # abstrakte Basisklasse (Farben, Radien, Spacing, Motion, Media, Contrast)
    materia_pop_tokens.dart      # Light + Dark
    aurora_glass_tokens.dart     # Light + Dark
    liquid_pulse_tokens.dart     # Light + Dark
    solstice_tokens.dart         # Light + Dark
    custom_tokens.dart           # Dynamische Ableitung aus Nutzer-Akzentfarbe (Light + Dark)
  effects/
    grain_painter.dart           # GrainOverlay + Noise-Cache
    pulse_glow.dart              # DesignPulseGlow (Unread-Rand-Glow)
  widgets/
    foundation/                  # Layer 0: DesignSurface, DesignText, DesignGlass
    primitives/                  # Layer 1: PressScale, DesignButton, DesignIconButton,
                                 #          DesignFab, DesignCard, DesignChip, DesignBadge,
                                 #          DesignDivider, DesignFieldFrame, DesignTextField,
                                 #          DesignSwitch, DesignCheckbox, DesignSlider,
                                 #          DesignSpinner, DesignProgressBar, DesignAvatar,
                                 #          DesignAdaptiveImage, DesignPulseDot
    composite/                   # Layer 2: DesignAppBar, DesignSubpageHeader,
                                 #          showDesignSheet, showDesignDialog, showDesignToast,
                                 #          DesignRefreshIndicator, DesignMediaViewer,
                                 #          DesignTabBar, DesignSegmentedSwitch, DesignListTile,
                                 #          DesignUserCard, DesignPickerField,
                                 #          DesignDateTimeField, DesignColorPicker,
                                 #          DesignCardChipGroup, CommentInput, DesignGridCard,
                                 #          Map-/Chat-/Poll-/Statistik-Composites
```

## Token-Spezifikation (Single Source of Truth)
Alle Werte sind in `DesignTokens` als benannte Getter definiert und werden
pro Design/Modus neu belegt:
- **Farben:** `background`, `backgroundGradient`, `surface`, `surfaceVariant`,
  `primary`, `onPrimary`, `secondary`, `onSecondary`, `accentA`, `accentB`,
  `textHigh`, `textLow`, `border`, `divider`, `glow`, `success`, `warning`,
  `danger`
- **Interaktions- & State-Farben:** `focusRing` (Default `primary`),
  `hoverOverlay`, `disabledBackground` (`surfaceVariant`), `disabledForeground`
  (`textLow`)
- **Media-Viewer-Farben:** `mediaBackdrop`, `mediaScrim`, `mediaForeground`,
  `mediaForegroundMuted`, `mediaForegroundSubtle`
- **Radien:** `radiusSm` (14–16) · `radiusMd` (20) · `radiusLg` (24–26) ·
  `radiusXl` (28–30) · `radiusPill` (999)
- **Spacing:** `spaceXs` 4 · `spaceSm` 8 · `spaceMd` 12 · `spaceLg` 16 ·
  `spaceXl` 24 · `spaceXxl` 32
- **Motion / Durations:** `durationFast` (120 ms, Press/Hover/Switch) ·
  `durationNormal` (200 ms, Übergänge/Dialog/Scroll) · `durationSlow` (320 ms) ·
  `durationPulse` (1600 ms, PulseDot/PulseGlow)
- **Typografie:** `display` 30/w900 · `title` 22/w700 · `subtitle` 18/w700 ·
  `body` 15/w400 · `label` 13/w600 (`Chivo`, Variable Font)
- **Effekte & Schatten:** `grainOpacity`, `glassBlur`, `glassOpacity`,
  `glowBlur`, `useGlass`, `surfaceShadow`, `glowShadow`

**No-Go-Beispiele:**
- ❌ `const SizedBox(height: 12)` → ✅ `SizedBox(height: tokens.spaceMd)`
- ❌ `const Text('Hallo', style: TextStyle(color: Colors.white))` → ✅ `DesignText('Hallo', color: tokens.onPrimary)`
- ❌ `Theme.of(context).brightness` → ✅ `DesignTheme.of(context).isDark`
- ❌ `Duration(milliseconds: 150)` in Widgets → ✅ `tokens.durationFast` / `tokens.durationNormal`

## Zugriff in Widgets
```dart
final tokens = DesignTheme.of(context);            // aktive DesignTokens (ohne Theme.of)
final maybeTokens = DesignTheme.maybeOf(context);  // null-sicher für isolierte Widgets
final variant = DesignScope.variantOf(context);    // aktives Design
DesignScope.notifierOf(context).value = DesignVariant.auroraGlass;
```

## Governance & Änderungsprozess (Rule Zero)
> **Rule Zero:** Jede Änderung erfüllt entweder die Regeln dieser Datei und von
> `AGENTS.md` oder zieht eine bewusste, dokumentierte Spec-Anpassung nach sich
> – niemals stillschweigende Sonderlocken im Widget-Code.

1. **Ein einziger Katalog** – alle UI-Bausteine leben unter `lib/design/widgets/`
   und werden von Screens nur zusammengesetzt.
2. **Hierarchie & Entkopplung** – `foundation` → `primitives` → `composite`.
   `lib/design/` importiert **keine** Feature-Modelle und kein `AppScope`
   (Host-Dienste wie `mediaLoader` werden optional über `DesignScope` injiziert).
3. **Keine Duplikate** – pro Bedarf genau ein Katalog-Widget (mit klaren
   Varianten/Modi wie `DesignDivider(axis:)`, `DesignUserCard(compact:)`,
   `DesignTabBar(scrollable:)`). Ungenutzte Widgets werden gelöscht.
4. **Pflicht-Checkliste bei neuen/geänderten Tokens oder Widgets:**
   - Token/Widget sauber in `lib/design/` implementieren (inkl. `dartdoc`,
     Disabled-/Loading-States, `Semantics`, `PressScale`-Fokus/Hover, Reduced
     Motion sowie unbeschnittene Schatten/Glows nach
     [Schatten- & Glow-Schutz](#schatten---glow-schutz-kein-clipping)).
   - Tests in `test/design_tokens_contrast_test.dart` bzw.
     `test/design_catalog_widgets_test.dart` ergänzen (inkl. Kontrast ≥ 4,5:1
     und 320-px-/2.0×-TextScaler-Check).
   - Eintrag im Katalog-Abschnitt dieser `DESIGN.md` im selben Schritt
     aktualisieren.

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
**Jedes Eingabe- und Auswahlfeld** nutzt `DesignFieldFrame` indirekt über
`DesignTextField`, `DesignPickerField` oder `DesignDateTimeField`. Es gibt
keine ad-hoc `TextField`-/ `OutlineInputBorder`-/`InputDecoration`- oder
`DropdownButtonFormField`-Kombinationen auf Screen-Ebene.
- Texteingabe → `DesignTextField` (`label`, `hint`, `errorText`, `enabled`,
  `readOnly`, `prefixIcon`, `suffix`, `onSubmitted`).
- Optionsauswahl → `DesignPickerField` (öffnet `showDesignSheet`).
- Datum / Uhrzeit → `DesignDateTimeField`.
- Zwei zusammengehörige Felder nebeneinander → zwei `Expanded(...)` in einer
  `Row` mit `tokens.spaceSm`/`spaceMd`.

Diese Regel stellt sicher, dass **jeder Input denselben Fokus-Glow, dieselbe
Border, dieselbe Mindesthöhe (48 px), denselben Fehler-/Disabled-Zustand und
dieselbe Schrift** aus den aktiven Design-Tokens bekommt.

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
`spotify_thumbnail.dart`). Brand-Farben dürfen
nie als allgemeine UI-Farbe (Buttons, Chips, Status) verwendet werden. Texte
außerhalb der Brand-Badges bleiben `DesignText`; Tap-Ziele bleiben ≥ 48 px.

### Vollständiger Komponenten-Katalog

#### Layer 0 – Foundation (`lib/design/widgets/foundation/`)
- **`DesignSurface`** – Seitenhintergrund mit `tokens.backgroundGradient` und
  punktuellem `GrainOverlay` (`withGrain`, `padding`). Wickelt die gesamte Seite
  (AppBar + Body) nahtlos ein.
- **`DesignText`** – Einziger Text-Renderer des Systems (`DesignTextStyle`:
  `display`/`title`/`subtitle`/`body`/`label`, `color`, `maxLines`, `overflow`,
  `linkify`, `linkColor`, `fontFamily`). Nie rohes `Text()` in Features nutzen.
- **`DesignGlass`** – Frosted-Glass-Panel (`BackdropFilter` + `ClipRRect`,
  `radius` oder `borderRadius`, `tint`, `borderColor`). Wird von `DesignCard`
  und `showDesignSheet` automatisch genutzt, wenn `tokens.useGlass == true`.

#### Layer 1 – Primitives (`lib/design/widgets/primitives/`)
- **`PressScale`** – Zentrale Interaktions-Basis (`onTap`, `borderRadius`,
  `semanticLabel`, `semanticButton`, `semanticSelected`, `showHoverOverlay`).
  Liefert Press-Scale, Hover-Tint, Pointer-Cursor, Tastaturfokus (`Enter`/`Space`),
  Reduced-Motion-Schutz und `Semantics`. Bei `onTap == null` vollständig
  inaktiv.
- **`DesignButton`** – Katalog-Button (`filled`, `outlined`, `ghost`,
  `patterned`, `text`; `icon`, `loading`, `fullWidth`, `semanticLabel`).
  Mindesthöhe `44 px`, `loading: true` zeigt `DesignSpinner` und sperrt Taps,
  Disabled-Zustand nutzt `disabledBackground`/`disabledForeground` mit ≥ 4,5:1
  Kontrast. Beispiel:
  ```dart
  DesignButton(
    label: 'Speichern',
    icon: Icons.check_rounded,
    loading: saving,
    fullWidth: true,
    onPressed: saving ? null : onSave,
  )
  ```
- **`DesignIconButton`** – Quadratischer Icon-Button (`44×44 px`, `icon`,
  `onPressed`, `tinted`, `semanticLabel`, `tooltip`). Pflicht: immer
  `semanticLabel` oder `tooltip` angeben, damit Icon-Buttons screenreader-lesbar
  bleiben.
- **`DesignFab`** – Floating Action Button (`DesignFabSize.regular` 56 px,
  `DesignFabSize.small` 40 px visuell in `44×44` Hit-Target; `onPressed`
  nullable, `loading`, `tooltip`, `semanticLabel`).
- **`DesignCard`** / **`DesignCard.list`** – Erhöhte Oberflächen-Karte,
  glas-first (`tokens.useGlass`), mit `surfaceShadow`, optionalem `pulseColor`
  (`DesignPulseGlow`) und `onTap` (`PressScale`). Standard-`margin`:
  `EdgeInsets.symmetric(horizontal: tokens.spaceLg)` (`EdgeInsets.zero`, wenn
  der Parent das Padding steuert). `DesignCard.list` trennt Kinder automatisch
  mit `spaceMd`.
- **`DesignChip`** – Interaktive oder statische Pill (`label`, Emoji-`icon`,
  optionaler runder Farbpunkt `dotColor`, `selected`, `onTap`, `semanticLabel`).
  Interaktive Chips garantieren ≥ 40 px Höhe. Nicht für Hauptnavigation oder
  exklusive Seiten-Tabs einsetzen (dafür `DesignTabBar`).
- **`DesignBadge`** – Kompakte Status-Pill (`label`, optionale `color`).
  Berechnet Textfarbe automatisch über `DesignTokens.contrastForeground`
  (≥ 4,5:1). Nicht interaktiv.
- **`DesignDivider`** – Haarlinie ohne Material-`Divider` (`axis`:
  `Axis.horizontal` oder `Axis.vertical`, `indent`, `thickness`). Ersetzt
  sowohl `Divider` als auch `VerticalDivider`.
- **`DesignFieldFrame`** – Gemeinsamer Feld-Rahmen (48 px Mindesthöhe, `label`,
  `errorText`, `focused`, `enabled`, `prefixIcon`, `suffix`) als Basis für
  `DesignTextField`, `DesignPickerField` und `DesignDateTimeField`.
- **`DesignTextField`** – Katalog-Textfeld auf Basis von `DesignFieldFrame`
  (`label`, `hint`, `errorText`, `controller`, `focusNode`, `enabled`,
  `readOnly`, `obscure`, `maxLines`, `minLines`, `maxLength`, `prefixIcon`,
  `suffix`, `onChanged`, `onSubmitted`, `semanticLabel`).
- **`DesignSwitch`** – Pill-Toggle-Schalter (`value`, `onChanged` nullable für
  Disabled, optional `activeColor`, `semanticLabel`), `50×44 px` Touch-Target,
  `Semantics(toggled:)`, Reduced-Motion-sicher. Ersetzt Material `Switch`.
- **`DesignCheckbox`** – Abgerundete Checkbox (`value`, `onChanged` nullable,
  `semanticLabel`), `44×44 px` Touch-Target, `Semantics(checked:)`. Ersetzt
  Material `Checkbox`.
- **`DesignSlider`** – Token-Slider (`label`, `value`, `min`, `max`, `divisions`,
  `valueText`, `gradient`, `onChanged` nullable) mit `44 px` Hit-Höhe,
  Pfeiltasten-Steuerung und vollständigen `Semantics` (`slider`, `value`,
  `increasedValue`, `decreasedValue`). Ersetzt Material `Slider`.
- **`DesignSpinner`** – Eigener Lade-Indikator per `CustomPaint` (`size`,
  `strokeWidth`, `color`, `semanticLabel`), pausiert bei `disableAnimations`.
  Ersetzt Material `CircularProgressIndicator`.
- **`DesignProgressBar`** – Linearer Fortschrittsbalken (determiniert über
  `value: 0..1` oder indeterminiert über `value: null`; `height`, `color`,
  `semanticLabel`). Ersetzt Material `LinearProgressIndicator`.
- **`DesignAvatar`** – Kreis-Avatar mit Bild oder Initialen (`imageUrl`, `name`,
  `size`, `onLoadFullQuality`, `semanticLabel`). Lädt Vorschau-HD-Bilder über
  `DesignScope.mediaLoaderOf(context)` (kein `AppScope`-Import in `lib/design/`).
- **`DesignAdaptiveImage`** – Inhaltsbild mit Low-Data-Vorschau und
  `44×44`-„HD laden“-Overlay-Button (`source`, `width`, `height`, `fit`,
  `borderRadius`, `placeholder`, `enableHd`, `onLoadFullQuality`).
- **`DesignPulseDot`** – Pulsierender Status-/Ungelesen-Punkt (`size`, `color`,
  `semanticLabel`, nutzt `tokens.durationPulse`, respektiert `disableAnimations`).

#### Layer 2 – Composite (`lib/design/widgets/composite/`)
- **`DesignAppBar`** – Globale Shell-AppBar (`PreferredSizeWidget`, status-bar-
  sicher, ellipsized Titel). Nur in der Shell oder shell-losen Top-Level-Screens.
- **`DesignSubpageHeader`** – In-Page-Header unterhalb der globalen AppBar
  ohne `SafeArea` (`leading`, `title`, `actions`).
- **`showDesignSheet`** – Einziger Bottom-Sheet-Host (Glass/Solid je Design,
  Drag-Handle, `SafeArea(top: false)`, einheitliches Außen-Padding).
- **`showDesignDialog`** – Design-konformer modaler Dialog auf Basis von
  `DesignCard` + `DesignButton` (`title`, `message`, `content`, `actions`,
  `confirmLabel`, `cancelLabel`, `barrierDismissible`). Ersetzt Material
  `AlertDialog`/`showDialog`.
- **`showDesignToast`** / **`dismissDesignToast`** – Schwebender Overlay-Toast
  (`message`, `tone`: `info`/`success`/`warning`/`danger`, `duration`, optional
  `actionLabel`/`onAction`, `Semantics(liveRegion: true)`). Ersetzt
  `ScaffoldMessenger`/`SnackBar` in Screens und Features.
- **`DesignRefreshIndicator`** – Token-gestylter Pull-to-Refresh-Wrapper
  (`tokens.primary` / `tokens.surface`). Ersetzt direktes `RefreshIndicator`.
- **`DesignMediaViewer`** – Einheitlicher dunkler Vollbild-Medien-Viewer auf
  Basis der Media-Overlay-Tokens (`itemCount`, `itemBuilder`, `initialIndex`,
  `title`, `showCounter`, `actions`, `footerBuilder`). Grundlage für
  `PhotoViewer`, `ChatImageViewer`, `RecipeImageViewer` und `TicketPreviewPage`.
- **`DesignTabBar`** – Einheitliche segmentierte Pill-Leiste für Tabs **und**
  exklusive Segment-Umschalter (`items` mit optionalem `icon`, `badgeLabel`
  und `iconOnly`, `index`, `onChanged`, `padding`, `scrollable: true`,
  `size: DesignTabBarSize.regular | compact`, `expand: true | false`). Die
  kompakte Variante (`DesignTabBarSize.compact`) dient als einzeilige,
  horizontal scrollende Leiste für Sortier-, Filter-, Metrik- und
  Zeitraum-Auswahlen sowie (mit `iconOnly: true` und `expand: false`) als
  platzsparende Icon-Button-Gruppe für Diagramm-Stile. Echte Mehrfach-Toggles
  bleiben `DesignChip`s. Ersetzt Material `TabBar` und lokale Segment-Umschalter.
- **`DesignSegmentedSwitch`** – An `DesignScope` gebundener Design-Varianten-
  Umschalter (delegiert vollständig an `DesignTabBar`).
- **`DesignListTile`** – Komponierte Listenzeile (`leading`, `title`, `subtitle`,
  `trailing`, `onTap`, `padding`, `enabled`, `selected`, `semanticLabel`).
- **`DesignUserCard`** – Personenzeile aus `DesignCard` + `DesignAvatar` +
  `DesignText` (`subtitle`) + `DesignBadge` (`Wrap`-overflow-sicher). Mit
  `compact: true` auch als kompakte Inline-Zeile ohne Karten-Rahmen nutzbar.
- **`DesignPickerField`** – Read-only-Auswahlfeld auf Basis von
  `DesignFieldFrame` + `PressScale` + `showDesignSheet`. Ersetzt Material
  `DropdownButtonFormField`.
- **`DesignDateTimeField`** – Read-only Datum-/Uhrzeit-Auswahlfeld auf Basis
  von `DesignFieldFrame` + `PressScale`.
- **`DesignColorPicker`** – HSL-Farbwähler aus drei `DesignSlider`n
  (`minLightness 0.28 … maxLightness 0.72`, `DesignColorPicker.hueGradient`).
- **`DesignCardChipGroup`** – Horizontal scrollbare Karten-Chip-Leiste mit
  intrinsischer Höhe (overflow-frei bis 2.0× `TextScaler`) und
  `initialScrollIndex`.
- **`CommentInput`** – Gemeinsamer Kommentar-Composer auf Basis von
  `DesignTextField`, `DesignIconButton` und `DesignSpinner` (Forum & Feedback).
- **`DesignGridCard`** – Kompakte Raster-Karte für Hub- und Dashboard-Kacheln.
- **`DesignMapCard`** / **`DesignMapMarker`** / **`DesignMapAttribution`** –
  Karten-Container (`useGlass: false` dokumentierte Sonderfläche), Pin-Marker
  mit automatischer Kontrast-Icon-Farbe und OSM-Attribution.
- **Chat-Composites:** `DesignConversationTile`, `DesignMessageBubble` (inkl.
  `DesignMessageImage`, `DesignReaction`, Gruppen-Ecken, Antwort-Zitat),
  `DesignChatDateDivider`, `DesignChatFloatingDate`, `DesignChatComposer`.
- **Umfrage-Composites:** `DesignPollCard`, `DesignQuestionField` (13 Typen),
  `DesignQuestionEditor`, `DesignAvailabilityMatrix`, `DesignPollResultBar`.
- **Statistik-, Chart- & Planungs-Composites:** `DesignStatTile`,
  `DesignMetricBar`, `DesignBarChart`, `DesignLineChart`, `DesignDonutChart`,
  `DesignActivityHeatmap`, `DesignComparisonTable`, `DesignOutcomeStrip`,
  `DesignPlanPhaseProgress`.

#### Detail-Spezifikationen spezialisierter Composites
- **`DesignConversationTile`** (`composite`) – Chat-Listeneintrag aus
  `DesignCard` + `DesignAvatar` + `DesignText` + `DesignBadge`. Zeigt
  Ungelesen-Glow (`pulseColor`), Tippindikator und Presence: bei 1:1 einen
  grünen Online-Punkt auf dem Avatar (`isOnline`, `DesignPulseDot`), bei
  Gruppen `onlineCount`/`memberCount` als farbigen Punkt mit Zahl.
- **`DesignMessageBubble`** (`composite`) – Chat-Sprechblase (eigene rechts,
  fremde links) aus Token-Palette + `DesignText`. Unterstützt Bild-Anhänge
  (`DesignMessageImage`, `pending` mit `DesignSpinner`), Reaktionen
  (`DesignReaction`), Antwort-Zitat, `highlighted` und Gruppenform
  (`firstInGroup`/`lastInGroup`).
- **`DesignChatDateDivider`** & **`DesignChatFloatingDate`** (`composite`) –
  Datums-Trenner (ca. 88 % Breite) und schwebende Live-Region-Datums-Pill
  (`tokens.durationNormal`, respektiert `disableAnimations`).
- **`DesignChatComposer`** (`composite`) – Eingabefeld mit Edit-, Antwort- und
  Anhang-Modus (`DesignComposerImage`), `DesignSpinner` während des Sendens.
  Enter sendet, `Shift+Enter` fügt einen Zeilenumbruch ein; einzeiliger Text
  ist vertikal zentriert, mehrzeiliger Text wächst mit und ist oben
  ausgerichtet. Die Buttons sind visuell 40 px groß bei 44×44-Touchziel.
- **`DesignPollCard`**, **`DesignQuestionField`**, **`DesignQuestionEditor`**,
  **`DesignAvailabilityMatrix`**, **`DesignPollResultBar`** (`composite`) –
  Vollständige, modellfreie Umfrage-Komponenten.
- **`DesignMetricBar`**, **`DesignStatTile`**, **`DesignBarChart`**,
  **`DesignLineChart`**, **`DesignDonutChart`**, **`DesignActivityHeatmap`**,
  **`DesignComparisonTable`**, **`DesignOutcomeStrip`**,
  **`DesignPlanPhaseProgress`** (`composite`) – Eigene Visualisierungs-Widgets
  ohne externe Chart-Dependencies; Werte werden stets auch als Text und
  `Semantics`-Label bereitgestellt (Status nie allein über Farbe).
  Mehrserien- und Donut-Diagramme nutzen die wahrnehmungsgetrennte kategoriale
  `DesignTokens.chartPalette` (8 Farben, hell-/dunkelmodus-abgestimmt), damit
  unabhängig vom gewählten App-Theme keine ähnlichen Farbtöne kollidieren.

### Feature-Adapter: Stories

Der Story-Bereich (`lib/features/stories/`, Route `/stories/:id`) nutzt
ausschließlich den Katalog (`DesignAvatar`, `DesignText`, `DesignTextField`,
`DesignButton`, `DesignIconButton`, `DesignChip`, `DesignListTile`,
`DesignDivider`, `DesignSpinner`, `DesignAdaptiveImage`, `PressScale`,
`showDesignSheet`, `showDesignDialog`, `showDesignToast`) sowie die dunklen
Media-Overlay-Tokens (`mediaBackdrop`, `mediaScrim`, `mediaForeground`,
`mediaForegroundMuted`, `mediaForegroundSubtle`). Feature-spezifisch bleiben:

- **`StoriesBar`** (`widgets/stories_bar.dart`) – horizontale Dashboard-Leiste
  (`clipBehavior: Clip.none`, Full-Bleed-Padding) mit dynamischer,
  `TextScaler`-sicherer Höhe. Anordnung: links immer **„Deine Story“**
  (eigener `DesignAvatar` mit `+`-Badge; ohne aktive Story startet Tap die
  Erstellung, mit aktiver Story öffnet Tap eigene Stories und das `+`-Badge
  fügt direkt nach), danach Kontakte mit ungelesenen Stories (`tokens.primary`
  + `tokens.glowShadow`), ganz rechts komplett gesehene Kontakte
  (`tokens.border`). Kontakte, in deren Story eine ungelesene `@Mention`
  (`story_mention`) für den aktuellen Nutzer vorliegt, tragen zusätzlich einen
  `DesignPulseDot` (analog markiert `Start` in Sidebar und Bottom-Navigation).
- **`StoryComposerScreen`** (`screens/story_composer_screen.dart`) –
  minimalistischer Vollbild-Composer nach Bildwahl (`startStoryCreation`) mit
  unüberlagerter Bildvorschau (`Column`: Kopfzeile mit `Bearbeiten`-Button und
  Lokal-Speichern, `Expanded`-Bildbühne mit `BoxFit.contain`, Fußbereich mit
  Reise-Erinnerungs-`DesignChip`s, optionaler Bildunterschrift `DesignTextField`
  und direktem `Veröffentlichen`). Hält das nicht-destruktive
  `StoryEditDocument` für erneutes Bearbeiten im Speicher; sobald Bearbeitungen
  existieren, bietet „Auf Gerät speichern“ per `showDesignSheet` die Auswahl
  **Beide Bilder speichern** (Original + Bearbeitet), **Nur bearbeitetes Bild**
  oder **Nur Originalbild**.
- **`StoryEditorScreen`** (`screens/story_editor_screen.dart`) +
  **`StoryTextEditorOverlay`** (`widgets/story_text_editor_sheet.dart`) +
  **`StoryStickerSheet`** (`widgets/story_sticker_sheet.dart`) – optionaler
  Vollbild-Editor im Media-Overlay-Design mit Undo/Redo, Mülleimer-Dropzone,
  Mitten-Hilfslinien und kompakter Desktop-/Web-Steuerleiste bei selektierter
  Ebene. Bietet frei platzierbare Textboxen (4 Stile inkl. Snapchat-Balken,
  Ausrichtung, Schnellfarben + `DesignColorPicker`), 4-Tab-Sticker-Menü
  (`DesignTabBar`: lokale Chat-Sticker, Emojis, eingefrorene Spezial-Snapshots
  für Uhrzeit/Standort/Wetter sowie interaktive `@Mentions` und App-Links auf
  öffentliche Foren-Beiträge, Entdecken-Orte und veröffentlichte Rezepte),
  Freihand-Zeichnen & Unkenntlichmachung (Stift, Marker, Mosaik-Pixel, Blur),
  9 Farbfilter-Presets mit Intensitäts-`DesignSlider` sowie 90°-Drehen und
  Zuschnitt (`image_cropper`, mit Positions-Hinweis bei bestehenden Ebenen).
  Alle Ebenen werden über den gemeinsamen `StoryCanvasPainter` /
  `StoryCanvasExporter` (`services/story_canvas_exporter.dart`) hochauflösend
  ins Bild gerendert; interaktive Elemente werden zusätzlich als normalisierte
  `StoryOverlayInput`-Hitboxen an `POST /stories` übergeben.
- **`StoryViewerScreen`** (`screens/story_viewer_screen.dart`) – zweistufiger
  Vollbild-Viewer (Personen-`PageView` + chronologische Story-Liste `alt -> neu`
  je Person) mit `StoryPinchZoom` (`widgets/story_pinch_zoom.dart`). Rein
  manuelle Navigation ohne Timer (Tap links/rechts, horizontaler Wisch,
  Pfeiltasten/Escape). Jede Person startet bei ihrer ältesten ungelesenen Story
  (erst wenn alle gesehen sind, wieder bei Index `0`). Nach der letzten Story
  einer Person springt der Viewer automatisch zur nächsten ungelesenen Person
  und schließt, sobald keine ungelesene Person mehr folgt. Interaktive
  `StoryOverlay`-Hitboxen liegen unter Berücksichtigung des `BoxFit.contain`-
  Bildrechtecks vor den Blatt-Zonen: der erste Tap öffnet eine schwebende
  Bestätigungs-Pill (`@Name · Profil öffnen`, `Beitrag öffnen`, `Ort ansehen`,
  `Rezept ansehen` bzw. `Inhalt nicht mehr verfügbar`), der zweite Tap navigiert
  zum Ziel. Reaktionen erscheinen als dezente, horizontal scrollbare
  Avatar-Leiste mit angeheftetem Emoji; eigene Stories und Admins zeigen einen
  kompakten Augen-Indikator mit Ansichtenzahl, der beim Antippen das kombinierte
  **`StoryInsightsSheet`** (`widgets/story_insights_sheet.dart`) öffnet. Fremde
  aktive Stories bieten unten ein Inline-Antwortfeld (`replyToStoryId` direkt im
  Hintergrund) plus Emoji-Auswahl. Admin-exklusive Aktionen bei fremden Stories
  tragen die Krone (`👑 Story löschen`, `👑 Zuschauer & Reaktionen`,
  `👑 Aus Reise-Erinnerungen entfernen`); das Melde-Flag (`Icons.flag_rounded`)
  ist auf jeder Story sichtbar.
- **`StoryDeepLinkScreen`** (`screens/story_deep_link_screen.dart`) – löst
  `/stories/:id` zunächst aus dem aktiven Feed und fällt für abgelaufene
  Moderations- oder Erinnerungs-Stories auf `GET /stories/{id}` zurück.

### Feature-Adapter: Color Hunt

Der Color-Hunt-Bereich (`lib/features/color_hunt/`, Routen
`/arcade/color-hunt`, `/arcade/color-hunt/:roundId`) nutzt ausschließlich den
Katalog (`DesignSurface`, `DesignSubpageHeader`, `DesignTabBar`, `DesignCard`,
`DesignBadge`, `DesignChip` inkl. `dotColor`, `DesignButton`,
`DesignIconButton`, `DesignText`, `DesignTextField`, `DesignAvatar`,
`DesignListTile`, `DesignDivider`, `DesignSpinner`, `DesignRefreshIndicator`,
`DesignMediaViewer`, `PressScale`, `showDesignSheet`, `showDesignDialog`,
`showDesignToast`) und `AppDesign.resolve`. Feature-spezifisch bleiben:

- **`ColorHuntHubScreen`** (`screens/color_hunt_hub_screen.dart`) –
  Subpage unterhalb der Shell-AppBar (`DesignSubpageHeader`) mit
  `DesignTabBar` (**Meine | Offen | Beendet**) und `DesignCard`-Rundenliste
  inkl. `DesignPulseGlow` (`pulseColor`) für ungelesene Einladungen/Enden.
- **`ColorHuntRoundScreen`** (`screens/color_hunt_round_screen.dart`) –
  Runden-Detail mit `DesignSubpageHeader`, Verwaltungs-Sheet
  (`showDesignSheet` + `DesignListTile`), `DesignTabBar`
  (**Mein Board | Rangliste**), Foto-Raster (`clipBehavior: Clip.none`),
  Soft-Farbcheck-Dialog (`showDesignDialog`) und Export-Sheet.
- **`ColorHuntPlayerBoardScreen`**
  (`screens/color_hunt_player_board_screen.dart`) – schreibgeschütztes Board
  nach Rundenende; Fotos öffnen einen wischbaren Vollbild-Viewer auf Basis von
  `DesignMediaViewer` (`media*`-Overlay-Tokens, Pinch-Zoom, Melde-Flag).
- **`showColorHuntCreateSheet`** (`screens/color_hunt_create_sheet.dart`) –
  `showDesignSheet` mit `DesignTabBar(size: DesignTabBarSize.compact)` für
  exklusive Einstellungen, `DesignChip(dotColor: ...)` für die Zielfarbe und
  `DesignChip` für die Mehrfachauswahl eingeladener Spieler.
- **`showColorHuntExportSheet`** (`screens/color_hunt_export_sheet.dart`) –
  `showDesignSheet` mit `DesignText`-Collage-Vorschau; die Export-Themes
  **Beyond Dark** und **Klassisch Hell** werden über `AppDesign.resolve` aus der
  aktiven Design-Variante (inkl. Custom-Akzent) abgeleitet, **Zielfarbe** nutzt
  `DesignTokens.contrastForeground` für ≥ 4,5:1 Kontrast.
- **`ColorHuntMiniGrid`** & **`ColorHuntPhotoTile`** (`widgets/`) –
  Fortschritts-Raster mit `Semantics`-Label bzw. `PressScale`-Fotokachel mit
  `mediaScrim`/`mediaForeground`-Punkte-Badge.

### Feature-Adapter: Fotos

Die Seite **Fotos** (`lib/features/photos/`, Route `/fotos`) zeigt den
Unsplash-Foto-Feed im Masonry-Grid. Sie nutzt ausschließlich den Katalog
(`DesignSurface`, `DesignText`, `DesignButton`, `PressScale`, `DesignTheme`)
und hält nur zwei feature-spezifische Adapter:

- **`PhotoTile`** (`widgets/photo_tile.dart`) — Masonry-Kachel mit
  `cached_network_image` (bereits Projekt-Dependency) und dezenter
  Fotograf-Attribution unten.
- **`PhotoViewer`** (`widgets/photo_viewer.dart`) — dünner Adapter um
  `DesignMediaViewer` mit Wisch-Navigation, Pinch-Zoom und vollständiger
  Attribution (Autor + Unsplash-Link).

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
- **`RecipeImageViewer`** (`widgets/recipe_detail_widgets.dart`) – dünner
  Adapter um `DesignMediaViewer` mit Pinch-Zoom.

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
  `YouTubePlayerEmbed`**, **`SpotifyThumbnail`** –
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

**Bowling** (`/karriere/bowling`, `/karriere/bowling/neu`,
`/karriere/bowling/match/:matchId`, `/karriere/bowling/match/:matchId/bearbeiten`)
ist als analoges, manuell erfasstes Spiel ohne Account-Verknüpfung integriert.
Die Karriere-Karte zeigt direkt Runden, Schnitt und Bestwert und öffnet den
5-Tab-Bereich (**Übersicht | Matches | Rangliste | Erfolge | Vergleich**) mit
`DesignStatTile`, `DesignLineChart`, `DesignDonutChart`, `DesignBarChart`,
`DesignActivityHeatmap`, `DesignComparisonTable` und `DesignOutcomeStrip`.
Das Scoreboard (`BowlingScoreboard`) folgt der gewählten **Variante A – Modern
Classic Sheet**: Beyond-native `DesignTokens`-Oberfläche, Kästchen-Raster mit
diagonaler Spare-Tönung (`tokens.success`) und Strike-Tönung (`tokens.primary`),
`Chivo` mit `FontFeature.tabularFigures()`, sticky linker `Spieler`-Spalte
(Beyond-Nutzer ohne Zusatz-Text, Gäste mit `Gast` in der Unterzeile) und
sticky rechter `TOT`-Spalte, sodass der Endscore auch ohne horizontales
Scrollen sichtbar bleibt. Unvollständige Bowling-Abende werden lokal als
Live-Entwurf zwischengespeichert (`BowlingDraftStore`); neu eingetragene
Mitspieler erhalten `bowling_match_added` mit `DesignPulseGlow` auf Karte und
Match-Eintrag.

Die Einstellungen sind in folgende Gruppen gegliedert: **Profil & Konto**
(Profil bearbeiten, Social Media, Kontaktmöglichkeiten, E-Mail ändern),
**Erscheinungsbild** (Design, Modus, Grain), **Präferenzen**
(Benachrichtigungen, Karten-App, Bildqualität, Zeitzone, Standort teilen),
**Verknüpfte Konten** (Spiele, Discord), **Integrationen & Tokens**
(Kalender/DAV, MCP, LaMetric), **Support** (Feedback, Mod-Anfragen, Admin) und
**App** (Version, Update, API-Instanz). Einzelne Menüpunkte bilden keine eigene
Kategorie; das Erscheinungsbild bleibt als Karte mit mehreren Steuerelementen
eine eigene Gruppe.

