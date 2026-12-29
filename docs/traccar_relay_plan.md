# Safe Traccar Dual-Forward Relay Plan (DO NOT APPLY YET)

> **Status:** Planning document only. We have **not** touched Traccar, `traccar.xml`, or the Azure VM.

## Goal
Send GPS positions from your existing Traccar server to **both**:
1. **Find My Bus backend** (must keep working with zero interruption).
2. **Find My Vehicle backend** (new car tracking app).

## Why Not Overwrite `forward.url`?
Traccar's `forward.url` accepts only **one** URL. Replacing it with the new backend would stop Find My Bus immediately.

## Safety Requirements (Before Switching)
1. **Full backup first**
   ```bash
   sudo cp /opt/traccar/conf/traccar.xml /opt/traccar/conf/traccar.xml.backup.$(date +%Y%m%d_%H%M%S)
   ```
2. **Relay runs on localhost only (`127.0.0.1:8090`)**
   - Receives the GET forward from Traccar and returns `200 OK` immediately after queueing/forwarding asynchronously so Traccar never stalls.
   - Forwards independently to:
     - Bus backend (exact same query string; ignores unknown car IMEIs and extra params).
     - Vehicle backend (adds a secret header `X-Traccar-Secret`; ignores unknown bus IMEIs).
   - Short per-target timeout (e.g. 5s) + small in-memory retry queue so a slow Vehicle backend **never** delays or blocks Bus updates.
   - Exposes `/health` for monitoring and logs forward failures (never logs secrets).
3. **Auto-restart on crash**
   - Run as a `systemd` service with:
     ```ini
     Restart=always
     RestartSec=2
     ```
   - Also enable at boot (`sudo systemctl enable traccar-relay`).
   - Add a **direct fallback health check** note so you get alerted if the relay ever stops.
4. **Test BEFORE switching `traccar.xml`**
   - Send test HTTP requests (1 real bus IMEI + 1 test car IMEI) directly to `http://127.0.0.1:8090/forward?...`.
   - Confirm:
     - Bus backend receives the bus position normally.
     - Vehicle backend receives the car position normally.
     - Simulated crash (`kill -9`) restarts the relay within ~2 seconds.
     - Simulated Vehicle backend down does **not** affect Bus forwarding.
5. **Switch `traccar.xml` (only after your OK & test passes)**
   - Point `forward.url` to `http://127.0.0.1:8090/forward?uniqueId={uniqueId}&latitude={latitude}&longitude={longitude}&speed={speed}&fixTime={fixTime}&course={course}&ignition={ignition}&alarm={alarm}&valid={valid}`
   - Restart Traccar and immediately confirm live bus GPS updates arrive in Find My Bus.

## Instant Undo / Rollback Steps (If Anything Goes Wrong)
1. Restore the backup:
   ```bash
   sudo cp /opt/traccar/conf/traccar.xml.backup.<TIMESTAMP> /opt/traccar/conf/traccar.xml
   ```
2. Restart Traccar:
   ```bash
   sudo systemctl restart traccar
   ```
3. Verify Find My Bus receives live GPS updates again.
4. Optionally stop the relay:
   ```bash
   sudo systemctl stop traccar-relay
   ```
