// Work Macs only. The unattended work service account must have no access
// to the separate personal vault. Never hand its bootstrap token to a client.
import AppKit
import CryptoKit
import Darwin
import Foundation
import LocalAuthentication
import Security

enum Failure: Error {
    case unavailable, denied, invalid, expired, busy, io, vault
}

let lifetime: UInt64 = 9 * 60 * 60
let second: UInt64 = 1_000_000_000
// Darwin CLOCK_MONOTONIC advances during sleep, unlike CLOCK_UPTIME_RAW.
func now() -> UInt64 { clock_gettime_nsec_np(CLOCK_MONOTONIC) }

struct Lease {
    let start: UInt64
    func remaining(_ current: UInt64) -> Int {
        guard current >= start, current - start < lifetime * second else { return 0 }
        // Always round down when setting ssh-add's lifetime.
        return Int((lifetime * second - (current - start)) / second)
    }
}

let home = FileManager.default.homeDirectoryForCurrentUser.path
let root = home + "/.ssh/braden-personal"
let agent = root + "/agent"
let control = root + "/control"
let record = URL(fileURLWithPath: root + "/enrollment.json")
let baseEnv = ["HOME": home, "PATH": "/usr/bin:/bin", "LC_ALL": "C"]
let agentEnv = baseEnv.merging(["SSH_AUTH_SOCK": agent]) { _, v in v }

func run(_ path: String, _ args: [String], _ environment: [String: String],
         input: Data? = nil) throws -> Data {
    let p = Process(), output = Pipe(), source = Pipe()
    p.executableURL = URL(fileURLWithPath: path)
    p.environment = environment
    p.arguments = args
    p.standardOutput = output
    p.standardError = FileHandle.nullDevice
    p.standardInput = source
    try p.run()
    if let data = input { try source.fileHandleForWriting.write(contentsOf: data) }
    try source.fileHandleForWriting.close()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw Failure.vault }
    return data
}

struct Vault {
    let machine: String
    let id: String
    let token: String
    func title(_ kind: String) -> String { "GitHub Machine \(kind) (\(machine) personal)" }
    func op(_ args: [String]) throws -> Data {
        var env = baseEnv
        env["OP_SERVICE_ACCOUNT_TOKEN"] = token
        env["OP_CACHE"] = "false"
        return try run("/opt/homebrew/bin/op", args, env)
    }
    func publicKey(_ kind: String) throws -> String {
        let bytes = try op(["item", "get", title(kind), "--vault", id, "--fields", "label=public key"])
        let key = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.hasPrefix("ssh-ed25519 "), !key.contains(where: { $0.isNewline }) else {
            throw Failure.invalid
        }
        return key
    }
    func item() throws -> Data {
        try op(["item", "get", title("PAT"), "--vault", id, "--format", "json", "--reveal"])
    }
    func load(_ lease: Lease) throws {
        // The only agent receiving these keys lives for this approval alone.
        struct Item: Decodable { let id, title: String }
        let items = try JSONDecoder().decode([Item].self, from:
            op(["item", "list", "--vault", id, "--categories", "SSH Key", "--format", "json"]))
        for kind in ["Auth", "Sign"] {
            let matches = items.filter { $0.title == title(kind) }
            guard matches.count == 1 else { throw Failure.invalid }
            let key = try op(["read", "op://\(id)/\(matches[0].id)/private key?ssh-format=openssh"])
            let seconds = lease.remaining(now())
            guard seconds > 0 else { throw Failure.expired }
            _ = try run("/usr/bin/ssh-add", ["-t", String(seconds), "-"], agentEnv, input: key)
        }
    }
}

// Only public keys, coordinates, a Secure Enclave handle and ciphertext persist.
// Bind the enrollment to its machine and vault. Enrollment changes invalidate
// the enclave key. No password, Apple Watch or last-unlock fallback.
struct Enrollment: Codable {
    let machine, id, auth, sign: String
    let handle, encapsulation, ciphertext: Data

    static func context() throws -> LAContext {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = ""
        ctx.localizedReason = "Allow personal GitHub access for nine hours"
        ctx.touchIDAuthenticationAllowableReuseDuration = 0
        guard SecureEnclave.isAvailable, ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
              error: nil), ctx.biometryType == .touchID else { throw Failure.unavailable }
        return ctx
    }

    static func create(_ vault: Vault) throws -> Enrollment {
        _ = try context()
        guard let acl = SecAccessControlCreateWithFlags(nil,
              kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet],
              nil) else { throw Failure.unavailable }
        let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: acl)
        var sender = try HPKE.Sender(recipientKey: key.publicKey, ciphersuite: .P256_SHA256_AES_GCM_256,
                                      info: Data("braden-personal:\(vault.machine):\(vault.id)".utf8))
        let encrypted = try sender.seal(Data(vault.token.utf8))
        return try Enrollment(machine: vault.machine, id: vault.id,
                              auth: vault.publicKey("Auth"), sign: vault.publicKey("Sign"),
                              handle: key.dataRepresentation, encapsulation: sender.encapsulatedKey,
                              ciphertext: encrypted)
    }

    func unlock() throws -> Vault {
        let ctx = try Self.context()
        defer { ctx.invalidate() }
        // The enclave itself requires a new biometric authorization to open
        // this payload. A forged timestamp or a successful shell command
        // cannot release the bootstrap credential.
        let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: handle,
                                                                  authenticationContext: ctx)
        var recipient = try HPKE.Recipient(privateKey: key, ciphersuite: .P256_SHA256_AES_GCM_256,
                                          info: Data("braden-personal:\(machine):\(id)".utf8),
                                          encapsulatedKey: encapsulation)
        let data = try recipient.open(ciphertext)
        guard let token = String(data: data, encoding: .utf8), token.hasPrefix("ops_") else {
            throw Failure.denied
        }
        return Vault(machine: machine, id: id, token: token)
    }
}

func readEnrollment(_ machine: String) throws -> Enrollment {
    let saved = try JSONDecoder().decode(Enrollment.self, from: Data(contentsOf: record))
    guard saved.machine == machine else { throw Failure.invalid }
    return saved
}

// Read the bootstrap credential only from the hidden terminal prompt. Clipboard
// cleanup is best effort and never supplies a credential to the helper.
func clearMatchingCopy(_ token: String, from board: NSPasteboard) -> Bool {
    let version = board.changeCount
    guard !token.isEmpty, board.string(forType: .string) == token,
          board.changeCount == version else { return false }
    board.clearContents()
    return true
}

func isServiceCredential(_ token: String) -> Bool {
    token.hasPrefix("ops_") && token.count > 4 && !token.contains(where: { $0.isWhitespace })
}

func readServiceToken(_ prompt: String) throws -> String {
    var buffer = [CChar](repeating: 0, count: 8192)
    defer { buffer.withUnsafeMutableBytes { _ = memset_s($0.baseAddress!, $0.count, 0, $0.count) } }
    guard readpassphrase(prompt, &buffer, buffer.count,
                         RPP_REQUIRE_TTY) != nil else { throw Failure.invalid }
    let token = String(cString: buffer)
    guard isServiceCredential(token) else {
        fputs("Expected the service account credential. Open the share link in a browser only.\n", stderr)
        throw Failure.invalid
    }
    if !clearMatchingCopy(token, from: .general) {
        fputs("Clipboard unchanged. Clear any copied credential and clipboard history.\n", stderr)
    }
    return token
}

// The work credential goes to the same login Keychain entry used by
// identity, secret and doctor. It must never be the personal vault reader.
struct ListedVault: Decodable { let id, name: String }

func workVaultID(_ visible: Data, expected: String) throws -> String {
    let vaults = try JSONDecoder().decode([ListedVault].self, from: visible)
    guard vaults.count == 1, !expected.isEmpty,
          vaults[0].id == expected || vaults[0].name == expected else { throw Failure.vault }
    return vaults[0].id
}

func checkWorkKeys(_ data: Data, auth: String, sign: String) throws {
    struct Key: Decodable { let title: String }
    let keys = try JSONDecoder().decode([Key].self, from: data)
    for title in [auth, sign] {
        guard keys.filter({ $0.title == title }).count == 1 else { throw Failure.invalid }
    }
}

func saveWorkToken(_ token: String, account: String, service: String, replace: Bool) throws {
    let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrAccount as String: account,
        kSecAttrService as String: service
    ]
    let value = [kSecValueData as String: Data(token.utf8)]
    var item = query
    item[kSecValueData as String] = Data(token.utf8)
    item[kSecAttrDescription as String] = "1Password work service account"
    var status = SecItemAdd(item as CFDictionary, nil)
    if status == errSecDuplicateItem && replace {
        status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
    }
    guard status == errSecSuccess else { throw Failure.io }
}

func setupWork(_ args: [String]) throws {
    guard args.count == 8, !args[3].isEmpty, !args[4].isEmpty, !args[5].isEmpty,
          isatty(STDIN_FILENO) == 1, isatty(STDOUT_FILENO) == 1 else {
        fputs("Run braden-dots init interactively in Terminal.\n", stderr)
        throw Failure.invalid
    }
    let token = try readServiceToken("Work vault service token (login Keychain): ")
    let vault = Vault(machine: args[2], id: args[3], token: token)
    let id = try workVaultID(vault.op(["vault", "list", "--format", "json"]), expected: vault.id)
    // Check the ordinary machine pair too, in case the configured vault
    // itself was accidentally set to the separate personal vault.
    try checkWorkKeys(vault.op(["item", "list", "--vault", id, "--categories", "SSH Key",
                               "--format", "json"]), auth: args[6], sign: args[7])
    try saveWorkToken(token, account: args[4], service: args[5], replace: args[1] == "replace-work")
}

func enroll(_ machine: String, _ id: String) throws {
    guard id.range(of: "^[a-z0-9]{26}$", options: .regularExpression) != nil else { throw Failure.invalid }
    _ = try Enrollment.context()
    let token = try readServiceToken("Dedicated personal vault service token (Touch ID): ")
    let vault = Vault(machine: machine, id: id, token: token)
    struct ListedVault: Decodable { let id: String }
    let visible = try JSONDecoder().decode([ListedVault].self, from:
        vault.op(["vault", "list", "--format", "json"]))
    guard visible.map({ $0.id }) == [id] else { throw Failure.invalid }
    let entry = try Enrollment.create(vault)
    // Opening the new enrollment is the first session. The following init
    // checks can use the same Touch ID approval. Only ciphertext is staged.
    let previous = FileManager.default.fileExists(atPath: record.path) ? try Data(contentsOf: record) : nil
    try JSONEncoder().encode(entry).write(to: record, options: .atomic)
    do {
        try start(machine)
    } catch {
        if let previous { try previous.write(to: record, options: .atomic) }
        else { try FileManager.default.removeItem(at: record) }
        throw error
    }
}

// The control socket accepts a single operation per connection. No arbitrary
// vault query, executable, token destination or caller-supplied TTL is allowed.
enum Request: UInt8 { case ssh = 1, api, lock, status }

func endpoint(listening: Bool) throws -> Int32 {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    let bytes = control.utf8CString
    guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw Failure.io }
    withUnsafeMutableBytes(of: &address.sun_path) { dest in
        bytes.withUnsafeBytes { dest.copyBytes(from: $0) }
    }
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { throw Failure.io }
    let rc = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            let length = socklen_t(MemoryLayout<sockaddr_un>.size)
            return listening ? bind(fd, $0, length) : connect(fd, $0, length)
        }
    }
    guard rc == 0 else {
        let missing = errno == ENOENT || errno == ECONNREFUSED
        close(fd)
        if !listening && missing { return -1 }
        throw Failure.io
    }
    return fd
}

func stream(_ fd: Int32) throws -> FileHandle {
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    var uid: uid_t = 0, gid: gid_t = 0
    guard getpeereid(fd, &uid, &gid) == 0, uid == getuid() else { throw Failure.denied }
    var limit = timeval(tv_sec: 90, tv_usec: 0)
    for opt in [SO_RCVTIMEO, SO_SNDTIMEO] {
        guard setsockopt(fd, SOL_SOCKET, opt, &limit, socklen_t(MemoryLayout<timeval>.size)) == 0
          else { throw Failure.io }
    }
    return handle
}

func serve(_ machine: String) throws {
    guard let socketName = ProcessInfo.processInfo.environment["SSH_AUTH_SOCK"],
          socketName.hasPrefix(root + "/session-"),
          !socketName.dropFirst(root.count + 1).contains("/") else { throw Failure.invalid }
    let vault = try readEnrollment(machine).unlock()
    let lease = Lease(start: now())
    // Each agent owns a unique socket. An old agent that exits late can
    // only remove its own socket, never one created by a newer approval.
    guard symlink(socketName, agent) == 0 else { throw Failure.io }
    defer { unlink(agent) }
    let listener = try endpoint(listening: true)
    defer { close(listener); unlink(control) }
    guard listen(listener, 8) == 0 else { throw Failure.io }
    // This process is ssh-agent's command. On exit the agent terminates too.
    // Bound blocking vault calls independently of the foreground client.
    alarm(UInt32(lifetime))
    try FileHandle.standardOutput.write(contentsOf: Data([1]))
    try FileHandle.standardOutput.close()
    try FileHandle.standardError.close()
    var loaded = false
    while lease.remaining(now()) > 0 {
        var event = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
        guard poll(&event, 1, 1000) > 0 else { continue }
        let fd = accept(listener, nil, nil)
        guard fd >= 0, let peer = try? stream(fd) else { continue }
        defer { try? peer.close() }
        do {
            guard let byte = try peer.read(upToCount: 1)?.first,
                  let request = Request(rawValue: byte) else { continue }
            guard lease.remaining(now()) > 0 else { return }
            var result = Data([1])
            switch request {
            case .ssh:
                if !loaded {
                    do { try vault.load(lease) }
                    catch { return } // never leave a partially loaded pair
                    loaded = true
                }
            case .api:
                result.append(try vault.item())
            case .lock:
                _ = try? run("/usr/bin/ssh-add", ["-D"], agentEnv)
                try? peer.write(contentsOf: result)
                return
            case .status:
                result.append(Data("\(lease.remaining(now()))".utf8))
            }
            guard lease.remaining(now()) > 0 else { return }
            try peer.write(contentsOf: result)
        } catch {
            try? peer.write(contentsOf: Data([0]))
        }
    }
}

func start(_ machine: String) throws {
    _ = try readEnrollment(machine)
    unlink(control)
    unlink(agent)
    let p = Process(), ready = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-agent")
    let socketName = root + "/session-" + String(UInt64.random(in: 0...UInt64.max), radix: 16)
    p.arguments = ["-a", socketName, CommandLine.arguments[0], "serve", machine]
    p.environment = baseEnv
    p.standardInput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    p.standardOutput = ready
    p.currentDirectoryURL = URL(fileURLWithPath: home)
    try p.run()
    guard try ready.fileHandleForReading.read(upToCount: 1) == Data([1]) else {
        throw Failure.denied
    }
}

func request(_ operation: Request, _ machine: String) throws {
    var fd = try endpoint(listening: false)
    if fd < 0 {
        if operation == .lock {
            // Also clear a surviving socket after an abnormal helper exit.
            if FileManager.default.fileExists(atPath: agent) {
                _ = try? run("/usr/bin/ssh-add", ["-D"], agentEnv)
                unlink(agent)
            }
            return
        }
        if operation == .status { print("locked"); return }
        try start(machine)
        fd = try endpoint(listening: false)
    }
    guard fd >= 0 else { throw Failure.io }
    let peer = try stream(fd)
    try peer.write(contentsOf: Data([operation.rawValue]))
    guard let data = try peer.readToEnd(), data.first == 1 else { throw Failure.vault }
    if operation == .api {
        try FileHandle.standardOutput.write(contentsOf: data.dropFirst())
    } else if operation == .status {
        print("seconds remaining: " + String(decoding: data.dropFirst(), as: UTF8.self))
    }
}

func main() throws {
    umask(0o077)
    signal(SIGPIPE, SIG_IGN)
    let args = CommandLine.arguments
    guard args.count >= 3, args[2].range(of: "^[A-Za-z0-9][A-Za-z0-9._-]*$",
          options: .regularExpression) != nil else { throw Failure.invalid }
    let machine = args[2]
    if args[1] == "add-work" || args[1] == "replace-work" {
        do { try setupWork(args) }
        catch Failure.io {
            fputs("Could not save the work credential. Check Keychain access or use identity store-token to replace it.\n", stderr)
            exit(1)
        } catch {
            fputs("Work credential not saved. Check the work vault, network and provisioned machine keys.\n", stderr)
            exit(1)
        }
        return
    }
    try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
    var info = stat()
    guard lstat(root, &info) == 0, info.st_uid == getuid(), (info.st_mode & S_IFMT) == S_IFDIR,
          info.st_mode & 0o077 == 0 else { throw Failure.invalid }
    if args[1] == "serve" { return try serve(machine) }
    // Serialize concurrent starts, manual lock and enrollment. Never inherit
    // this lock in the long-running agent.
    let mutex = open(root + "/lock", O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard mutex >= 0, flock(mutex, LOCK_EX) == 0 else { throw Failure.busy }
    defer { close(mutex) }
    switch args[1] {
    case "enroll":
        guard args.count == 4 else { throw Failure.invalid }
        try request(.lock, machine)
        try enroll(machine, args[3])
    case "ssh": try request(.ssh, machine)
    case "api":
        guard fstat(STDOUT_FILENO, &info) == 0, info.st_mode & S_IFMT == S_IFIFO else {
            throw Failure.invalid
        }
        try request(.api, machine)
    case "lock": try request(.lock, machine)
    case "status": try request(.status, machine)
    default: throw Failure.invalid
    }
}

#if LEASE_TEST
// Check the exact vault and default machine pair without saving anything.
let workList = Data(#"[{"id":"work-id","name":"Team<>Work"}]"#.utf8)
let several = Data(#"[{"id":"work-id","name":"Team<>Work"},{"id":"other","name":"Other"}]"#.utf8)
precondition((try? workVaultID(workList, expected: "Team<>Work")) == "work-id")
precondition((try? workVaultID(workList, expected: "work-id")) == "work-id")
precondition((try? workVaultID(workList, expected: "other")) == nil)
precondition((try? workVaultID(several, expected: "work-id")) == nil)
precondition((try? workVaultID(Data("[]".utf8), expected: "work-id")) == nil)
let workKeys = Data(#"[{"title":"auth"},{"title":"sign"}]"#.utf8)
let duplicate = Data(#"[{"title":"auth"},{"title":"sign"},{"title":"auth"}]"#.utf8)
try checkWorkKeys(workKeys, auth: "auth", sign: "sign")
precondition((try? checkWorkKeys(workKeys, auth: "other", sign: "sign")) == nil)
precondition((try? checkWorkKeys(duplicate, auth: "auth", sign: "sign")) == nil)
// Never read or modify the user's real clipboard in tests.
precondition(!isServiceCredential("https://example.invalid/share"))
precondition(!isServiceCredential("ops_"))
precondition(!isServiceCredential("ops_a b"))
precondition(isServiceCredential("ops_fixture"))
let board = NSPasteboard.withUniqueName()
defer { board.releaseGlobally() }
precondition(board.setString("fixture", forType: .string))
precondition(!clearMatchingCopy("different", from: board))
precondition(board.string(forType: .string) == "fixture")
precondition(clearMatchingCopy("fixture", from: board))
precondition(board.string(forType: .string) == nil)
let startTime: UInt64 = 123456789
let testLease = Lease(start: startTime)
precondition(testLease.remaining(startTime) == 32400)
precondition(testLease.remaining(startTime + 28800 * second) == 3600)
precondition(testLease.remaining(startTime + 32399 * second) == 1)
precondition(testLease.remaining(startTime + 32400 * second) == 0)
precondition(testLease.remaining(startTime - 1) == 0)
#else
do { try main() } catch {
    // Never print framework errors, vault output or process environments.
    fputs("Personal GitHub locked or unavailable. Check Touch ID, enrollment and the separate vault.\n", stderr)
    exit(1)
}
#endif
