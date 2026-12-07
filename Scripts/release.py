#!/usr/bin/env python3
"""Build and publish a signed Roomtone release. Uses only the Python stdlib.

Credentials arrive through environment variables on a protected GitHub runner.
No secret is printed, committed, or included in the distribution directory.
"""
from __future__ import annotations
import argparse
import base64
import datetime
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import secrets
import shlex
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent
SPARKLE_NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"
APP_NAME = "Roomtone"
BUNDLE_ID = "io.github.rileyloader7.Roomtone"
ET.register_namespace("sparkle", SPARKLE_NS)

def version_parts(tag: str) -> tuple[int, int, int]:
    match = re.fullmatch(r"v(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})", tag)
    if not match or tag == "v0.0.0":
        raise ValueError("Use a stable tag such as v0.1.0; each version component must be below 1000.")
    return tuple(map(int, match.groups()))

def build_number(tag: str) -> str:
    major, minor, patch = version_parts(tag)
    return str(major * 1_000_000 + minor * 1_000 + patch)

def repository_name(value: str) -> str:
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*/[A-Za-z0-9][A-Za-z0-9_.-]*", value):
        raise ValueError("GITHUB_REPOSITORY must be an owner/repository pair.")
    return value

def public_key(value: str) -> str:
    try:
        decoded = base64.b64decode(value, validate=True)
    except ValueError as error:
        raise ValueError("SPARKLE_PUBLIC_ED_KEY must be a base64 Ed25519 public key.") from error
    if len(decoded) != 32 or not any(decoded):
        raise ValueError("SPARKLE_PUBLIC_ED_KEY must contain 32 bytes.")
    return value

def feed_url(repository: str) -> str:
    return f"https://github.com/{repository_name(repository)}/releases/latest/download/appcast.xml"

def run(args: list[str], *, log: Path | None = None, capture: bool = False) -> str:
    if log:
        log.parent.mkdir(parents=True, exist_ok=True)
        with log.open("w") as stream:
            result = subprocess.run(args, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT)
    else:
        result = subprocess.run(args, cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if result.returncode:
        # security and notarytool can have sensitive command arguments. Do not
        # include args or captured output in an exception or an Actions log.
        raise RuntimeError(f"{Path(args[0]).name} failed (exit {result.returncode})." + (f" See {log}." if log else ""))
    return result.stdout.strip() if capture else ""

def github_json(endpoint: str, *, missing_ok: bool = False):
    result = subprocess.run(["gh", "api", endpoint], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if result.returncode:
        if missing_ok and "HTTP 404" in result.stderr:
            return None
        raise RuntimeError("GitHub could not read release metadata. Check repository permissions.")
    return json.loads(result.stdout)

def validate_repository(tag: str, repository: str) -> None:
    version_parts(tag)
    metadata = github_json(f"repos/{repository}")
    if metadata["private"]:
        raise ValueError("Official releases must use a public repository.")
    run(["git", "fetch", "origin", metadata["default_branch"], "--tags"])
    head = run(["git", "rev-parse", "HEAD"], capture=True)
    tagged = run(["git", "rev-parse", f"refs/tags/{tag}^{{commit}}"], capture=True)
    if head != tagged:
        raise ValueError("The checked-out commit does not match the requested release tag.")
    run(["git", "merge-base", "--is-ancestor", tagged, f"origin/{metadata['default_branch']}"])
    existing = github_json(f"repos/{repository}/releases/tags/{tag}", missing_ok=True)
    if existing and not existing["draft"]:
        raise ValueError("This release is already public; publish a new version instead of replacing it.")
    latest = github_json(f"repos/{repository}/releases/latest", missing_ok=True)
    if latest and version_parts(tag) <= version_parts(latest["tag_name"]):
        raise ValueError("The release version must be newer than the current stable release.")

def appcast(tag: str, repository: str, archive: Path, signature: str, notes: str) -> bytes:
    if len(base64.b64decode(signature, validate=True)) != 64:
        raise ValueError("Invalid Ed25519 archive signature.")
    version_parts(tag)
    root = ET.Element("rss", version="2.0")
    channel = ET.SubElement(root, "channel")
    ET.SubElement(channel, "title").text = "Roomtone Updates"
    ET.SubElement(channel, "link").text = f"https://github.com/{repository_name(repository)}"
    item = ET.SubElement(channel, "item")
    ET.SubElement(item, "title").text = f"Roomtone {tag[1:]}"
    ET.SubElement(item, "pubDate").text = datetime.datetime.now(datetime.timezone.utc).strftime("%a, %d %b %Y %H:%M:%S +0000")
    ET.SubElement(item, f"{{{SPARKLE_NS}}}version").text = build_number(tag)
    ET.SubElement(item, f"{{{SPARKLE_NS}}}shortVersionString").text = tag[1:]
    ET.SubElement(item, f"{{{SPARKLE_NS}}}minimumSystemVersion").text = "14.0"
    ET.SubElement(item, "description").text = notes
    ET.SubElement(item, "enclosure", {
        "url": f"https://github.com/{repository}/releases/download/{tag}/{archive.name}",
        "length": str(archive.stat().st_size), "type": "application/octet-stream",
        f"{{{SPARKLE_NS}}}edSignature": signature,
    })
    ET.indent(root)
    return ET.tostring(root, encoding="utf-8", xml_declaration=True)

def write_private(path: Path, data: bytes) -> None:
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as stream:
        stream.write(data)

def signing_entitlements(template: Path, bundle_id: str, team: str) -> bytes:
    if not re.fullmatch(r"[A-Z0-9]{10}", team):
        raise ValueError("APPLE_TEAM_ID must be a ten-character Apple team identifier.")
    content = template.read_text().replace("$(PRODUCT_BUNDLE_IDENTIFIER)", bundle_id).replace("$(DEVELOPMENT_TEAM)", team)
    if "$(" in content:
        raise ValueError("Unresolved signing entitlement setting.")
    return plistlib.dumps(plistlib.loads(content.encode()))

def build_release(tag: str, repository: str) -> None:
    required = ["SPARKLE_PUBLIC_ED_KEY", "SPARKLE_PRIVATE_KEY", "DEVELOPER_ID_P12_BASE64", "DEVELOPER_ID_P12_PASSWORD", "APPLE_TEAM_ID", "APPLE_API_KEY_ID", "APPLE_API_ISSUER_ID", "APPLE_API_PRIVATE_KEY"]
    missing = [name for name in required if not os.environ.get(name)]
    if missing:
        raise ValueError("Configure the release environment first: " + ", ".join(missing))
    key = public_key(os.environ["SPARKLE_PUBLIC_ED_KEY"])
    if not re.fullmatch(r"[A-Z0-9]{10}", os.environ["APPLE_TEAM_ID"]):
        raise ValueError("APPLE_TEAM_ID must be a 10-character team identifier.")
    validate_repository(tag, repository)
    derived = ROOT / ".build/release"
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    archive = dist / f"Roomtone-{tag[1:]}.zip"
    with tempfile.TemporaryDirectory(prefix="roomtone-signing-") as temporary:
        signing = Path(temporary)
        certificate = signing / "certificate.p12"
        apple_key = signing / "AuthKey.p8"
        sparkle_key = signing / "sparkle-private-key"
        keychain = signing / "release.keychain-db"
        write_private(certificate, base64.b64decode(os.environ["DEVELOPER_ID_P12_BASE64"], validate=True))
        write_private(apple_key, os.environ["APPLE_API_PRIVATE_KEY"].encode())
        write_private(sparkle_key, os.environ["SPARKLE_PRIVATE_KEY"].strip().encode())
        keychain_password = secrets.token_urlsafe(32)
        original_keychains = shlex.split(run(["security", "list-keychains", "-d", "user"], capture=True))
        run(["security", "create-keychain", "-p", keychain_password, str(keychain)])
        try:
            run(["security", "set-keychain-settings", "-lut", "21600", str(keychain)])
            run(["security", "unlock-keychain", "-p", keychain_password, str(keychain)])
            run(["security", "import", str(certificate), "-k", str(keychain), "-P", os.environ["DEVELOPER_ID_P12_PASSWORD"], "-T", "/usr/bin/codesign"])
            run(["security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s", "-k", keychain_password, str(keychain)])
            # --keychain selects the signing identity, but certificate-chain
            # discovery also needs this keychain in the user's search list.
            run(["security", "list-keychains", "-d", "user", "-s", str(keychain), *original_keychains])
            identities = run(["security", "find-identity", "-v", "-p", "codesigning", str(keychain)], capture=True)
            match = re.search(r'([A-F0-9]{40}) "Developer ID Application: [^"\n]+\(' + re.escape(os.environ["APPLE_TEAM_ID"]) + r'\)"', identities)
            if not match:
                raise ValueError("The certificate is not a valid Developer ID Application identity for APPLE_TEAM_ID.")
            identity = match[1]
            run(["xcodebuild", "-project", "Roomtone.xcodeproj", "-scheme", "Roomtone", "-configuration", "Release", "-destination", "generic/platform=macOS", "-derivedDataPath", str(derived), "-onlyUsePackageVersionsFromResolvedFile", "CODE_SIGNING_ALLOWED=NO", f"DEVELOPMENT_TEAM={os.environ['APPLE_TEAM_ID']}", f"MARKETING_VERSION={tag[1:]}", f"CURRENT_PROJECT_VERSION={build_number(tag)}", f"ROOMTONE_UPDATE_FEED_URL={feed_url(repository)}", f"ROOMTONE_UPDATE_PUBLIC_KEY={key}", "build"], log=derived / "build.log")
            app = derived / "Build/Products/Release/Roomtone.app"
            info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
            if info["SUPublicEDKey"] != key or info["SUFeedURL"] != feed_url(repository) or info["CFBundleVersion"] != build_number(tag):
                raise ValueError("The built app has unexpected update or version settings.")
            if info["CFBundleIdentifier"] != BUNDLE_ID:
                raise ValueError("Update the release script's BUNDLE_ID when deliberately changing the app identity.")
            run(["python3", "Scripts/verify-universal.py", str(app / "Contents/MacOS/Roomtone")])
            run(["python3", "Scripts/verify-widget.py", str(app), "--universal"])
            if info["RoomtoneAppGroup"] != os.environ["APPLE_TEAM_ID"] + "." + BUNDLE_ID + ".shared":
                raise ValueError("Built widget container does not match the signing team.")
            framework = app / "Contents/Frameworks/Sparkle.framework/Versions/B"
            for relative in ["XPCServices/Installer.xpc", "XPCServices/Downloader.xpc", "Autoupdate", "Updater.app"]:
                arguments = ["codesign", "--force", "--sign", identity, "--keychain", str(keychain), "--timestamp", "--options", "runtime"]
                if relative.endswith("Downloader.xpc"):
                    arguments.append("--preserve-metadata=entitlements")
                run(arguments + [str(framework / relative)], log=derived / f"sign-{Path(relative).name}.log")
            run(["codesign", "--force", "--sign", identity, "--keychain", str(keychain), "--timestamp", "--options", "runtime", str(framework.parent.parent)], log=derived / "sign-Sparkle.log")
            entitlements = signing / "Roomtone.entitlements"
            entitlements.write_bytes(signing_entitlements(ROOT / "Configuration/Roomtone.entitlements", BUNDLE_ID, os.environ["APPLE_TEAM_ID"]))
            widget_entitlements = signing / "Widget.entitlements"
            widget_entitlements.write_bytes(signing_entitlements(ROOT / "Configuration/Widget.entitlements", BUNDLE_ID + ".Widget", os.environ["APPLE_TEAM_ID"]))
            run(["codesign", "--force", "--sign", identity, "--keychain", str(keychain), "--timestamp", "--options", "runtime", "--entitlements", str(widget_entitlements), str(app / "Contents/PlugIns/RoomtoneWidget.appex")], log=derived / "sign-Widget.log")
            run(["codesign", "--force", "--sign", identity, "--keychain", str(keychain), "--timestamp", "--options", "runtime", "--entitlements", str(entitlements), str(app)], log=derived / "sign-Roomtone.log")
            run(["codesign", "--verify", "--deep", "--strict", str(app)], log=derived / "verify-signature.log")
            print("Universal app and nested Sparkle signatures verified. Submitting to Apple.", flush=True)
            submission = signing / "notarize.zip"
            run(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(app), str(submission)])
            result = json.loads(run(["xcrun", "notarytool", "submit", str(submission), "--key", str(apple_key), "--key-id", os.environ["APPLE_API_KEY_ID"], "--issuer", os.environ["APPLE_API_ISSUER_ID"], "--wait", "--timeout", "90m", "--output-format", "json"], capture=True))
            if result.get("status") != "Accepted":
                raise RuntimeError("Apple did not accept the notarization submission.")
            run(["xcrun", "stapler", "staple", str(app)])
            run(["xcrun", "stapler", "validate", str(app)])
            run(["spctl", "--assess", "--type", "execute", str(app)])
            run(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(app), str(archive)])
            candidates = list((derived / "SourcePackages/artifacts").rglob("bin/sign_update"))
            if len(candidates) != 1:
                raise RuntimeError("Could not uniquely locate Sparkle's pinned sign_update tool.")
            signature = run([str(candidates[0]), "--ed-key-file", str(sparkle_key), "-p", str(archive)], capture=True)
            run(["swift", "Scripts/verify-update.swift", str(archive), key, signature])
            notes = f"Roomtone {tag[1:]}. Free and open source. Read the release notes on GitHub."
            (dist / "appcast.xml").write_bytes(appcast(tag, repository, archive, signature, notes))
            (dist / "SHA256SUMS").write_text(f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  {archive.name}\n")
            shutil.copy2(ROOT / "LICENSE", dist / "LICENSE")
        finally:
            subprocess.run(["security", "list-keychains", "-d", "user", "-s", *original_keychains], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            subprocess.run(["security", "delete-keychain", str(keychain)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print(f"Built, signed, notarized, and verified {tag}.")

def publish(tag: str, repository: str) -> None:
    validate_repository(tag, repository)
    dist = ROOT / "dist"
    archive = dist / f"Roomtone-{tag[1:]}.zip"
    for path in [archive, dist / "appcast.xml", dist / "SHA256SUMS", dist / "LICENSE"]:
        if not path.is_file():
            raise ValueError("A required release asset is missing. Run the signed build first.")
    existing = github_json(f"repos/{repository}/releases/tags/{tag}", missing_ok=True)
    if not existing:
        run(["gh", "release", "create", tag, "--repo", repository, "--verify-tag", "--draft", "--title", f"Roomtone {tag[1:]}", "--generate-notes"])
    run(["gh", "release", "upload", tag, str(archive), str(dist / "appcast.xml"), str(dist / "SHA256SUMS"), str(dist / "LICENSE"), "--repo", repository, "--clobber"])
    run(["gh", "release", "edit", tag, "--repo", repository, "--draft=false", "--latest"])
    print(f"Published https://github.com/{repository}/releases/tag/{tag}")

def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["validate", "build", "publish"])
    parser.add_argument("--tag", default=os.environ.get("RELEASE_TAG", ""))
    options = parser.parse_args()
    repository = repository_name(os.environ.get("GITHUB_REPOSITORY", ""))
    {"validate": validate_repository, "build": build_release, "publish": publish}[options.action](options.tag, repository)

if __name__ == "__main__":
    try:
        main()
    except (ValueError, RuntimeError, OSError, KeyError, ET.ParseError) as error:
        print(f"Release stopped: {error}", file=sys.stderr)
        sys.exit(1)
