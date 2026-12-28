import Foundation
import AppKit
import CoreGraphics

// MARK: - Overlay View

final class PetOverlayView: NSView {
    var currentPose = PetPose()
    var currentSpec = kPetCatalog[0]
    var petScale: Double = 0.92
    var customAvatar: CGImage? = nil

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        // Anchor pet paws slightly below vertical center so ears/bubbles never clip
        let center = CGPoint(x: bounds.midX, y: bounds.height * 0.28)
        drawPet(
            in: ctx,
            pose: currentPose,
            spec: currentSpec,
            center: center,
            scale: petScale,
            outlineWidth: 4.5,
            customAvatar: customAvatar
        )
    }
}

// MARK: - App Delegate

final class NekoCursorAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var overlayWindow: NSWindow!
    private var overlayView: PetOverlayView!

    private let brain = PetBrain(x: 500, y: 400)
    private let audio = PetAudioEngine()

    private var timer: Timer?
    private var lastTick = CFAbsoluteTimeGetCurrent()
    private var globalMonitor: Any?
    private var scrollCooldown = 0.0

    // Settings
    private var selectedPetId: String = UserDefaults.standard.string(forKey: "petId") ?? "black" {
        didSet { UserDefaults.standard.set(selectedPetId, forKey: "petId") }
    }
    private var sizeScale: Double = {
        let v = UserDefaults.standard.double(forKey: "sizeScale")
        return v > 0.2 ? v : 1.0
    }() {
        didSet { UserDefaults.standard.set(sizeScale, forKey: "sizeScale") }
    }
    private var besideCursor: Bool = {
        if UserDefaults.standard.object(forKey: "besideCursor") == nil { return true }
        return UserDefaults.standard.bool(forKey: "besideCursor")
    }() {
        didSet { UserDefaults.standard.set(besideCursor, forKey: "besideCursor") }
    }
    private var soundEnabled: Bool = {
        if UserDefaults.standard.object(forKey: "soundEnabled") == nil { return true }
        return UserDefaults.standard.bool(forKey: "soundEnabled")
    }() {
        didSet {
            UserDefaults.standard.set(soundEnabled, forKey: "soundEnabled")
            audio.enabled = soundEnabled
        }
    }
    private var paused = false
    private var customAvatar: CGImage? = nil

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        audio.enabled = soundEnabled

        let mouse = NSEvent.mouseLocation
        brain.x = Double(mouse.x)
        brain.y = Double(mouse.y)
        brain.tx = brain.x
        brain.ty = brain.y

        brain.onSound = { [weak self] kind in
            guard let self else { return }
            self.audio.play(kind, pitch: petSpec(for: self.selectedPetId).pitch)
        }

        setupOverlayWindow()
        setupStatusBar()
        setupEventMonitors()
        startLoop()

        // Cute greeting meow on launch!
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.brain.trigger(.meow)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        if let m = globalMonitor { NSEvent.removeMonitor(m) }
    }

    private func windowSizeForCurrentScale() -> CGFloat {
        CGFloat(ceil(220.0 * sizeScale))
    }

    private func setupOverlayWindow() {
        let dim = windowSizeForCurrentScale()
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: dim, height: dim),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        win.isReleasedWhenClosed = false

        let view = PetOverlayView(frame: NSRect(x: 0, y: 0, width: dim, height: dim))
        view.currentSpec = petSpec(for: selectedPetId)
        view.petScale = 0.85 * sizeScale
        win.contentView = view
        win.orderFrontRegardless()

        self.overlayWindow = win
        self.overlayView = view
    }

    private func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 20, height: 20)
        let img = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let path = CGMutablePath()
            // Crisp minimal cat head silhouette template icon
            path.move(to: CGPoint(x: 3.5, y: 17.0))
            path.addLine(to: CGPoint(x: 7.5, y: 12.8))
            path.addQuadCurve(to: CGPoint(x: 12.5, y: 12.8), control: CGPoint(x: 10.0, y: 13.4))
            path.addLine(to: CGPoint(x: 16.5, y: 17.0))
            path.addLine(to: CGPoint(x: 17.2, y: 8.5))
            path.addQuadCurve(to: CGPoint(x: 10.0, y: 3.0), control: CGPoint(x: 17.0, y: 3.2))
            path.addQuadCurve(to: CGPoint(x: 2.8, y: 8.5), control: CGPoint(x: 3.0, y: 3.2))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillPath()

            // Clear eye cutouts
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: CGRect(x: 5.8, y: 7.2, width: 2.8, height: 2.8))
            ctx.fillEllipse(in: CGRect(x: 11.4, y: 7.2, width: 2.8, height: 2.8))
            return true
        }
        img.isTemplate = true
        return img
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = statusItem.button {
            btn.image = makeMenuBarIcon()
            btn.toolTip = "NekoCursor"
        }
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        let titleItem = NSMenuItem(title: "NekoCursor · 桌面猫猫", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        menu.addItem(.separator())

        // Pause / Resume
        let pauseItem = NSMenuItem(title: paused ? "恢复显示 (Resume)" : "暂停隐藏 (Pause)", action: #selector(togglePause), keyEquivalent: "p")
        pauseItem.target = self
        menu.addItem(pauseItem)

        // Pet / Coat Submenu
        let petSub = NSMenu()
        for spec in kPetCatalog {
            let item = NSMenuItem(title: "\(spec.name) (\(spec.enName))", action: #selector(selectPet(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = spec.id
            item.state = (spec.id == selectedPetId) ? .on : .off
            petSub.addItem(item)
        }
        let petMenu = NSMenuItem(title: "选择宠物 · \(petSpec(for: selectedPetId).name)", action: nil, keyEquivalent: "")
        petMenu.submenu = petSub
        menu.addItem(petMenu)

        // Size Submenu
        let sizeSub = NSMenu()
        let sizes: [(String, Double)] = [("小号 (Small)", 0.65), ("标准 (Normal)", 1.0), ("大号 (Large)", 1.35), ("超大 (Giant)", 1.75)]
        for (lbl, val) in sizes {
            let item = NSMenuItem(title: lbl, action: #selector(selectSize(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = val
            item.state = abs(sizeScale - val) < 0.05 ? .on : .off
            sizeSub.addItem(item)
        }
        let sizeMenu = NSMenuItem(title: "调整大小 (Size)", action: nil, keyEquivalent: "")
        sizeMenu.submenu = sizeSub
        menu.addItem(sizeMenu)

        // Follow Offset Mode
        let offsetItem = NSMenuItem(title: "紧贴光标旁跟随（不遮挡点击）", action: #selector(toggleBesideCursor), keyEquivalent: "")
        offsetItem.target = self
        offsetItem.state = besideCursor ? .on : .off
        menu.addItem(offsetItem)

        // Sound Toggle
        let soundItem = NSMenuItem(title: "音效开关 (Sound)", action: #selector(toggleSound), keyEquivalent: "m")
        soundItem.target = self
        soundItem.state = soundEnabled ? .on : .off
        menu.addItem(soundItem)

        menu.addItem(.separator())

        // Custom Avatar
        let avatarItem = NSMenuItem(title: customAvatar == nil ? "自定义头像贴纸..." : "更换自定义头像...", action: #selector(pickCustomAvatar), keyEquivalent: "")
        avatarItem.target = self
        menu.addItem(avatarItem)
        if customAvatar != nil {
            let clearItem = NSMenuItem(title: "清除自定义头像", action: #selector(clearCustomAvatar), keyEquivalent: "")
            clearItem.target = self
            menu.addItem(clearItem)
        }

        // Actions Submenu
        let actSub = NSMenu()
        let acts: [(String, ClipID)] = [
            ("喵喵叫 (Meow)", .meow),
            ("伸懒腰 (Stretch)", .stretch),
            ("呼噜蹭 (Purr)", .purr),
            ("翻滚 (Roll)", .roll),
            ("双爪扑 (Pounce)", .pounce),
            ("转晕倒 (Dizzy)", .dizzy),
            ("加载中 (Loading)", .loading),
            ("打个盹 (Nap)", .sleep),
        ]
        for (lbl, cid) in acts {
            let item = NSMenuItem(title: lbl, action: #selector(triggerAction(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = cid.rawValue
            actSub.addItem(item)
        }
        let actMenu = NSMenuItem(title: "互动动作 (Actions)", action: nil, keyEquivalent: "")
        actMenu.submenu = actSub
        menu.addItem(actMenu)

        menu.addItem(.separator())

        let webItem = NSMenuItem(title: "打开在线 Playground", action: #selector(openPlayground), keyEquivalent: "")
        webItem.target = self
        menu.addItem(webItem)

        let quitItem = NSMenuItem(title: "退出 NekoCursor", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func setupEventMonitors() {
        let mask: NSEvent.EventTypeMask = [
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
            .leftMouseDragged, .leftMouseUp, .scrollWheel
        ]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] ev in
            guard let self, !self.paused else { return }
            DispatchQueue.main.async {
                switch ev.type {
                case .leftMouseDown:
                    self.brain.trigger(.pawLeft)
                case .rightMouseDown:
                    self.brain.trigger(.pawRight)
                case .otherMouseDown:
                    self.brain.trigger(.pounce)
                case .leftMouseDragged:
                    self.brain.dragging = true
                case .leftMouseUp:
                    self.brain.dragging = false
                case .scrollWheel:
                    if self.scrollCooldown <= 0 && (abs(ev.scrollingDeltaY) > 6 || abs(ev.scrollingDeltaX) > 6) {
                        self.brain.trigger(.roll)
                        self.scrollCooldown = 0.85
                    }
                default:
                    break
                }
            }
        }
    }

    private func startLoop() {
        lastTick = CFAbsoluteTimeGetCurrent()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = CFAbsoluteTimeGetCurrent()
        let dt = clamp(now - lastTick, 0.001, 0.05)
        lastTick = now
        if scrollCooldown > 0 { scrollCooldown -= dt }
        if paused { return }

        let mouse = NSEvent.mouseLocation
        let ox = besideCursor ? 28.0 * sizeScale : 0.0
        let oy = besideCursor ? -32.0 * sizeScale : -12.0 * sizeScale
        brain.setTarget(x: Double(mouse.x), y: Double(mouse.y), offsetX: ox, offsetY: oy, dt: dt)

        let pose = brain.update(dt: dt)
        let dim = windowSizeForCurrentScale()
        let originX = CGFloat(brain.x) - dim / 2.0
        let originY = CGFloat(brain.y) - dim * 0.28

        overlayWindow.setFrame(NSRect(x: originX, y: originY, width: dim, height: dim), display: false)
        overlayView.currentPose = pose
        overlayView.currentSpec = petSpec(for: selectedPetId)
        overlayView.petScale = 0.85 * sizeScale
        overlayView.customAvatar = customAvatar
        overlayView.needsDisplay = true
    }

    // MARK: - Menu Actions

    @objc private func togglePause() {
        paused.toggle()
        if paused {
            overlayWindow.orderOut(nil)
        } else {
            overlayWindow.orderFrontRegardless()
            brain.trigger(.wakeUp)
        }
        rebuildMenu()
    }

    @objc private func selectPet(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String {
            selectedPetId = id
            brain.trigger(.meow)
            rebuildMenu()
        }
    }

    @objc private func selectSize(_ sender: NSMenuItem) {
        if let val = sender.representedObject as? Double {
            sizeScale = val
            rebuildMenu()
        }
    }

    @objc private func toggleBesideCursor() {
        besideCursor.toggle()
        rebuildMenu()
    }

    @objc private func toggleSound() {
        soundEnabled.toggle()
        if soundEnabled { audio.play("chirp", pitch: petSpec(for: selectedPetId).pitch) }
        rebuildMenu()
    }

    @objc private func pickCustomAvatar() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "选择头像图片"
        panel.allowedContentTypes = [.png, .jpeg, .webP, .gif]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) {
            var rect = CGRect(origin: .zero, size: img.size)
            if let cg = img.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
                customAvatar = cg
                brain.trigger(.meow)
                rebuildMenu()
            }
        }
    }

    @objc private func clearCustomAvatar() {
        customAvatar = nil
        rebuildMenu()
    }

    @objc private func triggerAction(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let cid = ClipID(rawValue: raw) {
            brain.trigger(cid)
        }
    }

    @objc private func openPlayground() {
        if let url = URL(string: "https://cklxx.github.io/neko-cursor/") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

// MARK: - Headless Snapshot / App Icon Generator (for Build & Visual QA)

func writePNG(_ image: CGImage, to path: String) -> Bool {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else { return false }
    do {
        try data.write(to: URL(fileURLWithPath: path))
        return true
    } catch {
        fputs("Failed to write PNG: \(error)\n", stderr)
        return false
    }
}

func renderShowcaseSnapshot(to path: String) {
    let w = 1280, h = 720
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return }

    // Warm stone backdrop
    ctx.setFillColor(RGBA(hex: 0xEAEAE7).cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

    // Hero warm amber mat + sitting black cat on the left
    ctx.setFillColor(RGBA(hex: 0xE2B249).cgColor)
    ctx.fillEllipse(in: CGRect(x: 75, y: 215, width: 390, height: 146))
    var heroPose = evalClip(.sit, uRaw: 0.25)
    heroPose.rootYaw = -0.32
    drawPet(in: ctx, pose: heroPose, spec: petSpec(for: "black"), center: CGPoint(x: 270, y: 286), scale: 3.05)

    // Minimal crisp brand wordmark below hero mat
    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 42, weight: .heavy),
        .foregroundColor: NSColor(srgbRed: 0.06, green: 0.06, blue: 0.07, alpha: 1),
    ]
    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 18, weight: .medium),
        .foregroundColor: NSColor(srgbRed: 0.36, green: 0.36, blue: 0.34, alpha: 1),
    ]
    let titleStr = "NekoCursor" as NSString
    let ts = titleStr.size(withAttributes: titleAttrs)
    titleStr.draw(at: CGPoint(x: 270 - ts.width / 2, y: 120), withAttributes: titleAttrs)

    let subStr = "macOS Native · Web Playground · 9 Pets · MIT" as NSString
    let ss = subStr.size(withAttributes: subAttrs)
    subStr.draw(at: CGPoint(x: 270 - ss.width / 2, y: 88), withAttributes: subAttrs)
    NSGraphicsContext.restoreGraphicsState()

    // 3x3 grid of ALL 9 pets in varied expressive actions on the right!
    let poses: [(ClipID, Double, Double, Double)] = [
        (.walk, 0.35, -1.1, 0),
        (.meow, 0.45, -0.25, -8),
        (.pawLeft, 0.35, 0.3, 0),
        (.purr, 0.30, -0.2, -6),
        (.loading, 0.25, -0.2, 0),
        (.sleep, 0.20, 0.4, 8),
        (.pounce, 0.40, -0.3, -4),
        (.stretch, 0.50, -1.0, 4),
        (.dizzy, 0.60, 0.1, 14),
    ]

    for (idx, spec) in kPetCatalog.enumerated() {
        let col = idx % 3
        let row = idx / 3
        let cx = 635.0 + Double(col) * 235.0
        let cy = 505.0 - Double(row) * 212.0

        // Soft card circle behind each pet
        ctx.setFillColor(RGBA(hex: 0xF7F7F4).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - 84, y: cy - 42, width: 168, height: 168))

        let (cid, u, yaw, dy) = poses[idx]
        var p = evalClip(cid, uRaw: u)
        p.rootYaw += yaw
        drawPet(in: ctx, pose: p, spec: spec, center: CGPoint(x: cx, y: cy + dy), scale: 1.44)
    }

    if let cg = ctx.makeImage(), writePNG(cg, to: path) {
        print("Saved native Swift showcase snapshot to \(path)")
    }
}

func renderAppIconPNG(to path: String, size dim: Int = 1024) {
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil, width: dim, height: dim, bitsPerComponent: 8, bytesPerRow: 0,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return }

    // Squircle warm amber backdrop
    let pad = CGFloat(dim) * 0.08
    let rect = CGRect(x: pad, y: pad, width: CGFloat(dim) - pad * 2, height: CGFloat(dim) - pad * 2)
    let bg = CGPath(roundedRect: rect, cornerWidth: CGFloat(dim) * 0.21, cornerHeight: CGFloat(dim) * 0.21, transform: nil)
    ctx.addPath(bg)
    ctx.setFillColor(RGBA(hex: 0xEAB73C).cgColor)
    ctx.fillPath()

    var p = evalClip(.sit, uRaw: 0.22)
    p.rootYaw = -0.22
    drawPet(
        in: ctx,
        pose: p,
        spec: petSpec(for: "black"),
        center: CGPoint(x: Double(dim) * 0.52, y: Double(dim) * 0.24),
        scale: Double(dim) / 145.0,
        outlineWidth: 5.2
    )

    if let cg = ctx.makeImage(), writePNG(cg, to: path) {
        print("Saved app icon PNG to \(path)")
    }
}

// MARK: - Entry Point

let args = CommandLine.arguments
if let idx = args.firstIndex(of: "--snapshot"), idx + 1 < args.count {
    _ = NSApplication.shared
    renderShowcaseSnapshot(to: args[idx + 1])
    exit(0)
}
if let idx = args.firstIndex(of: "--icon"), idx + 1 < args.count {
    _ = NSApplication.shared
    renderAppIconPNG(to: args[idx + 1])
    exit(0)
}

let app = NSApplication.shared
let delegate = NekoCursorAppDelegate()
app.delegate = delegate
app.run()
