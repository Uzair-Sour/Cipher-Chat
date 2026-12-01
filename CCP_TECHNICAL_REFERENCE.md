# CipherChat — CCP Technical Reference

This reference supports a university Complex Computing Problem (CCP) report and viva. Use the professor’s supplied template for the final structure and assessment criteria. The [README](README.md) contains the full protocol, endpoint contracts, installation instructions, and test matrix.

## 1. Project abstract

CipherChat is a local secure-messaging demonstration for approved employees. It combines browser-side end-to-end message encryption, a FastAPI relay, and an administrator dashboard. Employees register with policy-compliant passwords and wait for a decision. A SQLite transaction serializes capacity checks and account insertion. Approved browsers establish WebSocket sessions, exchange P-256 public keys, and derive a shared AES-256-GCM key locally. The backend forwards encrypted payloads, records ciphertext and routing metadata, and exposes operational events to authorized administrators. Targeted registration, access-control, and encrypted-relay checks passed on a disposable database copy. The relay supplies peer public keys and remains trusted for peer-key identity.

## 2. Problem statement and objectives

The project addresses a small organizational environment where employee enrollment must be reviewed, communication must remain interactive, and administrators need security evidence without requiring access to message plaintext. A secure solution must coordinate account state, asynchronous connections, cryptographic key use, and persistent records.

- Enforce consistent password rules while preserving existing sign-in behavior.
- Admit only supported employee accounts and maintain a bounded queue with administrator review.
- Apply present database authorization to protected HTTP requests and WebSocket handshakes.
- Exchange messages between online peers and give users delivery feedback.
- Record security and account decisions and provide real-time administrative visibility.

## 3. System architecture

```text
User browser ── REST authentication ──────┐
User browser ── /ws/chat ciphertext ──────┼─ FastAPI ── async SQLAlchemy ── SQLite
Admin browser ── REST administration ─────┤
Admin browser ── /ws/admin telemetry ──────┘
```

The user browser owns private keys and message encryption/decryption. FastAPI enforces account and role checks, serves browser assets, and directs WebSocket traffic. The connection manager tracks online users and key material limited to public keys. The SQLite layer holds durable account, session, ban, ciphertext, and audit records. The admin browser fetches management data over REST and listens to live events on a distinct socket.

## 4. Complete implemented features

| Area | Implemented behavior |
| --- | --- |
| Enrollment | Registration with live password strength and checklist, backend enforcement, 50 employee and 60 total default caps, zero guest registrations, pending employee status, review queue, and auditable approval/rejection. |
| Authentication | bcrypt password verification, signed JSON Web Tokens (JWTs), protected profile and logout endpoints, password change with current-password verification, and account-state checks across HTTP and chat. |
| Account controls | User and administrator roles, administrator-only decisions and management, account suspension/restoration, and local administrator provisioning. |
| Messaging | Online presence, P-256 public-key exchange, browser-side authenticated encryption, online ciphertext relay and persistence, and sent/delivered/seen feedback. |
| Monitoring | Audit event stream, threat and activity counters, registration metrics, paginated/filterable logs, CSV export, temporary brute-force bans, permanent manual bans, socket kicks, and chat heartbeat cleanup. |

## 5. Technologies and algorithms

Python, asyncio, FastAPI, Starlette, Uvicorn, and Pydantic supply the service runtime and HTTP contracts. SQLite, SQLAlchemy, and aiosqlite provide persistence. HTML, CSS, vanilla JavaScript, Fetch, native WebSockets, and Web Crypto provide the browser client. bcrypt generates password hashes with cost 12, and PyJWT signs and verifies HS256 tokens with a one-hour lifetime. ECDH P-256 yields the shared key input through the browser’s `deriveKey` operation, producing a 256-bit AES-GCM key. Encryption uses a random 96-bit nonce per message. Python’s cryptography package supplies a reference implementation and was used in the regression harness.

Two non-cryptographic algorithms also matter. An IP failure sliding window counts recent attempts before applying a temporary ban, and a bounded set per chat socket identifies repeated nonce strings. These have distinct purposes from GCM integrity verification.

## 6. Database schema

| Table | Keys and attributes |
| --- | --- |
| `users` | Integer primary key, unique indexed username, password hash and salt, role, block/approval booleans, and creation timestamp. |
| `active_sessions` | Session ID primary key, unique socket ID, user foreign key, IP address, connection and last-heartbeat timestamps, active flag. |
| `messages` | Integer primary key, required sender and optional receiver foreign keys to users, Base64 ciphertext/tag and nonce, and timestamp. |
| `security_logs` | Integer primary key, indexed timestamp, event type, severity, optional username/IP and serialized details. Independent of account rows so rejected requests can remain auditable. |
| `blocked_ips` | Integer primary key, unique indexed IP address, reason, block timestamp, and permanence flag. |

One user can have multiple session and message records in the schema. The message table has separate sender and receiver relationships. `is_approved` and `is_blocked` determine current status. Rejection removes the pending account and leaves a security event. Live routing and receipt state use in-process registries, while session rows mirror chat connections.

## 7. API and WebSocket design

| Interface | Contract |
| --- | --- |
| Public REST | `POST /api/auth/register` accepts username, password, and optional existing public role. `POST /api/auth/login` returns a bearer token after credential and account checks. `GET /api/health` reports service state. |
| Active-account REST | `GET /api/auth/me` returns profile data. `POST /api/auth/logout` records logout. `POST /api/auth/change-password` accepts current and new passwords. |
| Administrator REST | `/api/admin` covers metrics, sessions, users, pending users, approval/rejection, logs/export, blocked IPs, ban/unban, kick, suspend and restore. See the [method and response table](README.md#7-api-and-websocket-reference). |
| `/ws/chat` | First frame authenticates with JWT. The session supports presence, public-key share/lookup, encrypted messages, acknowledgments, receipts, ping/pong, and errors. |
| `/ws/admin` | Active administrators authenticate and receive an initial session snapshot, user join/leave events, security logs, and periodic metrics. Actions are submitted through REST. |

HTTP request validation and WebSocket message handling are separate paths. WebSocket login verifies the signed token against current account state before opening an authenticated session. A chat receipt is accepted only if its sender and destination agree with the recorded message participants.

## 8. Security implementation

1. **Admission.** The frontend and server require eight characters, two ASCII digits, uppercase and lowercase ASCII letters, and ASCII punctuation, with a 72 UTF-8 byte bcrypt ceiling for new passwords. The server rejects disallowed roles and leaves public employee accounts pending.
2. **Consistency.** Registration uses `BEGIN IMMEDIATE` before count and insert. Approval/rejection acts on still-pending state and commits the security event in the same transaction. Employee capacity includes pending and suspended employees. A rejected row releases its slot.
3. **Identity and authorization.** The server verifies bcrypt, then approves sign-in only for an approved and unsuspended account. It verifies JWTs and checks current account state for protected requests and handshakes. Admin privileges depend on the current database role.
4. **Message protection.** A browser derives a 256-bit shared AES key from its own private key and the peer’s relayed public key. AES-GCM authenticates ciphertext and detects tampering during decryption. The relay sees metadata and ciphertext. The per-socket nonce cache detects repeats within its scope.
5. **Detection and response.** Five invalid credential attempts from a non-exempt IP within 60 seconds trigger a temporary ten-minute in-memory ban. Manual bans persist. Administrators manage sockets and accounts using current dashboard data and audit events.

## 9. Development methodology

The recorded enhancement used a focused source review, a scoped implementation pass, and targeted tests. It traced the existing login, registration, approval, and messaging paths, reused account flags and roles, and added server-side enforcement and a matching frontend checklist. It verified behavior with direct application HTTP/WebSocket calls, a disposable database copy, and JavaScript policy evaluation. No formal development framework, user study, external penetration test, or performance benchmark is evidenced by this work.

## 10. Verified testing results

The numbered checks correspond to the [README test matrix](README.md#9-testing-and-results). The application was exercised through an ASGI harness and the browser’s password-policy function was evaluated with Node.js.

| IDs | Evidence | Result |
| --- | --- | --- |
| T01–T04 | Backend declined short and incomplete passwords with rule-specific guidance. | PASS for each |
| T05–T06 | A compliant password registered pending. Frontend and backend policies agreed on the tested valid, invalid, Unicode, and byte-limit inputs. | PASS for each |
| T07–T09 | Exactly one concurrent request obtained the final employee slot. The total cap, guest denial, and pending REST and WebSocket checks held. | PASS for each |
| T10–T11 | Admin decisions, database counts, security events, rejected login, approved login, and password changes behaved as expected. | PASS for each |
| T12 | Existing Alice/Bob records authenticated to chat with signed tokens, exchanged P-256 public keys, and relayed a message encrypted and decrypted with AES-256-GCM. The stored payload matched ciphertext. | PASS |
| T13–T14 | Interactive browser visuals and sign-in with Alice/Bob’s existing passwords were outside the recorded harness run. | NOT TESTED for each |

**Totals** — 12 passed, 0 failed, 2 not tested. The documentation pass checked source against the written claims. The matrix describes the prior executed verification and provides no result for unlisted operational scenarios.

## 11. Technical challenges and solutions

- **Race between registrations.** Two pre-insert counts can observe the same free slot. SQLite’s immediate write transaction makes counting and insertion one serialized operation.
- **Decision races and accountability.** Conditional database operations act only on pending rows. Atomic audit commits capture the decision alongside the account mutation.
- **Independent control planes.** Login, protected REST, and WebSocket authentication enforce current approval. Managed socket closure can remove a connected user without requiring browser cooperation.
- **Encrypted payload with usable operations.** Message content is encrypted locally, while metadata supports routing, receipts, and auditing. This trades metadata privacy for operational visibility.
- **Persistence versus live state.** Durable SQLite rows retain audit and ciphertext data. In-process connection indices simplify live routing while making restart and horizontal scaling explicit deployment constraints.
- **Compatibility.** Applying new password rules only at creation/change and keeping the existing account flags preserves stored records and the earlier login contract.

These topics demonstrate complexity across security, concurrency, persistence, and real-time networking. The professor’s criteria and template must supply the formal mapping to institutional CCP categories, report format, and assessment weights.

## 12. Limitations and future work

Current constraints include local plain HTTP/WebSocket transport, trust in the public-key relay, metadata visibility, bounded process-local replay detection, process-local live state and temporary bans, and online-only chat. There is no server-side JWT revocation list. The reported tests are targeted regression checks and do not establish production security.

Future work may include HTTPS and stricter origin controls, peer-key authentication, explicit token/session revocation, independently reviewed key rotation, automated browser coverage, and privacy-aware offline delivery and multi-process coordination.

## 13. Relevant source file references

| Topic | Source |
| --- | --- |
| Runtime, configuration, and database | [main.py](backend/main.py), [config.py](backend/config.py), [database.py](backend/database.py), [models.py](backend/models.py) |
| Passwords, enrollment, tokens, and roles | [password.py](backend/auth/password.py), [registration.py](backend/services/registration.py), [jwt_handler.py](backend/auth/jwt_handler.py), [rbac.py](backend/auth/rbac.py), [auth_router.py](backend/routers/auth_router.py), [schemas.py](backend/schemas.py) |
| Admin workflows and interface | [admin_router.py](backend/routers/admin_router.py), [admin.js](frontend/admin/admin.js), [admin index](frontend/admin/index.html) |
| WebSocket protocol, orchestration, and browser crypto | [ws_router.py](backend/routers/ws_router.py), [connection_manager.py](backend/services/connection_manager.py), [message_service.py](backend/services/message_service.py), [user.js](frontend/user/user.js), [user index](frontend/user/index.html), [aes_gcm.py](backend/crypto/aes_gcm.py) |
| Login detection and audit | [brute_force.py](backend/security/brute_force.py), [anomaly.py](backend/security/anomaly.py), [logger.py](backend/security/logger.py) |
| Demo and provisioning | [run_server.bat](run_server.bat), [seed.py](backend/seed.py), [create_user.py](create_user.py), [DEMO_GUIDE.md](DEMO_GUIDE.md) |

For algorithm and tool references, use the [official documentation links](README.md#13-references).

## 14. Glossary

| Term | Meaning |
| --- | --- |
| CCP | Complex Computing Problem. |
| API / REST | Application Programming Interface / Representational State Transfer. |
| ASGI | Asynchronous Server Gateway Interface used by the Python server. |
| RBAC | Role-Based Access Control. |
| JWT / HS256 | JSON Web Token / HMAC with the SHA-256 hash function. |
| ECDH / P-256 | Elliptic Curve Diffie–Hellman / the 256-bit prime-field curve used for key agreement. |
| AES-GCM | Advanced Encryption Standard in Galois/Counter Mode, providing encryption and integrity. |
| E2EE | End-to-end encryption, with content encryption and decryption at the communicating endpoints. |
| Nonce | Per-encryption value used with a key. CipherChat generates 12 random bytes per message. |
| SPKI | Subject Public Key Info, the public-key export format. |
| Base64 | Binary-to-text encoding used for public keys and ciphertext in JSON frames. |
| IP / CORS | Internet Protocol / Cross-Origin Resource Sharing. |
| CSV | Comma-separated values, used for audit export. |
| UTF-8 | Unicode encoding used to measure the bcrypt input byte limit. |

## 15. Possible viva questions

| Question | Short answer |
| --- | --- |
| Why does the backend validate a password after the browser has checked it? | Direct API requests can bypass JavaScript. The server controls accepted account state. |
| How is the final employee slot protected? | SQLite takes a write transaction before the count and holds it through insertion and commit. |
| Why can an employee with a valid password still be denied? | Approval and suspension are independent eligibility checks applied before access is granted. |
| What makes rejection visible after deletion? | The rejection and security event commit together. The event remains after the pending account row is removed. |
| How do the two clients obtain the same AES key? | Each runs ECDH with its own private key and the other client’s public key. Web Crypto derives the AES key locally. |
| What does the GCM authentication tag do? | It allows decryption to detect changes to the protected data. |
| Does JWT authenticate the peer’s public key? | JWT authenticates access to the service. Peer public keys are relayed without independent identity verification. |
| How does nonce tracking differ from authenticated encryption? | The cache detects repeated nonce strings within a socket. GCM checks ciphertext integrity under the cryptographic key. |
| What data is persisted for a chat message? | Sender and receiver references, encrypted payload, nonce, and timestamp. |
| How was encrypted messaging verified? | The harness used the existing Alice/Bob records with signed tokens, exchanged public keys, relayed AES-GCM ciphertext, decrypted it, and checked storage. |
| What persists when the service restarts? | Database accounts, messages, audit logs, and persistent bans remain. Live sockets and in-process replay, receipt, and temporary-ban state are volatile. |
| What would need to change for a network deployment? | Configure secure transport and tighter origins, strengthen peer-key identity and session revocation, and define shared state if multiple processes serve clients. |

