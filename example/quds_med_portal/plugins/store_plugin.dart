/// Optional decoupled data-store plugin (`use host:store as store`), showing
/// how persistence attaches cleanly as an opt-in plugin rather than being
/// hard-wired into Quds Web core.
library;

import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';

final List<Map<String, Object?>> _patients = [
  {
    'id': 101,
    'name': 'خالد منصور',
    'department': 'العناية القلبية CCU',
    'hr': 124,
    'spo2': 90,
    'bp': 92,
    'complaint': 'ألم صدري ضاغط وتسارع نبض',
  },
  {
    'id': 102,
    'name': 'سارة العلي',
    'department': 'الطوارئ التنفسية',
    'hr': 108,
    'spo2': 92,
    'bp': 114,
    'complaint': 'ضيق تنفس حاد وصفير صدري',
  },
  {
    'id': 103,
    'name': 'عمر الحسن',
    'department': 'العيادة الباطنية',
    'hr': 76,
    'spo2': 99,
    'bp': 120,
    'complaint': 'مراجعة روتينية بعد التعافي',
  },
];

int _nextId = 104;

QudsWebPlugin createPlugin() => QudsWebPlugin(
      name: 'store',
      modules: [
        QudsHostModule.builder(
          'host:store',
          description: 'Optional opt-in patient repository plugin.',
        ).function('allPatients', (pos, named, ctx) {
          return [for (final p in _patients) Map<String, Object?>.from(p)];
        }).function('findPatient', (pos, named, ctx) {
          final rawId = pos.isNotEmpty ? int.tryParse('${pos[0]}') : null;
          if (rawId == null) return null;
          for (final p in _patients) {
            if (p['id'] == rawId) return Map<String, Object?>.from(p);
          }
          return null;
        }).function('addPatient', (pos, named, ctx) {
          final m = pos.isNotEmpty && pos[0] is Map
              ? (pos[0] as Map)
              : const <Object?, Object?>{};
          final record = <String, Object?>{
            'id': _nextId++,
            'name': '${m['name'] ?? ''}',
            'department': '${m['department'] ?? 'الطوارئ العامة'}',
            'hr': int.tryParse('${m['hr']}') ?? 80,
            'spo2': int.tryParse('${m['spo2']}') ?? 98,
            'bp': int.tryParse('${m['bp']}') ?? 120,
            'complaint': '${m['complaint'] ?? 'فحص سريري عام'}',
          };
          _patients.insert(0, record);
          return Map<String, Object?>.from(record);
        }).build(),
      ],
    );
