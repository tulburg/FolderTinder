import AppKit
import Quartz
import SwiftUI
import UniformTypeIdentifiers

/// Shows one item (S-3): Quick Look for files it can preview, a large Finder icon and the
/// name for folders and everything else.
struct PreviewView: View {
    let url: URL

    var body: some View {
        if isFolder(url) || !quickLookCanPreview(url) {
            IconPreview(url: url)
        } else {
            QuickLookPreview(url: url)
        }
    }

    /// Types Quick Look shows as content. Anything else would only get Quick Look's generic
    /// icon with no name, so those show the icon and name ourselves (S-3 req 3).
    private func quickLookCanPreview(_ url: URL) -> Bool {
        guard let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType else { return false }
        let previewable: [UTType] = [
            .image, .pdf, .audiovisualContent, .text, .rtf, .font, .threeDContent,
            .presentation, .spreadsheet, .compositeContent,
        ]
        if previewable.contains(where: { type.conforms(to: $0) }) { return true }
        return type.identifier.hasPrefix("com.apple.iwork") || type.identifier.hasPrefix("org.openxmlformats")
            || type.identifier.hasPrefix("com.microsoft")
    }

    private func isFolder(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && values?.isPackage != true
    }
}

private struct IconPreview: View {
    let url: URL

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 180, height: 180)
            Text(url.lastPathComponent)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One QLPreviewView is kept and its item swapped, so moving to the next file does not flash.
private struct QuickLookPreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = PassThroughQLView(frame: .zero, style: .normal)!
        view.autostarts = false
        // SwiftUI clipping doesn't reach an AppKit view: round the card on its layer.
        view.wantsLayer = true
        view.layer?.cornerRadius = 18
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        view.shouldCloseWithWindow = true
        view.previewItem = url as NSURL
        return view
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        if (view.previewItem as? NSURL) as URL? != url {
            view.previewItem = url as NSURL
        }
    }

    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) {
        // Closing a Quick Look view that has already left its window trips a Quick Look
        // assertion (it happened when Start Over or Open Another Folder replaced the window's
        // content). Out of a window, just let go of the item.
        if view.window != nil {
            view.close()
        } else {
            view.previewItem = nil
        }
    }
}

/// Quick Look is an AppKit view, so it takes clicks above any SwiftUI drawn over it.
/// It lets clicks in its top-right corner through to the Open button there (S-2 req 13).
private final class PassThroughQLView: QLPreviewView {
    static let corner: CGFloat = 60

    private func inCorner(_ point: NSPoint) -> Bool {
        let p = convert(point, from: superview)
        let top = isFlipped ? p.y < Self.corner : p.y > bounds.height - Self.corner
        return p.x > bounds.width - Self.corner && top
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        inCorner(point) ? nil : super.hitTest(point)
    }
}
