import SwiftUI
import AppKit

/// Official service marks, shipped as bundled artwork in `Resources/ServiceIcons`.
/// Everything is clipped to a continuous squircle with a slight overscan so the
/// source image's own margin never shows as a square edge.
struct ServiceIcon: View {
    let providerID: String
    var size: CGFloat = 28

    private static var cache: [String: NSImage] = [:]

    private var image: NSImage? {
        if let cached = Self.cache[providerID] { return cached }
        guard let url = Bundle.main.url(forResource: providerID, withExtension: "png", subdirectory: "ServiceIcons"),
              let loaded = NSImage(contentsOf: url) else { return nil }
        Self.cache[providerID] = loaded
        return loaded
    }

    var body: some View {
        Group {
            if let image {
                let shape = RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size * 1.04, height: size * 1.04)
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    // Liquid Glass: a soft specular sweep across the top-left face.
                    .overlay(
                        shape
                            .fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(0.22), location: 0),
                                        .init(color: .white.opacity(0.05), location: 0.32),
                                        .init(color: .clear, location: 0.55),
                                        .init(color: .black.opacity(0.07), location: 1)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .blendMode(.plusLighter)
                            .allowsHitTesting(false)
                    )
                    // Glass edge: bright rim on top, darkened lip at the bottom.
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.55), .white.opacity(0.16), .black.opacity(0.10)],
                                startPoint: .top,
                                endPoint: .bottom
                                ),
                            lineWidth: 0.8
                        )
                    )
                    .overlay(shape.strokeBorder(Color.black.opacity(0.08), lineWidth: 0.4))
                    .shadow(color: .black.opacity(0.18), radius: size * 0.16, y: size * 0.06)
            } else {
                RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: providerID == "local" ? "folder.fill" : "music.note")
                            .font(.system(size: size * 0.4, weight: .medium))
                            .foregroundStyle(.secondary)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7)
                    )
            }
        }
        .accessibilityLabel(Text(providerID))
    }
}

/// The one solid control on the services page: a monochrome capsule.
struct ServicePillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.72 : 0.9)))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

/// Secondary text-only action, quiet until hovered or pressed.
struct ServiceQuietStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.06 : 0.0)))
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.18), value: configuration.isPressed)
    }
}

struct ServiceRow: View {
    let provider: MusicProvider
    let selected: Bool
    let subtitle: String
    let visible: Bool
    let toggle: (Bool) -> Void
    let select: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 11) {
                ServiceIcon(providerID: provider.id, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(provider.name)).font(.system(size: 13, weight: .medium))
                    Text(subtitle).font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button {
                    toggle(!visible)
                } label: {
                    Image(systemName: visible ? "eye" : "eye.slash")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(visible ? 0.55 : 0.28))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(hovering ? 0.06 : 0)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(visible ? tr("在主页显示此来源", "Show this source on Home") : tr("在主页隐藏此来源", "Hide this source on Home"))
                .accessibilityLabel(tr("在主页显示此来源", "Show this source on Home"))
                .accessibilityValue(visible ? tr("开", "On") : tr("关", "Off"))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(selected ? 0.085 : hovering ? 0.04 : 0))
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct ServiceRowDrop: DropDelegate {
    let target: String
    let providers: [MusicProvider]
    let commit: ([String]) -> Void

    func performDrop(info: DropInfo) -> Bool {
        guard let item = info.itemProviders(for: [.text]).first else { return false }
        item.loadObject(ofClass: NSString.self) { object, _ in
            guard let dragged = object as? String else { return }
            DispatchQueue.main.async {
                var ids = providers.map(\.id)
                guard let from = ids.firstIndex(of: dragged), let to = ids.firstIndex(of: target), from != to else { return }
                ids.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
                commit(ids)
            }
        }
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
}
