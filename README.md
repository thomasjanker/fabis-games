<img src="docs/images/icon.png" width="128" align="right" alt="App-Icon">

# Fabis Rallye 🏁

Ein 3D-Rallye-Rennspiel für iPhone und iPad, gebaut mit **SwiftUI** und **RealityKit**.
Wähle dein Auto, such dir eine Strecke aus und fahr drei Runden gegen die Uhr – über Schotter, durch heißen Sand oder auf rutschigem Schnee.
Unterwegs sammelst du Münzen, mit denen du neue Autos und Strecken kaufst. Aber Vorsicht vor den Tieren auf der Straße!

![Rennen auf der Waldpiste mit Reh und Lenkrad](docs/images/wald.jpg)

## Autos

Im Menü dreht sich das ausgewählte Auto auf einer Plattform. Mit den Pfeilen wechselst du zwischen den Autos, die Balken zeigen ihre Stärken.
Noch nicht gekaufte Autos und Strecken zeigen ein Schloss mit ihrem Preis.

| Blitz R5 | Sandsturm 4x4 | Polar GT |
| :---: | :---: | :---: |
| ![Blitz R5](docs/images/menu-blitz.jpg) | ![Sandsturm 4x4](docs/images/menu-sandsturm.jpg) | ![Polar GT](docs/images/menu-polar.jpg) |
| Wendiger Rallye-Klassiker | Robuster Geländewagen | Schneller Sportwagen |
| Gute Allround-Werte | Stark neben der Strecke | Höchstes Tempo, wenig Grip |
| **kostenlos** | **250 Münzen** | **500 Münzen** |

## Strecken

| Waldpiste | Wüstenrallye | Schneepass |
| :---: | :---: | :---: |
| ![Waldpiste](docs/images/wald.jpg) | ![Wüstenrallye](docs/images/wueste.jpg) | ![Schneepass](docs/images/schnee.jpg) |
| Schotter zwischen hohen Tannen | Schnelle Kurven durch heißen Sand | Rutschige Haarnadelkurven |
| Rehe und Wildschweine | Kamele | Elche |
| **kostenlos** | **200 Münzen** | **400 Münzen** |

## Münzen und Tiere

- **Münzen** schweben in kleinen Gruppen über der Straße – mal links, mal rechts, mal in der Mitte. Einfach drüberfahren! Jede Runde sind alle Münzen wieder da.
- Der Kontostand steht oben rechts im Menü und bleibt gespeichert, auch wenn die App beendet wird.
- **Tiere** laufen quer über die Straße. Wer eins anfährt, wird ausgebremst und **verliert 50 Münzen**. Das erschrockene Tier rennt weg und kommt erst in der nächsten Runde zurück.

## Steuerung

Unter **Lenkung** im Menü wählst du, wie du lenken möchtest:

| Lenkung | So geht's |
| --- | --- |
| **Pfeile** | Mit ◀ ▶ links unten lenken |
| **Lenkrad** | Das Lenkrad auf dem Display mit dem Finger drehen – beim Loslassen springt es zurück in die Mitte |
| **Neigen** | Das iPhone/iPad wie ein Lenkrad nach links oder rechts kippen |

Außerdem:

| Element | Funktion |
| --- | --- |
| **GAS** (rechts unten) | Beschleunigen |
| **BREMSE** | Bremsen – im Stand fährt das Auto rückwärts |
| Tacho | Zeigt die Geschwindigkeit in km/h |
| ✕ (links oben) | Zurück zum Menü |

Gas, Bremse und Lenken lassen sich gleichzeitig benutzen.

## So fährt es sich

- **Driften:** Auf Schotter rutscht das Auto durch die Kurven, auf Schnee noch mehr.
- **Neben der Strecke** wird es langsamer – der Geländewagen kommt dort am besten zurecht.
- **Bäume und Felsen** sind Hindernisse: Wer dagegen fährt, verliert Tempo.
- **Rennablauf:** Countdown 3-2-1-LOS!, drei Runden, danach zeigt der Zielbildschirm alle Rundenzeiten und die gewonnenen Münzen.

## Technik

Alle 3D-Modelle und Texturen werden beim Start per Code erzeugt – das Projekt enthält außer dem App-Icon keine Bild- oder Modelldateien.

| Ordner | Inhalt |
| --- | --- |
| `Models/` | Autos (`CarSpec`), Strecken (`TrackSpec`) und Spielstand mit Münzen (`PlayerProgress`) |
| `Game/` | Spiellogik (`RaceGame`), Fahrphysik (`CarPhysics`), Streckenverlauf (`TrackGeometry`), Tiere (`Animals`), Lenkmodi und Neigungssensor (`Steering`) |
| `Rendering/` | Aufbau von Autos, Landschaft, Straße und Bäumen; prozedurale Texturen und Himmel |
| `Views/` | SwiftUI-Oberfläche: Menü, Rennansicht, Lenkrad, Pedale, Tacho |

## Voraussetzungen

- Xcode 27 oder neuer
- iPhone oder iPad mit iOS 26.4 oder neuer (Querformat)
- Für die Neigungs-Lenkung ein echtes Gerät (der Simulator hat keinen Bewegungssensor)

## Starten

1. `fabis-games.xcodeproj` in Xcode öffnen.
2. Ein iPhone/iPad oder einen Simulator als Ziel wählen.
3. Mit **⌘R** bauen und starten.

Auf einem echten Gerät muss der **Entwicklermodus** eingeschaltet sein (*Einstellungen → Datenschutz & Sicherheit → Entwicklermodus*) und dem Entwicklerzertifikat vertraut werden (*Einstellungen → Allgemein → VPN und Geräteverwaltung*).
