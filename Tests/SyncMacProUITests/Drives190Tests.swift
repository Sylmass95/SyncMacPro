import SwiftUI
import XCTest
import SyncKit
@testable import SyncMacProUI

/// 1.9.0 : les disques externes se gèrent dans Connexions (ajouter, retirer) et se choisissent dans l'éditeur même
/// débranchés.
@MainActor
final class Drives190Tests: XCTestCase {
    private let hdd = MountedDrive(uuid: "AB7A", name: "HDDExtBRSM", rootPath: "/Volumes/HDDExtBRSM", format: "ExFAT",
                                   freeBytes: 1_300_000_000_000, totalBytes: 2_000_000_000_000)
    private let usb = MountedDrive(uuid: "C0FE", name: "Clé USB", rootPath: "/Volumes/Clé USB", format: "APFS",
                                   freeBytes: 10, totalBytes: 20)

    private func backup(to drive: String, uuid: String, name: String = "Sauvegarde") -> SyncTask {
        var task = SyncTask(name: name, source: .local(path: "/Users/x/Bureau"), destination: .local(path: "/Volumes/\(drive)/BACKUP"))
        task.removableDrive = RemovableDrive(volumeUUID: uuid, volumeName: drive, relativePath: "BACKUP", trigger: .everyConnection,
                                             resumeWindowDays: 3, eject: .button)
        return task
    }

    private func library(mounted: [MountedDrive] = []) -> DriveLibrary {
        let defaults = UserDefaults(suiteName: "drives-\(UUID().uuidString)")!
        return DriveLibrary(defaults: defaults, scan: { mounted })
    }

    func testDrivesUsedByTasksAreListedWithoutBeingAdded() {
        let entries = DriveCatalog.entries(known: [], tasks: [backup(to: "Extreme Pro", uuid: "E1"), backup(to: "HDDExtBRSM", uuid: "AB7A")],
                                           mounted: [hdd])
        XCTAssertEqual(entries.map(\.name), ["Extreme Pro", "HDDExtBRSM"])
        XCTAssertNil(entries[0].mounted, "débranché")
        XCTAssertEqual(entries[1].mounted?.format, "ExFAT")
        XCTAssertEqual(entries[1].taskNames, ["Sauvegarde"])
        XCTAssertFalse(entries[1].saved)
    }

    func testAPluggedDriveCanBeAddedAndIsRememberedOnceUnplugged() {
        let library = library(mounted: [hdd, usb])
        library.refresh(tasks: [])
        XCTAssertEqual(library.addable.map(\.name), ["Clé USB", "HDDExtBRSM"])
        library.add(usb)
        XCTAssertEqual(library.addable.map(\.name), ["HDDExtBRSM"], "déjà connu : plus proposé")
        let unplugged = DriveLibrary(defaults: library.defaults, scan: { [] })
        unplugged.refresh(tasks: [])
        XCTAssertEqual(unplugged.entries.map(\.name), ["Clé USB"], "retenu par son identifiant, même débranché")
        XCTAssertNil(unplugged.entries.first?.mounted)
    }

    func testADriveRenamedOnTheMacIsStillTheSameDrive() {
        let library = library(mounted: [hdd])
        library.add(hdd)
        var renamed = hdd
        renamed.name = "Sauvegardes"
        let later = DriveLibrary(defaults: library.defaults, scan: { [renamed] })
        later.refresh(tasks: [])
        XCTAssertEqual(later.entries.map(\.name), ["Sauvegardes"])
        XCTAssertEqual(later.entries.count, 1)
    }

    func testADriveStillUsedByATaskCannotBeRemoved() {
        let library = library(mounted: [hdd])
        library.add(hdd)
        let tasks = [backup(to: "HDDExtBRSM", uuid: "AB7A", name: "Mac PERSO-PROJECT → HDDExtBRSM")]
        XCTAssertEqual(library.remove(uuid: "AB7A", tasks: tasks), ["Mac PERSO-PROJECT → HDDExtBRSM"])
        library.refresh(tasks: [])
        XCTAssertEqual(library.entries.map(\.uuid), ["AB7A"], "toujours là")
        XCTAssertEqual(library.remove(uuid: "AB7A", tasks: []), [])
        library.refresh(tasks: [])
        XCTAssertEqual(library.entries, [])
    }

    func testAnUnpluggedDriveCanBeChosenAsDestination() {
        var draft = TaskDraft()
        let entry = DriveCatalog.entries(known: [KnownDrive(uuid: "AB7A", name: "HDDExtBRSM")], tasks: [], mounted: [])[0]
        draft.chooseDrive(entry)
        XCTAssertEqual(draft.destination.path, "/Volumes/HDDExtBRSM")
        draft.destination.path = "/Volumes/HDDExtBRSM/Sauvegardes/Photos"
        draft.refreshRemovable(lookup: { _ in nil })
        let task = draft.task(resolver: .localOnly)
        XCTAssertEqual(task.removableDrive?.volumeUUID, "AB7A")
        XCTAssertEqual(task.removableDrive?.relativePath, "Sauvegardes/Photos")
        XCTAssertEqual(task.removableDrive?.trigger, .everyConnection)
    }
}

@MainActor
final class DrivesRender190Tests: XCTestCase {
    let fr = Localizer(language: "fr")

    func testTheDrivesSectionRendersInBothAppearances() throws {
        let plugged = MountedDrive(uuid: "AB7A", name: "HDDExtBRSM", rootPath: "/Volumes/HDDExtBRSM", format: "ExFAT",
                                   freeBytes: 1_300_000_000_000, totalBytes: 2_000_000_000_000)
        let entries = [
            DriveEntry(uuid: "E1", name: "Extreme Pro", mounted: nil, taskNames: ["NAS 03_ARCHIVES → Extreme Pro"], saved: false),
            DriveEntry(uuid: "AB7A", name: "HDDExtBRSM", mounted: plugged, taskNames: [], saved: true),
        ]
        XCTAssertEqual(DrivesSection.stateLine(entries[0], localizer: fr), "Débranché")
        XCTAssertTrue(DrivesSection.stateLine(entries[1], localizer: fr).hasPrefix("Branché · ExFAT · "))
        for scheme in [ColorScheme.light, .dark] {
            let view = DrivesSection(entries: entries, addable: [], localizer: fr, onAdd: { _ in }, onRemove: { _ in })
            assertNotBlank(try render(view, name: "drives", size: CGSize(width: 640, height: 260), scheme: scheme))
        }
        let empty = DrivesSection(entries: [], addable: [], localizer: fr, onAdd: { _ in }, onRemove: { _ in })
        assertNotBlank(try render(empty, name: "drives-empty", size: CGSize(width: 640, height: 140), scheme: .light))
    }
}
