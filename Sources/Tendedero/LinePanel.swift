import AppKit

/// A transparent strip along the top of the screen that floats over every
/// app and every Space except full screen ones, never takes focus, and lets clicks pass through
/// everywhere except over the photos.
final class LinePanel: NSPanel {
    init(content: NSView) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        // Every Space, full screen ones included. Whether the line comes down
        // over a full screen app is up to the user, see FullScreen.showLineOver.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isMovable = false
        becomesKeyOnlyIfNeeded = true
        ignoresMouseEvents = true
        contentView = content
    }

    /// Two-finger swipes and the scroll wheel, for moving along a long line.
    var onScroll: ((NSEvent) -> Void)?

    /// Where an enlarged note's words are, in the panel's flipped
    /// coordinates: over them, the wheel scrolls the words, not the line.
    var textScrollRect: CGRect?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, let onScroll {
            let local = event.locationInWindow
            let flipped = CGPoint(x: local.x, y: frame.height - local.y)
            if takesKeyboard || textScrollRect?.contains(flipped) == true {
                super.sendEvent(event)
            } else {
                onScroll(event)
            }
        } else {
            super.sendEvent(event)
        }
    }

    /// The keyboard is borrowed only while a note is being edited on the
    /// line, the way the search field borrows it.
    var takesKeyboard = false

    override var canBecomeKey: Bool { takesKeyboard }
    override var canBecomeMain: Bool { false }

    /// The line hangs on the screen you are using, which is the one with the
    /// pointer: that is where you just took the screenshot.
    static func screenUnderPointer() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens.first
    }

    /// Extra height below the usual strip, while a card is enlarged in
    /// place and needs room to grow downwards without moving its clip.
    var extraHeight: CGFloat = 0

    func setExtraHeight(_ extra: CGFloat) {
        let clamped = max(0, extra)
        guard clamped != extraHeight else { return }
        extraHeight = clamped
        guard frame.height > 0 else { return }
        let top = frame.maxY
        let height = Layout.panelHeight + extraHeight
        let target = NSRect(x: frame.minX, y: top - height, width: frame.width, height: height)
        // Grow with the card's own expansion, so the strip never jumps
        // ahead of the card it is making room for.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.32
            animator().setFrame(target, display: true)
        }
    }

    func placeOnScreen(_ screen: NSScreen? = nil) {
        guard let visible = (screen ?? LinePanel.screenUnderPointer())?.visibleFrame else { return }
        let height = Layout.panelHeight + extraHeight
        let target = NSRect(x: visible.minX, y: visible.maxY - height,
                            width: visible.width, height: height)
        if frame != target { setFrame(target, display: true) }
    }
}
