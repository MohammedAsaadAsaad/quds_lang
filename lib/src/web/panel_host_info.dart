/// Cross-platform Host Machine Hardware Specifications & Live Health Collector
/// for `quds web panel` (`GET /api/host/specs` & `/api/overview`).
library;

import 'dart:io';

/// Snapshot of the host machine's hardware specs and real-time health metrics.
class QudsHostSpecs {
  const QudsHostSpecs({
    required this.hostname,
    required this.os,
    required this.osPrettyName,
    required this.osVersion,
    required this.architecture,
    required this.cpuModel,
    required this.cpuCores,
    required this.loadAvg1m,
    required this.loadAvg5m,
    required this.loadAvg15m,
    required this.cpuUsagePct,
    required this.memTotalMb,
    required this.memUsedMb,
    required this.memAvailableMb,
    required this.memUsagePct,
    required this.diskTotalGb,
    required this.diskUsedGb,
    required this.diskFreeGb,
    required this.diskUsagePct,
    required this.uptimeSeconds,
    required this.dartVersion,
    required this.panelRssMb,
    required this.healthStatus,
    required this.healthNotes,
    required this.sampledAtIso,
  });

  final String hostname;
  final String os;
  final String osPrettyName;
  final String osVersion;
  final String architecture;
  final String cpuModel;
  final int cpuCores;
  final double loadAvg1m;
  final double loadAvg5m;
  final double loadAvg15m;
  final double cpuUsagePct;
  final int memTotalMb;
  final int memUsedMb;
  final int memAvailableMb;
  final double memUsagePct;
  final double diskTotalGb;
  final double diskUsedGb;
  final double diskFreeGb;
  final double diskUsagePct;
  final int uptimeSeconds;
  final String dartVersion;
  final double panelRssMb;
  final String healthStatus; // 'healthy' | 'elevated' | 'critical'
  final List<String> healthNotes;
  final String sampledAtIso;

  Map<String, Object?> toJson() => {
        'hostname': hostname,
        'os': os,
        'osPrettyName': osPrettyName,
        'osVersion': osVersion,
        'architecture': architecture,
        'cpuModel': cpuModel,
        'cpuCores': cpuCores,
        'loadAvg1m': double.parse(loadAvg1m.toStringAsFixed(2)),
        'loadAvg5m': double.parse(loadAvg5m.toStringAsFixed(2)),
        'loadAvg15m': double.parse(loadAvg15m.toStringAsFixed(2)),
        'cpuUsagePct': double.parse(cpuUsagePct.toStringAsFixed(1)),
        'memTotalMb': memTotalMb,
        'memUsedMb': memUsedMb,
        'memAvailableMb': memAvailableMb,
        'memUsagePct': double.parse(memUsagePct.toStringAsFixed(1)),
        'diskTotalGb': double.parse(diskTotalGb.toStringAsFixed(2)),
        'diskUsedGb': double.parse(diskUsedGb.toStringAsFixed(2)),
        'diskFreeGb': double.parse(diskFreeGb.toStringAsFixed(2)),
        'diskUsagePct': double.parse(diskUsagePct.toStringAsFixed(1)),
        'uptimeSeconds': uptimeSeconds,
        'dartVersion': dartVersion,
        'panelRssMb': double.parse(panelRssMb.toStringAsFixed(1)),
        'healthStatus': healthStatus,
        'healthNotes': healthNotes,
        'sampledAtIso': sampledAtIso,
      };
}

/// Collects live host hardware specs and resource usage with fast caching so
/// frequent telemetry polls never overload the host.
class QudsHostSpecsCollector {
  QudsHostSpecsCollector({this.cacheTtl = const Duration(seconds: 4)});

  final Duration cacheTtl;
  QudsHostSpecs? _cached;
  DateTime? _cachedAt;

  Future<QudsHostSpecs> collect({
    String? diskProbePath,
    bool forceRefresh = false,
  }) async {
    final now = DateTime.now().toUtc();
    if (!forceRefresh &&
        _cached != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!) < cacheTtl) {
      return _cached!;
    }

    final hostname = Platform.localHostname;
    final os = Platform.operatingSystem;
    final osVersion = Platform.operatingSystemVersion;
    final cores = Platform.numberOfProcessors;
    final dartVer = Platform.version.split(' ').first;
    final panelRssMb = ProcessInfo.currentRss / (1024 * 1024);

    var arch = _detectArchFromDartVersion(Platform.version);
    var prettyOs = '$os $osVersion';
    var cpuModel = '$cores-core CPU';
    var load1 = 0.0;
    var load5 = 0.0;
    var load15 = 0.0;
    var memTotalMb = 0;
    var memAvailMb = 0;
    var uptimeSec = 0;

    if (Platform.isLinux) {
      prettyOs = _readLinuxPrettyOs() ?? prettyOs;
      cpuModel = _readLinuxCpuModel() ?? cpuModel;
      final loads = _readLinuxLoadAvg();
      load1 = loads.$1;
      load5 = loads.$2;
      load15 = loads.$3;
      final mem = _readLinuxMemoryMb();
      memTotalMb = mem.$1;
      memAvailMb = mem.$2;
      uptimeSec = _readLinuxUptimeSec();
      arch = await _runFirstLine('uname', ['-m']) ?? arch;
    } else if (Platform.isMacOS) {
      prettyOs = 'macOS $osVersion';
      cpuModel =
          await _runFirstLine('sysctl', ['-n', 'machdep.cpu.brand_string']) ??
              cpuModel;
      arch = await _runFirstLine('uname', ['-m']) ?? arch;
      final memBytes = int.tryParse(
            await _runFirstLine('sysctl', ['-n', 'hw.memsize']) ?? '',
          ) ??
          0;
      if (memBytes > 0) {
        memTotalMb = memBytes ~/ (1024 * 1024);
        memAvailMb = (memTotalMb * 0.4).round();
      }
      final loadRaw = await _runFirstLine('sysctl', ['-n', 'vm.loadavg']) ?? '';
      final nums = RegExp(r'[0-9]+(?:\.[0-9]+)?')
          .allMatches(loadRaw)
          .map((m) => double.tryParse(m.group(0)!) ?? 0.0)
          .toList();
      if (nums.length >= 3) {
        load1 = nums[0];
        load5 = nums[1];
        load15 = nums[2];
      }
    } else if (Platform.isWindows) {
      prettyOs = 'Windows $osVersion';
      arch = Platform.environment['PROCESSOR_ARCHITECTURE'] ?? arch;
      cpuModel = Platform.environment['PROCESSOR_IDENTIFIER'] ?? cpuModel;
    }

    final memUsedMb =
        memTotalMb > 0 ? (memTotalMb - memAvailMb).clamp(0, memTotalMb) : 0;
    final memPct = memTotalMb > 0 ? (memUsedMb * 100.0 / memTotalMb) : 0.0;

    final disk = await _probeDiskGb(diskProbePath ?? Directory.current.path);
    final diskTotalGb = disk.$1;
    final diskUsedGb = disk.$2;
    final diskFreeGb = disk.$3;
    final diskPct = diskTotalGb > 0 ? (diskUsedGb * 100.0 / diskTotalGb) : 0.0;

    final cpuPct =
        cores > 0 ? ((load1 / cores) * 100.0).clamp(0.0, 100.0) : 0.0;

    final notes = <String>[];
    var health = 'healthy';
    if (memPct >= 92 || diskPct >= 95 || cpuPct >= 95) {
      health = 'critical';
    } else if (memPct >= 80 || diskPct >= 85 || cpuPct >= 80) {
      health = 'elevated';
    }
    if (memPct >= 80) {
      notes.add('Memory usage high (${memPct.toStringAsFixed(0)}%)');
    }
    if (diskPct >= 85) {
      notes.add('Disk usage high (${diskPct.toStringAsFixed(0)}%)');
    }
    if (cpuPct >= 80) {
      notes.add('CPU load high (${load1.toStringAsFixed(2)} on $cores cores)');
    }

    final specs = QudsHostSpecs(
      hostname: hostname,
      os: os,
      osPrettyName: prettyOs,
      osVersion: osVersion,
      architecture: arch,
      cpuModel: cpuModel,
      cpuCores: cores,
      loadAvg1m: load1,
      loadAvg5m: load5,
      loadAvg15m: load15,
      cpuUsagePct: cpuPct,
      memTotalMb: memTotalMb,
      memUsedMb: memUsedMb,
      memAvailableMb: memAvailMb,
      memUsagePct: memPct,
      diskTotalGb: diskTotalGb,
      diskUsedGb: diskUsedGb,
      diskFreeGb: diskFreeGb,
      diskUsagePct: diskPct,
      uptimeSeconds: uptimeSec,
      dartVersion: dartVer,
      panelRssMb: panelRssMb,
      healthStatus: health,
      healthNotes: List.unmodifiable(notes),
      sampledAtIso: now.toIso8601String(),
    );

    _cached = specs;
    _cachedAt = now;
    return specs;
  }

  static String _detectArchFromDartVersion(String versionStr) {
    final m = RegExp(r'on\s+"[^"]+_([a-z0-9_]+)"').firstMatch(versionStr);
    return m?.group(1) ?? 'unknown';
  }

  static String? _readLinuxPrettyOs() {
    try {
      final f = File('/etc/os-release');
      if (!f.existsSync()) return null;
      for (final line in f.readAsLinesSync()) {
        if (line.startsWith('PRETTY_NAME=')) {
          return line
              .substring('PRETTY_NAME='.length)
              .trim()
              .replaceAll('"', '');
        }
      }
    } catch (_) {}
    return null;
  }

  static String? _readLinuxCpuModel() {
    try {
      final f = File('/proc/cpuinfo');
      if (!f.existsSync()) return null;
      for (final line in f.readAsLinesSync()) {
        final lower = line.toLowerCase();
        if (lower.startsWith('model name') || lower.startsWith('hardware')) {
          final idx = line.indexOf(':');
          if (idx > 0) return line.substring(idx + 1).trim();
        }
      }
    } catch (_) {}
    return null;
  }

  static (double, double, double) _readLinuxLoadAvg() {
    try {
      final f = File('/proc/loadavg');
      if (!f.existsSync()) return (0.0, 0.0, 0.0);
      final parts = f.readAsStringSync().trim().split(RegExp(r'\s+'));
      if (parts.length >= 3) {
        return (
          double.tryParse(parts[0]) ?? 0.0,
          double.tryParse(parts[1]) ?? 0.0,
          double.tryParse(parts[2]) ?? 0.0,
        );
      }
    } catch (_) {}
    return (0.0, 0.0, 0.0);
  }

  static (int, int) _readLinuxMemoryMb() {
    try {
      final f = File('/proc/meminfo');
      if (!f.existsSync()) return (0, 0);
      int totalKb = 0;
      int availKb = 0;
      int freeKb = 0;
      for (final line in f.readAsLinesSync()) {
        if (line.startsWith('MemTotal:')) {
          totalKb = _parseMeminfoKb(line);
        } else if (line.startsWith('MemAvailable:')) {
          availKb = _parseMeminfoKb(line);
        } else if (line.startsWith('MemFree:')) {
          freeKb = _parseMeminfoKb(line);
        }
      }
      final effectiveAvail = availKb > 0 ? availKb : freeKb;
      return (totalKb ~/ 1024, effectiveAvail ~/ 1024);
    } catch (_) {}
    return (0, 0);
  }

  static int _parseMeminfoKb(String line) {
    final m = RegExp(r'(\d+)').firstMatch(line);
    return m == null ? 0 : (int.tryParse(m.group(1)!) ?? 0);
  }

  static int _readLinuxUptimeSec() {
    try {
      final f = File('/proc/uptime');
      if (!f.existsSync()) return 0;
      final first = f.readAsStringSync().trim().split(RegExp(r'\s+')).first;
      return (double.tryParse(first) ?? 0).floor();
    } catch (_) {}
    return 0;
  }

  static Future<(double, double, double)> _probeDiskGb(String path) async {
    if (Platform.isLinux || Platform.isMacOS) {
      try {
        final target = Directory(path).existsSync() ? path : '/';
        final res = await Process.run('df', ['-k', target])
            .timeout(const Duration(seconds: 2));
        if (res.exitCode == 0) {
          final lines = '${res.stdout}'
              .trim()
              .split(RegExp(r'\r?\n'))
              .where((l) => l.trim().isNotEmpty)
              .toList();
          if (lines.length >= 2) {
            final cols = lines.last.trim().split(RegExp(r'\s+'));
            if (cols.length >= 4) {
              final totalKb = double.tryParse(cols[1]) ?? 0;
              final usedKb = double.tryParse(cols[2]) ?? 0;
              final availKb = double.tryParse(cols[3]) ?? 0;
              const div = 1024.0 * 1024.0;
              return (totalKb / div, usedKb / div, availKb / div);
            }
          }
        }
      } catch (_) {}
    }
    return (0.0, 0.0, 0.0);
  }

  static Future<String?> _runFirstLine(String exe, List<String> args) async {
    try {
      final res =
          await Process.run(exe, args).timeout(const Duration(seconds: 2));
      if (res.exitCode != 0) return null;
      final out = '${res.stdout}'.trim();
      return out.isEmpty ? null : out.split(RegExp(r'\r?\n')).first.trim();
    } catch (_) {
      return null;
    }
  }
}
