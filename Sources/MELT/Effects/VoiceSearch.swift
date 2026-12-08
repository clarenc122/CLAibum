import SwiftUI

/// Search field with voice input. While listening the field goes neutral — no
/// coloured rim, no glow, no transcript; the real listening UI is the single
/// centre dock, so this bar stays quiet and only carries the stop control.
struct VoiceSearchBar: View {
    @Binding var text: String
    var onSubmit: (String) -> Void = { _ in }
    let voice: VoiceInput

    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var listening: Bool { voice.phase == .listening }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: listening ? "waveform" : "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .symbolEffect(.variableColor.iterative, isActive: listening && !reduce)

            if listening {
                Spacer(minLength: 0)
            } else {
                TextField("搜索，或按麦克风说话", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .focused($focused)
                    .onSubmit { onSubmit(text) }
            }

            Button {
                voice.toggle { value in
                    text = value
                    onSubmit(value)
                }
            } label: {
                ZStack {
                    Circle().fill(.ultraThinMaterial)
                    Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6)
                    Image(systemName: listening ? "stop.fill" : "mic.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 26, height: 26)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(listening ? "停止语音输入" : "开始语音输入")
            .help(listening ? "停止并填入识别结果" : "用麦克风搜索")
        }
        .padding(.horizontal, 12)
        .frame(minWidth: 200, idealWidth: 268, maxWidth: 290)
        .frame(height: 36)
        .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
        .onExitCommand { if listening { voice.cancel() } }
        .alert("语音输入", isPresented: Binding(get: { voice.message != nil }, set: { if !$0 { voice.message = nil } })) {
            Button("好") { voice.message = nil }
        } message: {
            Text(voice.message ?? "")
        }
    }
}
