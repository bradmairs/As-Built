import SwiftUI

struct AccountView: View {
    @Environment(AppModel.self) private var model
    @State private var sessions: [AuthSession] = []
    @State private var current = ""
    @State private var new = ""
    @State private var confirm = ""
    @State private var action = Action()
    @State private var passwordChanged = false

    var body: some View {
        Form {
            Section("Signed in") {
                LabeledContent("User", value: model.user?.username ?? "")
                LabeledContent("Role", value: model.isAdmin ? "Admin" : "Viewer")
                LabeledContent("Server", value: model.client?.baseURL.absoluteString ?? "")
                Button("Sign Out", role: .destructive) { Task { await model.signOut() } }
            }
            Section {
                SecureField("Current password", text: $current).textContentType(.password)
                SecureField("New password", text: $new).textContentType(.newPassword)
                SecureField("Confirm new password", text: $confirm).textContentType(.newPassword)
                Button("Change password") {
                    action.run {
                        try await model.client?.changePassword(current: current, new: new)
                        current = ""; new = ""; confirm = ""
                        passwordChanged = true
                        await loadSessions()
                    }
                }
                .disabled(current.isEmpty || new.count < 8 || new != confirm || action.running)
            } header: {
                Text("Password")
            } footer: {
                Text("At least 8 characters. Changing it signs out every other device.")
            }
            TwoFactorSection()
            Section("Signed-in devices") {
                ForEach(sessions) { s in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(s.current ? "This device" : "Signed in \(Format.dateTime(s.createdAt))")
                            Text("Expires \(Format.day(s.expiresAt))").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !s.current {
                            Button("Sign out", role: .destructive) {
                                action.run { try await model.client?.revokeSession(s.id); await loadSessions() }
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            Section("About") {
                LabeledContent("As-Built", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                Text("Users, API keys, the audit log and the Trash are in the web app.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Account")
        .task { await loadSessions() }
        .errorAlert(action)
        .alert("Password changed", isPresented: $passwordChanged) { Button("OK") {} }
    }

    private func loadSessions() async {
        sessions = (try? await model.client?.sessions()) ?? []
    }
}
