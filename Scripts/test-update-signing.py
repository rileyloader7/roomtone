#!/usr/bin/env python3
"""Exercise the real pinned Sparkle signer with a disposable key, without Keychain access."""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parent.parent
tools = list(Path(sys.argv[1]).resolve().rglob('bin/sign_update'))
if len(tools) != 1:
    raise SystemExit('Expected one pinned Sparkle sign_update tool.')
with tempfile.TemporaryDirectory(prefix='roomtone-signature-test-') as directory:
    temporary = Path(directory)
    generator = temporary / 'generate.swift'
    generator.write_text('''import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let secret = directory.appendingPathComponent("private-key")
try key.rawRepresentation.base64EncodedData().write(to: secret)
try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: secret.path)
try key.publicKey.rawRepresentation.base64EncodedData().write(to: directory.appendingPathComponent("public-key"))
''')
    subprocess.run(['swift', str(generator), str(temporary)], check=True)
    archive = temporary / 'fixture.zip'
    archive.write_bytes(b'Roomtone update signature fixture')
    signature = subprocess.check_output([str(tools[0]), '--ed-key-file', str(temporary / 'private-key'), '-p', str(archive)], text=True).strip()
    verify = ['swift', str(root / 'Scripts/verify-update.swift'), str(archive), (temporary / 'public-key').read_text(), signature]
    subprocess.run(verify, check=True)
    archive.write_bytes(b'TAMPERED Roomtone update signature fixture')
    rejected = subprocess.run(verify, capture_output=True)
    if rejected.returncode != 1:
        raise SystemExit('Tampered update was not rejected.')
print('Real Sparkle signature verified; tampered update rejected.')
