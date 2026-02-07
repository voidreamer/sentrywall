import SwiftUI

struct LicenseActivationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var licenseKey = ""
    @State private var errorMessage = ""
    @State private var isActivating = false

    private var license: LicenseManager { LicenseManager.shared }

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "key.fill")
                .font(.system(size: 40))
                .foregroundStyle(.orange)

            Text("Trial Expired")
                .font(.title2)
                .fontWeight(.bold)

            Text("Your 14-day free trial has ended. Enter your license key to continue using Sentrywall, or purchase a license.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 360)

            VStack(alignment: .leading, spacing: 8) {
                TextField("License Key", text: $licenseKey)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 360)

                if !errorMessage.isEmpty {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }

            HStack(spacing: 16) {
                Link("Buy License ($29)", destination: URL(string: "https://sentrywall.com")!)
                    .font(.body)

                Spacer()

                Button("Cancel") {
                    dismiss()
                }

                Button("Activate") {
                    activateLicense()
                }
                .buttonStyle(.borderedProminent)
                .disabled(licenseKey.isEmpty || isActivating)
            }
            .frame(width: 360)
        }
        .padding(32)
        .frame(width: 440)
    }

    private func activateLicense() {
        isActivating = true
        errorMessage = ""

        let result = license.activateLicense(key: licenseKey)
        isActivating = false

        switch result {
        case .success:
            dismiss()
        case .failure(let error):
            errorMessage = error.message
        }
    }
}
