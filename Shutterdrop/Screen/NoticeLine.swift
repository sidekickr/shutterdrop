//
//  NoticeLine.swift
//  Shutterdrop
//

import SwiftUI

/// The status line: what became of the last photo, or what is wrong and a button to put it
/// right. It is as tall as its words, up to the room there is; past that the words scroll,
/// and the button stays in sight.
struct NoticeLine: View {
  let notice: ScreenNotice
  let act: (ScreenNotice.Remedy) -> Void

  @State private var wordsHeight: CGFloat = 0

  var body: some View {
    VStack(spacing: 10) {
      ScrollView {
        Text(notice.words)
          .font(.footnote)
          .monospacedDigit()
          .multilineTextAlignment(.center)
          .foregroundStyle(notice.isTrouble ? Color.trouble : .white.opacity(0.75))
          .frame(maxWidth: .infinity)
          .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
      }
      .scrollBounceBehavior(.basedOnSize)
      .frame(maxHeight: wordsHeight)
      if let remedy = notice.remedy {
        Button { act(remedy) } label: {
          Text(Self.words(for: remedy)).font(.footnote.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .tint(.white)
      }
    }
    .frame(maxWidth: .infinity)
    .onChange(of: notice) { _, notice in
      AccessibilityNotification.Announcement(notice.words).post()
    }
  }

  nonisolated static func words(for remedy: ScreenNotice.Remedy) -> String {
    switch remedy {
    case .tryAgain: String(localized: "Try again", comment: "A button")
    case .chooseFolderAgain: String(localized: "Choose folder…", comment: "A button")
    }
  }
}

#Preview {
  VStack(spacing: 40) {
    NoticeLine(notice: .saved(name: "20261228_132400_123.jpg", folder: "Cards")) { _ in }
    NoticeLine(notice: .waiting(count: 1, folder: "Cards", problem: .folderUnavailable)) { _ in }
    NoticeLine(notice: .waiting(count: 3, folder: "Cards", problem: .copyFailed("The server is not available."))) { _ in }
    NoticeLine(notice: .notWritten(count: 1, reason: "There isn’t enough space.")) { _ in }
  }
  .padding()
  .background(.black)
}
