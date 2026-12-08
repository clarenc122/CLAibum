import SwiftUI

/// Navigation stays in one coordinate space so the menu grows from its trigger.
struct GlassNavigation: View {
    @Binding var selection: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Namespace private var lens
    @State private var hovered: String?
    private let items = ["主页", "资料库", "黑胶", "音乐服务"]
    private let symbols = ["house.fill", "music.note.list", "opticaldisc.fill", "square.grid.2x2.fill"]
    private var motion: Animation { reduceMotion ? .linear(duration: 0.12) : .spring(response: 0.36, dampingFraction: 0.84) }

    var body: some View {
        let colors = meltColors(scheme)
        VStack(alignment: .leading, spacing: 6) {
            MeltBrandMark(iconSize: 26, showWordmark: true)
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 10)

            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                let active = selection == item
                let isHover = hovered == item
                Button {
                    withAnimation(motion) { selection = item }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: symbols[index])
                            .font(.system(size: 13, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? colors.accent : colors.textSecondary)
                            .frame(width: 18)
                        Text(LocalizedStringKey(item))
                            .font(.system(size: 13.5, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? colors.textPrimary : colors.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background {
                        // TSA-081 — a selection is a filament of light, not a
                        // button-shaped capsule. A filled row rectangle is what
                        // made the sidebar read as a list of grey pills.
                        if active {
                            HStack(spacing: 0) {
                                Capsule(style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [colors.accent.opacity(0.95),
                                                     colors.accent.opacity(0.35)],
                                            startPoint: .top, endPoint: .bottom)
                                    )
                                    .frame(width: 2.5, height: 17)
                                    .shadow(color: colors.accent.opacity(0.55), radius: 5)
                                    .matchedGeometryEffect(id: "selection", in: lens)
                                Spacer(minLength: 0)
                            }
                            .padding(.leading, 2)
                            .overlay(alignment: .leading) {
                                // Local optical pool: the accent bloom sits
                                // under the icon only and fades before the row
                                // ever reaches a rectangular edge.
                                RadialGradient(colors: [colors.accent.opacity(0.16), .clear],
                                               center: .leading, startRadius: 0, endRadius: 68)
                                    .frame(width: 110)
                                    .blendMode(.plusLighter)
                            }
                        } else if isHover {
                            RoundedRectangle(cornerRadius: MeltRadius.button, style: .continuous)
                                .fill(colors.hover.opacity(0.55))
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: MeltRadius.button, style: .continuous))
                }
                .buttonStyle(MeltBouncyButtonStyle())
                .onHover { inside in hovered = inside ? item : (hovered == item ? nil : hovered) }
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}
