# CipherChat publication security review

Review date: 2026-12-01. Scope: local first-party source and documentation, configuration, and the final source ZIP. This is a publication hygiene review, not a comprehensive security audit.

## Findings and actions

- The project name **CipherChat** is established by the existing README and both browser page titles.
- A first-party text scan covered 64 files before this report was added. Fixed test signing secrets and diagnostic passwords were found in `scratch/live_http_test.py`, `scratch/test_full_approval_flow.py`, `scratch/test_live_server.py`, `scratch/verify_approval_fix.py`, and `scratch/verify_login_counter.py`. The entire scratch directory is excluded and ignored. Original files are unchanged. Whether any diagnostic password was reused for a live account is unknown; any such credential must be changed before exposing that account.
- The working folder contains `database.sqlite3`, two databases under `data/`, and four database backups. These are excluded in full because application databases can contain password hashes, usernames, IP addresses, audit events, session metadata, and stored ciphertext. Database records were not dumped or copied into this report.
- One credential-pattern candidate in `frontend/user/user.js` was manually reviewed: the HTML autocomplete values `new-password` and `current-password` are browser hints, not credentials. No matching hardcoded production credentials, private keys, provider API keys, JWT literals, email addresses, personal home paths, or credential-bearing URLs were detected in the packaged text. Detection is heuristic and cannot prove absence of every secret or personal identifier.
- The original PowerPoint presentation is excluded as a nonessential binary artifact. Embedded presentation content and third-party virtual-environment packages were not audited. Local databases, the presentation, and diagnostics remain in the original working folder and should stay private.
- The sanitized `.env.example` contains only optional configuration defaults and a commented secret placeholder. Environment variables must be supplied externally; no dotenv loader was added.
- Application source, UI, and dependency requirements were not modified. No service was launched, accounts created, database altered, or GitHub publication performed. The existing README and ignore rules were updated; all other original files remain intact.

## Unresolved application security limitations

- The default Windows launcher binds to all interfaces over HTTP/plain WebSocket and enables development reload. The README provides a loopback-only startup command. Public deployment needs reviewed transport configuration.
- CORS is permissive; origin controls require deployment review. Peer public keys are supplied by the relay without independent identity verification, so confidentiality assumes an honest relay and trusted delivered browser code.
- Logout does not revoke copied JWTs. Established sockets do not periodically revalidate JWT expiry. Process-local replay and connection state have limited lifetimes and do not provide distributed coordination.
- Dependencies use version ranges rather than a lockfile; this preparation did not perform an online vulnerability audit or rerun historical functional/security tests. Python files are checked for syntax only.
- The frontend loads Google Fonts from an external service. Public source release does not remove that network dependency or its privacy implications.
- No license is present. Select a license before representing the code as licensed open source.

## Archive policy and verification

`CipherChat-GitHub.zip` uses an explicit allowlist: backend Python source and requirements, frontend HTML/CSS/JavaScript/SVG assets, README and supporting Markdown documentation, provisioning and launcher scripts, `.gitignore`, `.env.example`, this report, and `GITHUB_DETAILS.txt`.

Excluded: Git metadata, real environment files, databases and backups, diagnostics, presentation, dependency installations, virtual environments, caches, compiled Python, logs, temporary files, build outputs, editor/agent metadata, and ZIP archives including the archive itself.

Final verification reopens the ZIP, checks CRC integrity, exact expected filenames, byte-for-byte equality with selected source files, Python syntax, and credential/PII patterns across every archived text file. All essential backend and frontend files must be present. This review supports publication of the sanitized source archive as an educational project; it does not establish production readiness or guarantee that no undiscovered security issues exist.
