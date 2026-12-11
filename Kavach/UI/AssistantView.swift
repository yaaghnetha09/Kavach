import SwiftUI

/// Legal and emergency guidance assistant. Answers come from a built in knowledge base.
struct AssistantView: View {
    let model: AppModel
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(label: "Help and guidance", title: "Safety assistant")
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 10)
            ScreenScroll {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(model.messages) { message in
                        bubble(message)
                    }
                    if model.assistantTyping {
                        typing
                    }
                    if model.messages.count < 3 {
                        suggestions
                    }
                    Color.clear.frame(height: 4).id("end")
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            }
            .defaultScrollAnchor(.bottom)
            inputBar
        }
        .padding(.bottom, 84)
    }

    // MARK: Messages

    @ViewBuilder
    private func bubble(_ message: ChatMessage) -> some View {
        if message.isUser {
            HStack {
                Spacer(minLength: 50)
                Text(message.text)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(LinearGradient(colors: [Palette.accentDeep, Palette.accentBright], startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                IconBadge(symbol: "sparkles", color: Palette.violet, size: 32)
                VStack(alignment: .leading, spacing: 8) {
                    Text(message.text)
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(message.points.enumerated()), id: \.offset) { _, point in
                        HStack(alignment: .top, spacing: 8) {
                            Circle().fill(Palette.accent).frame(width: 5, height: 5).padding(.top, 7)
                            Text(point)
                                .font(.system(size: 14))
                                .foregroundStyle(Palette.text.opacity(0.9))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if let source = message.source {
                        HStack(spacing: 6) {
                            Image(systemName: "book.closed.fill").font(.system(size: 10))
                            Text(source).font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(Palette.dim)
                    }
                    if !message.actions.isEmpty {
                        RowScroll(spacing: 8) {
                            ForEach(message.actions) { action in
                                Button {
                                    model.perform(action)
                                } label: {
                                    Label(action.title, systemImage: action.symbol)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Palette.accent)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Palette.accent.opacity(0.14), in: Capsule())
                                        .overlay(Capsule().strokeBorder(Palette.accent.opacity(0.4), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(14)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))
                Spacer(minLength: 20)
            }
        }
    }

    private var typing: some View {
        HStack(spacing: 10) {
            IconBadge(symbol: "sparkles", color: Palette.violet, size: 32)
            TimelineView(.animation(minimumInterval: 0.15)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { index in
                        let lift = 0.5 + 0.5 * sin(t * 6 - Double(index) * 0.9)
                        Circle()
                            .fill(Palette.violet.opacity(0.4 + 0.6 * lift))
                            .frame(width: 8, height: 8)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Palette.card, in: Capsule())
            Spacer()
        }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Try asking", color: Palette.sub)
            ForEach(Knowledge.suggestions, id: \.self) { text in
                Button {
                    model.ask(text)
                } label: {
                    HStack {
                        Text(text)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 6)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.violet)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.violet.opacity(0.3), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 6)
    }

    // MARK: Input

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Ask about rights, helplines, first aid", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .foregroundStyle(Palette.text)
                .submitLabel(.send)
                .onSubmit(send)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Palette.card, in: Capsule())
                .overlay(Capsule().strokeBorder(Palette.line, lineWidth: 1))
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Palette.accent, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || model.assistantTyping)
            .opacity(draft.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    private func send() {
        let text = draft
        draft = ""
        model.ask(text)
    }
}
