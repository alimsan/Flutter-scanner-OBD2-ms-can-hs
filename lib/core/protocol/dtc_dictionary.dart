/// Kamus lokal kode DTC (OBD-II & UDS) serta Failure Type Byte (ISO 14229-1).
class DtcDictionary {
  DtcDictionary._();

  static const Map<String, String> _codes = {
    // Chassis / ABS (Prioritas Blueprint)
    'C0020': 'ABS Pump Motor Control — Gangguan Motor Pompa ABS',
    'C0031': 'Left Front Wheel Speed Sensor — Sensor Kecepatan Roda Depan Kiri',
    'C0032': 'Left Front Wheel Speed Sensor Supply — Suplai Sensor Roda Depan Kiri',
    'C0034': 'Right Front Wheel Speed Sensor — Sensor Kecepatan Roda Depan Kanan',
    'C0035': 'Right Front Wheel Speed Sensor Supply — Suplai Sensor Roda Depan Kanan',
    'C0037': 'Left Rear Wheel Speed Sensor — Sensor Kecepatan Roda Belakang Kiri',
    'C003A': 'Right Rear Wheel Speed Sensor — Sensor Kecepatan Roda Belakang Kanan',
    'C0040': 'Brake Pedal Switch "A" — Saklar Pedal Rem',
    'C0051': 'Steering Wheel Position Sensor — Sensor Posisi Sudut Setir',
    'C0061': 'Lateral Acceleration Sensor — Sensor Akselerasi Lateral',
    'C0062': 'Longitudinal Acceleration Sensor — Sensor Akselerasi Longitudinal',
    'C0077': 'Low Tire Pressure — Tekanan Ban Rendah',
    'C1095': 'ABS Hydraulic Pump Motor Circuit Failure — Sirkuit Motor Pompa ABS',
    'C1145': 'Wheel Speed RF Input Circuit Failure — Sirkuit Sensor Roda Depan Kanan',
    'C1155': 'Wheel Speed LF Input Circuit Failure — Sirkuit Sensor Roda Depan Kiri',
    'C1165': 'Wheel Speed RR Input Circuit Failure — Sirkuit Sensor Roda Belakang Kanan',
    'C1175': 'Wheel Speed LR Input Circuit Failure — Sirkuit Sensor Roda Belakang Kiri',
    'C1233': 'Left Front Wheel Speed Signal Missing — Sinyal Roda Depan Kiri Hilang',
    'C1234': 'Right Front Wheel Speed Signal Missing — Sinyal Roda Depan Kanan Hilang',
    'C200B': 'Steering Shaft Torque Sensor #1 — Sensor Torsi Batang Kemudi #1',
    'C200C': 'Steering Shaft Torque Sensor #2 — Sensor Torsi Batang Kemudi #2',

    // Toyota / Daihatsu (Avanza, Calya, Sigra, Agya, Ayla, Xenia)
    'C0200': 'Right Front Wheel Speed Sensor — Sensor Kecepatan Roda Depan Kanan (Toyota/Daihatsu)',
    'C0205': 'Left Front Wheel Speed Sensor — Sensor Kecepatan Roda Depan Kiri (Toyota/Daihatsu)',
    'C0210': 'Right Rear Wheel Speed Sensor — Sensor Kecepatan Roda Belakang Kanan (Toyota/Daihatsu)',
    'C0215': 'Left Rear Wheel Speed Sensor — Sensor Kecepatan Roda Belakang Kiri (Toyota/Daihatsu)',
    'C1201': 'Engine Control System Malfunction — Lampu ABS/VSC Nyala Karena Ada Error Mesin',
    'C1241': 'Low Battery Positive Voltage — Tegangan Aki Masuk ke ABS Terlalu Rendah',
    'C1405': 'FR Speed Sensor Circuit Open/Short — Sirkuit Sensor Roda Depan Kanan Putus/Short',
    'C1406': 'FL Speed Sensor Circuit Open/Short — Sirkuit Sensor Roda Depan Kiri Putus/Short',
    'C1407': 'RR Speed Sensor Circuit Open/Short — Sirkuit Sensor Roda Belakang Kanan Putus/Short',
    'C1408': 'RL Speed Sensor Circuit Open/Short — Sirkuit Sensor Roda Belakang Kiri Putus/Short',
    'C1515': 'Torque Sensor Zero Point Calibration Undone — Kalibrasi Titik Nol EPS Belum Selesai',
    'C1554': 'Power Supply Relay Failure — Gangguan Relay Catu Daya EPS',
    'C1555': 'Motor Relay Welding Failure — Gangguan Relay Motor EPS',

    // Network / Module (Prioritas Blueprint)
    'U3000': 'Control Module — Kegagalan Internal Modul Kontrol (ECU/ABS/BCM/EPS)',
    'U3001': 'Control Module Improper Shutdown — Modul Mati Tidak Normal',
    'U3003': 'Battery Voltage — Tegangan Aki di Luar Batas Normal',
    'U3006': 'Control Module Input Power "A" — Gangguan Daya Input Modul',
    'U0001': 'High Speed CAN Communication Bus — Gangguan Jalur HS-CAN',
    'U0010': 'Medium Speed CAN Communication Bus — Gangguan Jalur MS-CAN',
    'U0100': 'Lost Communication With ECM/PCM "A" — Hilang Komunikasi ke Mesin',
    'U0101': 'Lost Communication With TCM — Hilang Komunikasi ke Transmisi',
    'U0121': 'Lost Communication With ABS Control Module — Hilang Komunikasi ke ABS',
    'U0131': 'Lost Communication With Power Steering (EPS/PSCM) — Hilang Komunikasi ke EPS',
    'U0140': 'Lost Communication With Body Control Module (BCM) — Hilang Komunikasi ke BCM',
    'U0155': 'Lost Communication With Instrument Cluster (IPC) — Hilang Komunikasi ke Speedometer',
    'U0401': 'Invalid Data Received From ECM/PCM — Data Tidak Valid dari Mesin',
    'U0415': 'Invalid Data Received From ABS — Data Tidak Valid dari Modul ABS',
    'U0420': 'Invalid Data Received From EPS — Data Tidak Valid dari Modul EPS',

    // Engine Dual VVT-i / Toyota & Daihatsu
    'P0011': 'Camshaft Position "A" Timing Over-Advanced — OCV / VVT-i Macet Maju',
    'P0012': 'Camshaft Position "A" Timing Over-Retarded — OCV / VVT-i Macet Mundur',
    'P0016': 'Crankshaft-Camshaft Position Correlation — Sinkronisasi Timing CKP & CMP',
    'P0100': 'Mass or Volume Air Flow (MAF) Circuit — Gangguan Sensor MAF',
    'P0101': 'Mass or Volume Air Flow Range/Performance — Kinerja Sensor MAF',
    'P0102': 'Mass or Volume Air Flow Circuit Low — Tegangan Sensor MAF Rendah',
    'P0103': 'Mass or Volume Air Flow Circuit High — Tegangan Sensor MAF Tinggi',
    'P0105': 'Manifold Absolute Pressure (MAP) Circuit — Gangguan Sensor MAP',
    'P0110': 'Intake Air Temperature (IAT) Circuit — Gangguan Sensor Suhu Udara Masuk',
    'P0115': 'Engine Coolant Temperature (ECT) Circuit — Gangguan Sensor Suhu Mesin',
    'P0117': 'Engine Coolant Temperature Circuit Low — Suhu Coolant Terbaca Terlalu Tinggi/Short',
    'P0118': 'Engine Coolant Temperature Circuit High — Sirkuit Sensor Suhu Coolant Terputus',
    'P0120': 'Throttle Position Sensor (TPS) "A" Circuit — Gangguan Sensor TPS',
    'P0130': 'O2 Sensor Circuit (Bank 1 Sensor 1) — Gangguan Sensor Oksigen',
    'P0135': 'O2 Sensor Heater Circuit (Bank 1 Sensor 1) — Pemanas Sensor O2',
    'P0171': 'System Too Lean (Bank 1) — Campuran Bahan Bakar Terlalu Kurus',
    'P0172': 'System Too Rich (Bank 1) — Campuran Bahan Bakar Terlalu Kaya',
    'P0190': 'Fuel Rail Pressure Sensor Circuit — Gangguan Sensor Tekanan Rel BBM',
    'P0201': 'Injector Circuit Open (Cylinder 1) — Sirkuit Injektor Silinder 1',
    'P0300': 'Random/Multiple Cylinder Misfire Detected — Pengapian Acak Bermasalah',
    'P0301': 'Cylinder 1 Misfire Detected — Misfire Silinder 1',
    'P0302': 'Cylinder 2 Misfire Detected — Misfire Silinder 2',
    'P0303': 'Cylinder 3 Misfire Detected — Misfire Silinder 3',
    'P0304': 'Cylinder 4 Misfire Detected — Misfire Silinder 4',
    'P0325': 'Knock Sensor 1 Circuit — Gangguan Knock Sensor',
    'P0335': 'Crankshaft Position Sensor (CKP) "A" Circuit — Gangguan Sensor CKP',
    'P0340': 'Camshaft Position Sensor (CMP) "A" Circuit — Gangguan Sensor CMP',
    'P0401': 'EGR Flow Insufficient — Aliran EGR Kurang',
    'P0420': 'Catalyst System Efficiency Below Threshold (Bank 1) — Efisiensi Katalis Rendah',
    'P0443': 'EVAP Purge Control Valve Circuit — Gangguan Katup Purge EVAP',
    'P0456': 'EVAP System Small Leak Detected — Kebocoran Kecil Sistem EVAP',
    'P0500': 'Vehicle Speed Sensor (VSS) "A" — Gangguan Sensor Kecepatan Kendaraan',
    'P0505': 'Idle Air Control System — Gangguan Sistem Idle Air',
    'P0562': 'System Voltage Low — Tegangan Sistem / Aki Rendah',
    'P0563': 'System Voltage High — Tegangan Sistem / Pengisian Terlalu Tinggi',
    'P0606': 'ECM/PCM Processor — Gangguan Prosesor Internal ECU Mesin',
    'P0700': 'Transmission Control System (MIL Request) — Gangguan Sistem Transmisi',
    'P0715': 'Input/Turbine Speed Sensor "A" Circuit — Sensor Putaran Input Transmisi',
    'P0720': 'Output Speed Sensor Circuit — Sensor Putaran Output Transmisi',
    'P1604': 'Startability Malfunction — Mesin Sulit Distarter (Toyota/Daihatsu)',
    'P1605': 'Rough Idling — Putaran Langsam Tidak Stabil (Toyota/Daihatsu)',

    // Body / BCM / SRS Umum
    'B1000': 'ECU Malfunction — Kegagalan Modul Bodi (BCM)',
    'B10A2': 'Crash Input Signal — Sinyal Benturan / Airbag',
    'B1318': 'Battery Voltage Low — Tegangan Baterai Rendah pada Modul Bodi',
    'B1342': 'ECU Is Faulted — Kerusakan Internal Modul Kontrol',
    'B1801': 'Driving Side Squib Circuit Open — Kabel Spiral / Airbag Pengemudi Putus',
    'B1806': 'Passenger Squib Circuit Open — Sirkuit Airbag Penumpang Putus',
  };

  static const Map<String, String> _ftbDescriptions = {
    '00': 'Tidak ada sub-tipe tambahan (No Subtype Information)',
    '01': 'Kegagalan Kelistrikan Umum (General Electrical Failure)',
    '02': 'Kegagalan Sinyal Umum (General Signal Failure)',
    '04': 'Kegagalan Internal Sistem (System Internal Failure)',
    '07': 'Kegagalan Mekanis (Mechanical Failure)',
    '08': 'Kegagalan Sinyal Bus / Pesan (Bus Signal / Message Failure)',
    '09': 'Kegagalan Komponen (Component Failure)',
    '11': 'Sirkuit Hubung Singkat ke Massa/Ground (Short to Ground)',
    '12': 'Sirkuit Hubung Singkat ke Positif Aki (Short to Battery)',
    '13': 'Sirkuit Terputus (Circuit Open)',
    '14': 'Sirkuit Short ke Ground atau Open',
    '15': 'Sirkuit Short ke Battery atau Open',
    '16': 'Tegangan Sirkuit di Bawah Ambang (Voltage Below Threshold)',
    '17': 'Tegangan Sirkuit di Atas Ambang (Voltage Above Threshold)',
    '1C': 'Tegangan Sirkuit di Luar Rentang (Voltage Out of Range)',
    '21': 'Amplitudo Sinyal < Minimum',
    '22': 'Amplitudo Sinyal > Maksimum',
    '29': 'Sinyal Tidak Valid (Signal Invalid)',
    '2F': 'Sinyal Tidak Stabil / Erratic (Signal Erratic)',
    '41': 'Checksum Memory Error',
    '42': 'General Memory Failure',
    '44': 'Data Memory Failure',
    '45': 'Program Memory Failure',
    '49': 'Internal Electronic Failure — Kerusakan Elektronik Internal Modul',
    '4B': 'Over Temperature — Suhu Modul Berlebih',
    '54': 'Missing Calibration — Kalibrasi Hilang / Belum Dikalibrasi',
    '55': 'Not Configured — Modul Belum Dikonfigurasi',
    '62': 'Signal Compare Failure — Ketidakcocokan Perbandingan Sinyal',
    '64': 'Signal Plausibility Failure — Sinyal Tidak Masuk Akal',
    '68': 'Event Information — Informasi Kejadian',
    '87': 'Missing Message — Pesan CAN Tidak Diterima',
  };

  static String describeCode(String code) {
    final normalized = code.trim().toUpperCase();
    final exact = _codes[normalized];
    if (exact != null) return exact;

    if (normalized.isEmpty) return 'Kode DTC tidak dikenal';
    switch (normalized[0]) {
      case 'P':
        return 'Powertrain DTC ($normalized) — Periksa sistem mesin atau transmisi';
      case 'C':
        return 'Chassis DTC ($normalized) — Periksa ABS, sensor roda, rem, atau kemudi';
      case 'B':
        return 'Body DTC ($normalized) — Periksa modul bodi (BCM), airbag, atau kelistrikan kabin';
      case 'U':
        return 'Network / Module DTC ($normalized) — Gangguan komunikasi CAN atau internal modul';
      default:
        return 'DTC $normalized';
    }
  }

  static String? describeFtb(String? ftb) {
    if (ftb == null || ftb.isEmpty) return null;
    final normalized = ftb.trim().toUpperCase().padLeft(2, '0');
    return _ftbDescriptions[normalized] ?? 'Failure Type Byte 0x$normalized';
  }
}
