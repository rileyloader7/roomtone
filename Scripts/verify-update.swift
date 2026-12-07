import CryptoKit
import Foundation

guard CommandLine.arguments.count == 4,
      let publicBytes = Data(base64Encoded: CommandLine.arguments[2]),
      let signature = Data(base64Encoded: CommandLine.arguments[3]) else {
    fputs("Usage: swift verify-update.swift archive public-key signature\n", stderr)
    exit(2)
}
let key = try Curve25519.Signing.PublicKey(rawRepresentation: publicBytes)
let archive = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
guard key.isValidSignature(signature, for: archive) else {
    fputs("The archive signature does not match the public key embedded in Roomtone.\n", stderr)
    exit(1)
}
print("Update signature matches the embedded public key.")
