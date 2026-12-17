import AppKit
import SwiftUI
import WololoKit

/// The light that runs along a card's ring. The gradient is drawn once and Core Animation moves it, so the app does
/// no work per frame; a SwiftUI `TimelineView(.animation)` here redrew the gradient on the CPU at every frame, about half
/// a core for as long as a card waited on the person. It stops while the window is hidden or fully covered.
struct BeamLight: NSViewRepresentable {
    let color: Color
    let cornerRadius: CGFloat
    let lineWidth: CGFloat
    let lightSize: CGFloat
    let lap: TimeInterval

    func makeNSView(context: Context) -> BeamLightView { BeamLightView() }

    func updateNSView(_ view: BeamLightView, context: Context) {
        view.apply(.init(color: color.resolve(in: context.environment).cgColor, cornerRadius: cornerRadius,
                         lineWidth: lineWidth, lightSize: lightSize, lap: lap))
    }
}

final class BeamLightView: NSView {
    struct Style: Equatable {
        let color: CGColor
        let cornerRadius: CGFloat
        let lineWidth: CGFloat
        let lightSize: CGFloat
        let lap: TimeInterval
    }

    private static let animationKey = "lap"
    /// Stops along the ring; the light moves in a straight line between two of them.
    private static let stops = 240

    private let light = CAGradientLayer()
    private let ring = CAShapeLayer()
    private var style: Style?
    private var laidOutSize: CGSize = .zero
    private var occlusionObserver: NSObjectProtocol?

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        light.type = .radial
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 1)
        ring.fillColor = nil
        ring.strokeColor = .black
        layer?.mask = ring
        layer?.addSublayer(light)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit {
        if let occlusionObserver { NotificationCenter.default.removeObserver(occlusionObserver) }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func apply(_ style: Style) {
        guard style != self.style else { return }
        self.style = style
        rebuild()
    }

    override func layout() {
        super.layout()
        if bounds.size != laidOutSize { rebuild() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let occlusionObserver { NotificationCenter.default.removeObserver(occlusionObserver) }
        occlusionObserver = window.map { window in
            NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateAnimation() }
            }
        }
        light.removeAnimation(forKey: Self.animationKey)
        updateAnimation()
    }

    private func rebuild() {
        guard let style else { return }
        laidOutSize = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let inset = style.lineWidth / 2
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let radius = min(max(0, style.cornerRadius - inset), max(0, rect.width / 2), max(0, rect.height / 2))
        ring.frame = bounds
        ring.lineWidth = style.lineWidth
        ring.path = rect.isEmpty ? nil : CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        light.bounds = CGRect(x: 0, y: 0, width: style.lightSize, height: style.lightSize)
        light.colors = [style.color, style.color.copy(alpha: 0) ?? style.color]
        CATransaction.commit()
        light.removeAnimation(forKey: Self.animationKey)
        updateAnimation()
    }

    private func updateAnimation() {
        guard let style, !bounds.isEmpty, let window, window.occlusionState.contains(.visible) else {
            light.removeAnimation(forKey: Self.animationKey)
            return
        }
        guard light.animation(forKey: Self.animationKey) == nil else { return }
        let inset = style.lineWidth / 2
        let animation = CAKeyframeAnimation(keyPath: "position")
        animation.values = (0...Self.stops).map { stop in
            // The last stop is the first one again, so the lap closes without a jump.
            let point = roundedRectPoint(width: bounds.width - 2 * inset, height: bounds.height - 2 * inset,
                                         radius: max(0, style.cornerRadius - inset), fraction: Double(stop) / Double(Self.stops))
            return NSValue(point: CGPoint(x: point.x + inset, y: point.y + inset))
        }
        animation.calculationMode = .linear
        animation.duration = style.lap
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        // Every card's light is at the same point of its lap, whenever its animation started.
        animation.timeOffset = Date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: style.lap)
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        light.add(animation, forKey: Self.animationKey)
    }
}
