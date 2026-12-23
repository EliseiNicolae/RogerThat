import SwiftUI

/// Floating guide shown next to System Settings when the list there doesn't take a dragged app: a
/// video of the clicks, and the same steps in words.
struct AccessibilityStepsGuideView: View {
    /// Made by tools/permission_video/render.sh.
    static let videoURL = Bundle.main.url(forResource: "protection_override_guide", withExtension: "mp4")
    static let videoAspectRatio: CGFloat = 4 / 3

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let width: CGFloat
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
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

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
            .padding(.horizontal, 16)

            if !self.reduceMotion, let videoURL = Self.videoURL {
                LoopingVideoView(url: videoURL)
                    .frame(width: self.width, height: (self.width / Self.videoAspectRatio).rounded())
                    .accessibilityHidden(true)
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
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 16)
        .frame(width: self.width, alignment: .leading)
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
    static let gap: CGFloat = 14
    static let margin: CGFloat = 16

    /// As wide as the free space beside System Settings allows. The narrowest guide still fits there
    /// when that window is in the middle of a 13-inch screen.
    static func width(settings: NSRect?, visible: NSRect) -> CGFloat {
        let widths: ClosedRange<CGFloat> = 320...400
        guard let settings else { return widths.upperBound }
        let free = max(settings.minX - visible.minX, visible.maxX - settings.maxX) - self.gap - self.margin
        return max(widths.lowerBound, min(widths.upperBound, free.rounded(.down)))
    }

    /// The main System Settings window in screen coordinates. Its sheets are windows too, so the
    /// largest one counts. `windows` have their origin at the top left of the primary screen.
    static func settingsFrame(windows: [CGRect], primaryScreenHeight: CGFloat) -> NSRect? {
        guard let window = windows.filter({ !$0.isEmpty }).max(by: { $0.width * $0.height < $1.width * $1.height })
        else { return nil }
        return NSRect(x: window.minX, y: primaryScreenHeight - window.maxY, width: window.width, height: window.height)
    }

    static func frame(size: NSSize, settings: NSRect?, visible: NSRect) -> NSRect {
        func clamped(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
            max(lower, min(upper, value))
        }

        let bounds = visible.insetBy(dx: self.margin, dy: self.margin)
        let anchor = settings ?? visible
        let centeredX = clamped(anchor.midX - size.width / 2, bounds.minX, bounds.maxX - size.width)
        let centeredY = clamped(anchor.midY - size.height / 2, bounds.minY, bounds.maxY - size.height)
        let bottom = NSRect(origin: NSPoint(x: centeredX, y: bounds.minY), size: size)
        guard let settings else { return bottom }

        let besides = [
            NSPoint(x: centeredX, y: settings.minY - self.gap - size.height),
            NSPoint(x: centeredX, y: settings.maxY + self.gap),
            NSPoint(x: settings.maxX + self.gap, y: centeredY),
            NSPoint(x: settings.minX - self.gap - size.width, y: centeredY),
        ].map { NSRect(origin: $0, size: size) }
        // With no free side the guide covers the bottom edge; it can be dragged away.
        return besides.first { bounds.contains($0) } ?? bottom
    }
}
