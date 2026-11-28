//
//  CoinLabel.swift
//  fabis-games
//

import SwiftUI

/// A gold coin icon followed by a number, e.g. for the wallet or prices.
struct CoinLabel: View {
    let amount: Int
    var prefix = ""

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "centsign.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.brown, .yellow)
            Text("\(prefix)\(amount)")
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .animation(.snappy, value: amount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(prefix)\(amount) Münzen")
    }
}
