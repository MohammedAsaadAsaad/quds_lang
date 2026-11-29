/// Optional decoupled clinical repository plugin (`use host:store as store`)
/// backing Quds Med Portal: patients, vitals updates, clinical notes, discharge
/// status, ward capacity, and digitally signed prescriptions.
library;

import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';

final List<Map<String, Object?>> _patients = [
  {
    'id': 101,
    'name': 'خالد منصور',
    'age': 58,
    'department': 'العناية القلبية CCU',
    'bed': 'CCU-01',
    'hr': 124,
    'spo2': 90,
    'bp': 92,
    'dia': 58,
    'weight': 82.0,
    'height': 174.0,
    'gfr': 54,
    'status': 'active',
    'complaint': 'ألم صدري ضاغط وتسارع نبض مع تعرّق',
    'notes': [
      'تخطيط ECG فوري: ارتفاع ST خفيف',
      'بدء الأكسجين 4L/min ومتابعة مستمرة'
    ],
  },
  {
    'id': 102,
    'name': 'سارة العلي',
    'age': 34,
    'department': 'الطوارئ التنفسية',
    'bed': 'ER-04',
    'hr': 112,
    'spo2': 91,
    'bp': 114,
    'dia': 72,
    'weight': 64.0,
    'height': 163.0,
    'gfr': 92,
    'status': 'active',
    'complaint': 'ضيق تنفس حاد وصفير صدري',
    'notes': ['جلسة تبخير سالبوتامول أولى + قياس غازات الدم'],
  },
  {
    'id': 103,
    'name': 'عمر الحسن',
    'age': 27,
    'department': 'العيادة الباطنية',
    'bed': 'WARD-12',
    'hr': 76,
    'spo2': 99,
    'bp': 120,
    'dia': 78,
    'weight': 74.0,
    'height': 178.0,
    'gfr': 105,
    'status': 'active',
    'complaint': 'مراجعة روتينية بعد التعافي',
    'notes': ['المؤشرات الحيوية مستقرة وجاهز لتقييم الخروج'],
  },
  {
    'id': 104,
    'name': 'فاطمة الزهراء',
    'age': 66,
    'department': 'العناية المركزة ICU',
    'bed': 'ICU-02',
    'hr': 118,
    'spo2': 93,
    'bp': 96,
    'dia': 60,
    'weight': 71.0,
    'height': 160.0,
    'gfr': 36,
    'status': 'active',
    'complaint': 'اشتباه إنتان بولي مع هبوط ضغط وقصور كلوي متوسط',
    'notes': ['تفعيل حزمة Sepsis-6 + تعديل جرعة المضاد الحيوي وفق eGFR=36'],
  },
  {
    'id': 105,
    'name': 'يوسف الخالدي',
    'age': 45,
    'department': 'الجراحة العامة',
    'bed': 'SURG-07',
    'hr': 88,
    'spo2': 97,
    'bp': 126,
    'dia': 80,
    'weight': 86.0,
    'height': 176.0,
    'gfr': 78,
    'status': 'discharged',
    'complaint': 'متابعة ما بعد استئصال المرارة بالمنظار',
    'notes': ['تعافٍ ممتاز وتم التخريج مع وصفة مسكنات'],
  },
];

final List<Map<String, Object?>> _prescriptions = [
  {
    'rxId': 'RX-9001',
    'patientId': 104,
    'patientName': 'فاطمة الزهراء',
    'drug': 'Vancomycin IV',
    'baseDoseMg': 1000,
    'gfr': 36,
    'adjustedDoseMg': 500,
    'frequency': 'كل 12 ساعة',
    'doctor': 'د. أحمد الشامي',
    'signature': 'preset-signed-rx-9001',
  },
  {
    'rxId': 'RX-9002',
    'patientId': 101,
    'patientName': 'خالد منصور',
    'drug': 'Aspirin Loading + Heparin',
    'baseDoseMg': 300,
    'gfr': 54,
    'adjustedDoseMg': 225,
    'frequency': 'جرعة تحميل فورية',
    'doctor': 'د. أحمد الشامي',
    'signature': 'preset-signed-rx-9002',
  },
];

int _nextPatientId = 106;
int _nextRxNum = 9003;

Map<String, Object?> _clonePatient(Map<String, Object?> p) => {
      ...p,
      'notes':
          List<String>.from((p['notes'] as List? ?? const []).map((e) => '$e')),
    };

QudsWebPlugin createPlugin() => QudsWebPlugin(
      name: 'store',
      modules: [
        QudsHostModule.builder(
          'host:store',
          description: 'Optional opt-in clinical hospital repository plugin.',
        ).function('allPatients', (pos, named, ctx) {
          return [for (final p in _patients) _clonePatient(p)];
        }).function('searchPatients', (pos, named, ctx) {
          final q = (pos.isNotEmpty ? '${pos[0]}' : '').trim().toLowerCase();
          final statusFilter =
              (pos.length > 1 ? '${pos[1]}' : 'all').trim().toLowerCase();
          return [
            for (final p in _patients)
              if ((statusFilter == 'all' ||
                      statusFilter.isEmpty ||
                      '${p['status']}'.toLowerCase() == statusFilter) &&
                  (q.isEmpty ||
                      '${p['name']}'.toLowerCase().contains(q) ||
                      '${p['department']}'.toLowerCase().contains(q) ||
                      '${p['complaint']}'.toLowerCase().contains(q) ||
                      '${p['bed']}'.toLowerCase().contains(q)))
                _clonePatient(p),
          ];
        }).function('findPatient', (pos, named, ctx) {
          final rawId = pos.isNotEmpty ? int.tryParse('${pos[0]}') : null;
          if (rawId == null) return null;
          for (final p in _patients) {
            if (p['id'] == rawId) return _clonePatient(p);
          }
          return null;
        }).function('addPatient', (pos, named, ctx) {
          final m = pos.isNotEmpty && pos[0] is Map
              ? (pos[0] as Map)
              : const <Object?, Object?>{};
          final id = _nextPatientId++;
          final record = <String, Object?>{
            'id': id,
            'name': '${m['name'] ?? ''}',
            'age': int.tryParse('${m['age']}') ?? 40,
            'department': '${m['department'] ?? 'الطوارئ العامة'}',
            'bed': '${m['bed'] ?? 'ER-$id'}',
            'hr': int.tryParse('${m['hr']}') ?? 82,
            'spo2': int.tryParse('${m['spo2']}') ?? 97,
            'bp': int.tryParse('${m['bp']}') ?? 118,
            'dia': int.tryParse('${m['dia']}') ?? 76,
            'weight': double.tryParse('${m['weight']}') ?? 75.0,
            'height': double.tryParse('${m['height']}') ?? 170.0,
            'gfr': int.tryParse('${m['gfr']}') ?? 85,
            'status': 'active',
            'complaint': '${m['complaint'] ?? 'فحص سريري عام'}',
            'notes': <String>['تم إنشاء الملف السريري الأولي'],
          };
          _patients.insert(0, record);
          return _clonePatient(record);
        }).function('updateVitals', (pos, named, ctx) {
          final rawId = pos.isNotEmpty ? int.tryParse('${pos[0]}') : null;
          final m = pos.length > 1 && pos[1] is Map
              ? (pos[1] as Map)
              : const <Object?, Object?>{};
          if (rawId == null) return null;
          for (final p in _patients) {
            if (p['id'] == rawId) {
              if (m['hr'] != null) {
                p['hr'] = int.tryParse('${m['hr']}') ?? p['hr'];
              }
              if (m['spo2'] != null) {
                p['spo2'] = int.tryParse('${m['spo2']}') ?? p['spo2'];
              }
              if (m['bp'] != null) {
                p['bp'] = int.tryParse('${m['bp']}') ?? p['bp'];
              }
              if (m['dia'] != null) {
                p['dia'] = int.tryParse('${m['dia']}') ?? p['dia'];
              }
              if (m['gfr'] != null) {
                p['gfr'] = int.tryParse('${m['gfr']}') ?? p['gfr'];
              }
              final note = '${m['note'] ?? ''}'.trim();
              if (note.isNotEmpty) {
                (p['notes'] as List).insert(0, note);
              }
              return _clonePatient(p);
            }
          }
          return null;
        }).function('toggleDischarge', (pos, named, ctx) {
          final rawId = pos.isNotEmpty ? int.tryParse('${pos[0]}') : null;
          if (rawId == null) return null;
          for (final p in _patients) {
            if (p['id'] == rawId) {
              final next = p['status'] == 'active' ? 'discharged' : 'active';
              p['status'] = next;
              (p['notes'] as List).insert(
                0,
                next == 'discharged'
                    ? 'تم تخريج المريض من القسم'
                    : 'تم إعادة إدخال المريض للمتابعة',
              );
              return _clonePatient(p);
            }
          }
          return null;
        }).function('allPrescriptions', (pos, named, ctx) {
          return [
            for (final rx in _prescriptions) Map<String, Object?>.from(rx),
          ];
        }).function('prescriptionsFor', (pos, named, ctx) {
          final rawId = pos.isNotEmpty ? int.tryParse('${pos[0]}') : null;
          return [
            for (final rx in _prescriptions)
              if (rx['patientId'] == rawId) Map<String, Object?>.from(rx),
          ];
        }).function('addPrescription', (pos, named, ctx) {
          final m = pos.isNotEmpty && pos[0] is Map
              ? (pos[0] as Map)
              : const <Object?, Object?>{};
          final rx = <String, Object?>{
            'rxId': 'RX-${_nextRxNum++}',
            'patientId': int.tryParse('${m['patientId']}') ?? 0,
            'patientName': '${m['patientName'] ?? ''}',
            'drug': '${m['drug'] ?? ''}',
            'baseDoseMg': int.tryParse('${m['baseDoseMg']}') ?? 500,
            'gfr': int.tryParse('${m['gfr']}') ?? 90,
            'adjustedDoseMg': int.tryParse('${m['adjustedDoseMg']}') ?? 500,
            'frequency': '${m['frequency'] ?? 'كل 12 ساعة'}',
            'doctor': '${m['doctor'] ?? 'الطبيب المناوب'}',
            'signature': '${m['signature'] ?? ''}',
          };
          _prescriptions.insert(0, rx);
          return Map<String, Object?>.from(rx);
        }).function('wardStats', (pos, named, ctx) {
          var active = 0;
          var discharged = 0;
          final byDept = <String, int>{};
          for (final p in _patients) {
            if (p['status'] == 'active') {
              active++;
              final d = '${p['department']}';
              byDept[d] = (byDept[d] ?? 0) + 1;
            } else {
              discharged++;
            }
          }
          return {
            'total': _patients.length,
            'active': active,
            'discharged': discharged,
            'capacity': 12,
            'prescriptionsCount': _prescriptions.length,
            'departments': [
              for (final e in byDept.entries)
                {'name': e.key, 'occupied': e.value, 'beds': 4},
            ],
          };
        }).build(),
      ],
    );
