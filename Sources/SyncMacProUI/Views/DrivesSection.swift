import AppKit
import SwiftUI
import SyncKit

/// 1.9.0 : la section « Disques externes » de Connexions, sans état (rendue par les tests).
@MainActor
struct DrivesSection: View {
    let entries: [DriveEntry]
    let addable: [MountedDrive]
    let localizer: Localizer
    let onAdd: (MountedDrive) -> Void
    let onRemove: (DriveEntry) -> Void

    private var l: Localizer { localizer }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(l.text("drives.title")).font(.title3.bold())
                Spacer()
                Menu {
                    if addable.isEmpty { Text(l.text("drives.add.none")) }
                    ForEach(addable) { drive in
                        Button(Self.addLabel(drive, localizer: l)) { onAdd(drive) }
                    }
                } label: {
                    Label(l.text("drives.add"), systemImage: "plus")
                }
                .fixedSize()
            }
            Text(l.text("drives.help")).font(.caption).foregroundStyle(.secondary)
            if entries.isEmpty {
                Text(l.text("drives.empty")).foregroundStyle(.secondary).padding(.vertical, 8)
            }
            ForEach(entries) { entry in row(entry) }
        }
    }

    static func addLabel(_ drive: MountedDrive, localizer l: Localizer) -> String {
        [drive.name, drive.format, drive.freeBytes.map { l.format("drives.free", l.bytes($0)) }].compactMap { $0 }.joined(separator: " · ")
    }

    /// « Branché · ExFAT · 1,3 To libres sur 2 To » ou « Débranché ».
    static func stateLine(_ entry: DriveEntry, localizer l: Localizer) -> String {
        guard let drive = entry.mounted else { return l.text("drives.unplugged") }
        var parts = [l.text("drives.plugged")]
        if let format = drive.format { parts.append(format) }
        if let free = drive.freeBytes, let total = drive.totalBytes {
            parts.append(l.format("drives.space", l.bytes(free), l.bytes(total)))
        }
        return parts.joined(separator: " · ")
    }

    private func row(_ entry: DriveEntry) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: entry.mounted == nil ? "externaldrive.badge.xmark" : "externaldrive.fill")
                .font(.title2).foregroundStyle(entry.mounted == nil ? Color.secondary : Color.accentColor).frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).font(.headline)
                Text(Self.stateLine(entry, localizer: l)).font(.caption).foregroundStyle(.secondary)
                Text(entry.taskNames.isEmpty ? l.text("drives.unused") : l.format("drives.usedBy", entry.taskNames.joined(separator: ", ")))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            if let drive = entry.mounted {
                Button(l.text("details.finder")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: drive.rootPath)]) }
            }
            Button(role: .destructive) { onRemove(entry) } label: { Image(systemName: "minus.circle") }
                .help(l.text("drives.remove"))
        }
        .controlSize(.small)
        .padding(12)
        .glassCard(cornerRadius: 14)
        .accessibilityElement(children: .contain)
    }
}
