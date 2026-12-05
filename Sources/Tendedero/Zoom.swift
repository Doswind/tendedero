import AppKit

/// A closer look without clicking: resting the pointer on a card lets
/// that same card down on a lengthened cord, below its neighbours, where
/// it enlarges downwards without covering them. Moving away raises and
/// restores it. The line's panel grows downwards while a card is enlarged,
/// so the bigger card has room without covering the middle of the screen.
@MainActor
final class Zoom {
    /// Zoom on hover, from the menu bar. Off until chosen.
    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "zoomOn") }
        set { UserDefaults.standard.set(newValue, forKey: "zoomOn") }
    }

    /// How long the pointer rests on a card before it starts expanding.
    /// Barely a pause, so the card itself seems to answer the pointer;
    /// the expansion animation does the rest.
    private static let delay: TimeInterval = 0.12
    /// Crossing the gap between two cards does not restore it at once.
    private static let grace: TimeInterval = 0.15
    private static let maxSize = CGSize(width: 720, height: 560)
    /// A note opens this wide at most: room for its words at reading size.
    private static let noteWidth: CGFloat = 640
    /// Room under the enlarged card for its shadow and the Copied label.
    private static let shadowRoom: CGFloat = 36

    private var shownID: UUID?
    private var shownThumb: NSImage?
    /// The last note height measured, so the file is not re-read and
    /// re-measured on every tick while a note is enlarged.
    private var noteFit: (url: URL, modified: Date?, width: CGFloat, height: CGFloat)?
    private var candidate: UUID?
    private var candidateSince = Date.distantPast
    private var lostSince: Date?

    /// Called many times a second with the card under the pointer, if any.
    /// Returns how much taller the line's panel needs to be right now.
    func update(_ item: Pegged?, on screen: NSScreen?, line: Line) -> CGFloat {
        let now = Date()
        guard let item, let screen else {
            candidate = nil
            guard shownID != nil else { return 0 }
            let since = lostSince ?? now
            lostSince = since
            if now.timeIntervalSince(since) >= Self.grace { hide(line: line) }
            return extraHeight(for: line)
        }
        lostSince = nil
        if let shown = shownID {
            // Still the same card: keep it enlarged, following thumbnail reloads.
            if shown == item.id { return show(item, on: screen, line: line) }
            // Another card: restore this one and wait again, as for the first.
            hide(line: line)
        }
        if candidate != item.id {
            candidate = item.id
            candidateSince = now
        } else if now.timeIntervalSince(candidateSince) >= Self.delay {
            return show(item, on: screen, line: line)
        }
        return extraHeight(for: line)
    }

    func hide(line: Line) {
        candidate = nil
        lostSince = nil
        shownID = nil
        shownThumb = nil
        line.setZoomed(nil)
    }

    /// Enlarge at once, for Edit: no waiting for the pointer to rest.
    func showNow(_ item: Pegged, on screen: NSScreen, line: Line) -> CGFloat {
        candidate = item.id
        return show(item, on: screen, line: line)
    }

    private func show(_ item: Pegged, on screen: NSScreen, line: Line) -> CGFloat {
        let normalPhoto = PeggedView.photoSize(for: item.thumb.size)
        guard normalPhoto.width > 0, normalPhoto.height > 0 else { hide(line: line); return 0 }
        let visible = screen.visibleFrame
        // Let down far enough that the enlarged card's top clears the
        // bottom of the tallest card still hanging on the line.
        let drop = Layout.photoMaxHeight + 40
        let room = CGSize(width: min(Self.maxSize.width, visible.width - 32) - Frame.inset * 2,
                          height: min(Self.maxSize.height, visible.height - 80 - drop) - Frame.inset * 2)
        guard room.width > normalPhoto.width, room.height > normalPhoto.height else { hide(line: line); return 0 }

        let size: CGSize
        if isText(item.url) {
            // A note takes the size its words need at reading size, and
            // scrolls past the cap.
            let width = min(Self.noteWidth, room.width)
            let modified = Note.modificationDate(item.url)
            let fitted: CGFloat
            if let noteFit, noteFit.url == item.url, noteFit.modified == modified, noteFit.width == width {
                fitted = noteFit.height
            } else {
                fitted = Note.editorHeight(item.url, width: width)
                noteFit = (item.url, modified, width, fitted)
            }
            size = CGSize(width: width,
                          height: min(max(fitted, normalPhoto.height * 1.6), room.height))
        } else {
            let scale = min(room.width / normalPhoto.width, room.height / normalPhoto.height)
            guard scale > 1.25 else { hide(line: line); return 0 }
            size = CGSize(width: normalPhoto.width * scale, height: normalPhoto.height * scale)
        }
        let scale = size.height / normalPhoto.height

        if item.id != shownID || item.thumb !== shownThumb || line.zoomSize != size || line.zoomDrop != drop {
            // Drawn again at the larger size, so it stays sharp. A note is
            // drawn live by PeggedView and does not need this copy.
            let pixels = Int(max(size.width, size.height) * screen.backingScaleFactor)
            let image = makeThumbnail(item.url, maxPixels: pixels) ?? item.thumb
            line.setZoomed(item.id, scale: scale, drop: drop, size: size, thumb: image)
            shownID = item.id
            shownThumb = item.thumb
        }
        return extraHeight(for: line)
    }

    private func extraHeight(for line: Line) -> CGFloat {
        guard let id = line.zoomedID,
              let item = line.items.first(where: { $0.id == id && !$0.falling }) else { return 0 }
        let normal = PeggedView.cardSize(for: item.thumb.size)
        let grown = (line.zoomSize?.height ?? normal.height * line.zoomScale) + Frame.inset * 2
        return max(0, line.zoomDrop + grown - normal.height + Self.shadowRoom)
    }
}
