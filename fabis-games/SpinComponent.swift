//
//  SpinComponent.swift
//  fabis-games
//
//  Created by Thomas Janker on 28.11.26.
//

import RealityKit

/// A component that spins the entity around a given axis.
struct SpinComponent: Component {
    let spinAxis: SIMD3<Float> = [0, 1, 0]
}
