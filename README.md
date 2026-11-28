<img src="docs/images/icon.png" width="128" align="right" alt="App-Icon">

# Fabis Spiele 🏁✈️

Eine Spielesammlung für iPhone und iPad, gebaut mit **SwiftUI** und **RealityKit**.
Auf dem Startbildschirm wählst du das Spiel – **Rallye** oder **Stuntflug**.
Die Münzen aus allen Spielen landen in einer gemeinsamen Spardose. Damit kaufst du neue Autos, Strecken, Flugzeuge und Parcours.

![Startbildschirm mit Spieleauswahl](docs/images/hub.jpg)

---

## 🏁 Rallye

Wähle dein Auto, such dir eine Strecke aus und fahr drei Runden gegen die Uhr – über Schotter, durch heißen Sand oder auf rutschigem Schnee.
Unterwegs sammelst du Münzen, aber Vorsicht vor den Tieren auf der Straße!

![Rennen auf der Waldpiste mit Reh und Lenkrad](docs/images/wald.jpg)

### Autos

| Blitz R5 | Sandsturm 4x4 | Polar GT |
| :---: | :---: | :---: |
| ![Blitz R5](docs/images/menu-blitz.jpg) | ![Sandsturm 4x4](docs/images/menu-sandsturm.jpg) | ![Polar GT](docs/images/menu-polar.jpg) |
| Wendiger Rallye-Klassiker | Robuster Geländewagen | Schneller Sportwagen |
| **kostenlos** | **250 Münzen** | **500 Münzen** |

### Strecken

| Waldpiste | Wüstenrallye | Schneepass |
| :---: | :---: | :---: |
| ![Waldpiste](docs/images/wald.jpg) | ![Wüstenrallye](docs/images/wueste.jpg) | ![Schneepass](docs/images/schnee.jpg) |
| Schotter zwischen hohen Tannen | Schnelle Kurven durch heißen Sand | Rutschige Haarnadelkurven |
| Rehe und Wildschweine | Kamele | Elche |
| **kostenlos** | **200 Münzen** | **400 Münzen** |

### Münzen und Tiere

- **Münzen** schweben in kleinen Gruppen über der Straße. Jede Münze ist **5** wert, und jede Runde sind alle Münzen wieder da.
- **Tiere** laufen quer über die Straße. Wer eins anfährt, wird ausgebremst und **verliert 50 Münzen** (aber nie unter 0).

### Lenkung

| Lenkung | So geht's |
| --- | --- |
| **Pfeile** | Mit ◀ ▶ links unten lenken |
| **Lenkrad** | Das Lenkrad auf dem Display mit dem Finger drehen – beim Loslassen springt es zurück |
| **Neigen** | Das iPhone/iPad wie ein Lenkrad nach links oder rechts kippen |

Rechts unten sind **Gas** und **Bremse** (im Stand fährt das Auto rückwärts).

---

## ✈️ Stuntflug

Fliege einen Parcours hoch über der Landschaft, sammle Münzen, weiche Hindernissen aus und zeig an den farbigen Ringen deine Stunts.

![Flug im Waldtal mit Heißluftballon, Münzen und Stunt-Ring](docs/images/flug-waldtal.jpg)

### So geht's

- **Münzen:** Große goldene Münzen schweben in Gruppen entlang der Strecke, mal links, mal rechts, mal höher oder tiefer. Jede Münze ist **5** wert.
- **Stunts:** An den farbigen Ringen steht, welcher Stunt gefragt ist. Danach erscheint z. B. „Jetzt LOOPING!“, und der passende Knopf leuchtet. Wer den richtigen Stunt rechtzeitig fliegt, bekommt **25 Münzen** extra.
- **Hindernisse:** Heißluftballons, Vogelschwärme und Gewitterwolken stehen mitten auf der Ideallinie – dort hat die Leuchtspur eine Lücke. Wer dagegen fliegt, wird durchgeschüttelt und **verliert 50 Münzen** (aber nie unter 0).
- **Flughilfe:** Ein Autopilot lenkt sanft mit und hält das Flugzeug auf Kurs, eine Leuchtspur zeigt den Weg. Abstürzen kann man nicht – wird es zu tief, zieht das Flugzeug von selbst hoch. Nur ausweichen muss man selbst!
- **Ziel:** Am Ende zeigt der Ergebnis-Bildschirm Münzen, Stunts, Zusammenstöße und die Flugzeit.

![Geschaffte Rolle](docs/images/flug-looping.jpg)

### Stunts

| Stunt | Was passiert |
| --- | --- |
| **Rolle** | Eine Drehung um die Längsachse |
| **Looping** | Ein Überschlag nach oben |
| **Schraube** | Zwei schnelle Rollen hintereinander |
| **Rückenflug** | Umdrehen, ein Stück kopfüber fliegen, zurückdrehen |

### Steuerung

| Steuerung | So geht's |
| --- | --- |
| **Neigen** | Gerät nach links/rechts kippen = Kurve fliegen, oben zu dir kippen = steigen, von dir weg = sinken |
| **Joystick** | Den Knopf links unten in die gewünschte Richtung ziehen (nach oben = steigen) |
| **Stunt-Knöpfe** | Rolle, Looping, Schraube und Rückenflug rechts unten |

### Flugzeuge

| Rote Libelle | Gelber Blitz | Blauer Pfeil |
| :---: | :---: | :---: |
| ![Rote Libelle](docs/images/flug-menu.jpg) | ![Gelber Blitz](docs/images/flug-canyon.jpg) | ![Blauer Pfeil](docs/images/flug-menu-jet.jpg) |
| Gemütlicher Doppeldecker | Wendiger Kunstflieger | Superschneller Düsenjet |
| **kostenlos** | **300 Münzen** | **600 Münzen** |

### Parcours

| Waldtal | Canyonflug | Gipfelrunde |
| :---: | :---: | :---: |
| ![Waldtal](docs/images/flug-waldtal.jpg) | ![Canyonflug](docs/images/flug-canyon.jpg) | ![Gipfelrunde](docs/images/flug-gipfel.jpg) |
| Sanfte Kurven über dem Wald | Tief durch die rote Wüste | Hoch hinaus über die Berge |
| 5 Stunts · Ballons und Vögel | 6 Stunts · Ballons, Wolken und Vögel | 8 Stunts · Gewitterwolken und Ballons |
| **kostenlos** | **250 Münzen** | **450 Münzen** |

---

## Technik

Alle 3D-Modelle und Texturen werden beim Start per Code erzeugt – das Projekt enthält außer dem App-Icon keine Bild- oder Modelldateien.

| Ordner | Inhalt |
| --- | --- |
| `Models/` | Autos (`CarSpec`), Strecken (`TrackSpec`) und der gemeinsame Spielstand mit Münzen (`PlayerProgress`) |
| `Game/` | Rallye: Spiellogik (`RaceGame`), Fahrphysik, Streckenverlauf, Tiere, Lenkmodi und Neigungssensor (`Steering`) |
| `Flight/` | Stuntflug: Flugzeuge, Parcours und Stunts (`FlightSpecs`), Flugphysik mit Flughilfe (`FlightGame`), Münzen, Ringe, Hindernisse und Landschaft, Menü und Anzeigen |
| `Rendering/` | Aufbau von Autos, Landschaft, Straße und Bäumen; prozedurale Texturen und Himmel |
| `Views/` | Startbildschirm (`GameHubView`), Rallye-Menü und Rennansicht, gemeinsame Menü-Bausteine |

## Voraussetzungen

- Xcode 27 oder neuer
- iPhone oder iPad mit iOS 26.4 oder neuer (Querformat)
- Für die Neigungssteuerung ein echtes Gerät (der Simulator hat keinen Bewegungssensor)

## Starten

1. `fabis-games.xcodeproj` in Xcode öffnen.
2. Ein iPhone/iPad oder einen Simulator als Ziel wählen.
3. Mit **⌘R** bauen und starten.

Auf einem echten Gerät muss der **Entwicklermodus** eingeschaltet sein (*Einstellungen → Datenschutz & Sicherheit → Entwicklermodus*) und dem Entwicklerzertifikat vertraut werden (*Einstellungen → Allgemein → VPN und Geräteverwaltung*).
