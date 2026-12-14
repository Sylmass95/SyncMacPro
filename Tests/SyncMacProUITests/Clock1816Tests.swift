import XCTest
import SyncKit
@testable import SyncMacProUI

/// 1.8.16 : la barre de menus calculait ses durées avec l'heure du lancement de l'app (essai réel : app lancée le 27/11,
/// disque débranché le 10/12, le menu disait « débranché depuis 1 min » le 14/12 ; le tableau de bord disait 4 j).
@MainActor
final class Clock1816Tests: XCTestCase {
    func testTheMenuBarAndTheMiniatureReadTheCurrentTime() {
        let launch = Date(timeIntervalSince1970: 1_000_000)
        let later = launch.addingTimeInterval(17 * 86_400)
        XCTAssertEqual(LiveClock.text(localizer: Localizer(language: "fr"), at: later).now, later)
        XCTAssertEqual(LiveClock.refresh, 30, "comme le tableau de bord")
        let since = launch.addingTimeInterval(13 * 86_400)
        let drive = DrivePresentation(localizer: Localizer(language: "fr"), now: LiveClock.text(localizer: Localizer(language: "fr"), at: later).now)
        XCTAssertEqual(drive.elapsed(since: since), "4 j")
    }
}
