import SwiftUI

// MARK: - Glass verbs
//
// Native equivalents of two interaction verbs from the Liquid Glass UI kit
// (bilalgursen/liquid-glass, MIT). The kit itself is React + WebGL2 and its
// licence of use forbids porting the engine, so MELT draws these with the
// system's real glass (NSGlassEffectView / .glassEffect) instead:
//
//   Merge — an async action whose arrow droplet melts into the body and stays
//           merged through busy → done, then separates again.
//   Drag  — a deliberate action a stray click must not trigger: drag the glass
//           thumb to the end; release early and it springs back.
//
// Press / Travel / Slide / Flip / Hold already exist natively in MELT
// (MeltBouncyButtonStyle, MeltSegmented, QuietSlider, MeltLiquidSwitch, meltGlass).

// MARK: - Merge · async glass action button

struct MeltGlassMergeButton: View {
    let title: String
    let busyTitle: String
    let doneTitle: String
    var busy: Bool
    var disabled: Bool = false
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var done = false
    @State private var hovering = false

    private var colors: MeltColors { meltColors(scheme) }
    private var merged: Bool { busy || done }

    var body: some View {
        Button {
            guard !busy, !done, !disabled else { return }
            action()
        } label: {
            HStack(spacing: 7) {
                if busy {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.8)
                } else if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(colors.success)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(done ? doneTitle : (busy ? busyTitle : title))
                    .font(MeltFont.control)
                    .foregroundStyle(disabled ? colors.textDisabled : colors.textPrimary)
                    .contentTransition(.opacity)

                // The arrow lives in its own droplet at rest; while the action
                // runs it melts into the body and only separates once settled.
                if !merged {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(colors.textSecondary)
                        .frame(width: 18, height: 18)
                        .background(droplet)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, merged ? 12 : 4)
            .frame(height: 28)
            .background(bodyGlass)
            .scaleEffect(hovering && !merged && !reduce ? 1.03 : 1.0)
            .animation(reduce ? nil : .spring(response: 0.34, dampingFraction: 0.72), value: merged)
            .animation(reduce ? nil : .easeOut(duration: 0.16), value: hovering)
        }
        .buttonStyle(.plain)
        .disabled(disabled || busy)
        .onHover { hovering = $0 }
        .onChange(of: busy) { was, now in
            if was && !now {
                withAnimation(reduce ? nil : .spring(response: 0.3, dampingFraction: 0.8)) { done = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.25)) { done = false }
                }
            }
        }
        .accessibilityLabel(done ? doneTitle : (busy ? busyTitle : title))
    }

    @ViewBuilder private var bodyGlass: some View {
        if #available(macOS 26.0, *) {
            Capsule(style: .continuous)
                .fill(colors.surfaceSunken)
                .glassEffect(.clear.interactive(), in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(colors.separator, lineWidth: 0.7))
        } else {
            Capsule(style: .continuous)
                .fill(colors.surfaceElevated)
                .overlay(Capsule(style: .continuous).strokeBorder(colors.separator, lineWidth: 0.7))
                .shadow(color: .black.opacity(scheme == .dark ? 0.25 : 0.08), radius: 4, y: 2)
        }
    }

    @ViewBuilder private var droplet: some View {
        if #available(macOS 26.0, *) {
            Circle()
                .fill(colors.selected.opacity(0.5))
                .glassEffect(.clear, in: Circle())
        } else {
            Circle()
                .fill(colors.selected)
                .overlay(Circle().strokeBorder(colors.separator, lineWidth: 0.6))
        }
    }
}

// MARK: - Drag · slide to confirm

struct MeltGlassSlideToConfirm: View {
    let title: String
    let doneTitle: String
    var width: CGFloat = 168
    var height: CGFloat = 30
    var tint: Color? = nil
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var dragX: CGFloat = 0
    @State private var dragging = false
    @State private var done = false

    private var colors: MeltColors { meltColors(scheme) }
    private var ink: Color { tint ?? colors.accent }
    private var thumbSize: CGFloat { height - 6 }
    private var travel: CGFloat { max(1, width - thumbSize - 6) }
    private var fraction: CGFloat { min(1, max(0, dragX / travel)) }

    var body: some View {
        ZStack(alignment: .leading) {
            track

            // Progress fill grows behind the thumb as it travels.
            Capsule(style: .continuous)
                .fill(ink.opacity(done ? 0.30 : 0.16 + 0.10 * fraction))
                .frame(width: done ? width : 6 + thumbSize + dragX)
                .padding(3)

            Text(done ? doneTitle : title)
                .font(MeltFont.micro)
                .foregroundStyle(done ? colors.success : colors.textSecondary)
                .opacity(done ? 1 : Double(1 - fraction * 1.4))
                .frame(width: width, alignment: .center)
                .offset(x: done ? 0 : 6)
                .allowsHitTesting(false)

            thumb
                .offset(x: 3 + (done ? travel : dragX))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            guard !done else { return }
                            dragging = true
                            dragX = min(travel, max(0, g.translation.width))
                        }
                        .onEnded { _ in
                            dragging = false
                            if dragX >= travel * 0.92 {
                                withAnimation(reduce ? nil : .spring(response: 0.28, dampingFraction: 0.8)) {
                                    dragX = travel
                                    done = true
                                }
                                action()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                                    withAnimation(reduce ? nil : .spring(response: 0.42, dampingFraction: 0.74)) {
                                        done = false
                                        dragX = 0
                                    }
                                }
                            } else {
                                // Released early: spring back, nothing happens.
                                withAnimation(reduce ? nil : .spring(response: 0.4, dampingFraction: 0.68)) { dragX = 0 }
                            }
                        }
                )
        }
        .frame(width: width, height: height)
        .animation(reduce ? nil : .easeOut(duration: 0.12), value: dragging)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityHint(tr("拖动滑块到最右侧以确认", "Drag the thumb to the far end to confirm"))
        .accessibilityAction { if !done { action(); flashDone() } }
    }

    private func flashDone() {
        withAnimation(reduce ? nil : .spring(response: 0.28, dampingFraction: 0.8)) { done = true; dragX = travel }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(reduce ? nil : .spring(response: 0.42, dampingFraction: 0.74)) { done = false; dragX = 0 }
        }
    }

    @ViewBuilder private var track: some View {
        if #available(macOS 26.0, *) {
            Capsule(style: .continuous)
                .fill(colors.surfaceSunken)
                .glassEffect(.clear, in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(colors.separator, lineWidth: 0.7))
        } else {
            Capsule(style: .continuous)
                .fill(colors.surfaceSunken)
                .overlay(Capsule(style: .continuous).strokeBorder(colors.separator, lineWidth: 0.7))
        }
    }

    @ViewBuilder private var thumb: some View {
        let lens = dragging || done
        Group {
            if #available(macOS 26.0, *) {
                Capsule(style: .continuous)
                    .fill(.white.opacity(lens ? 0.24 : 0.16))
                    .glassEffect(lens ? .clear.interactive() : .clear, in: Capsule(style: .continuous))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.8), .white.opacity(0.2)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                    )
            } else {
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [.white, .white.opacity(0.88)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule(style: .continuous).strokeBorder(.black.opacity(0.12), lineWidth: 0.6))
                    .shadow(color: .black.opacity(0.22), radius: 3, y: 1.5)
            }
        }
        .overlay {
            Image(systemName: done ? "checkmark" : "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(done ? colors.success : (scheme == .dark ? .white.opacity(0.85) : .black.opacity(0.6)))
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: thumbSize + (dragging ? 6 : 0), height: thumbSize)
        .shadow(color: .black.opacity(scheme == .dark ? 0.3 : 0.12), radius: dragging ? 6 : 3, y: 1.5)
    }
}
