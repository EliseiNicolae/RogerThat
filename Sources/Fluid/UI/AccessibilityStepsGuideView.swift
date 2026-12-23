import SwiftUI

/// Floating guide shown next to System Settings when the list there doesn't take a dragged app.
struct AccessibilityStepsGuideView: View {
    static let width: CGFloat = 560

    let appIcon: NSImage
    let title: String
    let steps: [String]
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: self.appIcon)
                    .resizable()
                    .frame(width: 34, height: 34)
                    .accessibilityHidden(true)

                Text(self.title)
                    .font(.fluidSystem(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 8)

                Button(action: self.onClose) {
                    Image(systemName: "xmark")
                        .font(.fluidSystem(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.58))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.075)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help("Close guide")
                .accessibilityLabel("Close guide")
            }

            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(self.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.fluidSystem(size: 12, weight: .bold))
                            .foregroundStyle(FluidOnboardingLandingColors.blue)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(FluidOnboardingLandingColors.blue.opacity(0.16)))

                        Text(.init(step))
                            .font(.fluidSystem(size: 13))
                            .foregroundStyle(.white.opacity(0.82))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(width: Self.width, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(red: 0.11, green: 0.11, blue: 0.13).opacity(0.96))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
    }
}

/// Places the guide beside the System Settings window, never over the + button it talks about.
nonisolated enum AccessibilityGuidePlacement {
    /// The main System Settings window in screen coordinates. Its sheets are windows too, so the
    /// largest one counts. `windows` have their origin at the top left of the primary screen.
    static func settingsFrame(windows: [CGRect], primaryScreenHeight: CGFloat) -> NSRect? {
        guard let window = windows.filter({ !$0.isEmpty }).max(by: { $0.width * $0.height < $1.width * $1.height })
        else { return nil }
        return NSRect(x: window.minX, y: primaryScreenHeight - window.maxY, width: window.width, height: window.height)
    }

    static func frame(size: NSSize, settings: NSRect?, visible: NSRect, gap: CGFloat = 14, margin: CGFloat = 16) -> NSRect {
        func clamped(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
            max(lower, min(upper, value))
        }

        let bounds = visible.insetBy(dx: margin, dy: margin)
        let anchor = settings ?? visible
        let centeredX = clamped(anchor.midX - size.width / 2, bounds.minX, bounds.maxX - size.width)
        let centeredY = clamped(anchor.midY - size.height / 2, bounds.minY, bounds.maxY - size.height)
        let bottom = NSRect(origin: NSPoint(x: centeredX, y: bounds.minY), size: size)
        guard let settings else { return bottom }

        let besides = [
            NSPoint(x: centeredX, y: settings.minY - gap - size.height),
            NSPoint(x: centeredX, y: settings.maxY + gap),
            NSPoint(x: settings.maxX + gap, y: centeredY),
            NSPoint(x: settings.minX - gap - size.width, y: centeredY),
        ].map { NSRect(origin: $0, size: size) }
        // With no free side the guide covers the bottom edge; it can be dragged away.
        return besides.first { bounds.contains($0) } ?? bottom
    }
}
