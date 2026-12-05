//
//  PizzaExtras.swift
//  fabis-games
//

/// Upgrades for the pizza shop, bought once with coins.
enum PizzaExtra: String, CaseIterable, Identifiable {
    case rollerSkates
    case bigTray
    case turboOven
    case biggerRoom
    case waiter
    case jukebox
    case neonSign
    case tipJar
    case longerShift
    case waitress
    case secondOven

    var id: String { rawValue }

    /// ID used for purchases in `PlayerProgress`.
    var itemID: String { "pizza.\(rawValue)" }

    var title: String {
        switch self {
        case .rollerSkates: "Rollschuhe"
        case .bigTray: "Großes Tablett"
        case .turboOven: "Turbo-Ofen"
        case .biggerRoom: "Größerer Laden"
        case .waiter: "Kellner"
        case .jukebox: "Musikbox"
        case .neonSign: "Leuchtschild"
        case .tipJar: "Trinkgeld-Glas"
        case .longerShift: "Längere Schicht"
        case .waitress: "Kellnerin"
        case .secondOven: "Zweiter Ofen"
        }
    }

    var effect: String {
        switch self {
        case .rollerSkates: "Du flitzt viel schneller durch den Laden."
        case .bigTray: "Trag 2 Pizzen auf einmal."
        case .turboOven: "Der Ofen backt fast doppelt so schnell."
        case .biggerRoom: "Längerer Tresen mit Platz für 5 Kunden – mehr Gäste, mehr Münzen."
        case .waiter: "Ein Kellner hilft dir und bringt selbst Pizzen zu den Kunden."
        case .jukebox: "Mit Musik warten die Kunden viel länger."
        case .neonSign: "Ein leuchtendes OFFEN-Schild lockt mehr Kunden an."
        case .tipJar: "Jede Pizza bringt 15 statt 10 Münzen."
        case .longerShift: "Die Schicht dauert 3 statt 2 Minuten."
        case .waitress: "Eine Kellnerin hilft zusätzlich beim Ausliefern."
        case .secondOven: "Ein zweiter Ofen backt gleichzeitig mit – doppelt so viele Pizzen."
        }
    }

    var systemImage: String {
        switch self {
        case .rollerSkates: "figure.skating"
        case .bigTray: "square.stack.3d.up.fill"
        case .turboOven: "flame.fill"
        case .biggerRoom: "house.fill"
        case .waiter: "person.fill.badge.plus"
        case .jukebox: "music.note"
        case .neonSign: "lightbulb.fill"
        case .tipJar: "centsign.circle.fill"
        case .longerShift: "clock.fill"
        case .waitress: "person.2.fill"
        case .secondOven: "flame.circle.fill"
        }
    }

    var price: Int {
        switch self {
        case .rollerSkates: 200
        case .bigTray: 300
        case .turboOven: 400
        case .biggerRoom: 600
        case .waiter: 800
        case .jukebox: 350
        case .neonSign: 450
        case .tipJar: 500
        case .longerShift: 550
        case .waitress: 1000
        case .secondOven: 700
        }
    }
}

extension PlayerProgress {
    /// The pizza extras the player owns.
    var pizzaExtras: Set<PizzaExtra> {
        Set(PizzaExtra.allCases.filter { isUnlocked(item: $0.itemID, price: $0.price) })
    }
}
