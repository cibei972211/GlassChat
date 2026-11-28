import SwiftUI

/// 单条消息气泡：对方靠左深灰，己方靠右彩色，带小尾巴；
/// 开启毛玻璃开关后气泡切换为半透明磨砂样式。
struct MessageBubbleView: View {
    @EnvironmentObject var store: ChatStore
    let message: ChatMessage
    let isRight: Bool
    let isLastUser: Bool

    var body: some View {
        VStack(alignment: isRight ? .trailing : .leading, spacing: 3) {
            HStack {
                if isRight { Spacer(minLength: 64) }

                VStack(alignment: .leading, spacing: 5) {
                    if !message.subject.isEmpty {
                        Text(message.subject)
                            .font(.caption)
                            .bold()
                            .opacity(0.8)
                    }
                    Text(message.content)
                        .font(.body)
                        .textSelection(.enabled)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(bubbleBackground)
                .clipShape(BubbleShape(isRight: isRight))

                if !isRight { Spacer(minLength: 64) }
            }

            if isRight, isLastUser, store.settings.readReceipt, let readAt = message.readAt {
                Text("已读 \(readAt.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .opacity(0.65)
                    .padding(.trailing, 2)
            }
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder private var bubbleBackground: some View {
        let base = Color(hex: isRight ? store.settings.myBubbleHex : store.settings.theirBubbleHex)
        if store.settings.frostedBubbles {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                base.opacity(0.55)
            }
        } else {
            base
        }
    }
}
