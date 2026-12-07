# Releasing Roomtone

Roomtone is free to download and MIT licensed. GitHub Actions builds pull requests without secrets. Version tags publish official binaries only after tests, Developer ID signing, Apple notarization, and Sparkle signature verification succeed.

A maintainer must configure the credentials below before publishing binaries and the update feed. No production signing key or Apple credential is included in the repository. Record automated, physical-speaker, and live update checks separately in [Verification](Verification.md); clearly label releases with incomplete hardware or live update testing.

## Hosting and costs

Downloads and `appcast.xml` are assets on public GitHub Releases. The app uses `https://github.com/rileyloader7/roomtone/releases/latest/download/appcast.xml`. No server, domain, paid Sonos API, or GitHub Pages setup is needed. Standard GitHub-hosted runners are free for public repositories under GitHub's current policy. Apple Developer ID signing and notarization require an Apple Developer Program membership; any maintainer membership cost does not create a charge for Roomtone users.

## One-time setup

1. Create a GitHub environment named **release** under repository Settings → Environments. Restrict deployments to version tags and the default branch used for a manual retry. Protect `main` and release tags according to your maintainer policy. Review third-party actions and changes to workflows before merging.
2. In Apple Developer, create a **Developer ID Application** certificate. Export it with its private key as a password-protected `.p12` using Keychain Access. A distribution certificate for the Mac App Store is not interchangeable.
3. Create a **team App Store Connect API key** with access to notarization. Record its key ID and issuer ID, and download the `.p8` file. The workflow uses `notarytool` with this key; an individual API key with different issuer requirements is not supported by this workflow.
4. Resolve the pinned Sparkle package in Xcode. Its `bin/generate_keys` and `bin/sign_update` tools are inside DerivedData's `SourcePackages/artifacts` directory. Alternatively use Sparkle's official 2.10.1 distribution. Generate a dedicated signing key in your macOS Keychain:

   ```sh
   /path/to/Sparkle/bin/generate_keys --account roomtone
   /path/to/Sparkle/bin/generate_keys --account roomtone -p
   umask 077
   /path/to/Sparkle/bin/generate_keys --account roomtone -x /private/tmp/roomtone-signing-key
   ```

   The `-p` output is the public key. The exported file is secret. Back it up securely, use it to set the GitHub secret, then remove the temporary export. Keep the original Keychain entry. Never paste the private key into issues, commits, or chat.

5. Add these **environment variables** to `release`:

   | Variable | Value |
   | --- | --- |
   | `SPARKLE_PUBLIC_ED_KEY` | Base64 public Ed25519 key from `generate_keys -p` |
   | `APPLE_TEAM_ID` | The 10-character Apple team identifier |

6. Add these **environment secrets** to `release` through GitHub's settings or an authenticated GitHub CLI:

   | Secret | Value |
   | --- | --- |
   | `SPARKLE_PRIVATE_KEY` | Entire contents of the exported Sparkle key file |
   | `DEVELOPER_ID_P12_BASE64` | Base64 encoding of the `.p12` certificate/private key |
   | `DEVELOPER_ID_P12_PASSWORD` | Export password for that `.p12` |
   | `APPLE_API_KEY_ID` | App Store Connect team API key ID |
   | `APPLE_API_ISSUER_ID` | App Store Connect issuer UUID |
   | `APPLE_API_PRIVATE_KEY` | Entire `.p8` file including BEGIN/END lines |

   Examples that avoid printing secrets:

   ```sh
   gh secret set SPARKLE_PRIVATE_KEY --env release --repo rileyloader7/roomtone < /private/tmp/roomtone-signing-key
   base64 -i /path/to/certificate.p12 | gh secret set DEVELOPER_ID_P12_BASE64 --env release --repo rileyloader7/roomtone
   gh secret set APPLE_API_PRIVATE_KEY --env release --repo rileyloader7/roomtone < /path/to/AuthKey.p8
   ```

7. Allow Actions to run in the public repository. The release job requests `contents: write` for uploading assets; PR jobs use read-only permission and receive no release secrets. No personal access token is needed by the workflows.

## Publish a version

Update `CHANGELOG.md`, record completed checks and any testing limitations, and merge to `main`. Use a stable semantic version `vMAJOR.MINOR.PATCH`, with each component below 1000. Prerelease tags are intentionally rejected. The build number is `major × 1,000,000 + minor × 1,000 + patch`, so every stable version increases monotonically.

```sh
git switch main
git pull --ff-only
git tag -a v0.1.0 -m 'Roomtone 0.1.0'
git push origin v0.1.0
```

The workflow runs tests and a universal build, validates that the tag belongs to the default branch, imports the certificate into a temporary keychain, signs the nested Sparkle components and app, notarizes and staples it, then verifies Gatekeeper acceptance. It signs the final ZIP with Sparkle and independently checks that signature against the public key embedded in the app. A draft release receives the ZIP, appcast, checksum, and licence before being published as latest. A failed build does not publish a partial update feed.

The app build also verifies embedded Shortcuts/Siri metadata without executing actions. Notarization may take longer for a new developer account or during Apple delays; the workflow waits up to 90 minutes in a 120-minute release job. A timeout does not publish an unnotarized app. Check the failed job before retrying.

To retry a failed unpublished version, run **Actions → Signed release → Run workflow** on `main` and supply the existing tag. A public release cannot be overwritten by the script; publish a new patch version instead. Never delete and reuse a public version tag. If a bad version shipped, publish a higher version containing the fix or reverted code.

## Update validation before wider distribution

Use a separate test repository, bundle identifier, keys, and feed to stage two signed versions. Install version A in `/Applications`, publish B, then test manual checking, automatic checking, optional automatic installation, relaunch, cancelled updates, an unavailable feed, and a corrupted ZIP. Verify the menu-bar-only app reappears and retains preferences. Check both supported architectures when possible. Never temporarily point the production feed at an unsigned or differently signed app.

The automated `Scripts/test-update-signing.py` uses the real Sparkle signing tool with a disposable key and verifies that tampering is rejected. It does not prove that macOS accepted a production notarization or that a live A-to-B installation works. Those checks need configured credentials and two distributable builds.

## Local builds and forks

Local builds deliberately leave `ROOMTONE_UPDATE_FEED_URL` and `ROOMTONE_UPDATE_PUBLIC_KEY` empty, disabling the updater. For a signed staging build, pass your HTTPS feed URL and public key as Xcode build settings. The release script injects both automatically for official releases.

Forks should change the app bundle identifier in Xcode and `BUNDLE_ID` in `Scripts/release.py`, use their own GitHub repository, and generate their own keys. Do not distribute a fork that consumes the official Roomtone feed. Keep the Ed25519 private key backed up: replacing it without a signed migration can prevent existing installations from updating. Follow Sparkle's key-rotation documentation.

## References

- [Sparkle setup and signing](https://sparkle-project.org/documentation/)
- [Sparkle sandbox integration](https://sparkle-project.org/documentation/sandboxing/)
- [Publishing updates](https://sparkle-project.org/documentation/publishing/)
- [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
- [GitHub Actions billing](https://docs.github.com/en/billing/managing-billing-for-your-products/managing-billing-for-github-actions/about-billing-for-github-actions)

## Embedded desktop widget

The release build passes `APPLE_TEAM_ID` to Xcode as `DEVELOPMENT_TEAM`. Both Info.plists and entitlements resolve to the same team-prefixed macOS app group. The widget is signed before its containing app, with sandbox access to that group and no network entitlement. The script verifies both architectures, extension embedding, intent metadata, and matching host/widget versions before notarization. `signing_entitlements` rejects unresolved variables and malformed team identifiers.

For a fork, update both bundle identifiers and both app-group strings together. Use your own signing team, repository, update key and feed. An unsigned CI build verifies packaging but cannot establish that macOS registers an installed widget or grants its signed shared-container access. Those remain installation checks.
