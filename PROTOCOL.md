# Movex Local Protocol v1 (`movex/1`)

Movex uses an open, stateless-friendly local network protocol combining UDP broadcast discovery with an embedded HTTP/WebSocket server (`MovexLocalServer`).

## 1. Device Discovery (UDP)

- **Port:** `45845` (`IPv4`, `255.255.255.255` and subnet broadcast addresses)
- **Interval:** Every `3s`
- **Peer Expiry:** `12s` without a beacon (manual peers do not auto-expire)

### Beacon Payload (JSON)
```json
{
  "protocol": "movex/1",
  "deviceId": "550e8400-e29b-41d4-a716-446655440000",
  "alias": "Pixel-8-Pro",
  "platform": "android",
  "httpPort": 45846,
  "fingerprint": "A7F2-91C4",
  "portalEnabled": true
}
```

## 2. Embedded HTTP & WebSocket Server

- **Default Port:** `45846` (falls back to OS-assigned ephemeral port if occupied)

### Device & Auth Endpoints

| Method | Path | Description |
| :--- | :--- | :--- |
| `GET` | `/` | Serves the Zero-Install Web Portal (`assets/web_portal/index.html`) |
| `GET` | `/api/v1/info` | Returns `{ protocol, deviceId, alias, platform, fingerprint, httpPort, pinRequired, apkSupported }` |
| `POST` | `/api/v1/auth/verify` | Verifies `{ "pin": "1234" }` and returns `{ "token": "..." }` (passed in `X-Movex-Token`) |
| `GET` | `/ws` | WebSocket stream pushing live transfer progress and portal events |

### Resumable Chunked Transfer Endpoints

- **Chunk Size:** `1048576` bytes (1 MB)
- **Deterministic Transfer ID:** Derived by sender from `senderDeviceId + filePath + fileSize + lastModifiedMs` so paused or interrupted transfers resume seamlessly.

| Method | Path | Description |
| :--- | :--- | :--- |
| `POST` | `/api/v1/transfers/init` | Initializes or resumes a transfer. Body: `{ transferId, senderDeviceId, senderAlias, senderPlatform, senderFingerprint, fileName, fileSize, chunkSize, totalChunks, sha256 }`. Returns `{ transferId, status, chunkSize, receivedChunks }`. |
| `PUT` | `/api/v1/transfers/<id>/chunks/<index>` | Uploads raw bytes for chunk `<index>`. Optional `X-Chunk-Sha256` header verifies chunk integrity. Writes to `.movex_staging/<id>.part` and persists checkpoint in `<id>.meta.json`. |
| `POST` | `/api/v1/transfers/<id>/complete` | Verifies full-file SHA-256 (if provided), routes the completed file via Smart Inbox, cleans up staging files, and returns `{ status: "completed", savedPath, fileName }`. |

### Web Portal Shared Files

| Method | Path | Description |
| :--- | :--- | :--- |
| `GET` | `/api/v1/portal/shared` | Lists files explicitly shared on the Web Portal |
| `GET` | `/api/v1/portal/download/<id>` | Downloads a shared file (supports HTTP `Range` requests) |

### Gallery Pull + Smart Compress

| Method | Path | Description |
| :--- | :--- | :--- |
| `GET` | `/api/v1/gallery` | Lists device media items (`id`, `name`, `sizeBytes`, `modifiedAt`, `mimeType`, `isVideo`) |
| `GET` | `/api/v1/gallery/thumb/<id>` | Returns a cached 320px JPEG thumbnail |
| `GET` | `/api/v1/gallery/download/<id>?mode=original\|balanced\|compact` | Downloads original or isolate-compressed image (`balanced`: max 1920px Q82, `compact`: max 1280px Q68) |

### Smart App & Split-APK Manager (Android Host)

| Method | Path | Description |
| :--- | :--- | :--- |
| `GET` | `/api/v1/apps` | Lists installed applications (`packageName`, `appName`, `versionName`, `versionCode`, `isSystemApp`, `isSplitApk`, `totalSizeBytes`) |
| `GET` | `/api/v1/apps/icon/<packageName>` | Returns PNG app icon |
| `GET` | `/api/v1/apps/download/<packageName>` | Streams `.apk` (single) or bundled `.apks` ZIP archive (split APKs + `movex_manifest.json`) |
