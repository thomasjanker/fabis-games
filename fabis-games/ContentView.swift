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

struct ContentView: View {
    @State private var selectedCar = CarSpec.all[0]
    @State private var selectedTrack = TrackSpec.all[0]
    @State private var race: RaceSetup?
    @State private var progress = PlayerProgress()

    var body: some View {
        Group {
            if let race {
                RaceView(car: race.car, track: race.track, progress: progress) {
                    self.race = nil
                }
                .id(race.id)
            } else {
                MenuView(progress: progress, selectedCar: $selectedCar, selectedTrack: $selectedTrack) {
                    race = RaceSetup(car: selectedCar, track: selectedTrack)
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
