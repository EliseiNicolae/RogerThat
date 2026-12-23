// Draws the video of the permission guide on macOS 27.3 and later: how to add Roger That to
// System & App Protection Override. Run tools/permission_video/render.sh to make it again after
// macOS changes that screen.

import AppKit
import AVFoundation
import SwiftUI

// MARK: - Timeline

enum Clip {
    static let size = CGSize(width: 320, height: 240)
    static let scale: CGFloat = 3
    static let duration = 14.6

    static let menuOpens = 1.9
    static let appIsPicked = 3.1
    static let overrideIsClicked = 5.2
    static let itemsAreAccepted = [6.75, 7.45, 8.05, 8.65, 9.25]
    static let allowIsClicked = 10.45

    static let clicks = [menuOpens, appIsPicked, overrideIsClicked] + itemsAreAccepted + [allowIsClicked]
}

struct Keyframe {
    let time: Double
    let values: [CGFloat]
}

/// Holds each keyframe until the move to the next one starts, `move` seconds before it.
func interpolate(_ frames: [(keyframe: Keyframe, move: Double)], at time: Double) -> [CGFloat] {
    var current = frames[0].keyframe.values
    for (keyframe, move) in frames.dropFirst() {
        let progress = min(1, max(0, (time - (keyframe.time - move)) / move))
        guard progress > 0 else { break }
        let eased = CGFloat(progress * progress * progress * (progress * (progress * 6 - 15) + 10))
        current = zip(current, keyframe.values).map { $0 + ($1 - $0) * eased }
    }
    return current
}

func fade(_ time: Double, from start: Double, to end: Double = .infinity, over length: Double = 0.16) -> Double {
    min(1, max(0, (time - start) / length)) * (1 - min(1, max(0, (time - end) / length)))
}

// MARK: - Scene

/// Where things are in the drawn screen, in points. The cursor aims at the same numbers.
enum Layout {
    static let screen = CGSize(width: 1000, height: 780)
    static let window = CGRect(x: 130, y: 72, width: 740, height: 680)
    static let sidebarWidth: CGFloat = 212
    static let header = CGRect(x: 358, y: 132, width: 496, height: 64)
    static let list = CGRect(x: 358, y: 210, width: 496, height: 0)
    static let rowHeight: CGFloat = 48
    static let barHeight: CGFloat = 24
    static let menu = CGRect(x: 361, y: 332, width: 176, height: 106)
    static let chooseSheet = CGRect(x: 270, y: 132, width: 460, height: 343)
    static let reviewSheet = CGRect(x: 270, y: 92, width: 460, height: 606)

    static let itemHeights: [CGFloat] = [64, 64, 64, 46, 64]
    static let itemGap: CGFloat = 12
    static let itemsTop: CGFloat = 178

    static let addButton = CGPoint(x: list.minX + 14, y: list.minY + rowHeight * 2 + barHeight / 2)
    static let menuItem = CGPoint(x: menu.minX + 62, y: menu.maxY - 21)
    static let overrideButton = CGPoint(x: chooseSheet.minX + 111, y: chooseSheet.maxY - 29)
    static let allowButton = CGPoint(x: reviewSheet.minX + 143, y: reviewSheet.maxY - 29)

    static func itemTop(_ index: Int) -> CGFloat {
        self.itemsTop + self.itemHeights.prefix(index).reduce(0, +) + self.itemGap * CGFloat(index)
    }

    static func itemButton(_ index: Int) -> CGPoint {
        CGPoint(x: self.reviewSheet.maxX - 54, y: self.reviewSheet.minY + self.itemTop(index) + self.itemHeights[index] / 2)
    }
}

/// Center x, center y and width of what the video shows.
let camera: [(keyframe: Keyframe, move: Double)] = {
    let review = Layout.reviewSheet
    func follow(_ index: Int) -> [CGFloat] {
        let y = min(review.maxY - 168, max(review.minY + 168, Layout.itemButton(index).y))
        return [review.midX, y, 474]
    }
    return [
        (Keyframe(time: 0, values: [500, 372, 860]), 0),
        (Keyframe(time: 1.6, values: [494, 342, 300]), 1.0),
        (Keyframe(time: 4.0, values: [500, 303, 490]), 0.8),
        (Keyframe(time: 5.0, values: [430, 400, 340]), 0.8),
        (Keyframe(time: 5.95, values: follow(0)), 0.65),
        (Keyframe(time: 7.4, values: follow(1)), 0.6),
        (Keyframe(time: 8.0, values: follow(2)), 0.55),
        (Keyframe(time: 8.6, values: follow(3)), 0.55),
        (Keyframe(time: 9.2, values: follow(4)), 0.55),
        (Keyframe(time: 10.2, values: [434, review.maxY - 122, 350]), 0.8),
        (Keyframe(time: 11.4, values: [532, 292, 372]), 0.8),
        (Keyframe(time: 13.7, values: [500, 372, 860]), 1.0),
    ]
}()

let cursor: [(keyframe: Keyframe, move: Double)] = {
    func aim(_ time: Double, _ point: CGPoint, _ move: Double) -> (keyframe: Keyframe, move: Double) {
        (Keyframe(time: time, values: [point.x, point.y]), move)
    }
    let start = CGPoint(x: 600, y: 420)
    return [
        aim(0, start, 0),
        aim(1.7, Layout.addButton, 1.1),
        aim(2.85, Layout.menuItem, 0.6),
        aim(4.95, Layout.overrideButton, 0.95),
    ] + Clip.itemsAreAccepted.enumerated().map { index, time in
        aim(time - 0.12, Layout.itemButton(index), index == 0 ? 0.8 : 0.42)
    } + [
        aim(10.25, Layout.allowButton, 0.75),
        aim(11.5, CGPoint(x: 640, y: 420), 0.8),
        aim(13.7, start, 1.0),
    ]
}()

// MARK: - Drawing

enum Palette {
    static let window = Color(white: 0.122)
    static let sidebar = Color(red: 0.157, green: 0.153, blue: 0.157)
    static let card = Color(white: 0.155)
    static let bar = Color(white: 0.215)
    static let sheet = Color(red: 0.155, green: 0.15, blue: 0.148)
    static let item = Color(red: 0.19, green: 0.17, blue: 0.168)
    static let button = Color(white: 0.245)
    static let line = Color.white.opacity(0.09)
    static let text = Color.white.opacity(0.9)
    static let secondary = Color.white.opacity(0.56)
    static let red = Color(red: 1, green: 0.27, blue: 0.25)
    static let blue = Color(red: 0.04, green: 0.48, blue: 1)
}

struct Icons {
    let app: NSImage
    let shortcuts: NSImage
    let terminal: NSImage
}

extension View {
    func placed(_ rect: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: rect.width, height: rect.height, alignment: alignment)
            .offset(x: rect.minX, y: rect.minY)
    }
}

func label(_ text: String, _ size: CGFloat, _ weight: Font.Weight = .regular, _ color: Color = Palette.text) -> some View {
    Text(text).font(.system(size: size, weight: weight)).foregroundStyle(color)
}

struct FrameView: View {
    let time: Double
    let appName: String
    let icons: Icons

    var body: some View {
        let view = interpolate(camera, at: self.time)
        let zoom = Clip.size.width / view[2]
        let pointer = interpolate(cursor, at: self.time)

        ZStack(alignment: .topLeading) {
            ScreenView(time: self.time, appName: self.appName, icons: self.icons)
                .scaleEffect(zoom, anchor: .topLeading)
                .offset(x: Clip.size.width / 2 - view[0] * zoom, y: Clip.size.height / 2 - view[1] * zoom)

            CursorView(time: self.time)
                .offset(
                    x: Clip.size.width / 2 + (pointer[0] - view[0]) * zoom,
                    y: Clip.size.height / 2 + (pointer[1] - view[1]) * zoom
                )
        }
        .frame(width: Clip.size.width, height: Clip.size.height, alignment: .topLeading)
        .background(Color.black)
        .clipped()
        .environment(\.colorScheme, .dark)
    }
}

struct CursorView: View {
    let time: Double

    private var arrow: Path {
        Path { path in
            path.addLines([
                CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 17), CGPoint(x: 3.9, y: 13.4), CGPoint(x: 6.6, y: 19.6),
                CGPoint(x: 9.4, y: 18.4), CGPoint(x: 6.8, y: 12.4), CGPoint(x: 12.1, y: 12.1),
            ])
            path.closeSubpath()
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let click = Clip.clicks.last(where: { $0 <= self.time }), self.time - click < 0.42 {
                let progress = (self.time - click) / 0.42
                let radius = 7 + 10 * progress
                Circle()
                    .fill(Palette.blue.opacity(0.28 * (1 - progress)))
                    .overlay(Circle().stroke(Palette.blue.opacity(1 - progress), lineWidth: 2))
                    .frame(width: radius * 2, height: radius * 2)
                    .offset(x: -radius, y: -radius)
            }

            self.arrow
                .fill(Color.black)
                .overlay(self.arrow.stroke(Color.white, style: StrokeStyle(lineWidth: 1.3, lineJoin: .round)))
                .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
                .frame(width: 13, height: 20)
                .scaleEffect(self.isPressed ? 0.88 : 1, anchor: .topLeading)
        }
        .frame(width: 0, height: 0, alignment: .topLeading)
    }

    private var isPressed: Bool {
        Clip.clicks.contains { abs(self.time - $0) < 0.07 }
    }
}

struct ScreenView: View {
    let time: Double
    let appName: String
    let icons: Icons

    var body: some View {
        let menu = fade(self.time, from: Clip.menuOpens + 0.05, to: Clip.appIsPicked + 0.1, over: 0.12)
        let choose = fade(self.time, from: Clip.appIsPicked + 0.3, to: Clip.overrideIsClicked + 0.15)
        let review = fade(self.time, from: Clip.overrideIsClicked + 0.3, to: Clip.allowIsClicked + 0.15)

        ZStack(alignment: .topLeading) {
            Backdrop()
            SettingsWindow(rows: self.rows, isAddPressed: menu > 0)
                .shadow(color: .black.opacity(0.45), radius: 26, y: 14)
                .placed(Layout.window)

            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.32 * max(choose, review)))
                .placed(Layout.window)

            AddMenu(appName: self.appName, icon: self.icons.app, isHovered: self.time > 2.65)
                .placed(Layout.menu)
                .opacity(menu)
            ChooseSheet(appName: self.appName, icon: self.icons.app)
                .placed(Layout.chooseSheet)
                .opacity(choose)
            ReviewSheet(appName: self.appName, acceptedCount: Clip.itemsAreAccepted.count { $0 <= self.time })
                .placed(Layout.reviewSheet)
                .opacity(review)
        }
        .frame(width: Layout.screen.width, height: Layout.screen.height, alignment: .topLeading)
    }

    private var rows: [SettingsWindow.Row] {
        [
            SettingsWindow.Row(name: "Shortcuts", icon: self.icons.shortcuts),
            SettingsWindow.Row(name: "Terminal", icon: self.icons.terminal),
            // Leaves again at the end, so the video starts over without a jump.
            SettingsWindow.Row(
                name: self.appName,
                icon: self.icons.app,
                presence: fade(self.time, from: Clip.allowIsClicked + 0.3, to: 14.1, over: 0.3),
                highlight: fade(self.time, from: Clip.allowIsClicked + 0.4, to: 12.7, over: 0.4)
            ),
        ]
    }
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.30, blue: 0.78), Color(red: 0.04, green: 0.09, blue: 0.30)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color(red: 0.36, green: 0.66, blue: 1).opacity(0.75), .clear],
                center: UnitPoint(x: 0.12, y: 0.05),
                startRadius: 0,
                endRadius: 520
            )
            RadialGradient(
                colors: [Color(red: 0.42, green: 0.30, blue: 0.95).opacity(0.6), .clear],
                center: UnitPoint(x: 0.98, y: 0.35),
                startRadius: 0,
                endRadius: 420
            )
        }
        .frame(width: Layout.screen.width, height: Layout.screen.height)
    }
}

struct SettingsWindow: View {
    struct Row {
        let name: String
        let icon: NSImage
        var presence: Double = 1
        var highlight: Double = 0
    }

    let rows: [Row]
    let isAddPressed: Bool

    private static let sidebar: [[(title: String, symbol: String, color: Color)]] = [
        [
            ("Notifications", "bell.badge.fill", .red),
            ("Sound", "speaker.wave.3.fill", .pink),
            ("Focus", "moon.fill", .indigo),
            ("Screen Time", "hourglass", .indigo),
        ],
        [
            ("Lock Screen", "lock.fill", Color(white: 0.3)),
            ("Privacy & Security", "hand.raised.fill", Palette.blue),
            ("Touch ID & Password", "touchid", .pink),
            ("Users & Groups", "person.2.fill", Palette.blue),
        ],
        [
            ("Internet Accounts", "at", Palette.blue),
            ("Game Center", "gamecontroller.fill", Color(white: 0.45)),
            ("Wallet & Apple Pay", "wallet.bifold.fill", Color(white: 0.3)),
            ("Keyboard", "keyboard.fill", Color(white: 0.45)),
        ],
    ]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack(alignment: .topLeading) {
            Palette.window
            Palette.sidebar.frame(width: Layout.sidebarWidth)
            self.sidebar
            self.toolbar
            self.header.placed(self.local(Layout.header))
            self.list.offset(x: self.local(Layout.list).minX, y: self.local(Layout.list).minY)
        }
        .frame(width: Layout.window.width, height: Layout.window.height, alignment: .topLeading)
        .clipShape(shape)
        .overlay(shape.stroke(Color.white.opacity(0.16), lineWidth: 1))
    }

    private func local(_ rect: CGRect) -> CGRect {
        rect.offsetBy(dx: -Layout.window.minX, dy: -Layout.window.minY)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.78, blue: 0.25)], id: \.self) {
                    Circle().fill($0).frame(width: 12, height: 12)
                }
            }
            .padding(.leading, 8)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .medium))
                Text("Search").font(.system(size: 12))
                Spacer()
            }
            .foregroundStyle(Palette.secondary)
            .padding(.horizontal, 9)
            .frame(height: 27)
            .background(Capsule().fill(Color.white.opacity(0.1)))

            ForEach(Self.sidebar.indices, id: \.self) { group in
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Self.sidebar[group], id: \.title) { item in
                        HStack(spacing: 7) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 19, height: 19)
                                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(item.color))
                            label(item.title, 12, .medium)
                            Spacer()
                        }
                        .padding(.horizontal, 7)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(item.title == "Privacy & Security" ? 0.13 : 0))
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.top, 19)
        .frame(width: Layout.sidebarWidth, alignment: .leading)
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: "chevron.left")
                Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1, height: 15)
                Image(systemName: "chevron.right").opacity(0.4)
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 11)
            .frame(height: 29)
            .background(Capsule().fill(Color.white.opacity(0.1)))

            label("System & App Protection Override", 14, .bold)
        }
        .offset(x: Layout.sidebarWidth + 16, y: 13)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.blue))
            VStack(alignment: .leading, spacing: 3) {
                label("System & App Protection Override", 12, .medium)
                label(
                    "Apps that override system and app protections can fully control your Mac and apps, which allows them to gain access to all of your data.",
                    10,
                    .regular,
                    Palette.secondary
                )
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(width: Layout.header.width, height: Layout.header.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Palette.card))
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(self.rows, id: \.name) { row in
                HStack(spacing: 9) {
                    Image(nsImage: row.icon).resizable().interpolation(.high).frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        label(row.name, 12.5)
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.octagon.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.white, Palette.red)
                            label("Control your entire Mac and all apps", 10.5, .regular, Palette.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "info.circle").font(.system(size: 14)).foregroundStyle(Palette.secondary)
                }
                .padding(.horizontal, 11)
                .frame(height: Layout.rowHeight)
                .background(Palette.blue.opacity(0.3 * row.highlight))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Palette.line).frame(height: 0.5).padding(.leading, 48)
                }
                .opacity(row.presence)
                .frame(height: Layout.rowHeight * row.presence, alignment: .top)
                .clipped()
            }

            HStack(spacing: 0) {
                Image(systemName: "plus")
                    .foregroundStyle(Palette.text)
                    .frame(width: 28, height: Layout.barHeight)
                    .background(Color.white.opacity(self.isAddPressed ? 0.14 : 0))
                Rectangle().fill(Color.white.opacity(0.15)).frame(width: 0.5, height: 14)
                Image(systemName: "minus").foregroundStyle(Palette.secondary).frame(width: 28)
                Spacer()
            }
            .font(.system(size: 11, weight: .medium))
            .frame(height: Layout.barHeight)
            .background(Palette.bar)
        }
        .frame(width: Layout.list.width)
        .background(Palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct AddMenu: View {
    let appName: String
    let icon: NSImage
    let isHovered: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            label("Choose App…", 13, .medium).padding(.leading, 14).frame(height: 28)
            Rectangle().fill(Color.white.opacity(0.17)).frame(height: 1).padding(.horizontal, 14).padding(.vertical, 5)
            label("Recently Requested", 11.5, .semibold, Color.white.opacity(0.38)).padding(.leading, 14).frame(height: 25)
            HStack(spacing: 7) {
                Image(nsImage: self.icon).resizable().interpolation(.high).frame(width: 19, height: 19)
                label(self.appName, 13, .medium, .white)
                Spacer()
            }
            .padding(.leading, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(self.isHovered ? Palette.blue : .clear))
            .padding(.horizontal, 6)
        }
        .padding(.vertical, 7)
        .frame(width: Layout.menu.width, height: Layout.menu.height, alignment: .topLeading)
        .background(shape.fill(Color(white: 0.235)))
        .overlay(shape.stroke(Color.white.opacity(0.2), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
    }
}

struct SheetButton: View {
    let title: String
    let width: CGFloat
    var height: CGFloat = 25
    var fill = Palette.button
    var color = Palette.text

    var body: some View {
        label(self.title, 12, .medium, self.color)
            .frame(width: self.width, height: self.height)
            .background(RoundedRectangle(cornerRadius: 6.5, style: .continuous).fill(self.fill))
    }
}

struct SheetBackground: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        shape.fill(Palette.sheet)
            .overlay(shape.stroke(Color.white.opacity(0.14), lineWidth: 0.7))
            .shadow(color: .black.opacity(0.5), radius: 22, y: 10)
    }
}

struct ChooseSheet: View {
    let appName: String
    let icon: NSImage

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: self.icon).resizable().interpolation(.high).frame(width: 64, height: 64).padding(.top, 22)
            label("Choose Apps for “\(self.appName)” to Control", 14, .bold).padding(.top, 12).padding(.bottom, 11)
            VStack(spacing: 15) {
                Text("Your Mac will not be able to keep your data private and secure if you allow this app to override system protections.")
                Text("Apps request to override system protections so they can gain access to all of your data and fully control your Mac.")
                Text("You can choose specific apps for this app to control instead.")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Color.white.opacity(0.66))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 34)

            Spacer(minLength: 0)
            Rectangle().fill(Palette.line).frame(height: 1)
            HStack(spacing: 9) {
                SheetButton(title: "Override System Protections", width: 190)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .stroke(Palette.blue.opacity(0.65), lineWidth: 3)
                            .padding(-2)
                    )
                Spacer()
                SheetButton(title: "Cancel", width: 60)
                SheetButton(title: "Choose Apps", width: 94, fill: Palette.blue, color: .white)
            }
            .padding(.horizontal, 16)
            .frame(height: 58)
        }
        .frame(width: Layout.chooseSheet.width, height: Layout.chooseSheet.height)
        .background(SheetBackground())
    }
}

struct ReviewSheet: View {
    let appName: String
    let acceptedCount: Int

    private static let items: [(title: String, text: String)] = [
        (
            "Read, Change, Delete, and Export All Your Data",
            "Access your messages, your emails, photos and videos, and more, as well as anything added in the future and from other user accounts"
        ),
        (
            "View Hidden and Recently Deleted Photos",
            "Access and take action on your hidden photos and your recently deleted photos, as well as any you hide or delete in the future"
        ),
        (
            "View History and Browse As You on Websites",
            "Access current and future browsing history, and take action on websites you’re signed in to now and any you sign in to later, including bank and medical accounts"
        ),
        ("Control Your Mac, Apps, and Settings", "Use your Mac and apps, and change any setting"),
        (
            "Read and Monitor Everything",
            "See everything you type, which could reveal passwords, and every window and app, including ones in the background"
        ),
    ]

    var body: some View {
        let isReady = self.acceptedCount == Self.items.count
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                Image(systemName: "exclamationmark.octagon.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(.white, Palette.red)
                    .padding(.top, 26)
                label("Your Mac will not be able to protect\nyour data from “\(self.appName)”.", 15.5, .bold)
                    .multilineTextAlignment(.center)
                    .padding(.top, 13)
                label("To continue, review what this app will be able to do.", 11.5, .regular, Palette.secondary)
                    .padding(.top, 7)
            }
            .frame(width: Layout.reviewSheet.width)

            ForEach(Self.items.indices, id: \.self) { index in
                self.item(index).offset(x: 17, y: Layout.itemTop(index))
            }

            VStack(spacing: 0) {
                Rectangle().fill(Palette.line).frame(height: 1)
                HStack {
                    SheetButton(
                        title: "Allow System & App Protection Override",
                        width: 254,
                        color: isReady ? Palette.red : Color.white.opacity(0.28)
                    )
                    Spacer()
                    SheetButton(title: "Cancel", width: 60)
                }
                .padding(.horizontal, 16)
                .frame(height: 58)
            }
            .offset(y: Layout.reviewSheet.height - 59)
        }
        .frame(width: Layout.reviewSheet.width, height: Layout.reviewSheet.height, alignment: .topLeading)
        .background(SheetBackground())
    }

    private func item(_ index: Int) -> some View {
        let isAccepted = index < self.acceptedCount
        return HStack(spacing: 10) {
            Image(systemName: isAccepted ? "lock.open.fill" : "lock.fill")
                .font(.system(size: 17))
                .foregroundStyle(isAccepted ? Palette.red : Palette.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                label(Self.items[index].title, 12, .semibold)
                label(Self.items[index].text, 10.3, .regular, Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            SheetButton(title: isAccepted ? "Undo" : "OK", width: 50, height: 22, color: isAccepted ? Palette.text : Palette.red)
        }
        .padding(.horizontal, 12)
        .frame(width: Layout.reviewSheet.width - 34, height: Layout.itemHeights[index])
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.item))
    }
}

// MARK: - Output

enum RenderError: Error {
    case noImage(Double)
    case noBuffer
}

@MainActor
func image(at time: Double, appName: String, icons: Icons) throws -> CGImage {
    let renderer = ImageRenderer(content: FrameView(time: time, appName: appName, icons: icons))
    renderer.scale = Clip.scale
    guard let image = renderer.cgImage else { throw RenderError.noImage(time) }
    return image
}

@MainActor
func writeVideo(to url: URL, framesPerSecond: Int, appName: String, icons: Icons) async throws {
    let width = Int(Clip.size.width * Clip.scale)
    let height = Int(Clip.size.height * Clip.scale)
    try? FileManager.default.removeItem(at: url)

    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.hevc,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoColorPropertiesKey: [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_IEC_sRGB,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ],
        AVVideoCompressionPropertiesKey: [AVVideoQualityKey: 0.55, AVVideoMaxKeyFrameIntervalKey: 240],
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
    ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? RenderError.noBuffer }
    writer.startSession(atSourceTime: .zero)

    for frame in 0..<Int(Clip.duration * Double(framesPerSecond)) {
        while !input.isReadyForMoreMediaData {
            try await Task.sleep(for: .milliseconds(2))
        }
        try autoreleasepool {
            let image = try image(at: Double(frame) / Double(framesPerSecond), appName: appName, icons: icons)
            var buffer: CVPixelBuffer?
            guard let pool = adaptor.pixelBufferPool,
                  CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess,
                  let buffer
            else { throw RenderError.noBuffer }
            CVPixelBufferLockBaseAddress(buffer, [])
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: CVPixelBufferGetBaseAddress(buffer),
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                      space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                  )
            else { throw RenderError.noBuffer }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            let time = CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(framesPerSecond))
            guard adaptor.append(buffer, withPresentationTime: time) else { throw writer.error ?? RenderError.noBuffer }
        }
    }
    input.markAsFinished()
    await writer.finishWriting()
    if let error = writer.error {
        throw error
    }
}

@main
struct Render {
    @MainActor
    static func main() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count >= 3, let framesPerSecond = Int(arguments.count > 3 ? arguments[3] : "30") else {
            print("usage: render <Roger That.app> <output.mp4> [frames per second; a low number makes a quick draft]")
            exit(64)
        }
        let icons = Icons(
            app: NSWorkspace.shared.icon(forFile: arguments[1]),
            shortcuts: NSWorkspace.shared.icon(forFile: "/System/Applications/Shortcuts.app"),
            terminal: NSWorkspace.shared.icon(forFile: "/System/Applications/Utilities/Terminal.app")
        )
        try await writeVideo(
            to: URL(fileURLWithPath: arguments[2]),
            framesPerSecond: framesPerSecond,
            appName: "Roger That",
            icons: icons
        )
    }
}
