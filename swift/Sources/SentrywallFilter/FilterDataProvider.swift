import NetworkExtension
import os.log

class FilterDataProvider: NEFilterDataProvider {
    private let logger = Logger(subsystem: "com.sentrywall.filter", category: "FilterDataProvider")
    private var ruleMatcher = RuleMatcher()
    private var notifyToken: Int32 = 0
    private var rulesPollTimer: DispatchSourceTimer?

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        logger.info("Starting content filter")

        // Load rules from the shared rules.json
        ruleMatcher.loadRules()

        // Listen for rule changes from the main app via Darwin notification
        let result = notify_register_dispatch(
            "com.sentrywall.rules-changed",
            &notifyToken,
            DispatchQueue.main
        ) { [weak self] _ in
            self?.logger.info("Rules changed notification received, reloading")
            self?.ruleMatcher.loadRules()
        }

        if result != NOTIFY_STATUS_OK {
            // Darwin notifications are best-effort and *can* fail (e.g. if the
            // system has too many registered tokens). Fall back to polling the
            // rules file's mtime every 5s so the extension doesn't get stuck
            // on a stale ruleset for the rest of the session.
            logger.error("Failed to register for rules-changed notification: \(result); falling back to mtime polling")
            startRulesPolling()
        }

        // Configure the filter — we handle all new flows in handleNewFlow
        let filterSettings = NEFilterSettings(rules: [], defaultAction: .filterData)
        apply(filterSettings) { error in
            if let error {
                self.logger.error("Failed to apply filter settings: \(error.localizedDescription)")
                completionHandler(error)
            } else {
                self.logger.info("Filter settings applied successfully")
                completionHandler(nil)
            }
        }
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        logger.info("Stopping content filter, reason: \(String(describing: reason))")

        if notifyToken != 0 {
            notify_cancel(notifyToken)
            notifyToken = 0
        }

        rulesPollTimer?.cancel()
        rulesPollTimer = nil

        completionHandler()
    }

    /// Fallback to Darwin-notification-based reloads: re-read `rules.json` if
    /// its mtime changes. Only armed when notify_register_dispatch failed.
    private func startRulesPolling() {
        let home = NSHomeDirectory()
        let path = "\(home)/Library/Application Support/Sentrywall/rules.json"
        var lastMtime: Date?

        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 5, repeating: 5)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let attrs = try? FileManager.default.attributesOfItem(atPath: path)
            let mtime = attrs?[.modificationDate] as? Date
            if mtime != lastMtime {
                lastMtime = mtime
                self.ruleMatcher.loadRules()
            }
        }
        timer.resume()
        rulesPollTimer = timer
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        guard let socketFlow = flow as? NEFilterSocketFlow else {
            return .allow()
        }

        // Extract process name from audit token
        let processName = resolveProcessName(from: flow.sourceAppAuditToken)

        // Extract remote endpoint
        guard let remoteEndpoint = socketFlow.remoteEndpoint as? NWHostEndpoint else {
            return .allow()
        }

        let remoteHost = remoteEndpoint.hostname
        let remotePort = UInt16(remoteEndpoint.port) ?? 0

        // Extract protocol (IPPROTO_TCP = 6, IPPROTO_UDP = 17)
        let proto = socketFlow.socketProtocol
        let protocolFilter: ProtocolFilter
        switch proto {
        case 6:
            protocolFilter = .tcp
        case 17:
            protocolFilter = .udp
        default:
            protocolFilter = .any
        }

        // Evaluate against rules
        let action = ruleMatcher.evaluate(
            processName: processName,
            remoteHost: remoteHost,
            remotePort: remotePort,
            protocol: protocolFilter
        )

        switch action {
        case .Deny:
            logger.info("DENY: \(processName) -> \(remoteHost):\(remotePort)")
            return .drop()
        case .Allow:
            return .allow()
        }
    }

    private func resolveProcessName(from auditToken: Data?) -> String {
        guard let token = auditToken else {
            return "<unknown>"
        }

        // Extract PID from audit_token_t (pid is at offset 20 bytes / index 5 in the 8×uint32 struct)
        let pid: pid_t = token.withUnsafeBytes { ptr in
            guard ptr.count >= 24 else { return 0 }
            let tokenPtr = ptr.bindMemory(to: UInt32.self)
            return pid_t(tokenPtr[5])
        }

        guard pid > 0 else { return "<unknown>" }

        // Use proc_pidpath to get the full executable path
        // PROC_PIDPATHINFO_MAXSIZE = 4 * MAXPATHLEN = 4096
        let maxSize = 4096
        let pathBuffer = UnsafeMutablePointer<CChar>.allocate(capacity: maxSize)
        defer { pathBuffer.deallocate() }

        let pathLen = proc_pidpath(pid, pathBuffer, UInt32(maxSize))
        guard pathLen > 0 else { return "<pid:\(pid)>" }

        let fullPath = String(cString: pathBuffer)
        // Return just the last component (process name)
        return (fullPath as NSString).lastPathComponent
    }
}
