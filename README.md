# CipherChat — Secure Messaging Platform

## 1. Project overview

CipherChat is a local university demonstration of one-to-one, real-time browser messaging with account approval and security monitoring. Its problem is to let approved employees communicate privately while giving an administrator enough account, session, and network visibility to manage access and investigate events.

The solution combines a browser-side cryptographic client, a FastAPI relay, and a SQLite database. The browser encrypts message content before transmission. The backend controls admission, forwards ciphertext, and records routing and security metadata. The administrator reviews employee registrations and manages accounts, sessions, and IP (Internet Protocol) bans through a separate dashboard.

The objectives are to enforce an auditable account lifecycle, preserve message confidentiality under an honest relay, maintain live presence and delivery feedback, and demonstrate how application-layer security interacts with database consistency. The scope is online, one-to-one messaging on a local server. Group chat, offline delivery, and a persistent user-facing history view are outside the implemented scope. Peer public keys are accepted from the relay, which limits identity assurance.

## 2. Technologies and tools

| Technology | Purpose in CipherChat |
| --- | --- |
| Python, asyncio, FastAPI, Starlette, Uvicorn | Hypertext Transfer Protocol (HTTP) and WebSocket routing, asynchronous handlers, static browser pages, and the ASGI (Asynchronous Server Gateway Interface) runtime. |
| Pydantic v2 | Validates HTTP request models and serializes typed responses. |
| HyperText Markup Language (HTML), Cascading Style Sheets (CSS), vanilla JavaScript | User and administrator interfaces, interaction, live feedback, and form validation. |
| Browser Fetch, WebSocket, and Web Crypto APIs | REST (Representational State Transfer) requests, full-duplex frames, local key agreement and authenticated message encryption. |
| SQLite, SQLAlchemy 2, aiosqlite | Embedded persistence, object-relational mapping, asynchronous database access, and serialized registration writes. |
| bcrypt and PyJWT | Password hashing and signed JSON Web Token (JWT) issuance and validation. |
| ECDH P-256 and AES-256-GCM | Elliptic Curve Diffie–Hellman key agreement and Advanced Encryption Standard authenticated encryption in Galois/Counter Mode. |
| Python cryptography | AES-GCM reference utilities and the targeted encrypted relay test. The browser implements interactive chat encryption through Web Crypto. |
| Windows batch, Python venv, pip | Launching, isolating dependencies, and building the separate demo database. |
| Node.js and Python ASGI harness | JavaScript checks and policy parity, HTTP and WebSocket regression testing, and controlled SQLite fixtures. Node.js is a verification tool, not a runtime dependency. |

The installed dependency requirements also declare the Python `websockets` package for WebSocket support and `python-multipart`. Application authentication forms send JSON. See [backend/requirements.txt](backend/requirements.txt).

## 3. System architecture

```text
Chat browser A                                 Chat browser B
HTML/CSS/JS + Web Crypto                        HTML/CSS/JS + Web Crypto
    | REST account operations                      |
    | /ws/chat: keys, ciphertext, receipts          |
    +---------------------+-------------------------+
                          |      Admin browser /admin/
                          |      REST + /ws/admin telemetry
                          |              |
                   FastAPI / Uvicorn ----+
           +--------------+----------------+
           |                               |
  Auth and administration         Socket manager and relay
  policy, bcrypt, JWT, roles       presence, key forwarding,
  approval, limits, bans          nonce checks, heartbeats
           |                               |
           +------------- SQLite ----------+
                accounts, sessions, bans,
                  audit logs, ciphertext
```

The backend serves both interfaces. The user client calls REST endpoints for registration and authentication and opens a chat socket after signing in. The admin client uses authenticated REST for reads and actions, with WebSocket telemetry and periodic metrics refreshes. SQLite contains durable application data. The process maintains live sockets, public-key caches, replay detectors, temporary bans, and receipt tracking.

| Path | Responsibility |
| --- | --- |
| [backend/main.py](backend/main.py), [backend/config.py](backend/config.py) | App startup, static mounts, request error handling, and runtime settings. |
| [backend/database.py](backend/database.py), [backend/models.py](backend/models.py), [backend/schemas.py](backend/schemas.py) | Async sessions, table definitions, and HTTP request/response models. |
| [backend/routers/](backend/routers/) | Account and administrative REST endpoints and both WebSocket protocols. |
| [backend/auth/](backend/auth/) | Password rules and hashing, JWT signing, and role-based access control (RBAC). |
| [backend/services/](backend/services/) | Registration transactions, socket lifecycle, encrypted relay, and receipts. |
| [backend/security/](backend/security/) | Login monitoring, anomaly checks, audit persistence, and telemetry. |
| [backend/crypto/aes_gcm.py](backend/crypto/aes_gcm.py) | Python AES-GCM reference implementation. |
| [frontend/user/](frontend/user/), [frontend/admin/](frontend/admin/) | User chat and account UI and administrator dashboard, respectively. |
| [run_server.bat](run_server.bat), [backend/seed.py](backend/seed.py), [create_user.py](create_user.py) | Launcher, isolated demo setup, and local account provisioning. |

## 4. Implemented features

| Feature | Behavior |
| --- | --- |
| Registration and login | Normalizes usernames by trimming and lowercasing. New public accounts use the existing `user` role, which represents employees. Valid employee credentials are insufficient until approval. |
| Password validation | The browser updates a checklist and meter while typing. The server independently checks registration and password changes. A change requires the current password and an approved, unsuspended account. Existing passwords continue to work under the existing login flow. |
| Capacity and approval | Defaults are 60 current accounts and 50 employees. Pending and suspended accounts consume slots. Guest capacity is zero and public registration grants no other role. The difference between the employee and total caps is reserved from employee registration. The local administrator provisioning command uses the total cap. |
| Registration decisions | Admins approve or reject pending requests. Approval sets the approval flag. Rejection deletes the pending row, releases its slot, and records a rejection event. The dashboard reports outcomes through notifications and refreshes its queue and counters. |
| Account and role management | Roles are `user` and `admin`. The dashboard lists users and manages suspension and restoration. Administrators can provision admin accounts through the local command with access to the host. |
| Chat and presence | Online peers exchange public keys and encrypted messages over WebSockets. The UI shows online contacts and sent, delivered, and seen status, using acknowledgments and receipts. |
| Monitoring and session management | The dashboard displays live sessions, recent security events, threat metrics, pending approvals, users, and blocked addresses. It supports socket kicks, suspension, permanent IP bans, unbans, filtered logs, and comma-separated values (CSV) export. |
| Registration metrics | Total current account rows, approved and unsuspended employees, pending account rows, historical `USER_REJECTED` events, available employee slots, and guest status. Slots are capped by both remaining employee and total capacity and floored at zero. |

## 5. Security architecture

- **Passwords.** New passwords require at least eight characters, two digits from 0–9, one letter from A–Z, one from a–z, and one printable ASCII punctuation character. The maximum is 72 UTF-8 bytes because bcrypt has a byte limit. bcrypt uses a random salt and cost 12. The stored hash embeds the salt, and the schema also stores a separate copy. Verification retains legacy bcrypt input handling. Auth validation responses omit raw input values.
- **Authentication and access.** PyJWT signs tokens with HS256 (hash-based message authentication code using SHA-256). Tokens carry username in `sub`, user ID, role, issue time, and a 60-minute expiration. Protected routes verify the token and load current account state by username. Admin routes require an approved, unsuspended administrator. Clients send a bearer token in HTTP or in the first socket `AUTH` frame. Logout records an event, and the browser clears its session state.
- **Key agreement and message confidentiality.** The user browser generates a P-256 key pair after login and retains the private key in browser memory. It exchanges Base64-encoded Subject Public Key Info (SPKI) public keys through the relay. The browser imports the peer public key and calls Web Crypto `deriveKey` with ECDH to obtain a 256-bit AES-GCM key. The server stores ciphertext and routing metadata.
- **Integrity and replay handling.** Encryption uses a randomly generated 12-byte nonce for each message and produces ciphertext with a GCM authentication tag. A failed integrity check prevents successful decryption. The router checks frame shape and limits encoded message payloads to 65,536 bytes. A bounded per-socket set tracks seen nonce strings, shedding entries once it reaches 10,000. Its protection is local to that connection and cache lifetime.
- **Monitoring.** Invalid credentials feed sliding-window counters by username and, for non-exempt addresses, by IP. Five IP failures within 60 seconds trigger a 600-second in-memory ban. Username counters support diagnostics and alerts. Manual bans persist in SQLite. Permanent bans can terminate matching chat sockets. The audit feed records registration decisions, logins, bans, suspensions, kicks, disconnects, malformed frames, and detected replays.
- **Trust boundary.** The relay supplies peer public keys without independent identity verification. Message confidentiality therefore assumes an honest relay and trusted browser code. Transport on the default launcher is local HTTP and plain WebSocket. The server sees endpoints, timestamps, and connection metadata. Existing sockets authenticate during handshake, and this implementation has no token revocation list or periodic JWT revalidation on established sockets. Process-local state limits multi-worker deployment. Local Cross-Origin Resource Sharing (CORS) is permissive. The design is intended for a university demonstration.

## 6. Database design

Types below reflect object-relational model declarations. SQLite uses type affinities for storage. PK means primary key and FK means foreign key.

| Table | Important columns |
| --- | --- |
| `users` | `id` INTEGER PK, `username` VARCHAR(64) unique/indexed, `password_hash` TEXT, `salt` VARCHAR(128), `role` VARCHAR(16), `is_blocked` and `is_approved` BOOLEAN, `created_at` DATETIME. |
| `active_sessions` | `session_id` VARCHAR(36) PK, `user_id` INTEGER FK to `users.id` with declared cascade, `socket_id` VARCHAR(36) unique, `ip_address` VARCHAR(64), `connected_at` and `last_heartbeat` DATETIME, `is_active` BOOLEAN. |
| `messages` | `id` INTEGER PK, required `sender_id` and nullable `receiver_id` INTEGER FKs to `users.id`, `encrypted_payload` TEXT, `nonce` VARCHAR(32), `timestamp` DATETIME. |
| `security_logs` | `id` INTEGER PK, indexed `timestamp` DATETIME, `event_type` VARCHAR(32), `severity` VARCHAR(16), nullable `username` and `ip_address` VARCHAR(64), nullable `details` TEXT, often containing serialized JSON. |
| `blocked_ips` | `id` INTEGER PK, `ip_address` VARCHAR(64) unique/indexed, `reason` TEXT, `blocked_at` DATETIME, `is_permanent` BOOLEAN. |

```text
users 1 ----- 0..* active_sessions  (user_id)
users 1 ----- 0..* messages         (sender_id)
users 0..1 -- 0..* messages         (receiver_id)
security_logs                      (standalone audit records)
blocked_ips                        (standalone address blocklist)
```

Account status comes from two flags. Unapproved accounts are `PENDING`. Approved and unblocked accounts are `ACTIVE`. Approved and blocked accounts are `SUSPENDED`. A rejection removes the pending account and preserves the decision in `security_logs`. The chat manager mirrors live user connections in `active_sessions`, synchronizes heartbeat timestamps, and removes session records on normal cleanup. Dashboard live sessions come from in-process state. Receipt status is tracked in memory, with a stored-message identity check as a fallback.

## 7. API and WebSocket reference

REST request bodies use JSON where indicated. Protected routes use `Authorization: Bearer <access-token>`. “Active” means an approved, unsuspended account. “Admin” also requires the `admin` role. Invalid or missing bearer authentication generally yields 401. Access denial yields 403 and invalid request data yields 422 where request schemas apply.

| Method and path | Access | Request and successful response | Relevant errors |
| --- | --- | --- | --- |
| `POST /api/auth/register` | Public | `username, password, role?`. Omitted role defaults to `user`. 201 with `message, user` in pending state. | 400 duplicate username, 403 permanent IP ban or disallowed role, 409 capacity, 422 short username or password policy, 503 writer contention. |
| `POST /api/auth/login` | Public | `username, password`. Returns `access_token, token_type, user`. | 401 invalid credentials, 403 pending, suspended or permanently banned, 429 temporary ban, 422 invalid input. |
| `POST /api/auth/logout` | Active | No body. Logs logout and returns `message`. | Authentication/access errors. |
| `GET /api/auth/me` | Active | Returns `id, username, role, is_blocked`. | Authentication/access errors. |
| `POST /api/auth/change-password` | Active | `current_password, new_password`. Returns `message` after updating bcrypt hash and salt. | 400 wrong current password, 409 concurrent account change, 422 invalid new password. |
| `GET /api/admin/metrics` | Admin | Returns `online_users, messages_routed, failed_logins_24h, blocked_ips, threat_level, registration`. | Authentication/access errors. |
| `GET /api/admin/sessions` | Admin | Returns `sessions, count`. Session entries contain session/socket/user identifiers, role, IP and activity timestamps. | Authentication/access errors. |
| `GET /api/admin/users` | Admin | Returns `users` with public account fields. | Authentication/access errors. |
| `GET /api/admin/pending-users` | Admin | Returns `pending_users, count`. | Authentication/access errors. |
| `POST /api/admin/approve-user/{user_id}` | Admin | Integer path ID, no body. Returns `message`. An already approved account adds `already_approved: true`. | 404 missing target, 422 invalid path ID. |
| `POST /api/admin/reject-user/{user_id}` | Admin | Integer path ID, no body. Deletes pending employee and returns `message`. | 404 missing target, 409 target ineligible, 422 invalid path ID. |
| `GET /api/admin/logs` | Admin | Optional `limit` (100), `offset` (0), `severity`, `event_type`. Returns `logs, count` for the page. | 422 invalid numeric parameter. |
| `GET /api/admin/logs/export` | Admin | Downloads CSV with log fields. Export protects spreadsheet-sensitive leading characters. | Authentication/access errors. |
| `GET /api/admin/blocked-ips` | Admin | Returns `blocked_ips` with address, reason, time, permanence, and ID. | Authentication/access errors. |
| `POST /api/admin/ban-ip` | Admin | `ip_address, reason?`. 201 with `message, ip`. | 409 duplicate ban, 422 invalid address. |
| `DELETE /api/admin/ban-ip/{ip_address}` | Admin | Address path value. Returns `message`. | 404 address absent from blocklist. |
| `POST /api/admin/kick/{socket_id}` | Admin | Socket path value, no body. Returns `message, socket_id`. | 404 missing or disconnected socket. |
| `POST /api/admin/suspend/{user_id}` | Admin | Integer path ID, no body. Sets block flag, kicks chat sessions, and returns `message`. | 400 self-suspension, 404 missing target, 409 already suspended, 422 invalid path ID. |
| `POST /api/admin/unsuspend/{user_id}` | Admin | Integer path ID, no body. Clears block flag and returns `message`. | 404 missing target, 409 account is not suspended, 422 invalid path ID. |
| `GET /api/health` | Public | Returns `status, service, version, online_users`. | Standard server errors. |

A `user` object contains `id, username, role, is_blocked, is_approved, status, created_at`. A log entry contains `id, timestamp, event_type, ip_address, username, severity, details`. The `registration` metrics object contains `total_accounts, total_limit, active_employees, pending_approvals, rejected_registrations, employee_slots_remaining, employee_limit, guest_limit`. FastAPI also serves `/api/docs`, `/api/redoc`, and `/openapi.json`. Static app paths are `/user/` and `/admin/`.

### WebSocket protocol

The two socket endpoints exchange JSON objects with a `type` field. The first frame is `AUTH` with `token`, sent within five seconds. Success emits `AUTH_SUCCESS` with the socket ID and, for chat, the account object. Failed handshakes emit `AUTH_FAIL` and close. Chat checks the blocklist and active account state. The admin feed requires an active administrator.

| Endpoint and direction | Frame | Key fields and effect |
| --- | --- | --- |
| `/ws/chat` client → server | `GET_USERS` | Requests the current list. |
| `/ws/chat` server → client | `USER_LIST` | `users` with online usernames, roles, and socket IDs. Also sent on presence changes. |
| `/ws/chat` client → server | `SHARE_KEY`, `GET_PUBLIC_KEY` | Share `to, public_key` or request `username`. The manager caches published keys on live connections. |
| `/ws/chat` server → client | `PUBLIC_KEY` | `from, public_key` for recipient-side key derivation. |
| `/ws/chat` both directions | `MESSAGE` | Client sends `to, payload, nonce, msg_id?`. Server forwards `from, payload, nonce, timestamp, msg_id, id` to the online recipient. |
| `/ws/chat` server → client | `MESSAGE_SENT` | Sender acknowledgment with `msg_id, id, to, status, timestamp`. |
| `/ws/chat` client → server | `RECEIPT` | `msg_id, to, status`, where status is `delivered` or `seen`. Checks message participants and suppresses duplicate receipt events. |
| `/ws/chat` server → client | `MESSAGE_STATUS` | Relays `msg_id, status, from, timestamp` back to the original sender. |
| `/ws/chat` both directions | `PING`, `PONG` | Application heartbeat. The server interval is 30 seconds and cleanup follows two missed responses. |
| `/ws/chat` server → client | `ERROR`, `KICKED` | `message` for invalid frames/failed actions, `reason` for administrative disconnect. |
| `/ws/admin` server → client | `SNAPSHOT`, `USER_JOINED`, `USER_LEFT` | Initial sessions, then presence updates as chat connections join and leave. |
| `/ws/admin` server → client | `SECURITY_EVENT`, `METRICS_UPDATE` | Persisted event objects and periodic security metrics. Registration counters are fetched via REST. |
| `/ws/admin` client/server | `PING`, `PONG` | Handles ping/pong. Management commands use admin REST routes. |

## 8. Algorithms and workflows

1. **Registration.** Update the checklist as the user types. On submission the UI checks the password and sends the request. The backend normalizes the username, checks the permanent IP ban and role, validates password composition and length, and hashes the password. SQLite `BEGIN IMMEDIATE` acquires the write transaction before counting, checking uniqueness, and inserting. The account and registration event are committed together for web registration.
2. **Approval or rejection.** The admin opens Pending Approvals and chooses an action. A conditional update approves a still-pending record, and a conditional delete rejects a still-pending employee. Each decision commits with its audit event. The dashboard refreshes the queue and metrics.
3. **Login and token issuance.** Check IP restrictions, look up the normalized username, verify the supplied password with bcrypt, and check block and approval flags. On success, reset applicable failure counters, sign a JWT, and record success. A protected request or socket validates the token and loads the user record.
4. **Key agreement and message delivery.** Each browser generates its key pair and publishes a public key through the socket. Each side derives the shared AES key from its own private key and the other side’s public key. The sender encrypts plaintext with AES-GCM and a new nonce. The relay screens the frame, checks the replay cache, finds the online recipient, records ciphertext, forwards it, and acknowledges receipt at the server. The recipient verifies and decrypts locally and sends delivery or read status.
5. **Security monitoring.** Failures, anomalies, and administrative actions produce audit events when handled by their respective code paths. The manager broadcasts telemetry and checks chat heartbeats periodically. A heartbeat timeout removes the connection from the live registry and deletes its database session row. The timeout path does not explicitly close the WebSocket transport. Administrative kicks explicitly close the targeted chat socket.

```text
Register → PENDING → Admin approves → ACTIVE → Login → JWT → Chat socket
               └──→ Admin rejects → Account row removed + audit event
ACTIVE → Admin suspends → SUSPENDED → Admin restores → ACTIVE

Browser A: plaintext → AES-GCM → ciphertext + nonce
                                     ↓
                             Relay + SQLite
                                     ↓
Browser B: plaintext ← AES-GCM tag verification and decryption
```

## 9. Testing and results

The targeted implementation verification ran against a disposable copy of the primary SQLite database. A Python ASGI harness exercised the application HTTP and WebSocket routes. Node.js ran the actual frontend policy function on the same inputs evaluated by Python. The table records observed results and identifies remaining gaps. The documentation task used source inspection and did not rerun the behavior suite.

| ID | Feature tested | Scenario | Expected result | Actual result | Status |
| --- | --- | --- | --- | --- | --- |
| T01 | Minimum length | Password shorter than eight characters | HTTP 422 | 422 with length guidance | PASS |
| T02 | Digit count | Password with one digit | HTTP 422 | 422 with digit guidance | PASS |
| T03 | Letter cases | Separate passwords missing uppercase and lowercase | Both rejected | Both returned 422 with the relevant rule | PASS |
| T04 | Special character | Space is the only non-alphanumeric character | HTTP 422 | 422 with special-character guidance | PASS |
| T05 | Valid password | Register with a policy-compliant password | 201 and pending account | 201 with `PENDING` | PASS |
| T06 | Validation parity | Evaluate valid, weak, Unicode, and byte-limit boundary inputs in both policies | Same decision | JavaScript and Python decisions agreed | PASS |
| T07 | Capacity | Two simultaneous requests at 49 employees, then registration at 60 total | Final employee slot awarded once and total cap enforced | One 201 and one 409 at the employee limit. Total-limit rejection at 60. | PASS |
| T08 | Guest registration | Public request with guest role | 403 | 403. Public admin request also returned 403. | PASS |
| T09 | Pending access | Valid pending credentials and pending-user token at protected interfaces | Deny login, REST, and WebSocket | 403 for login/REST and `AUTH_FAIL` on chat socket | PASS |
| T10 | Review and audit | Admin approves one request and rejects another | Correct transitions, events, and counters | Both actions succeeded, event records were present, counters matched expected deltas, and rejected login was denied | PASS |
| T11 | Approved login and password change | Log in, try weak/wrong-current password changes, then set a valid password | Active login, invalid changes refused, new password accepted | Approved login succeeded. Invalid changes were refused. Old password failed after the valid change. | PASS |
| T12 | Alice/Bob encrypted messaging | Open chat sockets for both existing account records, exchange P-256 keys, and relay ciphertext | Recipient decrypts message and DB stores ciphertext | Key exchange, message acknowledgment, decryption, and ciphertext persistence succeeded | PASS |
| T13 | Visual browser walkthrough | Inspect live checklist, notifications, and dashboard rendering interactively | UI renders and updates correctly | No interactive visual walkthrough in the recorded run | NOT TESTED |
| T14 | Existing account passwords | Sign in as Alice and Bob with their existing passwords | Both sign-ins succeed | Messaging harness used signed tokens for existing account records | NOT TESTED |

**Totals for this matrix** — 12 PASS, 0 FAIL, 2 NOT TESTED. Other implemented features, such as manual IP bans, CSV export, and heartbeat cleanup, are source-documented and have no result asserted in this matrix.

## 10. Complex Computing Problem analysis

The implementation has interacting requirements across cryptography, state management, asynchronous networking, database consistency, and security observability. A valid password alone cannot grant access because account approval and suspension are independent controls. The same account state must govern HTTP and WebSocket entry points. The relay must know message participants and track delivery while keeping message content encrypted.

| Challenge | Applied design and trade-off |
| --- | --- |
| Concurrent admission | SQLite’s immediate write transaction protects the count-and-insert invariant across connections. It is appropriate for modest load and can delay competing writers. |
| Account lifecycle and audit | Conditional mutations prevent a completed decision from being reapplied to the same pending row. Committing the audit entry with the decision links state changes and accountability. Deletion frees capacity while the event retains decision history. |
| Browser key coordination | ECDH enables both clients to derive a shared AES key without sending that key. Key distribution is simple for a local demo and places trust in the relay for peer-key identity. |
| Real-time state and recovery | WebSockets support presence, key exchange, delivery, and telemetry with low interaction overhead. In-memory registries simplify routing and make process restarts and horizontal scaling a design constraint. |
| Monitoring and enforcement | Sliding windows and count thresholds are explainable in a viva. They provide rule-based signals and lack the context of a distributed detection system. |
| Integration and compatibility | The browser and Python independently implement password rules, so parity testing matters. Reusing approval fields and the existing role avoids an account schema migration and preserves existing records. |

The professor’s template must supply official CCP assessment dimensions, required report headings, originality or contribution requirements, marking weights, and submission format. This repository supports the technical analysis and does not establish those institutional criteria.

## 11. Installation and demonstration

Use Windows, a recent Python release available on `PATH`, and a modern browser with Web Crypto support. The supplied environment used Python 3.14 for verification. The launcher creates `venv` and installs dependencies when the environment is missing. To install or refresh dependencies manually:

```powershell
python -m venv venv
.\venv\Scripts\python.exe -m pip install -r backend\requirements.txt
```

Start from the repository root. For a demonstration, use the isolated database:

```powershell
.\run_server.bat --setup-demo
.\run_server.bat --demo
```

Setup requests unique passwords through hidden prompts and preserves an existing demo database. A fresh demo seeds one active administrator and two pending employees. It backs up the primary database if present when creating the demo. Running `.\run_server.bat` with no options uses `data/secure_messaging.db`. Startup creates missing tables and loads permanent bans. Running the launcher uses port 8080 and binds to `0.0.0.0`. Use a local browser and stop the server with Ctrl+C when finished.

| Setting | Use |
| --- | --- |
| `MAX_TOTAL_ACCOUNTS`, `MAX_EMPLOYEE_ACCOUNTS` | Optional integer environment overrides. Defaults 60 and 50. Set them before startup. |
| `JWT_SECRET` | Optional signing secret supplied privately through the environment. When absent, the server generates a per-process secret and restart invalidates prior tokens. |
| Guest capacity | Fixed at zero in the current role model. |

Open the [admin dashboard](http://127.0.0.1:8080/admin/), [chat client](http://127.0.0.1:8080/user/), and [interactive API docs](http://127.0.0.1:8080/api/docs). Use only locally provisioned credentials. For a normal database that needs a new administrator, run `.\venv\Scripts\python.exe create_user.py <username> --admin` and respond to the hidden password prompt.

1. Open the user client, choose **Create a new account**, and type a demonstration password while watching the checklist. Submit a compliant password for a new employee.
2. Attempt to sign in while the request is pending. Sign in separately to the admin dashboard, open **Pending Approvals**, and approve the request. Reject a second disposable request and check that the historical rejection count rises and the slot is released.
3. Sign in as two approved employees in separate browser windows or profiles. Select the other contact, wait for key exchange, send a message, and observe its receipt state.
4. Open the administrator’s live sessions and security logs. Use the isolated demo for actions that modify accounts or disconnect users. See [DEMO_GUIDE.md](DEMO_GUIDE.md) for the rehearsal sequence.

## 12. Future improvements

- Configure HTTPS and secure WebSockets, restrict cross-origin access, and test deployment with an explicit transport trust model.
- Authenticate peer keys independently and consider a reviewed session-key rotation protocol.
- Add token revocation and define when established sockets must revalidate their authorization.
- Add persistent automated browser tests and targeted tests for manual bans, receipts, heartbeat recovery, and management operations.
- If scope expands, design authenticated offline delivery, history retention, and shared multi-process state with explicit privacy and consistency requirements.

## 13. References

- Python and runtime [Python asyncio](https://docs.python.org/3/library/asyncio.html), [Python venv](https://docs.python.org/3/library/venv.html), [Uvicorn documentation](https://www.uvicorn.org/).
- API and validation [FastAPI documentation](https://fastapi.tiangolo.com/), [Pydantic documentation](https://docs.pydantic.dev/), [WebSocket protocol RFC 6455](https://www.rfc-editor.org/rfc/rfc6455).
- Persistence [SQLAlchemy asyncio](https://docs.sqlalchemy.org/en/20/orm/extensions/asyncio.html), [aiosqlite](https://aiosqlite.omnilib.dev/), [SQLite transactions](https://www.sqlite.org/lang_transaction.html).
- Password hashing and tokens [pyca/bcrypt](https://github.com/pyca/bcrypt), [PyJWT documentation](https://pyjwt.readthedocs.io/), [JWT RFC 7519](https://www.rfc-editor.org/rfc/rfc7519).
- Browser cryptography and standards [W3C Web Cryptography API](https://www.w3.org/TR/WebCryptoAPI/), [SubtleCrypto deriveKey](https://developer.mozilla.org/en-US/docs/Web/API/SubtleCrypto/deriveKey), [NIST SP 800-56A Rev. 3 key establishment](https://csrc.nist.gov/pubs/sp/800/56/a/r3/final), [NIST SP 800-38D GCM](https://csrc.nist.gov/pubs/sp/800/38/d/final), [pyca authenticated encryption](https://cryptography.io/en/latest/hazmat/primitives/aead/).

The [CCP technical reference](CCP_TECHNICAL_REFERENCE.md) provides a report-oriented synthesis, source map, glossary, and viva questions.



## GitHub quick start

This source distribution includes the complete backend, browser interfaces, local provisioning tools, and dependency requirements. Runtime databases, local diagnostic scripts, the presentation, virtual environments, and generated artifacts are intentionally excluded. Missing database tables are created automatically; no existing account credentials are distributed.

### Install and run

Use Python 3.14 (the version recorded by this project) and a modern browser. Other Python versions have not been verified for this publication package. From the extracted project root:

```powershell
python -m venv venv
.\venv\Scripts\python.exe -m pip install -r backend\requirements.txt
.\venv\Scripts\python.exe create_user.py administrator --admin
.\venv\Scripts\python.exe -m uvicorn backend.main:app --host 127.0.0.1 --port 8080 --no-proxy-headers
```

Choose a unique password at the hidden provisioning prompt. Open `http://127.0.0.1:8080/admin/` for administration, `/user/` for chat, and `/api/docs` for API documentation. Register employees through the chat interface, approve them as administrator, and sign in from two browser profiles to exchange messages. Stop the server with Ctrl+C.

For macOS/Linux, use `python3 -m venv venv` and `venv/bin/python` in place of the Windows Python executable above. These commands are provided for portability and were not executed during publication preparation. The Windows launcher and isolated demo workflow remain available as described above.

### Environment configuration

[.env.example](.env.example) documents the optional environment variables. The application does **not** automatically load `.env` files. Set variables in the launching shell or through your process manager. For example, generate and use a private signing secret in the same PowerShell session before provisioning or starting the service:

```powershell
$env:JWT_SECRET = (& .\venv\Scripts\python.exe -c "import secrets; print(secrets.token_hex(32))")
$env:MAX_TOTAL_ACCOUNTS = "60"
$env:MAX_EMPLOYEE_ACCOUNTS = "50"
```

Keep the secret private and reuse it across restarts if token continuity is required. With no `JWT_SECRET`, the application generates a random process secret and existing tokens stop working after restart. `BAKARCIPHER_DEMO=1` selects a previously initialized demo database; leave it unset for normal operation. The batch launcher clears this variable unless invoked with `--demo`.

### Publication and security status

This is an educational local demonstration. Public source availability does not establish production security. The default batch launcher listens on all interfaces with development reload enabled; the quick-start command above binds to loopback. HTTPS/WSS deployment, restrictive CORS and WebSocket origin policy, independent peer-key verification, token revocation, socket authorization renewal, and multi-process coordination require further review. Account/session metadata and stored ciphertext remain sensitive and must not be committed. Google Fonts requests also contact an external service.

The publication review inspected source and archive contents; it did not rerun the historical behavior tests, perform a penetration test, or audit installed dependencies for vulnerabilities. Dependency constraints are not a reproducible lockfile. See [PUBLICATION_SECURITY_REPORT.md](PUBLICATION_SECURITY_REPORT.md) for findings and exclusions. Do not upload the original working folder wholesale; publish the verified archive contents. No license has been selected, so choose an appropriate license if you intend to grant reuse rights.

Developed by BakarCipher
