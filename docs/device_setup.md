# GPS Tracker & Android Build Setup Notes

> **Important:** Do NOT change any server IP, port, APN, or password on your GPS tracker until you confirm with the seller/manufacturer.

## 1. GPS Tracker Verification
We do **not** assume any tracker features or protocol details until they are tested on the real device in Traccar.
Before enabling hardware-dependent features:
1. Check which Traccar protocol port accepts packets from your GPS tracker.
2. Verify which fields Traccar actually decodes from real packets:
   - Latitude, longitude, speed, heading, fix time, valid GPS flag
   - Ignition (on/off), only if the tracker sends it
   - Power cut / tamper events, only if the tracker sends them
   - Harsh braking / sudden acceleration events, only if the tracker sends them
   - Remote relay command support, only if hardware and wiring support it
3. Until a field is confirmed from the real GPS tracker, the app displays **"Not available"**.

### Hardware Feature Policy
- **Engine cut-off:** Not promised until hardware, protocol, and bench-relay test are passed (Phase 5).
- **Tamper / power-cut alert:** Not promised until a real disconnect packet is seen.
- **Harsh braking / acceleration:** Not promised until real packet support is confirmed.
- **Fuel level % & fault codes (DTCs):** Typically require an external fuel sensor or OBD-II/CAN interface. Until connected, the app displays **"Not available"**.

---

## 2. Database Privacy Rule for Trusted Contacts
- Trusted contacts receive **only the alert message and the location snapshot inside that alert** (`alert.data.lat`, `alert.data.lon`, `alert.data.captured_at`).
- Row Level Security (RLS) **denies** trusted contacts any `SELECT` access on:
  - `vehicles`
  - `vehicle_live_state`
  - `location_history`
  - `trips`
  - `vehicle_capabilities`
  - `vehicle_documents`
  - `maintenance_reminders`
  - `engine_commands`
- Backend endpoints also verify `vehicle.owner_id == current_user.id` for every live tracking, trip history, settings, and control route.

---

## 3. Android Build Setup — JDK 17
`flutter doctor` reported an issue executing `C:\Program Files\Microsoft\jdk-25.0.4.7-hotspot\bin\java`.
This project's Gradle config already targets **Java 17** (`sourceCompatibility = JavaVersion.VERSION_17`, `jvmTarget = JVM_17`).
To build Android APKs on this PC:
1. Confirm **JDK 17** is installed (for example, Eclipse Temurin JDK 17 or Android Studio's bundled JDK 17).
2. Tell Flutter to use JDK 17:
   ```powershell
   flutter config --jdk-dir="C:\Path\To\jdk-17"
   ```
3. Verify:
   ```powershell
   flutter doctor -v
   ```
   Confirm the Android toolchain shows `[√]`.
