// Offline macOS custodian tool. Only the public key and detached signatures
// may leave the signing host. Never accept arbitrary messages from CI.
import CryptoKit
import Foundation
import LocalAuthentication
import Security

typealias Publisher = SecureEnclave.P256.Signing.PrivateKey
let storage = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/RoverlangPublisher")
let handle = storage.appendingPathComponent("device.handle")
let publicFile = storage.appendingPathComponent("publisher.pem")

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}

func digest(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

// O_EXCL semantics keep an existing identity intact. A failed enrollment
// leaves its directory in place for manual inspection, never automatic retry.
func enroll() throws {
    guard SecureEnclave.isAvailable else { fail("Secure Enclave unavailable") }
    guard mkdir(storage.path, 0o700) == 0 else { fail("Cannot reserve a new custody directory") }
    var error: Unmanaged<CFError>?
    guard let policy = SecAccessControlCreateWithFlags(nil,
        kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence],
        &error) else { fail("User presence policy unavailable") }
    let key = try Publisher(accessControl: policy)
    try key.dataRepresentation.write(to: handle, options: .withoutOverwriting)
    try Data((key.publicKey.pemRepresentation + "\n").utf8)
        .write(to: publicFile, options: .withoutOverwriting)
    print(publicFile.path)
    print("SPKI SHA-256", digest(key.publicKey.derRepresentation))
}

// Each invocation signs one exact package digest from an independently
// reviewed list. Recompute the digest before requesting a fresh OS prompt.
func sign(path: String, approved: String, pin: String) throws {
    let file = URL(fileURLWithPath: path)
    let name = file.lastPathComponent
    let pattern = #"^roverlang-1\.0\.0-(linux|windows|macos)-(arm64|x86_64)\.zip\z"#
    guard name.range(of: pattern, options: .regularExpression) != nil,
          try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
          digest(try Data(contentsOf: file)) == approved else {
        fail("Expected an approved stable 1.0.0 ZIP")
    }
    let message = Data("\(approved)  \(name)\n".utf8)
    let manifest = file.deletingPathExtension().appendingPathExtension("sha256")
    let signature = file.deletingPathExtension().appendingPathExtension("sig")
    guard try Data(contentsOf: manifest) == message,
          !FileManager.default.fileExists(atPath: signature.path) else {
        fail("Manifest mismatch or existing signature")
    }
    let context = LAContext()
    context.localizedReason = "Approve Roverlang \(name) \(approved.prefix(16))"
    defer { context.invalidate() }
    let key = try Publisher(dataRepresentation: Data(contentsOf: handle),
                            authenticationContext: context)
    guard digest(key.publicKey.derRepresentation) == pin else { fail("Publisher pin mismatch") }
    print("Signing", name, approved)
    let result = try key.signature(for: message)
    guard key.publicKey.isValidSignature(result, for: message) else { fail("Signature failed") }
    try result.derRepresentation.write(to: signature, options: .withoutOverwriting)
}

umask(0o077)
let args = Array(CommandLine.arguments.dropFirst())
do {
    if args == ["status"] {
        print("Secure Enclave available", SecureEnclave.isAvailable)
        print("Handle present", FileManager.default.fileExists(atPath: handle.path))
    } else if args == ["enroll"] {
        try enroll()
    } else if args.count == 4 && args[0] == "sign" {
        try sign(path: args[1], approved: args[2], pin: args[3])
    } else {
        fail("Usage: publisher status | enroll | sign ZIP APPROVED_SHA256 SPKI_SHA256")
    }
} catch {
    fail("Publisher operation failed: \(error.localizedDescription)")
}
