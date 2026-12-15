import CoreImage.CIFilterBuiltins
import SwiftUI

/// Two-factor sign-in (TOTP), as on the web Account page: set up with an authenticator app, or turn off.
struct TwoFactorSection: View {
    @Environment(AppModel.self) private var model
    @State private var enabled: Bool?
    @State private var settingUp = false
    @State private var disabling = false
    @State private var password = ""
    @State private var action = Action()

    var body: some View {
        Section {
            switch enabled {
            case .none: ProgressView()
            case .some(true):
                Label("On", systemImage: "lock.shield.fill").foregroundStyle(.green)
                Button("Turn off two-factor", role: .destructive) { password = ""; disabling = true }
            case .some(false):
                Label("Off", systemImage: "lock.open")
                Button("Set up two-factor") { settingUp = true }
            }
        } header: {
            Text("Two-factor sign-in")
        } footer: {
            Text("A 6-digit code from an authenticator app (Passwords, 1Password, Google Authenticator) as well as your password.")
        }
        .task { await refresh() }
        .sheet(isPresented: $settingUp, onDismiss: { Task { await refresh() } }) { TwoFactorSetupSheet() }
        .alert("Turn off two-factor?", isPresented: $disabling) {
            SecureField("Password", text: $password)
            Button("Turn off", role: .destructive) {
                let p = password
                action.run { try await model.client?.totpDisable(password: p); await refresh() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter your password to confirm.")
        }
        .errorAlert(action)
    }

    private func refresh() async {
        enabled = (try? await model.client?.totpStatus())?.enabled
    }
}

struct TwoFactorSetupSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var setup: TotpSetup?
    @State private var code = ""
    @State private var action = Action()
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let error { ErrorRow(message: error) }
                if let setup {
                    Section("1. Add to your authenticator") {
                        if let qr = Self.qrCode(setup.otpauthUrl) {
                            Image(decorative: qr, scale: 1)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 200, height: 200)
                                .frame(maxWidth: .infinity)
                        }
                        if let url = URL(string: setup.otpauthUrl) {
                            Link("Open in an authenticator app on this device", destination: url)
                        }
                        LabeledContent("Or enter this key") {
                            Text(setup.secret).font(.body.monospaced()).textSelection(.enabled)
                        }
                    }
                    Section("2. Enter the code it shows") {
                        TextField("123456", text: $code)
                            .textContentType(.oneTimeCode)
                            .font(.title2.monospacedDigit())
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                        Button("Turn on") {
                            let c = code
                            action.run { try await model.client?.totpEnable(code: c); dismiss() }
                        }
                        .disabled(code.count < 6 || action.running)
                    }
                } else if error == nil {
                    ProgressView()
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Set up two-factor")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task {
                do { setup = try await model.client?.totpSetup() } catch { self.error = error.localizedDescription }
            }
            .errorAlert(action)
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 560)
        #endif
    }

    /// A crisp QR code for the otpauth:// link, drawn on the device (the secret never leaves it).
    static func qrCode(_ text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
