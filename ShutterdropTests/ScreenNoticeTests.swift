//
//  ScreenNoticeTests.swift
//  ShutterdropTests
//
//  Pins the words of the status line and what it offers to do.
//

import Foundation
import Testing
@testable import Shutterdrop

@Suite struct ScreenNoticeTests {
  private func words(_ notice: ScreenNotice) -> String {
    String(notice.words.inflected().characters)
  }

  /// The count's noun agrees with it, and the photos are said to be safe.
  @Test func waitingPhotosAreCounted() {
    #expect(words(.waiting(count: 1, folder: "Cards", problem: .folderUnavailable))
            == "Can’t reach Cards. 1 photo safe in Shutterdrop’s own folder. Choose the folder again to move them.")
    #expect(words(.waiting(count: 3, folder: "Cards", problem: .copyFailed("It is full.")))
            == "3 photos not yet in Cards, but safe in Shutterdrop’s own folder. It is full.")
    #expect(words(.notWritten(count: 2, reason: "It is full."))
            == "2 photos not saved. Keep Shutterdrop open, make room, then try again. It is full.")
  }

  @Test func eachTroubleHasItsRemedy() {
    #expect(ScreenNotice.waiting(count: 1, folder: "Cards", problem: .folderUnavailable).remedy == .chooseFolderAgain)
    #expect(ScreenNotice.waiting(count: 1, folder: "Cards", problem: .copyFailed("")).remedy == .tryAgain)
    #expect(ScreenNotice.notWritten(count: 1, reason: "").remedy == .tryAgain)
    #expect(ScreenNotice.notTaken(reason: "").remedy == nil)
    #expect(ScreenNotice.saved(name: "a.jpg", folder: nil).remedy == nil)
  }

  @Test func onlyGoodNewsIsNotTrouble() {
    #expect(!ScreenNotice.nothing.isTrouble)
    #expect(!ScreenNotice.saved(name: "a.jpg", folder: "Cards").isTrouble)
    #expect(ScreenNotice.notTaken(reason: "").isTrouble)
  }
}
