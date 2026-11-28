//
//  PlayerProgress.swift
//  fabis-games
//

import Foundation
import Observation

/// The player's coins and the cars and tracks they have bought.
/// Saved on the device so progress survives restarting the app.
@Observable
final class PlayerProgress {
    private(set) var coins: Int
    private(set) var unlockedCars: Set<String>
    private(set) var unlockedTracks: Set<String>

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let coins = "progress.coins"
        static let cars = "progress.unlockedCars"
        static let tracks = "progress.unlockedTracks"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        coins = defaults.integer(forKey: Key.coins)
        unlockedCars = Set(defaults.stringArray(forKey: Key.cars) ?? [])
        unlockedTracks = Set(defaults.stringArray(forKey: Key.tracks) ?? [])
    }

    func isUnlocked(_ car: CarSpec) -> Bool {
        car.price == 0 || unlockedCars.contains(car.id)
    }

    func isUnlocked(_ track: TrackSpec) -> Bool {
        track.price == 0 || unlockedTracks.contains(track.id)
    }

    func addCoins(_ amount: Int) {
        coins += amount
        save()
    }

    /// Takes coins away as a penalty; the balance never drops below zero.
    func removeCoins(_ amount: Int) {
        coins = max(0, coins - amount)
        save()
    }

    /// Buys the car if there are enough coins. Returns `true` on success.
    @discardableResult
    func buy(_ car: CarSpec) -> Bool {
        guard !isUnlocked(car), coins >= car.price else { return false }
        coins -= car.price
        unlockedCars.insert(car.id)
        save()
        return true
    }

    /// Buys the track if there are enough coins. Returns `true` on success.
    @discardableResult
    func buy(_ track: TrackSpec) -> Bool {
        guard !isUnlocked(track), coins >= track.price else { return false }
        coins -= track.price
        unlockedTracks.insert(track.id)
        save()
        return true
    }

    private func save() {
        defaults.set(coins, forKey: Key.coins)
        defaults.set(unlockedCars.sorted(), forKey: Key.cars)
        defaults.set(unlockedTracks.sorted(), forKey: Key.tracks)
    }
}
