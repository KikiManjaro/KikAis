# Security Policy

## Supported Versions

| Version | Supported          |
| ------- | ------------------ |
| 2.7.x   | :white_check_mark: |
| < 2.7   | :x:                |

Only the latest stable release is actively supported. Please upgrade before reporting.

## Reporting a Vulnerability

If you discover a security vulnerability, please report it responsibly:

1. **Do not** open a public issue.
2. Open a [private security advisory](https://github.com/KikiManjaro/KikAis/security/advisories/new) — this is the preferred channel. If you cannot use it, contact the maintainer through the [GitHub profile](https://github.com/KikiManjaro).
3. Include a description, steps to reproduce, affected versions and potential impact.

You will receive an initial response within 7 days. Once the issue is confirmed, a fix will be prioritized and a new release published.

## Scope

- NMEA parsing and forwarding — malformed input must not crash the app.
- Network feeds and destinations (UDP/TCP), file/serial feeds and RTL-SDR / AIS-catcher handling.
- AIS-catcher download and extraction path (zip extraction, executable placement).
- Dependency supply chain (`pubspec.yaml` / `pubspec.lock`) and GitHub Actions workflows.

CI includes a [gitleaks](https://github.com/gitleaks/gitleaks) secrets scan on every push and pull request.
