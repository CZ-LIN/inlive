# Security Policy

## Supported Versions

| Version | Supported |
| ------- | --------- |
| 1.0.x   | ✅ Yes    |

## Security & Privacy Architecture

- **Local-First Storage**: All concert records, notes, setlists, and photos are stored locally on the user's device.
- **Direct WebDAV Connection**: When WebDAV sync is enabled, InLive communicates directly with the user's configured WebDAV endpoint using HTTP Basic Auth over HTTPS (or local LAN HTTP if configured by the user). We recommend generating a dedicated **App Password** on your WebDAV server rather than reusing your primary account password.
- **No Built-In Telemetry or Third-Party Cloud**: The app contains no analytics SDKs or central user database.

## Reporting a Vulnerability

If you discover a security vulnerability (for example, credential leakage, path traversal during WebDAV media sync, or unsafe parsing), please **do not** open a public issue with exploit details.

Instead, report it privately via **GitHub Security Advisories** ("Report a vulnerability" under the repository's **Security** tab). Please include:
- A clear description of the vulnerability and potential impact
- Steps to reproduce or a minimal proof of concept
- Affected version and platform

We will acknowledge receipt promptly and work on a fix before public disclosure.
