# Security Policy

## Supply Chain & Release Integrity
- All binaries are compiled in a private, isolated build pipeline using SHA-pinned GitHub Actions.
- Releases are gated behind a protected `sdk-release` deployment environment requiring human approval and release tags (`v*.*.*`).
- Every release ships with `SHA256SUMS.txt` and GitHub Artifact Attestations (SLSA Build Provenance).
- GitHub Actions execution is disabled on this public distribution repository.

## Reporting a Vulnerability
Please report security issues privately to the PopGun team via security@popgunservers.com.
