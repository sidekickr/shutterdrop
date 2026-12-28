//
//  DistanceReadout.swift
//  Shutterdrop
//

import SwiftUI

/// The distance to the middle of the picture, or a dash when there is none.
struct DistanceReadout: View {
  let distance: Distance?

  var body: some View {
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

  /// `11.2 in`, or `11.2 inches`.
  nonisolated static func words(for distance: Distance, width: Measurement<UnitLength>.FormatStyle.UnitWidth) -> String {
    Measurement(value: distance.inches, unit: UnitLength.inches)
      .formatted(.measurement(width: width, usage: .asProvided,
                              numberFormatStyle: .number.precision(.fractionLength(1))))
  }
}

#Preview {
  VStack(spacing: 20) {
    DistanceReadout(distance: Distance(meters: 0.2845))
    DistanceReadout(distance: nil)
  }
  .padding(40)
  .background(.black)
}
