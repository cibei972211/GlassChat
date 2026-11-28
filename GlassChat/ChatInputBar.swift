import SwiftUI

/// 底部输入栏：加号菜单 + 双层输入框（主题行 + 主输入区）+ 语音 + 发送
struct ChatInputBar: View {
    @EnvironmentObject var store: ChatStore
    let conversationID: String

    var onExport: () -> Void
    var onClear: () -> Void
    var onRename: () -> Void

    @State var subject = ""
    @State var draft = ""
    @StateObject var speech = SpeechInputService()
    @FocusState var focused: Bool

    var body: some View {
        GlassPanel(cornerRadius: 24, padding: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                Menu {
                    Button {
                        onExport()
                    } label: {
                        Label("导出本会话", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        onClear()
                    } label: {
                        Label("清空聊天记录", systemImage: "trash")
                    }
                    Button {
                        onRename()
                    } label: {
                        Label("重命名会话", systemImage: "pencil")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(.blue)
                        .frame(width: 34, height: 34)
                }

                VStack(spacing: 5) {
                    TextField("主题", text: $subject)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 10))

                    inputField
                }

                micButton

                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(canSend ? Color.blue : Color.secondary.opacity(0.4))
                }
                .disabled(!canSend)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .onChange(of: speech.transcript) { _, new in
            if speech.isRecording { draft = new }
        }
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.isGenerating
    }

    @ViewBuilder private var inputField: some View {
        if store.settings.enterSends {
            TextField("iMessage 信息", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .onSubmit { send() }
        } else {
            TextEditor(text: $draft)
                .focused($focused)
                .frame(minHeight: 26, maxHeight: 96)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

    private var micButton: some View {
        Button {
            if speech.isRecording {
                speech.stop()
                if !speech.transcript.isEmpty { draft = speech.transcript }
            } else {
                speech.toggle()
            }
        } label: {
            Image(systemName: speech.isRecording ? "mic.fill" : "mic")
                .font(.system(size: 20))
                .foregroundStyle(speech.isRecording ? Color.red : Color.secondary)
                .frame(width: 32, height: 32)
        }
    }

    private func send() {
        let text = draft
        let subj = subject
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        draft = ""
        subject = ""
        focused = false
        Task {
            await store.send(text: text, subject: subj, conversationID: conversationID)
        }
    }
}
