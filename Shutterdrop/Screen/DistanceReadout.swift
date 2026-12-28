//
//  DistanceReadout.swift
//  Shutterdrop
//

import SwiftUI

/// The distance to the middle of the picture, or a dash when there is none. Nothing on a
/// device that can't measure it.
///
/// It takes the state, rather than the distance, so that a new distance draws this again and
/// not the whole screen.
struct DistanceReadout: View {
  let state: CameraScreenState

  var body: some View {
    if state.measuresDistance {
      let distance = state.distance
      Text(distance.map { Self.words(for: $0, width: .abbreviated) } ?? "–")
        .font(.body.monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .foregroundStyle(.white.opacity(distance == nil ? 0.5 : 0.9))
        .accessibilityLabel(Text("Distance", comment: "How far away the middle of the picture is"))
        .accessibilityValue(distance.map { Text(Self.words(for: $0, width: .wide)) }
                            ?? Text("Not measured", comment: "Said when there is no distance"))
        .accessibilityAddTraits(.updatesFrequently)
    }
  }

  /// `11.2 in`, or `11.2 inches`.
  nonisolated static func words(for distance: Distance,
                                width: Measurement<UnitLength>.FormatStyle.UnitWidth,
                                locale: Locale = .autoupdatingCurrent) -> String {
    Measurement(value: distance.inches, unit: UnitLength.inches)
      .formatted(.measurement(width: width, usage: .asProvided,
                              numberFormatStyle: .number.precision(.fractionLength(1)))
        .locale(locale))
  }
}
