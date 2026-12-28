import Foundation
import ServiceManagement

struct BridgeError: Error, LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Lightweight async bridge to the authoritative Python backend (zero polling, no embedded browser).
final class BackendBridge {
    let projectDir: String
    let pythonPath: String
    let scriptPath: String

    init(projectDir: String = BackendBridge.detectProjectDir()) {
        self.projectDir = projectDir
        self.pythonPath = "\(projectDir)/.venv/bin/python3"
        self.scriptPath = "\(projectDir)/outpass.py"
    }

    /// Deterministic project root discovery independent of launch working directory.
    /// Priority:
    /// 1. GATEPASS_PROJECT_DIR environment variable (if valid)
    /// 2. Bundle Info.plist key "GatepassWorkspacePath" (local override)
    /// 3. ~/.config/gatepass/workspace.json ("workspace_path")
    /// 4. Ancestor directories of Gatepass.app containing outpass.py (up to 4 levels)
    /// 5. Current working directory only if it actually contains outpass.py
    static func detectProjectDir() -> String {
        let fm = FileManager.default
        func isValidRoot(_ path: String) -> Bool {
            !path.isEmpty && fm.fileExists(atPath: "\(path)/outpass.py")
        }

        if let env = ProcessInfo.processInfo.environment["GATEPASS_PROJECT_DIR"], isValidRoot(env) {
            return env
        }
        if let plistPath = Bundle.main.object(forInfoDictionaryKey: "GatepassWorkspacePath") as? String,
           isValidRoot(plistPath) {
            return plistPath
        }
        let configURL = fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/gatepass/workspace.json")
        if let data = try? Data(contentsOf: configURL),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let cfgPath = obj["workspace_path"] as? String,
           isValidRoot(cfgPath) {
            return cfgPath
        }

        var cursor = Bundle.main.bundleURL.deletingLastPathComponent()
        for _ in 0..<4 {
            if isValidRoot(cursor.path) {
                return cursor.path
            }
            let parent = cursor.deletingLastPathComponent()
            if parent.path == cursor.path { break }
            cursor = parent
        }

        let cwd = fm.currentDirectoryPath
        if isValidRoot(cwd) {
            return cwd
        }
        return Bundle.main.bundleURL.deletingLastPathComponent().path
    }

    var backendAvailable: Bool {
        FileManager.default.isExecutableFile(atPath: pythonPath) &&
            FileManager.default.fileExists(atPath: scriptPath)
    }

    var availabilityError: String? {
        let fm = FileManager.default
        if !fm.fileExists(atPath: scriptPath) {
            return "Could not find outpass.py in workspace: \(projectDir). Set GATEPASS_PROJECT_DIR or ~/.config/gatepass/workspace.json."
        }
        if !fm.isExecutableFile(atPath: pythonPath) {
            return "Python interpreter not found at \(pythonPath). Create .venv and install requirements.txt."
        }
        return nil
    }

    func run(args: [String], completion: @escaping (BackendResult) -> Void) {
        if let err = availabilityError {
            DispatchQueue.main.async {
                completion(BackendResult(exitCode: 127, stdout: "", stderr: err))
            }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: self.pythonPath)
            proc.arguments = [self.scriptPath] + args
            proc.currentDirectoryURL = URL(fileURLWithPath: self.projectDir)

            let outPipe = Pipe()
            let errPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = errPipe

            do {
                try proc.run()
                proc.waitUntilExit()
                let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                DispatchQueue.main.async {
                    completion(BackendResult(exitCode: proc.terminationStatus, stdout: out.trimmingCharacters(in: .whitespacesAndNewlines), stderr: err.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(BackendResult(exitCode: -1, stdout: "", stderr: error.localizedDescription))
                }
            }
        }
    }

    func fetchDashboard(completion: @escaping (Result<DashboardSnapshot, BridgeError>) -> Void) {
        run(args: ["--dashboard-json"]) { res in
            guard res.exitCode == 0, let data = res.stdout.data(using: .utf8) else {
                completion(.failure(BridgeError(res.stderr.isEmpty ? "Unable to load Gatepass state." : res.stderr)))
                return
            }
            do {
                completion(.success(try JSONDecoder().decode(DashboardSnapshot.self, from: data)))
            } catch {
                completion(.failure(BridgeError("Invalid dashboard response: \(error.localizedDescription)")))
            }
        }
    }

    func syncPortal(completion: @escaping (Result<DashboardSnapshot, BridgeError>) -> Void) {
        run(args: ["--sync-json"]) { res in
            guard let data = res.stdout.data(using: .utf8) else {
                completion(.failure(BridgeError(res.stderr.isEmpty ? "Portal sync failed." : res.stderr)))
                return
            }
            if res.exitCode != 0 {
                if let errObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let msg = errObj["error"] as? String {
                    completion(.failure(BridgeError(msg)))
                    return
                }
                completion(.failure(BridgeError(res.stderr.isEmpty ? "Portal sync failed." : res.stderr)))
                return
            }
            do {
                completion(.success(try JSONDecoder().decode(DashboardSnapshot.self, from: data)))
            } catch {
                if let errObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let msg = errObj["error"] as? String {
                    completion(.failure(BridgeError(msg)))
                } else {
                    completion(.failure(BridgeError("Could not parse sync response.")))
                }
            }
        }
    }

    func saveSettings(_ settings: GatepassSettingsDTO, completion: @escaping (Result<GatepassSettingsDTO, BridgeError>) -> Void) {
        guard let encoded = try? JSONEncoder().encode(settings),
              let jsonStr = String(data: encoded, encoding: .utf8) else {
            completion(.failure(BridgeError("Failed to encode settings.")))
            return
        }
        run(args: ["--save-settings-json", jsonStr]) { res in
            if let data = res.stdout.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if obj["ok"] as? Bool == true {
                    completion(.success(settings))
                    return
                }
                if let err = obj["error"] as? String {
                    completion(.failure(BridgeError(err)))
                    return
                }
            }
            completion(.failure(BridgeError(res.stderr.isEmpty ? "Failed to save settings." : res.stderr)))
        }
    }

    func setPaused(_ paused: Bool, completion: @escaping (Bool) -> Void) {
        run(args: ["--set-paused", paused ? "true" : "false"]) { res in
            completion(res.exitCode == 0)
        }
    }

    func setWeekend(friday: String = "current", decision: String, completion: @escaping (Bool) -> Void) {
        run(args: ["--set-weekend", friday, decision]) { res in
            completion(res.exitCode == 0)
        }
    }

    func submitHomePass(_ payload: HomePassSubmission, dryRun: Bool, completion: @escaping (String, String) -> Void) {
        guard let encoded = try? JSONEncoder().encode(payload),
              let jsonStr = String(data: encoded, encoding: .utf8) else {
            completion("error", "Could not encode pass request.")
            return
        }
        var args = ["--submit-home-json", jsonStr]
        if !dryRun { args.append("--live") }
        run(args: args) { res in
            if let data = res.stdout.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let status = obj["status"] as? String ?? (res.exitCode == 0 ? "dry_run" : "error")
                let msg = obj["message"] as? String ?? res.stderr
                completion(status, msg)
                return
            }
            completion("error", res.stderr.isEmpty ? "Backend error while processing request." : res.stderr)
        }
    }

    func openLoginInTerminal() {
        let cmd = "cd '\(projectDir)' && '\(pythonPath)' login.py"
        let script = "tell application \"Terminal\"\nactivate\ndo script \"\(cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\"\nend tell"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        try? proc.run()
    }

    // Native macOS Launch at Login (macOS 13+ SMAppService)
    static var launchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setLaunchAtLogin(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
