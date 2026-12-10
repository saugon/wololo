import SwiftUI
import WololoKit

/// What a card in review shows in its status pill: the PR's state ("Listo para aprobar", "Decidís vos", "CI corriendo")
/// in that state's colour, in place of "En revisión", and "Aprobando y mergeando" while the session works at the person's
/// /wololo approve; nil for any other run, or one whose PR the mod has not read yet.
func reviewPillBadge(_ run: Run, status: RunStatus) -> ReviewBadge? {
    guard status == .inReview || run.pr?.merging != nil, let badge = prReviewBadge(run), badge.key != .rework else { return nil }
    return badge
}

/// Where the PR's review stands, as a small capsule beside it: the same words as the card's pill, in the same colour.
struct ReviewBadgeView: View {
    let badge: ReviewBadge
    let size: CGFloat

    @Environment(\.theme) private var theme

    var body: some View {
        let colors = theme.review(badge.tone)
        Text(badge.label)
            .font(theme.font(.body, size: size, weight: .semibold))
            .foregroundStyle(colors.color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(colors.background, in: Capsule())
            .help(badge.title)
            .accessibilityLabel(badge.title)
    }
}

/// The buttons of a PR that waits on the person: ready, "Aprobar y mergear" filled in its colour; their call, "Aprobar y
/// mergear igual" outlined in its colour and "Pedir /review"; a re-review running, a small "Aprobar sin esperar". Each
/// types its command in the run's session. Shorter labels, then the approval alone, when the card is narrow.
struct ReviewButtons: View {
    let badge: ReviewBadge
    let lang: Lang
    let act: (ReviewAction) -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        if !badge.actions.isEmpty {
            ViewThatFits(in: .horizontal) {
                row(short: false, approveOnly: false)
                row(short: true, approveOnly: false)
                row(short: true, approveOnly: true)
            }
        }
    }

    private func row(short: Bool, approveOnly: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(badge.actions.filter { !approveOnly || $0 == .approve }, id: \.self) { action in
                button(action, short: short)
            }
        }
        .fixedSize()
    }

    private func button(_ action: ReviewAction, short: Bool) -> some View {
        let es = lang == .es
        let colors = theme.review(badge.tone)
        let text: String
        let style: ReviewButtonStyle.Kind
        switch (badge.key, action) {
        case (.ready, _):
            text = es ? "Aprobar y mergear" : "Approve and merge"
            style = .filled(colors.color, text: theme.style(.done).badgeText)
        case (.rereview, _):
            text = short ? (es ? "Aprobar ya" : "Approve now") : (es ? "Aprobar sin esperar" : "Approve without waiting")
            style = .small(theme.muted)
        case (_, .review):
            text = es ? "Pedir /review" : "Ask for /review"
            style = .outline(theme.borderHover, text: theme.secondary)
        default:
            text = short ? (es ? "Aprobar igual" : "Approve anyway") : (es ? "Aprobar y mergear igual" : "Approve and merge anyway")
            style = .outline(colors.color, text: colors.color)
        }
        return Button(text) { act(action) }
            .buttonStyle(ReviewButtonStyle(kind: style, font: theme.font(.body, size: style.isSmall ? 11.5 : 12, weight: .semibold),
                                           radius: theme.r(6)))
            .help(action.command)
            .accessibilityHint(es ? "Escribe \(action.command) en la sesión del run" : "Types \(action.command) in the run's session")
    }
}

private struct ReviewButtonStyle: ButtonStyle {
    enum Kind {
        case filled(Color, text: Color)
        case outline(Color, text: Color)
        case small(Color)

        var isSmall: Bool {
            if case .small = self { return true }
            return false
        }
    }

    let kind: Kind
    let font: Font
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        let pressed = configuration.isPressed ? 0.75 : 1
        switch kind {
        case .filled(let fill, let text):
            label(configuration, font: font, horizontal: 12, vertical: 6)
                .foregroundStyle(text)
                .background(fill.opacity(pressed), in: shape)
        case .outline(let border, let text):
            label(configuration, font: font, horizontal: 12, vertical: 6)
                .foregroundStyle(text.opacity(pressed))
                .overlay(shape.strokeBorder(border, lineWidth: 1))
        case .small(let color):
            label(configuration, font: font, horizontal: 9, vertical: 4)
                .foregroundStyle(color.opacity(pressed))
                .overlay(shape.strokeBorder(color.opacity(0.45), lineWidth: 1))
        }
    }

    private func label(_ configuration: Configuration, font: Font, horizontal: CGFloat, vertical: CGFloat) -> some View {
        configuration.label
            .font(font)
            .lineLimit(1)
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .contentShape(RoundedRectangle(cornerRadius: radius))
    }
}

/// The card's right column while its PR is in review: "REVIEW · ETAPA 9/9" over the CI, the project's review check, the
/// findings answered, the base and the approval, each with its mark. Narrow, the marks with three letters.
struct ReviewChecklistView: View {
    let run: Run
    let title: String
    var isCompact = false

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 9 : 7) {
            Text(title)
                .font(theme.font(.body, size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(theme.muted)
                .lineLimit(1)
                .padding(.bottom, 2)
            ForEach(Array(reviewChecklist(run).enumerated()), id: \.offset) { _, check in
                HStack(alignment: .top, spacing: isCompact ? 5 : 8) {
                    mark(check.kind)
                        .frame(width: 14, height: 14)
                        .padding(.top, 1)
                    if isCompact {
                        Text(check.shortLabel)
                            .font(theme.font(.body, size: 11.5, weight: .semibold))
                            .foregroundStyle(theme.heading)
                            .lineLimit(1)
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(check.label)
                                .font(theme.font(.body, size: 12))
                                .foregroundStyle(theme.heading)
                                .lineLimit(1)
                            Text(check.value)
                                .font(theme.font(.body, size: 11))
                                .foregroundStyle(theme.muted)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .help("\(check.label): \(check.value)")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reviewChecklist(run).map { "\($0.label): \($0.value)" }.joined(separator: ", "))
    }

    private func mark(_ kind: ReviewCheck.Kind) -> some View {
        let (symbol, color): (String, Color) = {
            switch kind {
            case .ok: return ("checkmark", theme.review(.ready).color)
            case .warn: return ("exclamationmark", theme.review(.yourCall).color)
            case .wait: return ("clock", theme.muted)
            case .you: return ("arrow.right", theme.review(.yourCall).color)
            case .problem: return ("xmark", theme.ci(.failing))
            }
        }()
        return Image(systemName: symbol)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(color)
    }
}

extension View {
    /// The ring of a card that waits on the person: 2 pt of `color` at 20% around it, and a soft light, 140 pt across,
    /// that runs along the ring at a steady speed, one lap every 2.6 s, seen only through the ring. With Reduce Motion
    /// the light stays off and the ring is stronger.
    func reviewBeam(_ color: Color?, cornerRadius: CGFloat) -> some View {
        modifier(ReviewBeam(color: color, cornerRadius: cornerRadius))
    }
}

private struct ReviewBeam: ViewModifier {
    static let lap: TimeInterval = 2.6
    static let lineWidth: CGFloat = 2
    static let lightSize: CGFloat = 140

    let color: Color?
    let cornerRadius: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            if let color {
                let shape = RoundedRectangle(cornerRadius: cornerRadius)
                if reduceMotion {
                    shape.strokeBorder(color.opacity(0.55), lineWidth: Self.lineWidth)
                        .allowsHitTesting(false)
                } else {
                    GeometryReader { proxy in
                        TimelineView(.animation) { context in
                            let size = proxy.size
                            let inset = Self.lineWidth / 2
                            let fraction = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.lap) / Self.lap
                            let point = roundedRectPoint(width: size.width - 2 * inset, height: size.height - 2 * inset,
                                                         radius: max(0, cornerRadius - inset), fraction: fraction)
                            let center = UnitPoint(x: (point.x + inset) / max(size.width, 1), y: (point.y + inset) / max(size.height, 1))
                            ZStack {
                                shape.strokeBorder(color.opacity(0.2), lineWidth: Self.lineWidth)
                                shape.strokeBorder(
                                    RadialGradient(colors: [color, color.opacity(0)], center: center,
                                                   startRadius: 0, endRadius: Self.lightSize / 2),
                                    lineWidth: Self.lineWidth
                                )
                            }
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
        }
    }
}
