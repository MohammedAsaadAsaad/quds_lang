import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Point 5: Smart Error Messages & Bilingual Rich Stack Traces', () {
    test(
        'suggests closest variable name, attaches source line caret and locals snapshot',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      const src = '''
calcScore(playerName: String) -> int:
  basePoints = 42
  return basePoint + 1

calcScore("Ahmad")
''';
      final res = await session.run(src);
      expect(res.succeeded, isFalse);
      expect(res.error, isA<QudsRuntimeException>());
      final err = res.error as QudsRuntimeException;
      expect(err.code, 'E200');
      expect(err.suggestions, contains('basePoints'));
      expect(err.message, contains('Did you mean `basePoints`?'));
      expect(err.sourceLine, contains('basePoint + 1'));

      final detailed = err.formatDetailed(arabic: true);
      expect(detailed, contains('هل تقصد'));
      expect(detailed, contains('basePoints'));
      expect(detailed, contains('^'));
      expect(detailed, contains('basePoints = 42'));
    });

    test('suggests closest member name on classes, strings, and modules',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final r1 = await session.run('''
class Account:
  var balance: double = 100.0
  deposit(amount: double) -> double:
    return balance + amount

acc = Account()
acc.balnce
''');
      expect(r1.succeeded, isFalse);
      final err1 = r1.error as QudsRuntimeException;
      expect(err1.suggestions, contains('balance'));
      expect(err1.message, contains('Did you mean `balance`?'));

      final r2 = await session.run('''
use quds:math as m
m.sinn(1.0)
''');
      expect(r2.succeeded, isFalse);
      final err2 = r2.error as QudsRuntimeException;
      expect(err2.suggestions, contains('sin'));
    });
  });

  group('Point 6: Stateful Hot-Reload', () {
    test(
        'hotPatchFunction and hotReloadPreservingState update functions and live class methods without losing state',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final init = await session.run('''
var score = 100
class Hero:
  var hp: int = 50
  power() -> int:
    return hp * 2

hero = Hero()
bonus(x: int) -> int:
  return x + 10

[score, hero.power(), bonus(5)]
''');
      expect(init.succeeded, isTrue, reason: '${init.error}');
      expect(init.value, [100, 100, 15]);

      // Mutate live state
      final step = await session.run('score = 250\nhero.hp = 80\nscore');
      expect(step.succeeded, isTrue);

      // Hot-reload new logic for bonus(), Hero.power(), AND add a new variable while preserving score & hero!
      final reload = await session.hotReloadPreservingState('''
var score = 0
var combo = 3
class Hero:
  var hp: int = 1
  power() -> int:
    return hp * 5

bonus(x: int) -> int:
  return x * 10
''');
      expect(reload.succeeded, isTrue, reason: '${reload.error}');
      expect(reload.updatedFunctions, contains('bonus'));
      expect(reload.updatedClasses, contains('Hero'));
      expect(reload.preservedVariables, contains('score'));

      // Verify state was preserved AND patched methods/functions execute new logic immediately!
      final after =
          await session.run('[score, combo, hero.hp, hero.power(), bonus(5)]');
      expect(after.succeeded, isTrue, reason: '${after.error}');
      expect(after.value, [250, 3, 80, 400, 50]);
    });
  });

  group('Point 7: Session Checkpoints & Time-Travel Replay Scrubbing', () {
    test(
        'saveCheckpoint and restoreCheckpoint round-trip globals, typed buffers, and class instances',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      await session.run('''
class Player:
  var name: String = "Ali"
  var level: int = 1

var counter = 42
var weights = Float32Array([1.5, 2.5, 3.5])
var hero = Player()
hero.level = 7
''');
      final bytes = session.saveCheckpoint(label: 'boss_room');
      expect(bytes.length, greaterThan(20));

      // Mutate state heavily
      await session.run('counter = 999\nweights[0] = 0.0\nhero.level = 1');
      expect(session.getVariable('counter'), 999);

      // Restore checkpoint!
      final info = session.restoreCheckpoint(bytes);
      expect(info.label, 'boss_room');
      expect(info.restoredVariables, greaterThanOrEqualTo(3));

      final check =
          await session.run('[counter, weights[0], weights.sum(), hero.level]');
      expect(check.succeeded, isTrue, reason: '${check.error}');
      final vals = check.value as List;
      expect(vals[0], 42);
      expect(vals[1], closeTo(1.5, 1e-5));
      expect(vals[2], closeTo(7.5, 1e-5));
      expect(vals[3], 7);
    });

    test(
        'QudsDebugController records time-travel snapshots, supports scrubTo, diffHistory, and JSON export',
        () async {
      final dbg = QudsDebugController(recordHistory: true);
      final session = QudsSession(debugger: dbg);
      addTearDown(session.dispose);

      final res = await session.run('''
var total = 0
total = total + 10
total = total + 20
total = total + 30
total
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.value, 60);
      expect(dbg.history.length, greaterThanOrEqualTo(4));

      final first = dbg.scrubTo(0);
      final last = dbg.scrubTo(dbg.history.length - 1);
      expect(first, isNotNull);
      expect(last, isNotNull);

      final diff = dbg.diffHistory(0, dbg.history.length - 1);
      expect(diff.containsKey('total'), isTrue);

      final timelineJson = dbg.exportTimelineJson();
      expect(timelineJson, contains('"step"'));
    });
  });

  group('Point 8: Deterministic Replay Mode & .qreplay', () {
    test(
        'produces bit-for-bit identical trajectories across .qreplay encode/decode and replayFromLog',
        () async {
      const simScript = '''
use quds:replay as rp
r = rp.randomInt(1000)
t = rp.nowMs()
[r, t]
''';
      final s1 = QudsSession(deterministicSeed: 202605);
      addTearDown(s1.dispose);

      final recorded = <Object?>[];
      for (var i = 0; i < 5; i++) {
        final r = await s1.stepDeterministicFrame(
          simScript,
          dt: 1.0 / 60.0,
          inputs: {'steer': i * 0.25},
        );
        expect(r.succeeded, isTrue, reason: '${r.error}');
        recorded.add(r.value);
      }

      // Encode to binary .qreplay bytes and decode back
      final qreplayBytes = s1.deterministic!.log.encodeBytes();
      final decodedLog = QudsReplayLog.decodeBytes(qreplayBytes);
      expect(decodedLog.seed, 202605);
      expect(decodedLog.frames.length, 5);

      // Replay in a brand-new session and assert 100% bit-for-bit equality!
      final s2 = QudsSession();
      addTearDown(s2.dispose);
      final replayedResults = await s2.replayFromLog(simScript, decodedLog);
      expect(replayedResults.length, 5);
      for (var i = 0; i < 5; i++) {
        expect(replayedResults[i].succeeded, isTrue);
        expect(replayedResults[i].value, equals(recorded[i]));
      }
    });
  });
}
