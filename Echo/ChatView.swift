import EchoesCloudKit
import EchoesCore
import SwiftUI

struct ChatView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var session: CommunitySession
    var avatars: GatewayCommunityAvatarBinding? = nil
    var showsLoadingState = true
    var isActive = true
    @FocusState private var inputFocused: Bool
    @State private var atBottom = true
    @State private var reportID: String?
    var body: some View { NavigationStack { chatContent } }
    private var chatContent: some View {
        VStack(spacing: 0) {
            Text("Okolica około 3 km • wiadomości wygasają po 2 godzinach").font(.caption)
                .foregroundStyle(.secondary).padding(.horizontal)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 14) {
                        if session.nextCursor != nil {
                            Button("Wczytaj starsze") {
                                Task { await session.refreshMessages(older: true) }
                            }
                            .disabled(session.isLoadingMessages || !isActive)
                        }
                        if session.isLoadingMessages && !session.didLoadMessages {
                            if showsLoadingState { ProgressView("Wczytywanie wiadomości…") }
                        } else if session.usableCoordinate == nil {
                            if showsLoadingState {
                                ContentUnavailableView(
                                    "Czekamy na lokalizację", systemImage: "location.slash",
                                    description: Text("Kanał pojawi się po uzyskaniu aktualnej pozycji."))
                            }
                        } else if session.didLoadMessages && session.messages.isEmpty
                            && session.outgoingMessage == nil && session.pendingMessage == nil
                        {
                            ContentUnavailableView(
                                "W okolicy jest cicho", systemImage: "bubble.left.and.bubble.right",
                                description: Text("Możesz wysłać pierwszą wiadomość."))
                        }
                        ForEach(session.messages) { message in
                            MessageRow(
                                message: message, own: message.senderID == session.userID,
                                avatars: avatars
                            ).id(
                                message.id
                            )
                            .contextMenu {
                                if message.senderID != session.userID {
                                    Button("Zgłoś wiadomość", systemImage: "flag") {
                                        reportID = message.id
                                    }
                                    Button(
                                        "Zablokuj nadawcę", systemImage: "person.crop.circle.badge.xmark",
                                        role: .destructive
                                    ) {
                                        Task { await session.block(userID: message.senderID) }
                                    }
                                }
                            }
                        }
                        if let outgoing = session.outgoingMessage,
                            session.isSending || session.pendingMessage == nil
                        {
                            OutgoingMessageRow(message: outgoing)
                        } else if let pending = session.pendingMessage {
                            PendingMessageView(session: session, pending: pending).disabled(!isActive)
                        }
                        Color.clear.frame(height: 1).id("timeline-bottom")
                    }.padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onScrollGeometryChange(for: Bool.self) {
                    $0.contentSize.height - $0.visibleRect.maxY < 100
                } action: { _, value in
                    atBottom = value
                }
                .onChange(of: session.messages.last?.id) { _, _ in
                    guard atBottom else { return }
                    if reduceMotion {
                        proxy.scrollTo("timeline-bottom", anchor: .bottom)
                    } else {
                        withAnimation { proxy.scrollTo("timeline-bottom", anchor: .bottom) }
                    }
                }
                .onChange(of: session.outgoingMessage?.id) { _, id in
                    guard id != nil else { return }
                    atBottom = true
                    proxy.scrollTo("timeline-bottom", anchor: .bottom)
                }
            }
            HStack(alignment: .bottom) {
                TextField("Napisz wiadomość…", text: $session.draft, axis: .vertical)
                    .lineLimit(1...5).focused($inputFocused).textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("chat.draft")
                Button(action: send) {
                    Image(systemName: "paperplane.fill").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Wyślij wiadomość").accessibilityIdentifier("chat.send").disabled(
                    !isActive || !session.canSend || session.pendingMessage != nil)
            }.padding().background(.regularMaterial)
            if session.draft.utf16.count > CommunityPolicy.maximumMessageLength {
                Text("Wiadomość może mieć najwyżej 500 znaków.").font(.caption).foregroundStyle(
                    Color.meddleCoral)
            }
        }
        .safeAreaInset(edge: .top) { SessionFeedback(session: session) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if inputFocused {
                KeyboardDismissControl(identifier: "chat.keyboard.hide") { inputFocused = false }
            }
        }
        .background(Color.meddleNavy).navigationTitle("Lokalny kanał").navigationBarTitleDisplayMode(
            .inline
        )
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Zamknij") { dismiss() } }
        }
        .task(id: isActive) {
            guard !Task.isCancelled else { return }
            guard isActive else { closePresentation(); return }
            session.isChatOpen = true
            await session.refreshMessages()
        }
        .onChange(of: isActive) { _, active in
            if !active { closePresentation() }
        }
        .onDisappear { closePresentation() }
        .confirmationDialog(
            "Zgłoś wiadomość",
            isPresented: Binding(get: { reportID != nil }, set: { if !$0 { reportID = nil } }),
            titleVisibility: .visible
        ) {
            ForEach(["Spam", "Nękanie lub groźby", "Inna niedozwolona treść"], id: \.self) { reason in
                Button(reason) {
                    if let id = reportID { Task { await session.report(messageID: id, reason: reason) } }
                    reportID = nil
                }
            }
        }
    }
    private func closePresentation() {
        session.isChatOpen = false
        inputFocused = false
        reportID = nil
    }
    private func send() {
        guard isActive else { return }
        atBottom = true
        Task { _ = await session.sendDraft() }
    }
}

private struct MessageRow: View {
    let message: ChatMessage
    let own: Bool
    let avatars: GatewayCommunityAvatarBinding?
    var body: some View {
        HStack {
            if own { Spacer(minLength: 35) }
            if !own, let avatars, message.avatarReference != nil {
                CommunityAvatarView(
                    avatars: avatars, reference: message.avatarReference, surface: .message(message.id),
                    name: message.senderName, size: 36, color: .meddleTeal)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(own ? "Ty" : message.senderName).font(.caption.bold()).foregroundStyle(
                    Color.meddleTeal)
                Text(message.text).textSelection(.enabled)
                Text(Date(timeIntervalSince1970: message.timestamp / 1000), style: .time).font(.caption2)
                    .foregroundStyle(.secondary)
                if own { Text("Wysłano").font(.caption2).foregroundStyle(.secondary) }
            }
            .padding(12).background(
                own ? Color.meddleCoral.opacity(0.25) : Color.white.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 16))
            if own, let avatars, message.avatarReference != nil {
                CommunityAvatarView(
                    avatars: avatars, reference: message.avatarReference, surface: .message(message.id),
                    name: message.senderName, size: 36)
            }
            if !own { Spacer(minLength: 35) }
        }.accessibilityElement(children: .combine)
    }
}

private struct OutgoingMessageRow: View {
    let message: OutgoingCommunityMessage
    var body: some View {
        HStack {
            Spacer(minLength: 35)
            VStack(alignment: .leading, spacing: 5) {
                Text("Ty").font(.caption.bold()).foregroundStyle(Color.meddleTeal)
                Text(message.text).textSelection(.enabled).accessibilityIdentifier("chat.outgoing.text")
                Text(message.state == .sending ? "Wysyłanie…" : "Nie potwierdzono wysłania")
                    .font(.caption2).foregroundStyle(.secondary)
                    .accessibilityIdentifier("chat.outgoing.status")
            }.padding(12)
                .background(Color.meddleCoral.opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
        }.accessibilityElement(children: .contain).accessibilityIdentifier("chat.outgoing")
    }
}
