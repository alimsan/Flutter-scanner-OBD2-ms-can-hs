# ForLims OBD-II

Mayoritas aplikasi scanner OBD-II generik hanya mengirim Mode `03` ke alamat broadcast powertrain (`7DF`). Hasilnya, alat hanya bisa membaca kode error mesin (`P-code`) dan buta terhadap modul **ABS**, **EPS**, **SRS Airbag**, **BCM**, serta error internal modul seperti **`U3000`**.

**ForLims OBD-II** adalah klien diagnostik berbasis Flutter untuk adapter **Bluetooth ELM327 (HS-CAN / MS-CAN)** yang berbicara langsung ke masing-masing ECU menggunakan **SAE J1979 (Standard OBD-II)**, **ISO 14229 (UDS)**, dan **KWP2000-over-CAN**.

---

## Kemampuan Utama

- **Direct ECU Addressing & Fallback Protokol Otomatis**
  - **Standard OBD-II (`03` Stored / `07` Pending):** otomatis fallback dari broadcast `7DF` ke alamat fisik PCM `7E0` jika ECU menolak broadcast.
  - **UDS Service `0x19`:** mengirim `19 02 FF` lalu fallback otomatis ke mask `19 02 8F` / `19 02 09` saat menerima Negative Response Code (`7F 19 xx`).
  - **KWP2000-over-CAN (Toyota / Daihatsu):** jika UDS `0x19` ditolak, otomatis mencoba `18 00 FF 00` (`58 ...`) lalu `13 80` (`53 ...`), termasuk fallback hapus DTC `14 FF FF FF` → `14 FF 00` → `14`.
- **Reassembly Frame ISO-TP & Decode FTB**
  - Merakit ulang *Single Frame*, raw *ISO-TP Multi-Frame* (`10 XX` / `21 ...`), serta format `AT CAF1` (`0:` / `1:`), baik mode hex rapat (`AT S0`) maupun berspasi (`AT S1`).
  - Mendekode 2 byte kode DTC (`P`, `C`, `B`, `U`), **Failure Type Byte (FTB)** (contoh: `C0031:07`, `U3000:49`), dan bit status ISO 14229 (*MIL*, *Aktif Saat Ini*, *Confirmed*, *Pending*, *Histori*).
- **Preset Kendaraan & Jalur Bus (HS-CAN, MS-CAN, KWP2000)**
  - **Ford / Mazda (Default):** HS-CAN (`AT SP 6`, 500 kbps) untuk Engine, TCM, ABS (`760`), EPS (`730`); MS-CAN (`AT SP B`, 125 kbps) untuk BCM (`726`), IPC (`720`), ACM (`727`) lengkap dengan konfirmasi saklar fisik.
  - **Toyota / Daihatsu 2015+ (Avanza, Calya, Sigra, Agya, Ayla, Xenia):** CAN 11-bit (`AT SP 6`) untuk Engine (`7E0`), A/T-CVT (`7E1`), ABS/VSC (`7B0`), EPS (`7A1`), SRS Airbag (`780`), Meter (`7C0`), plus jalur **KWP2000 K-Line (`AT SP 5`)** untuk unit transisi 2015–2016.
  - Preset tambahan **Honda** & **Mitsubishi**, serta editor TX/RX header (`AT SH` / `AT CRA`) dan modul custom.
- **Live Data Telemetry**
  - Polling realtime **ECT** (`01 05` / `22 F4 05`), **OIT/EOT** (`01 5C` / `22 F4 5C` / `21 82` / `22 13 10`), **TPS** (`01 11`), **RPM** (`01 0C`), **VSS** (`01 0D`), dan tegangan aki adapter (`AT RV`).
  - **Grid 4 Sensor Kecepatan Roda ABS (`FL`, `FR`, `RL`, `RR`):** membaca header `760` (`22 2B 06`–`09`) untuk Ford/Mazda atau blok `7B0` (`21 03` / `21 01` — 1x query per siklus untuk keempat roda) untuk Toyota/Daihatsu, lengkap dengan penanda otomatis **Anomali / Drop** jika salah satu roda tertinggal `>= 5 km/h`.
  - Caching TX/RX header aktif serta PID tiap sensor bisa diedit langsung dari UI.
- **Service Wizard: Guided Throttle Body & Idle Relearn (Ford / Mazda & Sejenisnya)**
  - Panduan langkah demi langkah ramah awam lengkap dengan opsi **Matik / Powershift** vs **Manual**, countdown timer otomatis per tahap, monitor live `TPS` / `ECT` / `RPM` / `Aki`, serta tombol **Reset PCM (`7E0`)** (`14 FF FF FF` / `04` → `10 03` → `11 01` / `11 03`).
- **Raw Terminal & Simulator Bawaan**
  - Antrean perintah serial yang menunggu prompt `>` secara ketat agar tabrakan frame tidak terjadi.
  - Konsol manual AT/UDS dengan *quick-command chips*, **Copy All Logs**, generator **Laporan Field Testing**, dan export `.txt`.
  - **Mode Simulasi ELM327 v1.5** bawaan untuk menguji alur scan multi-frame dan Live Data tanpa harus colok ke mobil.

---

## Di Balik Layar (Protokol & Payload)

### Urutan Handshake ELM327
Saat terhubung lewat soket SPP, `Elm327Controller` mengirim urutan inisialisasi berikut sebelum memilih protokol bus (`AT SP 6` / `AT SP B` / `AT SP 5`):

```text
AT Z    -> Reset adapter & baca versi firmware (misal ELM327 v1.5)
AT E0   -> Matikan echo perintah
AT L0   -> Matikan linefeed
AT S0   -> Spasi hex mati (bisa diubah ke AT S1 untuk bacaan manual di terminal)
AT H1   -> Tampilkan CAN header (wajib aktif untuk membedakan ID modul pembalas)
AT CAF1 -> Aktifkan CAN Auto Formatting
AT CFC1 -> Aktifkan CAN Flow Control (wajib untuk multi-frame ISO-TP)
```

### Contoh Decode Multi-Frame ABS (`760` → `768`)
Permintaan `19 02 FF` ke modul ABS menghasilkan dua frame ISO-TP:

```text
> AT SH 760
> AT CRA 768
> 19 02 FF
< 768 10 0B 59 02 FF 40 31 00
< 768 21 09 F0 00 49 09
```

`DtcParser` membuang PCI byte (`10 0B` panjang total 11 byte, dilanjutkan `21`), melewati header `59 02 FF`, lalu memecah rekaman 4-byte:
- `40 31 00 09` → **`C0031`** (*Left Front Wheel Speed Sensor*, FTB `00`, Status `0x09` Confirmed + TestFailed)
- `F0 00 49 09` → **`U3000:49`** (*Control Module — Internal Electronic Failure*, Status `0x09`)

### Peta Alamat CAN Default

**Ford / Mazda**

| Modul | Jalur | Protokol | TX (`AT SH`) | RX (`AT CRA`) |
| :--- | :--- | :--- | :--- | :--- |
| Engine / PCM | HS-CAN | OBD-II / UDS | `7DF` / `7E0` | `7E8` |
| TCM (Transmisi) | HS-CAN | UDS | `7E1` | `7E9` |
| ABS / DSC | HS-CAN | UDS | `760` | `768` |
| EPS / PSCM | HS-CAN | UDS | `730` | `738` |
| BCM (Bodi) | MS-CAN | UDS | `726` | `72E` |
| IPC (Speedometer) | MS-CAN | UDS | `720` | `728` |
| ACM (Audio) | MS-CAN | UDS | `727` | `72F` |

**Toyota / Daihatsu 2015+ (Avanza, Calya, Sigra, Agya, Ayla, Xenia)**

| Modul | Jalur | Protokol | TX (`AT SH`) | RX (`AT CRA`) |
| :--- | :--- | :--- | :--- | :--- |
| Engine / EFI | HS-CAN / KWP2000 | OBD-II / UDS / KWP | `7DF` / `7E0` | `7E8` |
| A/T / CVT | HS-CAN | UDS / KWP | `7E1` | `7E9` |
| ABS / VSC | HS-CAN | UDS / KWP (`18`/`13`, `21 03`) | `7B0` | `7B8` |
| EPS (Power Steering) | HS-CAN | UDS / KWP | `7A1` | `7A9` |
| SRS / Airbag | HS-CAN | UDS / KWP | `780` | `788` |
| Combination Meter | HS-CAN | UDS / KWP | `7C0` | `7C8` |

---

## Hardware & Kompatibilitas OS

- **Adapter yang Disarankan:** **ELM327 v1.5 (chip PIC18F25K80)** dengan saklar fisik HS-CAN / MS-CAN. Adapter kloning `v2.1` murah sering gagal menjalankan `AT SH`, `AT CFC1`, atau pembacaan UDS/KWP multi-frame.
- **Android:** Didukung penuh (`minSdk 24`, compile SDK 36). Teruji hingga **Android 16 (API 36)** memakai `BLUETOOTH_CONNECT` dan `BLUETOOTH_SCAN` dengan flag `neverForLocation`, sehingga tidak mewajibkan GPS aktif di Android 12+.
- **iOS:** iOS tidak membuka profil Bluetooth Classic SPP tanpa sertifikasi MFi Apple. Lapisan koneksi dipisahkan melalui `ObdConnectionInterface` agar transport BLE (`flutter_blue_plus` + *vLinker FD BLE* / *OBDLink MX+*) dapat dipasang di masa depan tanpa mengubah logika protokol ELM327 maupun parser.

---

## Struktur Proyek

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
    ├── service_screen.dart
    └── raw_terminal_screen.dart
test/
├── dtc_parser_test.dart
├── elm327_controller_test.dart
├── live_data_parser_test.dart
└── widget_test.dart
```

---

## Cara Menjalankan & Build

### Prasyarat
- Flutter SDK (`3.44+`) / Dart (`^3.12.2`)
- Perangkat Android dengan Bluetooth Classic untuk pengujian langsung di kendaraan

### Setup & Verifikasi
```bash
flutter pub get
flutter analyze
flutter test
```

### Build & Jalankan
```bash
# Jalankan langsung ke HP Android via USB/wireless debugging
flutter run

# Build APK debug siap pasang
flutter build apk --debug
```

**Checklist Koneksi di Mobil:**
1. Lakukan pairing ELM327 di **Pengaturan Bluetooth Android** terlebih dahulu (PIN standar `1234` atau `0000`).
2. Berikan izin **Perangkat di sekitar (Nearby Devices)** saat aplikasi meminta akses Bluetooth.
3. Pastikan posisi awal saklar fisik ELM327 di **HS-CAN** sebelum scan Engine atau ABS.

---

## Keselamatan

- Lakukan pembacaan dan **Clear DTC** hanya saat kendaraan berhenti total, rem parkir aktif, dan kunci kontak di posisi **IG-ON**.
- Jangan mengoperasikan aplikasi atau memantau Live Data kecepatan roda sambil menyetir; minta penumpang memantau layar atau lakukan uji putar roda di atas dongkrak dengan aman.
