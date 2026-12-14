import SwiftUI
import SyncKit

/// 1.8.16 : l'heure des textes relatifs (« débranché depuis 4 j », « ce soir 21:30 »). Une vue construite une seule fois
/// (barre de menus, miniature) gardait l'heure de sa création : celle du lancement de l'app.
public enum LiveClock {
    /// Rafraîchissement, comme le tableau de bord.
    public static let refresh: TimeInterval = 30

    public static func text(localizer: Localizer, at date: Date) -> CardText { CardText(localizer: localizer, now: date) }
}

/// Le panneau de la barre de menus, à l'heure.
public struct LiveMenuBarPanel: View {
    let model: AgentModel
    let localizer: Localizer
    let onOpen: () -> Void
    let onQuit: () -> Void

    public init(model: AgentModel, localizer: Localizer, onOpen: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.model = model
        self.localizer = localizer
        self.onOpen = onOpen
        self.onQuit = onQuit
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: LiveClock.refresh)) { context in
            MenuBarPanel(model: model, text: LiveClock.text(localizer: localizer, at: context.date), onOpen: onOpen, onQuit: onQuit)
        }
    }
}
