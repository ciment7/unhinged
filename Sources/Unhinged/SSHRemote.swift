import Foundation

/// A dedicated Linux account. Authentication, ports and jump hosts belong in OpenSSH.
struct SSHRemote: SandboxRemote {
    let config: Config
    var guest: String { config.sshHost }

    static func valid(_ alias: String) -> Bool {
        alias.range(of: #"\A[a-zA-Z0-9][a-zA-Z0-9._-]{0,252}\z"#, options: .regularExpression) != nil
    }

    var sshOptions: [String] {
        ["-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
         "-o", "ForwardAgent=no", "-o", "ClearAllForwardings=yes",
         "-o", "RequestTTY=no", "-o", "ConnectTimeout=8",
         "-o", "ServerAliveInterval=10", "-o", "ServerAliveCountMax=2"]
    }

    private var invalid: ShellResult {
        ShellResult(status: 1, stdout: "", stderr: "Set a valid OpenSSH host alias in Setup.")
    }

    func run(_ command: String, stdin: Data?, timeout: TimeInterval) async -> ShellResult {
        guard Self.valid(guest) else { return invalid }
        return await Shell.run("/usr/bin/ssh", sshOptions + ["-T", guest, command],
                               stdin: stdin, timeout: timeout)
    }

    func rsync(_ arguments: [String], cwd: String?) async -> ShellResult {
        guard Self.valid(guest) else { return invalid }
        return await Shell.run("/usr/bin/rsync", ["-az", "-e", sshCommandLine] + arguments, cwd: cwd)
    }

    static let path = #"export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:/usr/local/bin:$PATH""#
    func ensureExists() async throws {
        let r = await run("""
        set -e
        \(Self.path)
        [ "$(uname -s)" = Linux ] && [ "$(id -u)" != 0 ] || { echo 'Use a non-root Linux account.' >&2; exit 1; }
        for tool in bash git rsync setsid nohup realpath claude; do
          command -v "$tool" >/dev/null || { echo "Missing on SSH host: $tool" >&2; exit 1; }
        done
        test -w "$HOME" || { echo 'Home directory is not writable.' >&2; exit 1; }
        """, stdin: nil, timeout: 15)
        guard r.ok else { throw LidError("SSH setup: \(r.errorLine)") }
    }

    func status() async -> SandboxStatus {
        do { try await ensureExists(); return .running } catch { return .unknown }
    }

    func prepareConnection() async throws {
        guard Self.valid(guest) else { throw LidError(invalid.errorLine) }
    }
    func leaving() async {}
    func returned() async {}

    /// Only adopt empty directories. The sibling marker survives the .git mirror.
    static func workspace(_ root: String) throws -> String {
        guard root.hasPrefix("/Users/"), root.split(separator: "/").count >= 3,
              (root as NSString).standardizingPath == root,
              root.range(of: #"^[a-zA-Z0-9_./-]+$"#, options: .regularExpression) != nil
        else { throw LidError("SSH needs a project under /Users/<name>/ with a simple path (no spaces).") }
        return """
        root=\(Shell.q(root))
        marker="$root.unhinged-managed"
        mkdir -p "$root" || { echo "Prepare a writable parent for $root" >&2; exit 1; }
        [ "$(realpath "$root")" = "$root" ] && [ -r "$root" ] && [ -w "$root" ] && [ ! -L "$marker" ] || exit 1
        if [ ! -f "$marker" ]; then
          [ -z "$(ls -A "$root")" ] || { echo "Refusing existing nonempty directory: $root" >&2; exit 1; }
          (umask 077; printf '%s' "$root" > "$marker")
        fi
        [ "$(cat "$marker")" = "$root" ] && [ ! -L "$root/.git" ] || exit 1
        """
    }
}
