//
//  ContentView.swift
//  fabis-games
//
//  Created by Thomas Janker on 28.11.26.
//

import SwiftUI

/// The car and track picked in the menu for one race.
struct RaceSetup: Identifiable {
    let id = UUID()
    let car: CarSpec
    let track: TrackSpec
}

/// The vehicle and landscape picked for an off-road drive.
struct OffroadSetup: Identifiable {
    let id = UUID()
    let car: CarSpec
    let land: OffroadLand
}

/// The plane and course picked for one flight.
struct FlightSetup: Identifiable {
    let id = UUID()
    let plane: PlaneSpec
    let course: FlightCourseSpec
}

/// Navigates between the game collection, the game menus and the running games.
struct ContentView: View {
    @State private var progress = PlayerProgress()
    @State private var game: GameKind?

    @State private var selectedCar = CarSpec.all[0]
    @State private var selectedTrack = TrackSpec.all[0]
    @State private var race: RaceSetup?
    @State private var selectedOffroadCar = CarSpec.offroader
    @State private var selectedLand = OffroadLand.mountains
    @State private var offroadRun: OffroadSetup?

    @State private var selectedPlane = PlaneSpec.all[0]
    @State private var selectedCourse = FlightCourseSpec.all[0]
    @State private var flight: FlightSetup?
    @State private var duel: UUID?
    @State private var snowboardRun: UUID?
    @State private var pizzaShift: UUID?
    @State private var islandTrip: UUID?
    @State private var crashCar = CarSpec.all[0]
    @State private var crashRun: UUID?

    var body: some View {
        Group {
            if let race {
                RaceView(car: race.car, track: race.track, progress: progress) {
                    self.race = nil
                }
                .id(race.id)
            } else if let offroadRun {
                OffroadView(car: offroadRun.car, land: offroadRun.land, progress: progress) {
                    self.offroadRun = nil
                }
                .id(offroadRun.id)
            } else if let flight {
                FlightView(plane: flight.plane, course: flight.course, progress: progress) {
                    self.flight = nil
                }
                .id(flight.id)
            } else if let crashRun {
                CrashView(car: crashCar, progress: progress) {
                    self.crashRun = nil
                }
                .id(crashRun)
            } else if let islandTrip {
                IslandView(progress: progress) {
                    self.islandTrip = nil
                }
                .id(islandTrip)
            } else if let pizzaShift {
                PizzaView(progress: progress) {
                    self.pizzaShift = nil
                }
                .id(pizzaShift)
            } else if let snowboardRun {
                SnowboardView(progress: progress) {
                    self.snowboardRun = nil
                }
                .id(snowboardRun)
            } else if let duel {
                FencingView(withHelp: UserDefaults.standard.string(forKey: FencingHelp.storageKey) != FencingHelp.off.rawValue,
                            progress: progress) {
                    self.duel = nil
                }
                .id(duel)
            } else {
                switch game {
                case .rally:
                    MenuView(progress: progress, selectedCar: $selectedCar, selectedTrack: $selectedTrack) {
                        race = RaceSetup(car: selectedCar, track: selectedTrack)
                    } onBack: {
                        game = nil
                    }
                case .offroad:
                    OffroadMenuView(progress: progress, selectedCar: $selectedOffroadCar, selectedLand: $selectedLand) {
                        offroadRun = OffroadSetup(car: selectedOffroadCar, land: selectedLand)
                    } onBack: {
                        game = nil
                    }
                case .flight:
                    FlightMenuView(progress: progress, selectedPlane: $selectedPlane, selectedCourse: $selectedCourse) {
                        flight = FlightSetup(plane: selectedPlane, course: selectedCourse)
                    } onBack: {
                        game = nil
                    }
                case .fencing:
                    FencingMenuView(progress: progress) {
                        duel = UUID()
                    } onBack: {
                        game = nil
                    }
                case .snowboard:
                    SnowboardMenuView(progress: progress) {
                        snowboardRun = UUID()
                    } onBack: {
                        game = nil
                    }
                case .pizza:
                    PizzaMenuView(progress: progress) {
                        pizzaShift = UUID()
                    } onBack: {
                        game = nil
                    }
                case .island:
                    IslandMenuView(progress: progress) {
                        islandTrip = UUID()
                    } onBack: {
                        game = nil
                    }
                case .crash:
                    CrashMenuView(progress: progress, selectedCar: $crashCar) {
                        crashRun = UUID()
                    } onBack: {
                        game = nil
                    }
                case nil:
                    GameHubView(progress: progress) { game = $0 }
                }
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

#Preview(traits: .landscapeLeft) {
    ContentView()
}
