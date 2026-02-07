import Foundation
import os.log

struct LicenseError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@Observable
final class LicenseManager {
    static let shared = LicenseManager()

    private(set) var isLicensed = false
    private(set) var trialDaysRemaining: Int = 14
    private(set) var licenseEmail: String?
    private(set) var isTrialExpired = false

    var showActivationSheet = false

    private let logger = Logger(subsystem: "com.sentrywall.app", category: "LicenseManager")

    private init() {
        refreshStatus()
    }

    func refreshStatus() {
        let json = MonitorHandle.get_license_status().toString()
        guard let data = json.data(using: .utf8) else { return }

        do {
            let status = try JSONDecoder().decode(LicenseStatusResponse.self, from: data)
            isLicensed = status.state == "licensed"
            trialDaysRemaining = status.trial_days_remaining
            licenseEmail = status.email
            isTrialExpired = status.state == "expired"
        } catch {
            logger.error("Failed to decode license status: \(error.localizedDescription)")
        }
    }

    func activateLicense(key: String) -> Result<String, LicenseError> {
        let json = MonitorHandle.activate_license(key).toString()
        guard let data = json.data(using: .utf8) else {
            return .failure(LicenseError(message: "Failed to process response"))
        }

        // Check for error
        if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data),
           let error = errorResponse.error {
            return .failure(LicenseError(message: error))
        }

        // Parse success
        if let info = try? JSONDecoder().decode(LicenseInfoResponse.self, from: data) {
            isLicensed = true
            licenseEmail = info.email
            isTrialExpired = false
            showActivationSheet = false
            logger.info("License activated for \(info.email)")
            return .success(info.email)
        }

        return .failure(LicenseError(message: "Unknown error activating license"))
    }

    func checkOnLaunch() {
        refreshStatus()
        if isTrialExpired && !isLicensed {
            showActivationSheet = true
        }
    }

    var statusText: String {
        if isLicensed {
            return "Licensed"
        } else if trialDaysRemaining > 0 {
            return "Trial (\(trialDaysRemaining) days left)"
        } else {
            return "Trial Expired"
        }
    }

    var statusColor: String {
        if isLicensed { return "green" }
        if trialDaysRemaining > 3 { return "blue" }
        if trialDaysRemaining > 0 { return "orange" }
        return "red"
    }
}

private struct LicenseStatusResponse: Decodable {
    let state: String
    let trial_days_remaining: Int
    let email: String?
}

private struct LicenseInfoResponse: Decodable {
    let email: String
    let created: String
    let valid: Bool
}

private struct ErrorResponse: Decodable {
    let error: String?
}
