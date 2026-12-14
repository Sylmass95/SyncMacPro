import Foundation
import Observation
import SyncKit

/// 1.9.0 : un disque externe retenu par SyncMacPro, par l'identifiant de son volume (un disque renommé reste reconnu).
public struct KnownDrive: Codable, Equatable, Sendable {
    public var uuid: String
    public var name: String

    public init(uuid: String, name: String) {
        self.uuid = uuid
        self.name = name
    }
}

/// Un disque externe branché.
public struct MountedDrive: Equatable, Sendable, Identifiable {
    public var uuid: String
    public var name: String
    public var rootPath: String
    /// « ExFAT », « APFS »…
    public var format: String?
    public var freeBytes: Int64?
    public var totalBytes: Int64?
    public var id: String { uuid }

    public init(uuid: String, name: String, rootPath: String, format: String? = nil, freeBytes: Int64? = nil, totalBytes: Int64? = nil) {
        self.uuid = uuid
        self.name = name
        self.rootPath = rootPath
        self.format = format
        self.freeBytes = freeBytes
        self.totalBytes = totalBytes
    }

    /// Disques externes montés sous /Volumes (ni le disque interne, ni un partage réseau, ni un volume caché).
    public static func scan() -> [MountedDrive] {
        let keys: [URLResourceKey] = [
            .volumeUUIDStringKey, .volumeNameKey, .volumeIsInternalKey, .volumeIsLocalKey, .volumeIsEjectableKey,
            .volumeLocalizedFormatDescriptionKey, .volumeAvailableCapacityKey, .volumeTotalCapacityKey,
        ]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url in
            guard url.path.hasPrefix("/Volumes/"), let values = try? url.resourceValues(forKeys: Set(keys)),
                  let uuid = values.volumeUUIDString else { return nil }
            let info = VolumeInfo(uuid: uuid, name: values.volumeName ?? url.lastPathComponent, rootPath: url.path,
                                  isInternal: values.volumeIsInternal ?? true, isNetwork: !(values.volumeIsLocal ?? true),
                                  isEjectable: values.volumeIsEjectable ?? false)
            guard info.isRemovable else { return nil }
            return MountedDrive(uuid: uuid, name: info.name, rootPath: url.path, format: values.volumeLocalizedFormatDescription,
                                freeBytes: values.volumeAvailableCapacity.map(Int64.init), totalBytes: values.volumeTotalCapacity.map(Int64.init))
        }
    }
}

/// Une ligne de la section « Disques externes » de Connexions.
public struct DriveEntry: Equatable, Sendable, Identifiable {
    public var uuid: String
    public var name: String
    /// `nil` : débranché.
    public var mounted: MountedDrive?
    /// Tâches liées à ce disque.
    public var taskNames: [String]
    /// Ajouté dans Connexions (sinon : connu seulement par ses tâches).
    public var saved: Bool
    public var id: String { uuid }
}

/// Les disques connus : ajoutés dans Connexions, ou utilisés par une tâche ; sans vue ni stockage.
public enum DriveCatalog {
    public static func entries(known: [KnownDrive], tasks: [SyncTask], mounted: [MountedDrive]) -> [DriveEntry] {
        var entries: [DriveEntry] = []
        func entry(_ uuid: String, name: String) -> Int {
            if let index = entries.firstIndex(where: { $0.uuid == uuid }) { return index }
            let plugged = mounted.first { $0.uuid == uuid }
            entries.append(DriveEntry(uuid: uuid, name: plugged?.name ?? name, mounted: plugged, taskNames: [], saved: false))
            return entries.count - 1
        }
        for drive in known { entries[entry(drive.uuid, name: drive.name)].saved = true }
        for task in tasks {
            guard let drive = task.removableDrive else { continue }
            entries[entry(drive.volumeUUID, name: drive.volumeName)].taskNames.append(task.name)
        }
        return entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Disques branchés qui ne sont pas encore connus.
    public static func addable(mounted: [MountedDrive], known: [KnownDrive], tasks: [SyncTask]) -> [MountedDrive] {
        let used = Set(known.map(\.uuid)).union(tasks.compactMap { $0.removableDrive?.volumeUUID })
        return mounted.filter { !used.contains($0.uuid) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Tâches qui empêchent d'oublier ce disque.
    public static func blockingTasks(uuid: String, tasks: [SyncTask]) -> [String] {
        tasks.filter { $0.removableDrive?.volumeUUID == uuid }.map(\.name)
    }
}

/// Les disques externes de Connexions, retenus par l'app (l'agent reconnaît déjà les disques des tâches).
@MainActor
@Observable
public final class DriveLibrary {
    public static let shared = DriveLibrary()
    static let key = "knownDrives"

    public private(set) var entries: [DriveEntry] = []
    public private(set) var addable: [MountedDrive] = []
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored private let scan: () -> [MountedDrive]
    @ObservationIgnored private var tasks: [SyncTask] = []

    public init(defaults: UserDefaults = .standard, scan: @escaping () -> [MountedDrive] = MountedDrive.scan) {
        self.defaults = defaults
        self.scan = scan
    }

    var known: [KnownDrive] {
        get { defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([KnownDrive].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.key) }
    }

    /// Relit les disques branchés ; le nom d'un disque connu suit celui de son volume.
    public func refresh(tasks: [SyncTask]) {
        self.tasks = tasks
        let mounted = scan()
        var known = self.known
        for index in known.indices {
            if let plugged = mounted.first(where: { $0.uuid == known[index].uuid }) { known[index].name = plugged.name }
        }
        if known != self.known { self.known = known }
        entries = DriveCatalog.entries(known: known, tasks: tasks, mounted: mounted)
        addable = DriveCatalog.addable(mounted: mounted, known: known, tasks: tasks)
    }

    public func add(_ drive: MountedDrive) {
        guard !known.contains(where: { $0.uuid == drive.uuid }) else { return }
        known.append(KnownDrive(uuid: drive.uuid, name: drive.name))
        refresh(tasks: tasks)
    }

    /// Oublie le disque ; renvoie les tâches qui l'en empêchent (vide : c'est fait). Rien n'est effacé sur le disque.
    @discardableResult
    public func remove(uuid: String, tasks: [SyncTask]) -> [String] {
        let blocking = DriveCatalog.blockingTasks(uuid: uuid, tasks: tasks)
        guard blocking.isEmpty else { return blocking }
        known.removeAll { $0.uuid == uuid }
        refresh(tasks: tasks)
        return []
    }
}
