import SwiftUI

struct LoginView: View {
    @Environment(AppModel.self) private var model
    @State private var server = ""
    @State private var username = ""
    @State private var password = ""
    @State private var code = ""
    @State private var challenge: String?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Image(systemName: "building.2.crop.circle").font(.system(size: 56)).foregroundStyle(.tint)
                    Text("As-Built").font(.largeTitle.bold())
                    Text("Sign in to your Engineering Archive").foregroundStyle(.secondary)
                }
                .padding(.top, 40)

                VStack(spacing: 12) {
                    if challenge == nil {
                        field("Server", text: $server, prompt: "nas.local:8080")
                        field("Username", text: $username, prompt: "admin")
                        SecureField("Password", text: $password)
                            .textContentType(.password)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(signIn)
                    } else {
                        Text("Enter the 6-digit code from your authenticator app.").font(.callout)
                        TextField("Code", text: $code)
                            .textContentType(.oneTimeCode)
                            .textFieldStyle(.roundedBorder)
                            .font(.title2.monospacedDigit())
                            .multilineTextAlignment(.center)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .onSubmit(verify)
                    }
                    if let error { Text(error).foregroundStyle(.red).font(.callout).multilineTextAlignment(.center) }
                    Button(action: challenge == nil ? signIn : verify) {
                        HStack {
                            if busy { ProgressView().controlSize(.small) }
                            Text(challenge == nil ? "Sign In" : "Verify")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(busy || (challenge == nil ? server.isEmpty || username.isEmpty || password.isEmpty : code.count < 6))
                    if challenge != nil { Button("Back") { challenge = nil; code = ""; error = nil } }
                }
                .frame(maxWidth: 360)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .onAppear { if server.isEmpty { server = model.serverAddress } }
    }

    private func field(_ label: String, text: Binding<String>, prompt: String) -> some View {
        TextField(label, text: text, prompt: Text(prompt))
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            .keyboardType(label == "Server" ? .URL : .default)
            #endif
    }

    private func signIn() {
        guard !busy else { return }
        busy = true; error = nil
        Task {
            defer { busy = false }
            do {
                if case .needsCode(let token) = try await model.signIn(server: server, username: username, password: password) {
                    challenge = token
                }
            } catch {
                self.error = (error as? APIError)?.message ?? "Couldn't reach the server: \(error.localizedDescription)"
            }
        }
    }

    private func verify() {
        guard let challenge, !busy else { return }
        busy = true; error = nil
        Task {
            defer { busy = false }
            do { try await model.verify(challengeToken: challenge, code: code) } catch {
                self.error = error.localizedDescription
                if (error as? APIError)?.message.contains("expired") == true { self.challenge = nil }
            }
        }
    }
}
