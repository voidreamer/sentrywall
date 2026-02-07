import AppKit
import Foundation
import NetworkExtension
import SystemExtensions
import os.log

@Observable
class ExtensionManager: NSObject {
    static let shared = ExtensionManager()

    enum FilterState: Equatable {
        case notInstalled
        case installing
        case needsApproval
        case running
        case error(String)
    }

    private(set) var filterState: FilterState = .notInstalled
    private let logger = Logger(subsystem: "com.sentrywall.app", category: "ExtensionManager")
    private let extensionIdentifier = "com.sentrywall.filter"

    override init() {
        super.init()
        checkCurrentState()
    }

    func installExtension() {
        filterState = .installing
        logger.info("Requesting activation of system extension")

        let request = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: extensionIdentifier,
            queue: .main
        )
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    func enableFilter() {
        logger.info("Enabling content filter")

        NEFilterManager.shared().loadFromPreferences { [weak self] error in
            guard let self else { return }
            if let error {
                logger.error("Failed to load filter preferences: \(error.localizedDescription)")
                filterState = .error(error.localizedDescription)
                return
            }

            let config = NEFilterProviderConfiguration()
            config.filterSockets = true
            config.filterDataProviderBundleIdentifier = self.extensionIdentifier

            NEFilterManager.shared().providerConfiguration = config
            NEFilterManager.shared().isEnabled = true

            NEFilterManager.shared().saveToPreferences { [weak self] error in
                guard let self else { return }
                if let error {
                    logger.error("Failed to save filter preferences: \(error.localizedDescription)")
                    filterState = .error(error.localizedDescription)
                } else {
                    logger.info("Content filter enabled")
                    filterState = .running
                }
            }
        }
    }

    func disableFilter() {
        logger.info("Disabling content filter")

        NEFilterManager.shared().loadFromPreferences { [weak self] error in
            guard let self else { return }
            if let error {
                logger.error("Failed to load filter preferences: \(error.localizedDescription)")
                return
            }

            NEFilterManager.shared().isEnabled = false
            NEFilterManager.shared().saveToPreferences { [weak self] error in
                guard let self else { return }
                if let error {
                    logger.error("Failed to disable filter: \(error.localizedDescription)")
                } else {
                    logger.info("Content filter disabled")
                    filterState = .notInstalled
                }
            }
        }
    }

    private func checkCurrentState() {
        NEFilterManager.shared().loadFromPreferences { [weak self] error in
            guard let self else { return }
            if error == nil && NEFilterManager.shared().isEnabled {
                filterState = .running
            }
        }
    }
}

// MARK: - OSSystemExtensionRequestDelegate

extension ExtensionManager: OSSystemExtensionRequestDelegate {
    func request(
        _ request: OSSystemExtensionRequest,
        didFinishWithResult result: OSSystemExtensionRequest.Result
    ) {
        logger.info("Extension request finished with result: \(String(describing: result))")

        switch result {
        case .completed:
            enableFilter()
        case .willCompleteAfterReboot:
            filterState = .needsApproval
        @unknown default:
            filterState = .error("Unknown result")
        }
    }

    func request(
        _ request: OSSystemExtensionRequest,
        didFailWithError error: Error
    ) {
        logger.error("Extension request failed: \(error.localizedDescription)")
        filterState = .error(error.localizedDescription)

        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "System Extension Error"
            alert.informativeText = "Failed to install the network filter extension: \(error.localizedDescription)\n\nPlease check System Settings > Privacy & Security."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Open System Settings")
            let response = alert.runModal()
            if response == .alertSecondButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?General")!)
            }
        }
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        logger.info("Extension needs user approval")
        filterState = .needsApproval
    }

    func request(
        _ request: OSSystemExtensionRequest,
        actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        logger.info("Replacing existing extension")
        return .replace
    }
}
