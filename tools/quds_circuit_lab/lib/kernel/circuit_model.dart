import 'dart:math' as math;

/// Exact integer schematic grid coordinate.
/// Two component terminals sharing the same [GridPoint] are electrically connected.
class GridPoint {
  const GridPoint(this.x, this.y);

  final int x;
  final int y;

  GridPoint operator +(GridPoint other) => GridPoint(x + other.x, y + other.y);
  GridPoint operator -(GridPoint other) => GridPoint(x - other.x, y - other.y);

  double distanceTo(GridPoint other) {
    final dx = (x - other.x).toDouble();
    final dy = (y - other.y).toDouble();
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GridPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

/// All electrical component types supported by `QudsCircuitKernel`.
enum CircuitComponentType {
  dcSource,
  acSource,
  currentSource,
  resistor,
  capacitor,
  inductor,
  diode,
  led,
  switchComp,
  lamp,
  ground,
  wire,
}

extension CircuitComponentTypeMeta on CircuitComponentType {
  String get codeName => switch (this) {
        CircuitComponentType.dcSource => 'battery',
        CircuitComponentType.acSource => 'acSource',
        CircuitComponentType.currentSource => 'currentSource',
        CircuitComponentType.resistor => 'resistor',
        CircuitComponentType.capacitor => 'capacitor',
        CircuitComponentType.inductor => 'inductor',
        CircuitComponentType.diode => 'diode',
        CircuitComponentType.led => 'led',
        CircuitComponentType.switchComp => 'switchComp',
        CircuitComponentType.lamp => 'lamp',
        CircuitComponentType.ground => 'ground',
        CircuitComponentType.wire => 'wire',
      };

  String get idPrefix => switch (this) {
        CircuitComponentType.dcSource => 'V',
        CircuitComponentType.acSource => 'AC',
        CircuitComponentType.currentSource => 'I',
        CircuitComponentType.resistor => 'R',
        CircuitComponentType.capacitor => 'C',
        CircuitComponentType.inductor => 'L',
        CircuitComponentType.diode => 'D',
        CircuitComponentType.led => 'LED',
        CircuitComponentType.switchComp => 'SW',
        CircuitComponentType.lamp => 'LP',
        CircuitComponentType.ground => 'GND',
        CircuitComponentType.wire => 'W',
      };

  String label({required bool isArabic}) => switch (this) {
        CircuitComponentType.dcSource => isArabic ? 'بطارية DC' : 'DC Battery',
        CircuitComponentType.acSource => isArabic ? 'مصدر AC' : 'AC Source',
        CircuitComponentType.currentSource =>
          isArabic ? 'مصدر تيار' : 'Current Src',
        CircuitComponentType.resistor => isArabic ? 'مقاومة' : 'Resistor',
        CircuitComponentType.capacitor => isArabic ? 'مكثف' : 'Capacitor',
        CircuitComponentType.inductor => isArabic ? 'ملف' : 'Inductor',
        CircuitComponentType.diode => isArabic ? 'دايود' : 'Diode',
        CircuitComponentType.led => isArabic ? 'مصباح LED' : 'LED',
        CircuitComponentType.switchComp => isArabic ? 'مفتاح' : 'Switch',
        CircuitComponentType.lamp => isArabic ? 'مصباح' : 'Lamp',
        CircuitComponentType.ground => isArabic ? 'أرضي 0V' : 'Ground',
        CircuitComponentType.wire => isArabic ? 'سلك' : 'Wire',
      };

  String get defaultUnit => switch (this) {
        CircuitComponentType.dcSource => 'V',
        CircuitComponentType.acSource => 'V',
        CircuitComponentType.currentSource => 'A',
        CircuitComponentType.resistor => 'Ω',
        CircuitComponentType.capacitor => 'µF',
        CircuitComponentType.inductor => 'mH',
        CircuitComponentType.diode => 'V',
        CircuitComponentType.led => 'V',
        CircuitComponentType.switchComp => '',
        CircuitComponentType.lamp => 'Ω',
        CircuitComponentType.ground => '',
        CircuitComponentType.wire => '',
      };

  double get defaultValue => switch (this) {
        CircuitComponentType.dcSource => 10.0,
        CircuitComponentType.acSource => 10.0,
        CircuitComponentType.currentSource => 1.0,
        CircuitComponentType.resistor => 10.0,
        CircuitComponentType.capacitor => 220.0,
        CircuitComponentType.inductor => 50.0,
        CircuitComponentType.diode => 0.7,
        CircuitComponentType.led => 2.0,
        CircuitComponentType.switchComp => 1.0,
        CircuitComponentType.lamp => 12.0,
        CircuitComponentType.ground => 0.0,
        CircuitComponentType.wire => 0.0,
      };

  String get defaultColorHex => switch (this) {
        CircuitComponentType.dcSource => '#22D3EE',
        CircuitComponentType.acSource => '#38BDF8',
        CircuitComponentType.currentSource => '#06B6D4',
        CircuitComponentType.resistor => '#34D399',
        CircuitComponentType.capacitor => '#A78BFA',
        CircuitComponentType.inductor => '#F59E0B',
        CircuitComponentType.diode => '#FB7185',
        CircuitComponentType.led => '#4ADE80',
        CircuitComponentType.switchComp => '#FBBF24',
        CircuitComponentType.lamp => '#FDE047',
        CircuitComponentType.ground => '#94A3B8',
        CircuitComponentType.wire => '#CBD5E1',
      };

  bool get isOneTerminal => this == CircuitComponentType.ground;
  bool get hasEditableValue =>
      this != CircuitComponentType.wire &&
      this != CircuitComponentType.ground &&
      this != CircuitComponentType.switchComp;
}

/// Immutable electrical component placed on the schematic grid.
class CircuitComponent {
  const CircuitComponent({
    required this.id,
    required this.type,
    required this.p1,
    required this.p2,
    this.value = 10.0,
    this.frequency = 5.0,
    this.phaseDeg = 0.0,
    this.closed = true,
    this.label = '',
    this.colorHex = '#34D399',
    this.probed = false,
  });

  final String id;
  final CircuitComponentType type;

  /// First terminal (`+` for sources, anode for diode/LED).
  final GridPoint p1;

  /// Second terminal (`-` for sources, cathode for diode/LED).
  final GridPoint p2;

  /// Primary electrical parameter (V, A, Ω, µF, mH, Vf).
  final double value;

  /// Frequency in Hz (for [CircuitComponentType.acSource]).
  final double frequency;

  /// Phase in degrees (for [CircuitComponentType.acSource]).
  final double phaseDeg;

  /// Contact state (for [CircuitComponentType.switchComp]).
  final bool closed;

  /// Optional display label; falls back to [id].
  final String label;

  /// Accent color hex for schematic rendering & oscilloscope traces.
  final String colorHex;

  /// Whether this component's trace is pinned on the live oscilloscope.
  final bool probed;

  String get displayName => label.trim().isNotEmpty ? label.trim() : id;

  String get formattedValue {
    String fmt(double v) {
      if ((v - v.roundToDouble()).abs() < 1e-6) {
        return '${v.round()}';
      }
      if (v.abs() >= 100) return v.toStringAsFixed(1);
      if (v.abs() >= 10) {
        return v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
      }
      return v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    }

    return switch (type) {
      CircuitComponentType.dcSource => '${fmt(value)}V',
      CircuitComponentType.acSource => '${fmt(value)}V ${fmt(frequency)}Hz',
      CircuitComponentType.currentSource => '${fmt(value)}A',
      CircuitComponentType.resistor ||
      CircuitComponentType.lamp =>
        value >= 1000 ? '${fmt(value / 1000)}kΩ' : '${fmt(value)}Ω',
      CircuitComponentType.capacitor =>
        value >= 1000 ? '${fmt(value / 1000)}mF' : '${fmt(value)}µF',
      CircuitComponentType.inductor =>
        value >= 1000 ? '${fmt(value / 1000)}H' : '${fmt(value)}mH',
      CircuitComponentType.diode => 'Vf ${fmt(value)}V',
      CircuitComponentType.led => 'LED ${fmt(value)}V',
      CircuitComponentType.switchComp => closed ? 'ON' : 'OFF',
      CircuitComponentType.ground => 'GND',
      CircuitComponentType.wire => '',
    };
  }

  CircuitComponent copyWith({
    String? id,
    CircuitComponentType? type,
    GridPoint? p1,
    GridPoint? p2,
    double? value,
    double? frequency,
    double? phaseDeg,
    bool? closed,
    String? label,
    String? colorHex,
    bool? probed,
  }) =>
      CircuitComponent(
        id: id ?? this.id,
        type: type ?? this.type,
        p1: p1 ?? this.p1,
        p2: p2 ?? this.p2,
        value: value ?? this.value,
        frequency: frequency ?? this.frequency,
        phaseDeg: phaseDeg ?? this.phaseDeg,
        closed: closed ?? this.closed,
        label: label ?? this.label,
        colorHex: colorHex ?? this.colorHex,
        probed: probed ?? this.probed,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.codeName,
        'x1': p1.x,
        'y1': p1.y,
        'x2': p2.x,
        'y2': p2.y,
        'value': value,
        if (type == CircuitComponentType.acSource) 'frequency': frequency,
        if (type == CircuitComponentType.acSource && phaseDeg != 0)
          'phaseDeg': phaseDeg,
        if (type == CircuitComponentType.switchComp) 'closed': closed,
        if (label.isNotEmpty) 'label': label,
        'color': colorHex,
        if (probed) 'probed': true,
      };
}

/// Complete mutable schematic document supporting undo/redo snapshots and
/// clean bidirectional generation of executable Quds 1.2 source code.
class CircuitDocument {
  CircuitDocument({
    this.title = 'Untitled Circuit',
    this.subtitle = '',
    List<CircuitComponent>? components,
    Map<String, GridPoint>? namedNodes,
  })  : _components = List<CircuitComponent>.from(components ?? const []),
        _namedNodes = Map<String, GridPoint>.from(namedNodes ?? const {});

  String title;
  String subtitle;
  final List<CircuitComponent> _components;
  final Map<String, GridPoint> _namedNodes;

  List<CircuitComponent> get components => List.unmodifiable(_components);
  Map<String, GridPoint> get namedNodes => Map.unmodifiable(_namedNodes);

  CircuitDocument clone() => CircuitDocument(
        title: title,
        subtitle: subtitle,
        components: _components,
        namedNodes: _namedNodes,
      );

  void replaceFrom(CircuitDocument other) {
    title = other.title;
    subtitle = other.subtitle;
    _components
      ..clear()
      ..addAll(other._components);
    _namedNodes
      ..clear()
      ..addAll(other._namedNodes);
  }

  void clear() {
    _components.clear();
    _namedNodes.clear();
  }

  void defineNamedNode(String name, GridPoint point) {
    final clean = name.trim();
    if (clean.isEmpty) return;
    _namedNodes[clean] = point;
  }

  GridPoint? resolveNode(Object? raw) {
    if (raw is GridPoint) return raw;
    if (raw is String) {
      final hit = _namedNodes[raw.trim()];
      if (hit != null) return hit;
      final m = RegExp(r'^\(?\s*(-?\d+)\s*,\s*(-?\d+)\s*\)?$').firstMatch(raw);
      if (m != null) {
        return GridPoint(int.parse(m.group(1)!), int.parse(m.group(2)!));
      }
    }
    if (raw is List && raw.length >= 2 && raw[0] is num && raw[1] is num) {
      return GridPoint((raw[0] as num).round(), (raw[1] as num).round());
    }
    return null;
  }

  String? nameForPoint(GridPoint p) {
    for (final e in _namedNodes.entries) {
      if (e.value == p) return e.key;
    }
    return null;
  }

  CircuitComponent? byId(String id) {
    for (final c in _components) {
      if (c.id == id) return c;
    }
    return null;
  }

  String nextIdFor(CircuitComponentType type) {
    final prefix = type.idPrefix;
    var n = 1;
    while (_components.any((c) => c.id == '$prefix$n')) {
      n++;
    }
    return '$prefix$n';
  }

  void upsert(CircuitComponent comp) {
    final idx = _components.indexWhere((c) => c.id == comp.id);
    if (idx >= 0) {
      _components[idx] = comp;
    } else {
      _components.add(comp);
    }
  }

  bool remove(String id) {
    final before = _components.length;
    _components.removeWhere((c) => c.id == id);
    return _components.length != before;
  }

  /// Rotates a component 90 degrees clockwise around its midpoint on the grid.
  bool rotate90(String id) {
    final comp = byId(id);
    if (comp == null || comp.type.isOneTerminal) return false;
    final mx = (comp.p1.x + comp.p2.x) / 2.0;
    final my = (comp.p1.y + comp.p2.y) / 2.0;
    final dx = comp.p1.x - mx;
    final dy = comp.p1.y - my;
    final np1 = GridPoint((mx - dy).round(), (my + dx).round());
    final np2 = GridPoint((mx + dy).round(), (my - dx).round());
    if (np1 == np2) return false;
    upsert(comp.copyWith(p1: np1, p2: np2));
    return true;
  }

  /// Swaps p1 and p2 (flips polarity / orientation).
  bool flip(String id) {
    final comp = byId(id);
    if (comp == null || comp.type.isOneTerminal) return false;
    upsert(comp.copyWith(p1: comp.p2, p2: comp.p1));
    return true;
  }

  /// Translates a component on the schematic grid by `(dx, dy)`.
  bool moveBy(String id, int dx, int dy) {
    final comp = byId(id);
    if (comp == null) return false;
    final delta = GridPoint(dx, dy);
    upsert(comp.copyWith(p1: comp.p1 + delta, p2: comp.p2 + delta));
    return true;
  }

  /// Generates clean, human-editable Quds 1.2 source code that faithfully
  /// reproduces this schematic when interpreted by `QudsCircuitKernel`.
  String toQudsSource() {
    final buf = StringBuffer()
      ..writeln('# Quds Circuit Lab — Generated Quds 1.2 Circuit Script')
      ..writeln(
          '# Edit values, add loops or sweeps, and press Run to simulate!')
      ..writeln('use host:circuit as c')
      ..writeln()
      ..writeln('c.clear()');

    if (title.trim().isNotEmpty) {
      buf.writeln(
          'c.title(${_qudsStr(title)}, subtitle: ${_qudsStr(subtitle)})');
    }

    if (_namedNodes.isNotEmpty) {
      buf.writeln();
      buf.writeln('# Named schematic nodes');
      for (final entry in _namedNodes.entries) {
        buf.writeln(
          'c.node(${_qudsStr(entry.key)}, ${entry.value.x}, ${entry.value.y})',
        );
      }
    }

    String fmtPoint(GridPoint p) {
      final named = nameForPoint(p);
      if (named != null) return _qudsStr(named);
      return '[${p.x}, ${p.y}]';
    }

    String fmtNum(double v) {
      if ((v - v.roundToDouble()).abs() < 1e-6) return '${v.round()}.0';
      return v
          .toStringAsFixed(4)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '.0');
    }

    if (_components.isNotEmpty) {
      buf.writeln();
      buf.writeln('# Circuit components');
      for (final comp in _components) {
        final p1Str = fmtPoint(comp.p1);
        final p2Str = fmtPoint(comp.p2);
        final extras = <String>[];
        if (comp.label.isNotEmpty && comp.label != comp.id) {
          extras.add('label: ${_qudsStr(comp.label)}');
        }
        if (comp.colorHex != comp.type.defaultColorHex) {
          extras.add('color: ${_qudsStr(comp.colorHex)}');
        }
        if (comp.probed) {
          extras.add('probed: true');
        }
        final tail = extras.isEmpty ? '' : ', ${extras.join(', ')}';

        switch (comp.type) {
          case CircuitComponentType.dcSource:
            buf.writeln(
              'c.battery(${_qudsStr(comp.id)}, $p1Str, $p2Str, voltage: ${fmtNum(comp.value)}$tail)',
            );
          case CircuitComponentType.acSource:
            buf.writeln(
              'c.acSource(${_qudsStr(comp.id)}, $p1Str, $p2Str, voltage: ${fmtNum(comp.value)}, freq: ${fmtNum(comp.frequency)}$tail)',
            );
          case CircuitComponentType.currentSource:
            buf.writeln(
              'c.currentSource(${_qudsStr(comp.id)}, $p1Str, $p2Str, current: ${fmtNum(comp.value)}$tail)',
            );
          case CircuitComponentType.resistor:
            buf.writeln(
              'c.resistor(${_qudsStr(comp.id)}, $p1Str, $p2Str, ohms: ${fmtNum(comp.value)}$tail)',
            );
          case CircuitComponentType.capacitor:
            buf.writeln(
              'c.capacitor(${_qudsStr(comp.id)}, $p1Str, $p2Str, uF: ${fmtNum(comp.value)}$tail)',
            );
          case CircuitComponentType.inductor:
            buf.writeln(
              'c.inductor(${_qudsStr(comp.id)}, $p1Str, $p2Str, mH: ${fmtNum(comp.value)}$tail)',
            );
          case CircuitComponentType.diode:
            buf.writeln(
              'c.diode(${_qudsStr(comp.id)}, $p1Str, $p2Str, vf: ${fmtNum(comp.value)}$tail)',
            );
          case CircuitComponentType.led:
            buf.writeln(
              'c.led(${_qudsStr(comp.id)}, $p1Str, $p2Str, vf: ${fmtNum(comp.value)}$tail)',
            );
          case CircuitComponentType.switchComp:
            buf.writeln(
              'c.switchComp(${_qudsStr(comp.id)}, $p1Str, $p2Str, closed: ${comp.closed}$tail)',
            );
          case CircuitComponentType.lamp:
            buf.writeln(
              'c.lamp(${_qudsStr(comp.id)}, $p1Str, $p2Str, ohms: ${fmtNum(comp.value)}$tail)',
            );
          case CircuitComponentType.ground:
            buf.writeln('c.ground($p1Str, id: ${_qudsStr(comp.id)})');
          case CircuitComponentType.wire:
            buf.writeln('c.wire($p1Str, $p2Str, id: ${_qudsStr(comp.id)})');
        }
      }
    }

    buf
      ..writeln()
      ..writeln('# Run DC operating-point analysis & print summary')
      ..writeln('res = c.solve()')
      ..writeln('it = res["totalCurrent"]')
      ..writeln('req = res["req"]')
      ..writeln('pwr = res["totalPower"]')
      ..writeln('print "I_total = {it} A | R_eq = {req} Ω | P = {pwr} W"');

    return buf.toString();
  }

  static String _qudsStr(String raw) {
    final escaped = raw
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', r'\n');
    return '"$escaped"';
  }
}
