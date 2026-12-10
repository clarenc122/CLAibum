import SwiftUI

/// Reference 1: a sliding glass lens, a warm/cool rim and dissipating particles.
struct GlassAppearanceSwitch: View {
    var beforeChange: () -> Void = {}
    @AppStorage("appearance") private var appearance = "system"
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var burst: Date?
    private var dark: Bool { appearance == "system" ? scheme == .dark : appearance == "dark" }
    private var tint: Color { dark ? Color(red: 0.64, green: 0.60, blue: 1) : Color(red: 1, green: 0.72, blue: 0.24) }
    var body: some View {
        Button {
            beforeChange()
            withAnimation(reduce ? nil : .spring(response: 0.48, dampingFraction: 0.7)) { appearance = dark ? "light" : "dark" }
            burst = reduce ? nil : Date()
        } label: {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 19).fill(dark ? Color.black.opacity(0.42) : Color.black.opacity(0.07))
                    .overlay(RoundedRectangle(cornerRadius: 19).stroke(.black.opacity(0.16), lineWidth: 1))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(dark ? 0.07 : 0.32), lineWidth: 1).padding(1))
                RoundedRectangle(cornerRadius: 15).fill(tint.opacity(0.38)).frame(width: 36, height: 30)
                    .blur(radius: 6).offset(x: dark ? 3 : 35, y: dark ? 5 : -4)
                ZStack {
                    RoundedRectangle(cornerRadius: 15).fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 15).fill(LinearGradient(colors: [.white.opacity(0.20), .white.opacity(0.02), tint.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    RoundedRectangle(cornerRadius: 15).stroke(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.06), tint.opacity(0.7)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                    Image(systemName: dark ? "moon.stars.fill" : "sun.max.fill")
                        .font(.system(size: 14, weight: .light)).foregroundStyle(dark ? .white.opacity(0.85) : .black.opacity(0.62))
                        .contentTransition(.symbolEffect(.replace))
                }.frame(width: 36, height: 30)
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 2).offset(x: dark ? 4 : 35)
            }.frame(width: 74, height: 38).contentShape(RoundedRectangle(cornerRadius: 19))
        }.buttonStyle(.plain).accessibilityLabel(dark ? "切换浅色外观" : "切换深色外观")
            .overlay {
                if let burst, !reduce {
                    SwitchParticles(start: burst, tint: tint).frame(width: 140, height: 100)
                        .offset(x: dark ? -14 : 14).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .task(id: burst) {
                guard burst != nil else { return }
                do { try await Task.sleep(for: .milliseconds(1300)); burst = nil } catch { }
            }
    }
}

struct SwitchParticles: View {
    let start: Date
    let tint: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { timeline in
            let age = timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                for i in 0..<48 {
                    let particle = MotionMath.particle(index: i, age: age)
                    guard particle.opacity > 0 else { continue }
                    let center = CGPoint(x: size.width/2 + particle.x, y: size.height/2 + particle.y)
                    let radius = i % 4 == 0 ? 2.0 : 1.2
                    let rect = CGRect(x: center.x-radius, y: center.y-radius, width: radius*2, height: radius*2)
                    context.opacity = particle.opacity
                    context.fill(Path(ellipseIn: rect.insetBy(dx: -2, dy: -2)), with: .color(tint.opacity(0.15)))
                    context.fill(Path(ellipseIn: rect), with: .color(i % 3 == 0 ? .white : tint))
                    if i % 6 == 0 {
                        var spark = Path()
                        spark.move(to: CGPoint(x: center.x-3, y: center.y)); spark.addLine(to: CGPoint(x: center.x+3, y: center.y))
                        spark.move(to: CGPoint(x: center.x, y: center.y-3)); spark.addLine(to: CGPoint(x: center.x, y: center.y+3))
                        context.stroke(spark, with: .color(.white), lineWidth: 0.7)
                    }
                }
            }
        }
    }
}

/// One floating glass menu, anchored to its trigger. No fixed dark panel, no
/// duplicated inner card, no page-wide pink light: the panel inherits the page
/// theme and only adds a thin specular rim.
struct GlassLanguagePicker: View {
    @AppStorage("language") private var language = "zh-Hans"
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var expanded = false
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private var english: Bool { language == "en" }
    private var items: [(code: String, name: String)] { [("zh-Hans", "简体中文"), ("en", "English")] }

    var body: some View {
        Button {
            highlighted = items.firstIndex { $0.code == language } ?? 0
            withAnimation(MeltMotion.soft(reduce)) { expanded.toggle() }
            if expanded { focused = true }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "globe").font(.system(size: 11.5, weight: .medium))
                Text(tr("语言", "Language")).font(MeltFont.control)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .rotationEffect(.degrees(expanded ? 180 : 0))
                    .foregroundStyle(meltColors(scheme).textTertiary)
            }
            .foregroundStyle(meltColors(scheme).textSecondary)
            .padding(.horizontal, 13)
            .frame(height: 34)
            .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("语言", "Language"))
        .accessibilityValue(english ? "English" : "简体中文")
        .popover(isPresented: $expanded, arrowEdge: .bottom) {
            menu
                .presentationBackground(.clear)
        }
        .task {
            if ProcessInfo.processInfo.environment["MELT_LANGUAGE_MENU"] == "1", !expanded {
                try? await Task.sleep(for: .milliseconds(400))
                highlighted = items.firstIndex { $0.code == language } ?? 0
                expanded = true
            }
        }
    }

    private var menu: some View {
        let colors = meltColors(scheme)
        return VStack(alignment: .leading, spacing: 4) {
            Text(tr("语言", "Language"))
                .font(MeltFont.micro)
                .foregroundStyle(colors.textTertiary)
                .tracking(0.5)
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 2)

            ForEach(Array(items.enumerated()), id: \.element.code) { index, item in
                row(item, index: index, colors: colors)
            }
        }
        .padding(8)
        .frame(width: 232)
        .meltGlass(.floating, radius: MeltRadius.menu, shadow: true)
        .overlay {
            // A quiet pointer is fused into the top edge instead of a black triangle.
            Triangle()
                .fill(colors.surfaceElevated)
                .frame(width: 12, height: 5)
                .overlay(Triangle().stroke(colors.separator, lineWidth: 0.6))
                .offset(y: -8)
                .accessibilityHidden(true)
        }
        .scaleEffect(expanded ? 1 : 0.97, anchor: .top)
        .opacity(expanded ? 1 : 0)
        .animation(MeltMotion.soft(reduce), value: expanded)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.return) { choose(items[highlighted].code); return .handled }
        .onKeyPress(.space) { choose(items[highlighted].code); return .handled }
        .onKeyPress(.escape) { withAnimation(MeltMotion.soft(reduce)) { expanded = false }; return .handled }
        .onAppear { focused = true }
    }

    private func row(_ item: (code: String, name: String), index: Int, colors: MeltColors) -> some View {
        let selected = language == item.code
        let hovered = highlighted == index
        return Button {
            choose(item.code)
        } label: {
            HStack(spacing: 8) {
                Text(item.name)
                    .font(.system(size: 13.5, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? colors.textPrimary : colors.textSecondary)
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(colors.accent)
                    .opacity(selected ? 1 : 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background {
                RoundedRectangle(cornerRadius: MeltRadius.row, style: .continuous)
                    .fill(hovered && !selected ? colors.hover : .clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: MeltRadius.row, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in
            guard inside else { return }
            highlighted = index
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func move(_ delta: Int) {
        highlighted = min(max(0, highlighted + delta), items.count - 1)
    }

    private func choose(_ code: String) {
        guard language != code else {
            withAnimation(MeltMotion.soft(reduce)) { expanded = false }
            return
        }
        withAnimation(MeltMotion.soft(reduce)) {
            language = code
            expanded = false
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct LiquidPanel: Shape {
    var position: Double
    var animatableData: Double { get { position } set { position = newValue } }
    func path(in rect: CGRect) -> Path {
        let swell = sin(position * .pi) * 9
        let r = 25.0
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: r, y: 0))
        p.addCurve(to: CGPoint(x: w-r, y: 0), control1: CGPoint(x: w*0.35, y: swell*0.35), control2: CGPoint(x: w*0.7, y: -swell*0.15))
        p.addQuadCurve(to: CGPoint(x: w, y: r), control: CGPoint(x: w, y: 0))
        p.addCurve(to: CGPoint(x: w, y: h-r), control1: CGPoint(x: w-swell, y: h*0.35), control2: CGPoint(x: w+swell*0.35, y: h*0.7))
        p.addQuadCurve(to: CGPoint(x: w-r, y: h), control: CGPoint(x: w, y: h))
        p.addCurve(to: CGPoint(x: r, y: h), control1: CGPoint(x: w*0.7, y: h-swell*0.3), control2: CGPoint(x: w*0.3, y: h+swell*0.15))
        p.addQuadCurve(to: CGPoint(x: 0, y: h-r), control: CGPoint(x: 0, y: h))
        p.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: swell, y: h*0.7), control2: CGPoint(x: -swell*0.35, y: h*0.3))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
        p.closeSubpath()
        return p
    }
}

func localized(_ key: String, locale: Locale? = nil) -> String {
    let language = locale?.identifier ?? UserDefaults.standard.string(forKey: "language") ?? "zh-Hans"
    guard let path = Bundle.main.path(forResource: language, ofType: "lproj"), let bundle = Bundle(path: path) else { return key }
    return bundle.localizedString(forKey: key, value: key, table: nil)
}
