# Security

Please report vulnerabilities privately through this repository's **Security → Report a vulnerability** feature when available. If it is unavailable, open an issue requesting a private contact without including exploit details, credentials, or personal network information. Maintainers should enable GitHub private vulnerability reporting before the first public binary release.

The latest published stable version is the supported release. Roomtone is currently preparing its first public release; no hardware compatibility certification is implied.

## Release trust

- Update archives use Sparkle Ed25519 signatures and HTTPS. Archives are verified before extraction.
- Public releases require Developer ID signing and successful Apple notarization.
- Signing material belongs in the protected GitHub `release` environment, never in the source tree, artifacts, logs, issues, or pull requests.
- CI uses `pull_request`, not `pull_request_target`, and receives no release secrets.
- The publish workflow only accepts stable semantic-version tags reachable from the default branch, and never overwrites a published release.
- Users can disable automatic checks or automatic installation. Sparkle system profiling is disabled.

Keep backups of the Sparkle private key. Replacing it without a planned key rotation can prevent existing installations from updating.
