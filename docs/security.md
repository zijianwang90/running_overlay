# Security Policy

## Supported Versions

Security fixes are applied to the latest protected release-ready branch.
Pre-release builds may change without backward compatibility guarantees.

## Reporting

Do not publish an unpatched vulnerability, credential, private FIT/GPX file, GPS
trace, or source video in a public issue.

Use GitHub's private vulnerability reporting feature for this repository. If
that feature is unavailable, contact the repository owner privately through
the contact method listed on the GitHub profile.

Include:

- affected version or commit;
- reproduction steps or a minimal proof of concept;
- impact assessment;
- suggested mitigation, if known.

The project will acknowledge a valid report, investigate it, and coordinate a
fix and disclosure timeline. No fixed response-time SLA is currently offered.

## Sensitive Data

Running Overlay Studio processes activity timestamps, GPS traces, local media paths,
and optional API credentials. Test cases and issue reports must use synthetic
or intentionally public data. OpenWeather keys and signing credentials must
never be committed.

## Marketplace Downloads

Catalog data is untrusted input. The app accepts it only from the single
trusted HTTPS origin in `MarketplaceOrigin`: requests and redirects must stay
on that scheme, host, port and path prefix, with no user info, query or
fragment, and every path segment must be a safe file name. Sessions are
ephemeral, without cookies or URL cache. Only HTTP 200 is accepted, and
responses are streamed with size limits (8 MiB for the index, 1 MiB for
other catalog files, and each release file's declared size). Activities,
featured lists, preview images and release files must match the SHA-256 in
the index. Installs are staged, re-validated with the M1 release validator,
then moved into the library atomically; a failure leaves the library
unchanged. The cached catalog is re-verified on every read.
Design prompts and component or template JSON shown in the Marketplace come
only from hash-verified release files. They are displayed as plain,
selectable text (never Markdown, links or HTML) and marked as untrusted;
nothing in them is executed or sent anywhere. Copy Prompt and Remix with AI
only place text on the clipboard. Report a Problem opens a fixed
content-repository URL whose query holds only the public listing ID and
version.
