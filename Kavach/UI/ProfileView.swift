import SwiftUI

/// Account and trusted contacts.
struct ProfileView: View {
    let model: AppModel
    @State private var adding = false
    @State private var name = ""
    @State private var relation = ""
    @State private var phone = "+91"
    @State private var failed = false

    var body: some View {
        ZStack {
            AppBackground()
            ScreenScroll {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        ScreenHeader(label: "Account", title: "Your profile")
                        Button {
                            model.page = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Palette.sub)
                                .frame(width: 38, height: 38)
                                .background(Palette.card, in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 22)

                    HStack(spacing: 14) {
                        Text(String(model.firstName.prefix(1)))
                            .font(.system(size: 28, weight: .bold, design: .serif))
                            .foregroundStyle(.white)
                            .frame(width: 64, height: 64)
                            .background(LinearGradient(colors: [Palette.accentDeep, Palette.accentBright], startPoint: .topLeading,
                                                       endPoint: .bottomTrailing), in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(model.userName).font(.display(22)).foregroundStyle(Palette.text)
                            Text(AppModel.pretty(model.userPhone)).font(.system(size: 13)).foregroundStyle(Palette.sub)
                            Pill(text: "Signed in with Google", symbol: "checkmark.seal.fill", color: Palette.safe)
                        }
                        Spacer(minLength: 0)
                    }
                    .card(padding: 16)

                    contactsCard

                    Button {
                        model.signOut()
                    } label: {
                        Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.coral))
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
        }
    }

    private var contactsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionLabel(text: "Trusted contacts")
                Spacer()
                Text("\(model.contacts.count) of 5")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.sub)
            }
            ForEach(model.contacts) { contact in
                HStack(spacing: 12) {
                    Text(contact.initials)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 40, height: 40)
                        .background(Palette.accent.opacity(0.22), in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(contact.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.text)
                        Text("\(contact.relation), \(AppModel.pretty(contact.phone))")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.sub)
                    }
                    Spacer()
                    Button {
                        model.removeContact(contact.id)
                    } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: 20)).foregroundStyle(Palette.dim)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(contact.name)")
                }
            }
            if adding {
                VStack(spacing: 8) {
                    field("Name", text: $name)
                    field("Relation", text: $relation)
                    field("Phone, E.164 format", text: $phone)
                    if failed {
                        Text("Use a name and a number like +919876543210.")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.coral)
                    }
                    HStack(spacing: 8) {
                        Button("Cancel") { adding = false; failed = false }
                            .buttonStyle(SoftButtonStyle(color: Palette.sub))
                        Button("Save contact") {
                            if model.addContact(name: name, relation: relation, phone: phone) {
                                adding = false
                                failed = false
                                name = ""; relation = ""; phone = "+91"
                            } else {
                                failed = true
                            }
                        }
                        .buttonStyle(SoftButtonStyle(color: Palette.accent))
                    }
                }
            } else if model.contacts.count < 5 {
                Button {
                    adding = true
                } label: {
                    Label("Add a trusted contact", systemImage: "person.badge.plus")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.accent))
            }
        }
        .card(padding: 16)
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .foregroundStyle(Palette.text)
            .padding(12)
            .background(Palette.cardHi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
