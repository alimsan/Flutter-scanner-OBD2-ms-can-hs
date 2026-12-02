# ForLims OBD-II

Generic OBD-II scanners only send Mode `03` to the powertrain broadcast address (`7DF`), which leaves them blind to chassis, steering, body modules, and internal module faults like `U3000`. **ForLims OBD-II** is a Flutter diagnostic client built around **ELM327 (HS-CAN / MS-CAN)** over Bluetooth Classic (SPP) that speaks both **SAE J1979 (OBD-II)** and **ISO 14229 (UDS)** directly to individual ECUs.

---

## Capabilities

- **Direct ECU Addressing & UDS DTC Reading**
  - Standard OBD-II (`03` Stored / `07` Pending) with automatic fallback from `7DF` broadcast to physical PCM `7E0`.
  - UDS Service `0x19` (`19 02 FF`) with automatic status-mask fallback (`19 02 8F`, `19 02 09`) on Negative Response Codes (`7F 19 xx`) or `NO DATA`.
  - Built-in CAN ID presets for **Ford / Mazda** (default), **Toyota / Lexus**, **Honda**, and **Mitsubishi**, plus editable TX/RX headers (`AT SH` / `AT CRA`) and custom modules.
- **ISO-TP Reassembly & 4-Byte UDS Decoding**
  - Reassembles Single Frames, raw ISO-TP multi-frame payloads (`10 XX` / `21`), and `AT CAF1` indexed lines (`0:` / `1:`), whether `AT S0` (compact hex) or `AT S1` (spaced hex) is active.
  - Decodes 2-byte DTCs (`P`, `C`, `B`, `U`), **Failure Type Byte (FTB)** (e.g., `C0031:07`, `U3000:49`), and ISO 14229 status flags (*Active*, *Confirmed*, *Pending*, *MIL*).
- **HS-CAN & MS-CAN Switch Workflow**
  - Switch between **HS-CAN** (`500 kbps`, `AT SP 6`) for Engine, TCM, ABS, and EPS, and **MS-CAN** (`125 kbps`, `AT SP B`) for BCM, IPC, and Audio with a physical-switch confirmation prompt.
- **Live Data Telemetry**
  - Polls **ECT** (`01 05` / `22 F4 05`), **OIT/EOT** (`01 5C` / `22 F4 5C` / `22 13 10`), **RPM** (`01 0C`), **VSS** (`01 0D`), and adapter battery voltage (`AT RV`).
  - Reads all **4 ABS Wheel Speed Sensors** (`FL`, `FR`, `RL`, `RR` via `22 2B 06`–`09` on `760`) in a 2x2 grid and flags wheel-speed drops/anomalies automatically.
  - Caches active TX/RX headers and resolved PIDs per session to keep polling latency low; every sensor PID/header is editable in-app.
- **Raw ELM327 Terminal & Field Logging**
  - Serialized command queue waiting strictly on the `>` prompt.
  - Manual AT/UDS console with quick-command chips, **Copy All Logs**, **Field Test Report** template generator, and `.txt` export via native share sheet.
- **Built-in ELM327 v1.5 Simulator**
  - Virtual adapter mode (`MockObdConnection`) simulating handshake, multi-frame ABS DTCs (`C0031`, `U3000:49`), MS-CAN BCM, and Live Data anomalies without plugging into a vehicle.

---

## Under the Hood

### Adapter Handshake
On connection, `Elm327Controller` runs the following sequence before selecting `AT SP 6` (HS-CAN) or `AT SP B` (MS-CAN):

```text
AT Z    -> Reset adapter & read firmware version (e.g. ELM327 v1.5)
AT E0   -> Echo off
AT L0   -> Linefeeds off
AT S0   -> Spaces off (toggleable to AT S1 for terminal readability)
AT H1   -> CAN headers on (required to identify responding ECU IDs)
AT CAF1 -> CAN auto formatting on
AT CFC1 -> CAN flow control on (required for multi-frame ISO-TP)
```

### Multi-Frame UDS Example
Querying the ABS module (`760` / `768`) with `19 02 FF`:

```text
> AT SH 760
> AT CRA 768
> 19 02 FF
< 768 10 0B 59 02 FF 40 31 00
< 768 21 09 F0 00 49 09
```

`DtcParser` strips the ISO-TP PCI bytes (`10 0B` total length `11`, followed by `21`), skips `59 02 FF`, and decodes each 4-byte record:
- `40 31 00 09` -> `C0031` (Left Front Wheel Speed Sensor, FTB `00`, Status `0x09`)
- `F0 00 49 09` -> `U3000:49` (Control Module — Internal Electronic Failure, Status `0x09`)

### Default CAN Addresses (Ford / Mazda)

| Module | Bus | Protocol | TX (`AT SH`) | RX (`AT CRA`) |
| :--- | :--- | :--- | :--- | :--- |
| Engine / PCM | HS-CAN | OBD-II / UDS | `7DF` / `7E0` | `7E8` |
| TCM (Transmission) | HS-CAN | UDS | `7E1` | `7E9` |
| ABS / DSC | HS-CAN | UDS | `760` | `768` |
| EPS / PSCM | HS-CAN | UDS | `730` | `738` |
| BCM (Body) | MS-CAN | UDS | `726` | `72E` |
| IPC (Cluster) | MS-CAN | UDS | `720` | `728` |
| ACM (Audio) | MS-CAN | UDS | `727` | `72F` |

---

## Hardware & Platform Support

- **Recommended Adapter:** **ELM327 v1.5 (PIC18F25K80 chip)** with a physical HS-CAN / MS-CAN toggle switch. Cheap `v2.1` clones frequently reject `AT SH`, `AT CFC1`, or multi-frame UDS queries.
- **Android:** Supported (`minSdk 24`, compiled against Android SDK 36). Tested up to **Android 16 (API 36)** using `BLUETOOTH_CONNECT` and `BLUETOOTH_SCAN` (`neverForLocation`) without forcing GPS/location on Android 12+.
- **iOS:** Standard Bluetooth Classic SPP is not supported by iOS without MFi certification. Transport is abstracted behind `ObdConnectionInterface`, allowing a BLE backend (e.g., `flutter_blue_plus` for vLinker FD BLE / OBDLink MX+) to be swapped in without touching the ELM327 or parser layers.

---

## Project Structure

```text
lib/
├── main.dart
├── state/
│   └── obd_app_controller.dart
├── core/
│   ├── bluetooth/
│   │   ├── obd_connection.dart
│   │   ├── bt_classic_service.dart
│   │   └── mock_obd_connection.dart
│   ├── models/
│   │   ├── dtc_result.dart
│   │   ├── ecu_module.dart
│   │   ├── live_sensor.dart
│   │   └── terminal_log_entry.dart
│   └── protocol/
│       ├── dtc_dictionary.dart
│       ├── dtc_parser.dart
│       ├── elm327_controller.dart
│       └── live_data_parser.dart
└── ui/
    ├── app_shell.dart
    ├── home_screen.dart
    ├── scanner_screen.dart
    ├── live_data_screen.dart
    └── raw_terminal_screen.dart
test/
├── dtc_parser_test.dart
├── elm327_controller_test.dart
├── live_data_parser_test.dart
└── widget_test.dart
```

---

## Getting Started

### Prerequisites
- Flutter SDK (`3.44+`) / Dart (`^3.12.2`)
- Android device with Bluetooth Classic (for live vehicle testing)

### Setup & Verification
```bash
flutter pub get
flutter analyze
flutter test
```

### Build & Run
```bash
# Run on connected Android device
flutter run

# Build debug APK
flutter build apk --debug
```

For real hardware testing:
1. Pair your ELM327 adapter in Android Bluetooth Settings first (PIN is usually `1234` or `0000`).
2. Grant the **Nearby Devices** permission when prompted.
3. Keep the physical adapter switch on **HS-CAN** initially before opening the app.

---

## Safety

- Perform DTC scans and **Clear DTC** operations only while parked with the parking brake engaged and ignition at **IG-ON**.
- Do not operate the screen or read live wheel-speed telemetry while driving; have a passenger monitor Live Data or test wheels safely on jack stands.
