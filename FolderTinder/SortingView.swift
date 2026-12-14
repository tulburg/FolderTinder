import AppKit
import QuickLookThumbnailing
import SwiftUI

/// The keep / delete window (S-2): one item at a time, its preview, the info line, two choices.
struct SortingView: View {
    @State private var model: SortingModel
    @State private var info: ItemInfo?
    @State private var thumbnail: NSImage?
    /// The item flying into the trash can, while the Delete animation runs (req 8).
    @State private var flight: Flight?
    @State private var lidOpen = false

    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Flight: Equatable {
        let id = UUID()
        let url: URL
        let image: NSImage?
        var landed = false
    }

    init(folder: URL) {
        _model = State(initialValue: SortingModel(folder: folder))
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(model.folder.lastPathComponent)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 90)
                .frame(height: 40)
                .allowsHitTesting(false)
            if model.isDone && flight == nil {
                DoneView(kept: model.kept, deleted: model.deleted,
                         nothingNew: model.resumed && model.kept == 0 && model.deleted == 0)
            } else {
                card
                infoLine
            }
            bar
        }
        .task(id: model.current) { await loadDetails() }
    }

    // MARK: Card

    private var card: some View {
        ZStack {
            if let flight {
                FlightCard(image: flight.image, url: flight.url)
                    .modifier(FlightEffect(landed: flight.landed, reduceMotion: reduceMotion))
            } else if let url = model.current {
                PreviewView(url: url)
                    .background(.black.opacity(0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        // PreviewView leaves this corner's clicks to the button (see PassThroughQLView).
                        OpenButton(url: url) { model.error = $0 }
                            .padding(12)
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 20)
    }

    private var infoLine: some View {
        VStack(spacing: 4) {
            if let error = model.error {
                Text(error)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 8) {
                if let url = model.current, flight == nil {
                    Text(url.lastPathComponent)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let info {
                        Text(info.details)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
            }
            .font(.system(size: 12))
        }
        .frame(height: model.error == nil ? 18 : 48)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }

    // MARK: Bar

    private var bar: some View {
        HStack(spacing: 0) {
            TrashCan(lidOpen: lidOpen)
            Spacer(minLength: 12)
            HStack(spacing: 12) {
                ChoiceButton(label: "Delete", symbol: "xmark", tint: Color(red: 1, green: 0.27, blue: 0.23),
                             key: "\u{2190}", shortcut: .leftArrow, action: delete)
                ChoiceButton(label: "Keep", symbol: "checkmark", tint: Color(red: 0.19, green: 0.82, blue: 0.35),
                             key: "\u{2192}", shortcut: .rightArrow, action: keep)
            }
            .disabled(model.isDone)
            Spacer(minLength: 12)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    // MARK: Choices

    private func keep() {
        finishFlight()
        guard let undo = model.keep() else { return }
        register(undo: undo, redo: keep, name: "Keep")
    }

    private func delete() {
        finishFlight()
        guard let url = model.current else { return }
        // Taken before the move: once in the Trash the path no longer has an icon.
        let image = thumbnail ?? NSWorkspace.shared.icon(forFile: url.path)
        guard let undo = model.delete() else { return }
        register(undo: undo, redo: delete, name: "Delete")
        fly(url, image: image)
    }

    /// Lid opens, the item shrinks and flips into the can, the lid closes (D-1).
    private func fly(_ url: URL, image: NSImage?) {
        let flight = Flight(url: url, image: image)
        self.flight = flight
        withAnimation(.easeOut(duration: 0.12)) { lidOpen = true }
        withAnimation(.easeIn(duration: reduceMotion ? 0.25 : 0.45)) {
            self.flight?.landed = true
        } completion: {
            guard self.flight?.id == flight.id else { return }
            self.flight = nil
            withAnimation(.spring(duration: 0.25, bounce: 0.3)) { lidOpen = false }
        }
    }

    /// A second choice during the animation ends it at once (req 8).
    private func finishFlight() {
        guard flight != nil else { return }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            flight = nil
            lidOpen = false
        }
    }

    private func register(undo: @escaping () -> Void, redo: @escaping () -> Void, name: String) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: model) { _ in
            finishFlight()
            undo()
            undoManager.registerUndo(withTarget: model) { _ in redo() }
            undoManager.setActionName(name)
        }
        undoManager.setActionName(name)
    }

    // MARK: Details

    private func loadDetails() async {
        info = nil
        thumbnail = nil
        guard let url = model.current else { return }
        let loaded = await Task.detached(priority: .userInitiated) { ItemInfo.load(url) }.value
        guard url == model.current else { return }
        info = loaded
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: CGSize(width: 480, height: 480), scale: 2, representationTypes: .thumbnail)
        if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request),
           url == model.current {
            thumbnail = rep.nsImage
        }
    }
}

// MARK: - Pieces

/// What flies into the can: the item's thumbnail, or its icon.
private struct FlightCard: View {
    let image: NSImage?
    let url: URL

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxWidth: image.size.width >= 256 ? .infinity : 220,
                           maxHeight: image.size.height >= 256 ? .infinity : 220)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FlightEffect: ViewModifier {
    let landed: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        if reduceMotion {
            content.opacity(landed ? 0 : 1)
        } else {
            GeometryReader { geo in
                content
                    .rotation3DEffect(.degrees(landed ? 75 : 0), axis: (x: 0.2, y: 1, z: 0), perspective: 0.6)
                    .rotationEffect(.degrees(landed ? -25 : 0))
                    .scaleEffect(landed ? 0.05 : 1, anchor: .center)
                    // From the card's centre to the trash can, below the card's bottom-left corner.
                    .offset(x: landed ? -(geo.size.width / 2) + 22 : 0,
                            y: landed ? geo.size.height / 2 + 64 : 0)
                    .opacity(landed ? 0.2 : 1)
            }
        }
    }
}

private struct TrashCan: View {
    let lidOpen: Bool

    var body: some View {
        VStack(spacing: 1.5) {
            Capsule()
                .frame(width: 18, height: 2.5)
                .rotationEffect(.degrees(lidOpen ? -40 : 0), anchor: .leading)
                .offset(y: lidOpen ? -3 : 0)
            UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4)
                .strokeBorder(lineWidth: 2)
                .frame(width: 14, height: 16)
        }
        .foregroundStyle(.secondary)
        .frame(width: 44, height: 44)
        .glassCircle()
        .accessibilityLabel("Trash")
    }
}

/// Opens the item in its default app, or a folder in Finder (reqs 13-15). The window stays on it.
private struct OpenButton: View {
    let url: URL
    let onError: (String) -> Void

    private var isFolder: Bool {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return v?.isDirectory == true && v?.isPackage != true
    }

    private var help: String {
        if isFolder { return "Show in Finder" }
        guard let app = NSWorkspace.shared.urlForApplication(toOpen: url) else { return "Open" }
        let name = FileManager.default.displayName(atPath: app.path)
        return "Open in \((name as NSString).deletingPathExtension)"
    }

    var body: some View {
        Button(action: open) {
            Image(systemName: "arrow.up.forward.app")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCircle()
        .help("\(help)  \u{2318}\u{2193}")
        .keyboardShortcut(.downArrow, modifiers: .command)
        .accessibilityLabel(help)
    }

    private func open() {
        if isFolder {
            NSWorkspace.shared.open(url)
            return
        }
        NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error {
                DispatchQueue.main.async { onError(error.localizedDescription) }
            }
        }
    }
}

private struct ChoiceButton: View {
    let label: String
    let symbol: String
    let tint: Color
    let key: String
    let shortcut: KeyEquivalent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(tint, in: Circle())
                Text(label)
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.trailing, 2)
                Text(key)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
            }
            .padding(.leading, 6)
            .padding(.trailing, 8)
            .frame(height: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassCapsule()
        .keyboardShortcut(shortcut, modifiers: [])
    }
}

private struct DoneView: View {
    let kept: Int
    let deleted: Int
    /// Opened again with every item already decided before (req 16).
    let nothingNew: Bool

    var body: some View {
        VStack(spacing: 10) {
            Text("All sorted")
                .font(.system(size: 28, weight: .bold))
            Text(nothingNew ? "Nothing new since last time" : "\(kept) kept \u{00B7} \(deleted) in the Trash")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
            Button {
                NSApp.sendAction(#selector(AppDelegate.openFolder(_:)), to: nil, from: nil)
            } label: {
                Text("Open Another Folder\u{2026}")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassCapsule()
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Glass

extension View {
    /// Liquid Glass on macOS 26 and later, the ultra-thin material before (req 12).
    @ViewBuilder func glassCapsule() -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.interactive(), in: .capsule)
        } else {
            background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
        }
    }

    @ViewBuilder func glassCircle() -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: .circle)
        } else {
            background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.15)))
        }
    }
}
