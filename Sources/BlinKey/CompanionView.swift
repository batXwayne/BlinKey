import BlinKeyCore
import SwiftUI

enum CompanionMood: Equatable {
    case alert
    case sleepy
    case shushed
    case peeked
}

enum CompanionMode: Equatable {
    case peek
    case tray
}

@MainActor
final class CompanionState: ObservableObject {
    @Published var mode: CompanionMode = .peek
    @Published var isShown = false
    @Published var isExpanded = false
    @Published var isHovered = false
    @Published var hasNotch = false
    @Published var notchWidth: CGFloat = 188
    @Published var notchHeight: CGFloat = 34
    @Published var mood: CompanionMood = .alert
    @Published var blinkPulse = false
    @Published var unreadItems: [UnreadItem] = []

    struct UnreadItem: Identifiable, Equatable {
        let id: String
        let appName: String
        let badge: String
        let isActive: Bool
    }
}

private struct CompanionPalette {
    let usesDarkSurface: Bool
    let isDarkScheme: Bool
    let customColor: BlinkerColor

    var surface: Color {
        usesDarkSurface ? Color.black : Color(nsColor: .windowBackgroundColor).opacity(0.96)
    }

    var border: Color {
        if usesDarkSurface {
            return isDarkScheme ? Color.white.opacity(0.16) : Color.black.opacity(0.12)
        }
        return Color.black.opacity(0.10)
    }

    var mark: Color {
        usesDarkSurface
            ? Color(red: 235 / 255, green: 235 / 255, blue: 237 / 255)
            : Color(red: 29 / 255, green: 29 / 255, blue: 31 / 255)
    }

    var effectiveBlinkerColor: BlinkerColor {
        if !usesDarkSurface && customColor == .lime {
            return .limeLightMode
        }
        return customColor
    }

    var accent: Color {
        Color(red: effectiveBlinkerColor.red, green: effectiveBlinkerColor.green, blue: effectiveBlinkerColor.blue)
    }

    var accentForeground: Color {
        effectiveBlinkerColor.prefersDarkForeground ? Color.black : Color.white
    }

    var secondaryText: Color {
        usesDarkSurface ? Color(white: 0.78) : Color.secondary
    }

    var gearBackground: Color {
        usesDarkSurface ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
    }

    var gearForeground: Color {
        usesDarkSurface ? Color(white: 0.78) : Color.secondary
    }

    var fallbackAppBackground: Color {
        usesDarkSurface ? Color(white: 0.22) : Color.black.opacity(0.10)
    }

    var fallbackAppForeground: Color {
        usesDarkSurface ? Color.white : Color.primary
    }
}

struct CompanionView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var state: CompanionState
    @ObservedObject var model: AppModel
    let onCharacterClick: () -> Void
    let onOpenApp: (String) -> Void
    let onShush: () -> Void
    let onOpenSettings: () -> Void

    private var palette: CompanionPalette {
        CompanionPalette(
            usesDarkSurface: state.hasNotch || colorScheme == .dark,
            isDarkScheme: colorScheme == .dark,
            customColor: model.blinkerColor
        )
    }

    private var peekMarkColor: Color {
        colorScheme == .dark
            ? Color(red: 235 / 255, green: 235 / 255, blue: 237 / 255)
            : Color(red: 29 / 255, green: 29 / 255, blue: 31 / 255)
    }

    private var peekAccentColor: Color {
        let effective = (colorScheme == .light && model.blinkerColor == .lime)
            ? BlinkerColor.limeLightMode
            : model.blinkerColor
        return Color(red: effective.red, green: effective.green, blue: effective.blue)
    }

    var body: some View {
        ZStack(alignment: state.hasNotch ? .topLeading : .top) {
            switch state.mode {
            case .tray:
                expandedTray
            case .peek:
                if state.hasNotch {
                    notchSidePeek
                } else {
                    topCenterPill
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: state.hasNotch ? .topLeading : .top)
        .onHover { state.isHovered = $0 }
    }

    private var isLedOn: Bool {
        state.mood != .shushed && (model.isLit || state.blinkPulse)
    }

    @ViewBuilder
    private func companionMark(
        mood: CompanionMood,
        peekingSideways: Bool,
        lime: Color,
        markColor: Color,
        dotDiameter: CGFloat
    ) -> some View {
        switch model.companionStyle {
        case .icon:
            BlinKeyBuddy(
                mood: mood,
                isLit: isLedOn,
                peekingSideways: peekingSideways,
                lime: lime,
                markColor: markColor
            )
        case .dot:
            GlowingDotBuddy(
                mood: mood,
                isLit: isLedOn,
                color: lime,
                diameter: dotDiameter
            )
        }
    }

    private var notchSidePeek: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: 12)
            companionMark(
                mood: state.mood,
                peekingSideways: true,
                lime: peekAccentColor,
                markColor: peekMarkColor,
                dotDiameter: 8
            )
            .frame(width: 30, height: 22)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .onTapGesture(perform: onCharacterClick)
        }
        .frame(height: max(state.notchHeight, 34))
        .offset(x: state.isShown ? 0 : -56)
        .opacity(state.isShown ? 1 : 0)
    }

    private var topCenterPill: some View {
        companionMark(
            mood: state.mood,
            peekingSideways: false,
            lime: peekAccentColor,
            markColor: peekMarkColor,
            dotDiameter: 8.5
        )
        .frame(width: 32, height: 24)
        .padding(.horizontal, 10)
        .padding(.top, 5)
        .padding(.bottom, 5)
        .contentShape(Rectangle())
        .onTapGesture(perform: onCharacterClick)
        .offset(y: state.isShown ? 0 : -42)
        .opacity(state.isShown ? 1 : 0)
    }

    private var trayMood: CompanionMood {
        if state.mood == .shushed { return .shushed }
        if isLedOn { return .alert }
        return state.unreadItems.isEmpty ? .peeked : state.mood
    }

    private var trayHeight: CGFloat {
        state.hasNotch ? max(state.notchHeight, 32) + 64 : 74
    }

    private var expandedTray: some View {
        VStack(spacing: 0) {
            if state.hasNotch {
                Spacer().frame(height: max(state.notchHeight - 2, 28))
            } else {
                Spacer().frame(height: 8)
            }

            HStack(spacing: 12) {
                companionMark(
                    mood: trayMood,
                    peekingSideways: false,
                    lime: palette.accent,
                    markColor: palette.mark,
                    dotDiameter: 8
                )
                .frame(width: 32, height: 24)
                .contentShape(Rectangle())
                .onTapGesture(perform: onCharacterClick)

                if state.unreadItems.isEmpty {
                    Text("All caught up")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                    Spacer(minLength: 4)
                } else {
                    HStack(spacing: 8) {
                        ForEach(state.unreadItems) { item in
                            UnreadAppButton(item: item, palette: palette) {
                                onOpenApp(item.id)
                            }
                        }
                    }
                    Spacer(minLength: 4)
                    if model.canHush {
                        Button(action: onShush) {
                            Text("Shh")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(palette.accentForeground)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(palette.accent))
                        }
                        .buttonStyle(.plain)
                        .help("Quiet blinking until something new arrives")
                    }
                }

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.gearForeground)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(palette.gearBackground))
                }
                .buttonStyle(.plain)
                .help("Open BlinKey settings")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 18,
                bottomTrailingRadius: 18,
                topTrailingRadius: 0,
                style: .continuous
            )
            .fill(palette.surface)
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 18,
                    bottomTrailingRadius: 18,
                    topTrailingRadius: 0,
                    style: .continuous
                )
                .stroke(palette.border, lineWidth: 0.75)
            )
        )
        .offset(y: state.isExpanded ? 0 : -(trayHeight + 6))
        .opacity(state.isExpanded ? 1 : 0)
    }
}

private struct UnreadAppButton: View {
    let item: CompanionState.UnreadItem
    let palette: CompanionPalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                iconImage
                    .frame(width: 32, height: 32)

                Text(item.badge)
                    .font(.system(size: 9.5, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color(red: 0.92, green: 0.28, blue: 0.25)))
                    .offset(x: 5, y: -4)
            }
        }
        .buttonStyle(.plain)
        .help("Open \(item.appName) (\(item.badge) unread)")
    }

    @ViewBuilder
    private var iconImage: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.id) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "app.fill")
                .resizable()
                .scaledToFit()
                .padding(5)
                .foregroundStyle(palette.fallbackAppForeground)
                .background(palette.fallbackAppBackground)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

private struct BlinKeyBuddy: View {
    let mood: CompanionMood
    let isLit: Bool
    let peekingSideways: Bool
    let lime: Color
    let markColor: Color

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 24, size.height / 18)
            let tx = (size.width - 24 * scale) / 2
            let ty = (size.height - 18 * scale) / 2
            context.translateBy(x: tx, y: ty)
            context.scaleBy(x: scale, y: scale)

            let bodyOpacity: Double = mood == .sleepy ? 0.72 : (mood == .shushed ? 0.56 : 1.0)

            var arch = Path()
            arch.move(to: CGPoint(x: 4, y: 13.0998))
            arch.addLine(to: CGPoint(x: 4, y: 11.5498))
            arch.addCurve(to: CGPoint(x: 5.68414, y: 7.48394), control1: CGPoint(x: 4, y: 10.0248), control2: CGPoint(x: 4.6058, y: 8.56227))
            arch.addCurve(to: CGPoint(x: 9.75, y: 5.7998), control1: CGPoint(x: 6.76247, y: 6.40561), control2: CGPoint(x: 8.22501, y: 5.7998))
            arch.addCurve(to: CGPoint(x: 13.8159, y: 7.48394), control1: CGPoint(x: 11.275, y: 5.7998), control2: CGPoint(x: 12.7375, y: 6.40561))
            arch.addCurve(to: CGPoint(x: 15.5, y: 11.5498), control1: CGPoint(x: 14.8942, y: 8.56227), control2: CGPoint(x: 15.5, y: 10.0248))
            arch.addLine(to: CGPoint(x: 15.5, y: 13.0998))
            arch.addLine(to: CGPoint(x: 13.7, y: 13.0998))
            arch.addLine(to: CGPoint(x: 13.7, y: 11.5498))
            arch.addCurve(to: CGPoint(x: 12.5431, y: 8.75673), control1: CGPoint(x: 13.7, y: 10.5022), control2: CGPoint(x: 13.2838, y: 9.4975))
            arch.addCurve(to: CGPoint(x: 9.75, y: 7.5998), control1: CGPoint(x: 11.8023, y: 8.01596), control2: CGPoint(x: 10.7976, y: 7.5998))
            arch.addCurve(to: CGPoint(x: 6.95693, y: 8.75673), control1: CGPoint(x: 8.70239, y: 7.5998), control2: CGPoint(x: 7.6977, y: 8.01596))
            arch.addCurve(to: CGPoint(x: 5.8, y: 11.5498), control1: CGPoint(x: 6.21616, y: 9.4975), control2: CGPoint(x: 5.8, y: 10.5022))
            arch.addLine(to: CGPoint(x: 5.8, y: 13.0998))
            arch.closeSubpath()
            context.fill(arch, with: .color(markColor.opacity(bodyOpacity)))

            let base = Path(roundedRect: CGRect(x: 1.5, y: 14.5, width: 16.5, height: 2.5), cornerRadius: 1.25)
            context.fill(base, with: .color(markColor.opacity(bodyOpacity)))

            let dotRect = CGRect(x: 16.1001, y: 5.75, width: 3.6, height: 3.6)
            if isLit {
                let glow = Path(ellipseIn: dotRect.insetBy(dx: -2.0, dy: -2.0))
                context.fill(glow, with: .color(lime.opacity(0.32)))
                context.fill(Path(ellipseIn: dotRect), with: .color(lime))

                let topRay = Path(roundedRect: CGRect(x: 17.3999, y: 1.0, width: 1.0, height: 2.95), cornerRadius: 0.5)
                context.fill(topRay, with: .color(lime))

                var sideRay = Path()
                sideRay.move(to: CGPoint(x: 20.25, y: 4.8299))
                sideRay.addLine(to: CGPoint(x: 21.92, y: 3.3999))
                context.stroke(sideRay, with: .color(lime), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
            } else {
                let ringColor = mood == .shushed ? markColor.opacity(0.42) : lime.opacity(0.55)
                context.stroke(
                    Path(ellipseIn: dotRect.insetBy(dx: 0.45, dy: 0.45)),
                    with: .color(ringColor),
                    lineWidth: 0.9
                )
            }
        }
        .shadow(color: isLit ? lime.opacity(0.45) : .clear, radius: isLit ? 5 : 0)
        .scaleEffect(x: mood == .sleepy ? 1.03 : 1.0, y: mood == .sleepy ? 0.88 : (isLit ? 1.08 : 1.0), anchor: .bottom)
        .rotationEffect(.degrees(mood == .sleepy ? -6 : (peekingSideways && isLit ? 5 : 0)), anchor: .bottom)
        .offset(y: isLit && mood == .alert ? -1.5 : 0)
        .animation(.spring(response: 0.22, dampingFraction: 0.62), value: isLit)
        .animation(.easeInOut(duration: 0.22), value: mood)
    }
}

private struct GlowingDotBuddy: View {
    let mood: CompanionMood
    let isLit: Bool
    let color: Color
    let diameter: CGFloat

    var body: some View {
        let dotOpacity: Double = mood == .sleepy ? 0.65 : (mood == .shushed ? 0.42 : 1.0)
        let boxSize = diameter * 2.0

        ZStack {
            Circle()
                .fill(color.opacity(0.28))
                .frame(width: diameter * 1.75, height: diameter * 1.75)
                .scaleEffect(isLit ? 1.0 : 0.65)
                .opacity(isLit ? 1.0 : 0.0)
            Circle()
                .fill(color.opacity(dotOpacity))
                .frame(width: diameter, height: diameter)
                .shadow(color: color.opacity(isLit ? 0.55 : 0.0), radius: 3.5)
                .scaleEffect(isLit ? (mood == .sleepy ? 0.92 : 1.08) : 0.72)
                .opacity(isLit ? 1.0 : 0.0)
            Circle()
                .stroke(color.opacity(mood == .shushed ? 0.38 : 0.62), lineWidth: 1.4)
                .frame(width: diameter * 0.9, height: diameter * 0.9)
                .scaleEffect(mood == .sleepy ? 0.88 : 1.0)
                .opacity(isLit ? 0.0 : 1.0)
        }
        .frame(width: boxSize, height: boxSize)
        .animation(.easeInOut(duration: 0.16), value: isLit)
        .animation(.easeInOut(duration: 0.2), value: mood)
    }
}
