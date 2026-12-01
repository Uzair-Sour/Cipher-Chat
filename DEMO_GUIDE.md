# BakarCipher demo guide

## Prepare and start

Use PowerShell from the project folder. Stop any old BakarCipher instance in its console with **Ctrl+C** so port 8080 is available.

```powershell
.\run_server.bat --setup-demo
.\run_server.bat --demo
```

Setup asks for three different passwords without echoing them. Choose at least 12 characters per password, within the 72-byte bcrypt limit. The original database is backed up under `data/backups/`. Demo data lives in `data/demo.db`. Setup preserves an existing demo database, including approval decisions from earlier runs.

| Account | Initial access |
| --- | --- |
| `admin` | Active administrator |
| `alice` | Pending user |
| `bob` | Pending user |

Use the [admin console](http://127.0.0.1:8080/admin/), [messaging client](http://127.0.0.1:8080/user/), and [API health check](http://127.0.0.1:8080/api/health). Running `.\run_server.bat` with no flags opens the original project database.

## Walkthrough

1. Sign in as the administrator. Refresh the console and show Alice and Bob under **Pending Approvals**.
2. Try signing in as Alice before approval and show the pending-account message. Approve Alice and Bob from the console.
3. Open the messaging client in two browser windows or profiles. Sign in as Alice in one and Bob in the other.
4. Show the mutual online indicators. Select the other user in each chat and wait for **AES-256-GCM encrypted**.
5. Send a message from Alice to Bob and reply from Bob. Show both live sessions and the routed-message counter.
6. Attempt one sign-in with a wrong password. Show the failed-login event in the live feed or the Security Logs tab.
7. Export security logs. Use **Kick** on a demo session and show that the affected chat leaves its authenticated screen.
8. Sign out from the remaining chat and the administrator console.

Run the walkthrough against the isolated demo database. If you want Alice and Bob pending on presentation day, use a separate rehearsal copy of the project and its demo database.

## How it works

FastAPI serves both browser clients and the API on the same origin. SQLite stores account approval and suspension state, bcrypt password hashes, session metadata, security events, and encrypted message records. Login issues a signed JWT. Admin routes recheck the account’s role and status, and WebSocket handshakes authenticate before joining chat or the admin feed.

Each chat client generates an ephemeral ECDH P-256 key pair through Web Crypto. The server relays the public keys. Each browser uses its private key and its peer’s public key to derive the same AES-256-GCM key. A fresh 12-byte nonce accompanies each ciphertext. The relay receives ciphertext, nonce, sender and recipient metadata. The recipient decrypts the message in the browser.

## Likely questions

| Question | Short answer |
| --- | --- |
| Can the relay read the messages? | It receives ciphertext in the demonstrated flow. Peer public keys pass through the server without an independent identity check, so this demo does not protect against a relay that substitutes keys. |
| What prevents a pending user from chatting? | Login rejects pending users, and chat authentication checks account status before registering a connection. |
| What does sign-out do? | It records the event, clears the client’s token, and closes its socket. A copied JWT remains usable until it expires unless the account is disabled. |
| Is this ready for internet deployment? | The demo targets local HTTP and Web Crypto on loopback. A deployment would require HTTPS/WSS, a production origin policy, and independent peer identity verification. |
| Why separate the databases? | Demo approvals, messages, and audit activity stay in the demo file. The original database and its backup remain available. |
