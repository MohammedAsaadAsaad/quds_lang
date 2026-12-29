import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  group('Authentic Hand (هاند) Meld & Joker-Swap Rules', () {
    test('validates Sets (3-4 distinct suits) & rejects duplicate suits', () {
      const c1 = HandCard(id: 1, suit: 0, rank: 13); // K♠
      const c2 = HandCard(id: 2, suit: 1, rank: 13); // K♥
      const c3 = HandCard(id: 3, suit: 2, rank: 13); // K♦
      const dup = HandCard(id: 4, suit: 0, rank: 13); // K♠ duplicate suit
      const jkr = HandCard(id: 5, suit: -1, rank: 0);

      final m3 = HandMeldValidator.validateMeld([c1, c2, c3]);
      expect(m3, isNotNull);
      expect(m3!.type, equals('set'));
      expect(m3.points, equals(30));

      final m4J = HandMeldValidator.validateMeld([c1, c2, c3, jkr]);
      expect(m4J, isNotNull);
      expect(m4J!.points, equals(40));

      expect(HandMeldValidator.validateMeld([c1, c2, dup]), isNull);
    });

    test('validates Runs (Ace-low A-2-3, Ace-high Q-K-A, and Joker gap fill)', () {
      const aH = HandCard(id: 1, suit: 1, rank: 1);
      const r2H = HandCard(id: 2, suit: 1, rank: 2);
      const r3H = HandCard(id: 3, suit: 1, rank: 3);
      const qH = HandCard(id: 4, suit: 1, rank: 12);
      const kH = HandCard(id: 5, suit: 1, rank: 13);
      const jkr = HandCard(id: 6, suit: -1, rank: 0);

      final low = HandMeldValidator.validateMeld([aH, r2H, r3H]);
      expect(low, isNotNull);
      expect(low!.type, equals('run'));
      expect(low.points, equals(6)); // 1 + 2 + 3

      final high = HandMeldValidator.validateMeld([qH, kH, aH]);
      expect(high, isNotNull);
      expect(high!.type, equals('run'));
      expect(high.points, equals(31)); // 10 + 10 + 11

      // Gap fill: 7♠ + Joker + 9♠ -> 7, 8(J), 9 = 24 pts
      const s7 = HandCard(id: 10, suit: 0, rank: 7);
      const s9 = HandCard(id: 11, suit: 0, rank: 9);
      final bridged = HandMeldValidator.validateMeld([s7, jkr, s9]);
      expect(bridged, isNotNull);
      expect(bridged!.points, equals(24));
      expect(bridged.cards[1].isJoker, isTrue);

      // Authentic Joker Swap: play natural 8♠ to reclaim Joker!
      const s8 = HandCard(id: 12, suit: 0, rank: 8);
      final swap = HandMeldValidator.tryLayOff(bridged, s8);
      expect(swap, isNotNull);
      expect(swap!.swappedJoker, equals(jkr));
      expect(swap.updatedMeld.cards[1], equals(s8));
    });
  });

  group('Hand Match Flow, Opening 51, Pure Hand & AI Bots', () {
    test('deals 15 cards to starter, 14 to others, and hides opponents hands in viewForSeat', () {
      final eng = HandGameEngine(playerCount: 4, openThreshold: 51, totalRounds: 3, seed: 42);
      eng.startRound(resetMatch: true);

      expect(eng.players[0].hand.length, equals(15));
      expect(eng.players[1].hand.length, equals(14));
      expect(eng.players[2].hand.length, equals(14));
      expect(eng.players[3].hand.length, equals(14));
      expect(eng.stock.length, equals(108 - 57));

      // Verify anti-cheat viewForSeat only sends viewer's private hand!
      final v1 = eng.viewForSeat(1);
      expect((v1['myHand'] as List).length, equals(14));
      final plist = v1['players'] as List;
      expect((plist[0] as Map).containsKey('hand'), isFalse);
      expect((plist[0] as Map)['cardCount'], equals(15));
    });

    test('4 smart AI bots complete a full Hand round cleanly with authentic scoring', () {
      final eng = HandGameEngine(playerCount: 4, openThreshold: 51, totalRounds: 1, seed: 777);
      for (final p in eng.players) {
        p.isBot = true;
      }
      eng.startRound(resetMatch: true);

      var turns = 0;
      while (!eng.isRoundOver && turns < 300) {
        eng.runBotTurn();
        turns++;
      }
      expect(eng.isRoundOver, isTrue);
      expect(eng.phase, equals('match_over'));
      // Winner has negative bonus score!
      final scores = eng.players.map((p) => p.totalScore).toList();
      expect(scores.any((s) => s < 0), isTrue);
    });
  });

  group('Live Offline LAN / Hotspot WebSocket Integration', () {
    test('Host and Client connect over localhost WebSocket and sync private Hand states', () async {
      final host = QudsLanTransport(gameId: 'quds_hand_test');
      final client = QudsLanTransport(gameId: 'quds_hand_test');

      final welcomeC = Completer<Map<String, Object?>>();
      final stateC = Completer<Map<String, Object?>>();

      final eng = HandGameEngine(playerCount: 2, seed: 99);
      eng.players[0].name = 'HostPhone';
      eng.players[0].isBot = false;

      host.onHostMessage = (cid, msg) {
        if (msg['kind'] == 'hello') {
          eng.players[1].name = '${msg['name']}';
          eng.players[1].isBot = false;
          host.sendToClient(cid, {'kind': 'welcome', 'seat': 1});
          eng.startRound(resetMatch: true);
          host.sendToClient(cid, {'kind': 'state', 'view': eng.viewForSeat(1)});
        }
      };

      client.onClientMessage = (msg) {
        if (msg['kind'] == 'welcome' && !welcomeC.isCompleted) {
          welcomeC.complete(msg);
        }
        if (msg['kind'] == 'state' && !stateC.isCompleted) {
          stateC.complete(msg);
        }
      };

      try {
        final started = await host.startHost(
          hostPlayerName: 'HostPhone',
          title: 'Test Majlis',
          maxSeats: 2,
          preferredPort: 0, // ephemeral port for deterministic CI tests
          enableDiscovery: false,
        );
        expect(started, isTrue);
        expect(host.hostPort, greaterThan(0));

        final joined = await client.connectToHost('127.0.0.1', port: host.hostPort);
        expect(joined, isTrue);
        client.sendToHost({'kind': 'hello', 'name': 'GuestPhone'});

        final welcome = await welcomeC.future.timeout(const Duration(seconds: 3));
        expect(welcome['seat'], equals(1));

        final stateMsg = await stateC.future.timeout(const Duration(seconds: 3));
        final view = stateMsg['view'] as Map;
        expect(view['viewerSeat'], equals(1));
        expect((view['myHand'] as List).length, equals(14));
        expect(((view['players'] as List)[1] as Map)['name'], equals('GuestPhone'));
      } finally {
        await client.stopAll();
        await host.stopAll();
      }
    });
  });

  group('SDUI Widget Rendering', () {
    testWidgets('QudsHandTableWidget renders Solo Hand table cleanly with zero overflow',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: QudsHandTableWidget(
                node: const {
                  'mode': 'solo',
                  'playerName': 'محمد',
                  'playerCount': 4,
                  'openThreshold': 51,
                  'totalRounds': 5,
                  'theme': 'emerald',
                  'lang': 'ar',
                  'sfx': false,
                  'haptics': false,
                },
                onAction: (_, [__ = const {}]) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });
  });
}
