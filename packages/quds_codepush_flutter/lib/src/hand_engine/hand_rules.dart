import 'dart:math' as math;

/// Playing card in a standard 108-card Arab/Levantine Hand (هاند) deck
/// (2 full 52-card decks + 4 Jokers).
class HandCard {
  const HandCard({
    required this.id,
    required this.suit, // 0=♠, 1=♥, 2=♦, 3=♣, -1=Joker
    required this.rank, // 1=A, 2..10, 11=J, 12=Q, 13=K, 0=Joker
  });

  final int id;
  final int suit;
  final int rank;

  bool get isJoker => suit == -1 || rank == 0;
  bool get isRed => suit == 1 || suit == 2;

  /// Deadwood penalty value if left in hand at round end.
  int get deadwoodPoints {
    if (isJoker) return 25;
    if (rank == 1) return 11;
    if (rank >= 10) return 10;
    return rank;
  }

  String get rankLabel {
    if (isJoker) return '★';
    switch (rank) {
      case 1:
        return 'A';
      case 11:
        return 'J';
      case 12:
        return 'Q';
      case 13:
        return 'K';
      default:
        return '$rank';
    }
  }

  String get suitSymbol {
    switch (suit) {
      case 0:
        return '♠';
      case 1:
        return '♥';
      case 2:
        return '♦';
      case 3:
        return '♣';
      default:
        return '★';
    }
  }

  Map<String, Object?> toJson() => {'id': id, 's': suit, 'r': rank};

  static HandCard fromJson(Map<Object?, Object?> m) => HandCard(
        id: (m['id'] as num?)?.toInt() ?? 0,
        suit: (m['s'] as num?)?.toInt() ?? 0,
        rank: (m['r'] as num?)?.toInt() ?? 1,
      );

  @override
  bool operator ==(Object other) => other is HandCard && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => isJoker ? 'JOKER#$id' : '$rankLabel$suitSymbol#$id';
}

/// Validated meld placed on the table (Set or Run).
class HandMeld {
  const HandMeld({
    required this.id,
    required this.type, // 'set' or 'run'
    required this.cards, // ordered cards
    required this.points,
    required this.ownerSeat,
    this.runSuit = -1,
    this.runStartRank = 0, // 1..12 (14 means high Ace at end)
  });

  final int id;
  final String type;
  final List<HandCard> cards;
  final int points;
  final int ownerSeat;
  final int runSuit;
  final int runStartRank;

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type,
        'cards': cards.map((c) => c.toJson()).toList(),
        'points': points,
        'ownerSeat': ownerSeat,
        'runSuit': runSuit,
        'runStartRank': runStartRank,
      };

  static HandMeld fromJson(Map<Object?, Object?> m) {
    final raw = (m['cards'] as List?) ?? const [];
    return HandMeld(
      id: (m['id'] as num?)?.toInt() ?? 0,
      type: '${m['type'] ?? 'set'}',
      cards: raw
          .whereType<Map>()
          .map((e) => HandCard.fromJson(e))
          .toList(),
      points: (m['points'] as num?)?.toInt() ?? 0,
      ownerSeat: (m['ownerSeat'] as num?)?.toInt() ?? 0,
      runSuit: (m['runSuit'] as num?)?.toInt() ?? -1,
      runStartRank: (m['runStartRank'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Result of attempting to lay off a card (or swap a Joker) onto a table meld.
class LayOffResult {
  const LayOffResult({required this.updatedMeld, this.swappedJoker});

  final HandMeld updatedMeld;
  final HandCard? swappedJoker;
}

/// Authentic Levantine/Turkish Hand (هاند) Meld & Lay-Off Validator.
class HandMeldValidator {
  static int _rankPoints(int rank, {required bool aceLow}) {
    if (rank == 1 || rank == 14) return aceLow ? 1 : 11;
    if (rank >= 10) return 10;
    return rank;
  }

  /// Validates whether [selected] forms a legal Set (3-4 cards of same rank,
  /// distinct suits) or Run (3+ consecutive cards of same suit, Ace-low or
  /// Ace-high, with Jokers substituting any slot).
  static HandMeld? validateMeld(
    List<HandCard> selected, {
    int id = 0,
    int ownerSeat = 0,
  }) {
    if (selected.length < 3) return null;

    final jokers = selected.where((c) => c.isJoker).toList();
    final naturals = selected.where((c) => !c.isJoker).toList();
    // Require at least 1 natural card (or 2 if >1 joker) so melds are unambiguous
    if (naturals.isEmpty) return null;

    // 1. Check SET (مجموعة / ثلاثي أو رباعي)
    if (selected.length <= 4) {
      final targetRank = naturals.first.rank;
      final sameRank = naturals.every((c) => c.rank == targetRank);
      final suits = naturals.map((c) => c.suit).toSet();
      if (sameRank && suits.length == naturals.length) {
        final ordered = [...naturals..sort((a, b) => a.suit.compareTo(b.suit)), ...jokers];
        final pts = _rankPoints(targetRank, aceLow: false) * selected.length;
        return HandMeld(
          id: id,
          type: 'set',
          cards: ordered,
          points: pts,
          ownerSeat: ownerSeat,
        );
      }
    }

    // 2. Check RUN / SEQUENCE (سيريا / تسلسل)
    if (selected.length <= 13) {
      final targetSuit = naturals.first.suit;
      if (naturals.every((c) => c.suit == targetSuit)) {
        // Try Ace-high (A=14) first because Q-K-A gives higher opening points!
        final highRun = _tryBuildRun(naturals, jokers, targetSuit, aceHigh: true, id: id, ownerSeat: ownerSeat);
        if (highRun != null) return highRun;
        final lowRun = _tryBuildRun(naturals, jokers, targetSuit, aceHigh: false, id: id, ownerSeat: ownerSeat);
        if (lowRun != null) return lowRun;
      }
    }
    return null;
  }

  static HandMeld? _tryBuildRun(
    List<HandCard> naturals,
    List<HandCard> jokers,
    int suit, {
    required bool aceHigh,
    required int id,
    required int ownerSeat,
  }) {
    final mapped = <int, HandCard>{};
    for (final c in naturals) {
      final r = (c.rank == 1 && aceHigh) ? 14 : c.rank;
      if (mapped.containsKey(r)) return null; // duplicate rank in run
      mapped[r] = c;
    }

    final sortedRanks = mapped.keys.toList()..sort();
    final minR = sortedRanks.first;
    final maxR = sortedRanks.last;
    final span = maxR - minR + 1;
    final total = naturals.length + jokers.length;

    if (span > total) return null; // not enough jokers to bridge interior gaps

    var remJokers = total - span;
    var startR = minR;
    var endR = maxR;
    final maxBound = aceHigh ? 14 : 13;
    final minBound = aceHigh ? 2 : 1;

    // Prefer extending high end first (gives higher points for opening!)
    while (remJokers > 0 && endR < maxBound) {
      endR++;
      remJokers--;
    }
    while (remJokers > 0 && startR > minBound) {
      startR--;
      remJokers--;
    }
    if (remJokers > 0) return null;

    final ordered = <HandCard>[];
    var jIdx = 0;
    var pts = 0;
    final isAceLow = !aceHigh && startR == 1;
    for (var r = startR; r <= endR; r++) {
      final nat = mapped[r];
      if (nat != null) {
        ordered.add(nat);
      } else {
        ordered.add(jokers[jIdx++]);
      }
      pts += _rankPoints(r, aceLow: isAceLow);
    }

    return HandMeld(
      id: id,
      type: 'run',
      cards: ordered,
      points: pts,
      ownerSeat: ownerSeat,
      runSuit: suit,
      runStartRank: startR,
    );
  }

  /// Checks if [card] can extend [meld] OR swap out a Joker inside [meld].
  static LayOffResult? tryLayOff(HandMeld meld, HandCard card) {
    // 1. Authentic Hand Rule: Joker Swap! If table meld contains a Joker and
    //    player holds the exact natural card it represents, swap & take Joker!
    if (!card.isJoker) {
      final jokerIndices = <int>[];
      for (var i = 0; i < meld.cards.length; i++) {
        if (meld.cards[i].isJoker) jokerIndices.add(i);
      }
      if (jokerIndices.isNotEmpty) {
        if (meld.type == 'run' && card.suit == meld.runSuit) {
          for (final ji in jokerIndices) {
            final expectedRank = meld.runStartRank + ji;
            final cardRankMatch = expectedRank == 14 ? card.rank == 1 : card.rank == expectedRank;
            if (cardRankMatch) {
              final next = List<HandCard>.from(meld.cards);
              final took = next[ji];
              next[ji] = card;
              return LayOffResult(
                updatedMeld: HandMeld(
                  id: meld.id,
                  type: 'run',
                  cards: next,
                  points: meld.points,
                  ownerSeat: meld.ownerSeat,
                  runSuit: meld.runSuit,
                  runStartRank: meld.runStartRank,
                ),
                swappedJoker: took,
              );
            }
          }
        } else if (meld.type == 'set') {
          final naturals = meld.cards.where((c) => !c.isJoker).toList();
          if (naturals.isNotEmpty &&
              card.rank == naturals.first.rank &&
              !naturals.any((c) => c.suit == card.suit)) {
            final ji = jokerIndices.first;
            final next = List<HandCard>.from(meld.cards);
            final took = next[ji];
            next[ji] = card;
            return LayOffResult(
              updatedMeld: HandMeld(
                id: meld.id,
                type: 'set',
                cards: next,
                points: meld.points,
                ownerSeat: meld.ownerSeat,
              ),
              swappedJoker: took,
            );
          }
        }
      }
    }

    // 2. Standard extension (add card to meld)
    final extended = validateMeld(
      [...meld.cards, card],
      id: meld.id,
      ownerSeat: meld.ownerSeat,
    );
    if (extended != null && extended.type == meld.type) {
      return LayOffResult(updatedMeld: extended);
    }
    return null;
  }

  /// Finds the highest-scoring valid meld inside [hand] for smart player hints
  /// and AI Bot decision making.
  static List<HandCard>? findBestMeld(List<HandCard> hand) {
    final naturals = hand.where((c) => !c.isJoker).toList();
    final jokers = hand.where((c) => c.isJoker).toList();
    List<HandCard>? best;
    var bestPts = -1;

    // Search Runs by Suit
    for (var s = 0; s < 4; s++) {
      final bySuit = naturals.where((c) => c.suit == s).toList();
      if (bySuit.length + jokers.length < 3) continue;
      final uniqueByRank = <int, HandCard>{};
      for (final c in bySuit) {
        uniqueByRank[c.rank] = c;
      }
      final ranks = uniqueByRank.keys.toList()..sort();
      // Also test Ace as 14
      if (uniqueByRank.containsKey(1)) ranks.add(14);

      for (var i = 0; i < ranks.length; i++) {
        final cand = <HandCard>[];
        var jUsed = 0;
        var prev = ranks[i];
        cand.add(uniqueByRank[prev == 14 ? 1 : prev]!);
        for (var j = i + 1; j < ranks.length; j++) {
          final r = ranks[j];
          final gap = r - prev - 1;
          if (gap < 0) continue;
          if (gap <= jokers.length - jUsed) {
            for (var g = 0; g < gap; g++) {
              cand.add(jokers[jUsed++]);
            }
            final card = uniqueByRank[r == 14 ? 1 : r]!;
            if (!cand.contains(card)) cand.add(card);
            prev = r;
          } else {
            break;
          }
        }
        // Try adding 1 joker if length == 2
        if (cand.length == 2 && jUsed < jokers.length) {
          cand.add(jokers[jUsed++]);
        }
        if (cand.length >= 3) {
          final m = validateMeld(cand);
          if (m != null && m.points > bestPts) {
            bestPts = m.points;
            best = List<HandCard>.from(cand);
          }
        }
      }
    }

    // Search Sets by Rank
    for (var r = 1; r <= 13; r++) {
      final uniqueSuits = <int, HandCard>{};
      for (final c in naturals) {
        if (c.rank == r) uniqueSuits[c.suit] = c;
      }
      final list = uniqueSuits.values.toList();
      if (list.length >= 3) {
        final m = validateMeld(list);
        if (m != null && m.points > bestPts) {
          bestPts = m.points;
          best = List<HandCard>.from(list);
        }
      } else if (list.length == 2 && jokers.isNotEmpty) {
        final cand = [...list, jokers.first];
        final m = validateMeld(cand);
        if (m != null && m.points > bestPts) {
          bestPts = m.points;
          best = cand;
        }
      }
    }

    return best;
  }

  /// Greedily extracts disjoint valid melds from [hand] (for opening check / AI).
  static List<HandMeld> extractGreedyMelds(List<HandCard> hand, {int ownerSeat = 0}) {
    final remaining = List<HandCard>.from(hand);
    final melds = <HandMeld>[];
    var idSeq = 1;
    while (true) {
      final found = findBestMeld(remaining);
      if (found == null) break;
      final m = validateMeld(found, id: idSeq++, ownerSeat: ownerSeat);
      if (m == null) break;
      melds.add(m);
      for (final c in found) {
        remaining.removeWhere((x) => x.id == c.id);
      }
    }
    return melds;
  }
}

/// Seat state for 1 of 2–4 players at the Hand table.
class HandPlayer {
  HandPlayer({
    required this.seat,
    required this.name,
    this.isBot = false,
    this.connected = true,
    this.clientId = '',
  });

  final int seat;
  String name;
  bool isBot;
  bool connected;
  String clientId;
  final List<HandCard> hand = <HandCard>[];
  bool opened = false;
  int totalScore = 0;
  int lastRoundDelta = 0;
  String emote = '';
  int emoteTick = 0;
}

/// Authoritative Arab/Levantine Hand (هاند) Match Engine.
/// Runs on the Host device (or locally in Solo vs AI mode) and emits sanitized
/// per-seat snapshots so opponents NEVER receive each other's hidden cards!
class HandGameEngine {
  HandGameEngine({
    required this.playerCount,
    this.partnership = false,
    this.openThreshold = 51,
    this.totalRounds = 5,
    int? seed,
  }) : _rng = math.Random(seed ?? DateTime.now().microsecondsSinceEpoch) {
    final defaultNames = ['المضيف', 'اللاعب 2', 'اللاعب 3', 'اللاعب 4'];
    for (var i = 0; i < playerCount.clamp(2, 4); i++) {
      players.add(HandPlayer(
        seat: i,
        name: defaultNames[i],
        isBot: i > 0,
      ));
    }
  }

  final int playerCount;
  bool partnership; // true = 2 vs 2 (only when playerCount == 4)
  int openThreshold; // 51 (Classic), 30 (Quick), 0 (Open)
  int totalRounds;

  final math.Random _rng;
  final List<HandPlayer> players = <HandPlayer>[];
  final List<HandCard> stock = <HandCard>[];
  final List<HandCard> discard = <HandCard>[];
  final List<HandMeld> tableMelds = <HandMeld>[];

  int roundNumber = 0;
  int currentTurn = 0;
  String phase = 'lobby'; // lobby, draw, play, round_over, match_over
  int _meldIdSeq = 1;
  bool _openedThisTurn = false;
  int _pointsMeldedThisTurn = 0;
  int _winnerSeat = -1;
  bool _pureHandWin = false;
  bool _jokerFinish = false;
  String statusMsgAr = '';
  String statusMsgEn = '';

  bool get isMatchOver => phase == 'match_over';
  bool get isRoundOver => phase == 'round_over' || phase == 'match_over';

  /// Builds & shuffles a full 108-card Hand deck (2×52 + 4 Jokers).
  List<HandCard> _createDeck() {
    final deck = <HandCard>[];
    var id = 1;
    for (var copy = 0; copy < 2; copy++) {
      for (var s = 0; s < 4; s++) {
        for (var r = 1; r <= 13; r++) {
          deck.add(HandCard(id: id++, suit: s, rank: r));
        }
      }
      // 2 Jokers per deck = 4 Jokers total
      deck.add(HandCard(id: id++, suit: -1, rank: 0));
      deck.add(HandCard(id: id++, suit: -1, rank: 0));
    }
    deck.shuffle(_rng);
    return deck;
  }

  /// Starts a fresh round: deals 14 cards to each player and 15 to the starting
  /// player (who begins immediately in `play` phase — authentic Hand dealing!).
  void startRound({bool resetMatch = false}) {
    if (resetMatch) {
      roundNumber = 0;
      for (final p in players) {
        p.totalScore = 0;
        p.lastRoundDelta = 0;
      }
    }
    roundNumber++;
    stock
      ..clear()
      ..addAll(_createDeck());
    discard.clear();
    tableMelds.clear();
    _winnerSeat = -1;
    _pureHandWin = false;
    _jokerFinish = false;

    final startSeat = (roundNumber - 1) % players.length;
    currentTurn = startSeat;
    phase = 'play'; // Starter holds 15 cards and plays/discards first!
    _openedThisTurn = false;
    _pointsMeldedThisTurn = 0;

    for (final p in players) {
      p.hand.clear();
      p.opened = false;
      p.lastRoundDelta = 0;
      final dealCount = p.seat == startSeat ? 15 : 14;
      for (var k = 0; k < dealCount; k++) {
        p.hand.add(stock.removeLast());
      }
      sortHandBySuit(p.seat);
    }

    statusMsgAr = 'بدأت الجولة $roundNumber — دور ${players[currentTurn].name}';
    statusMsgEn = 'Round $roundNumber started — ${players[currentTurn].name}\'s turn';
  }

  void sortHandBySuit(int seat) {
    if (seat < 0 || seat >= players.length) return;
    players[seat].hand.sort((a, b) {
      if (a.isJoker && b.isJoker) return a.id.compareTo(b.id);
      if (a.isJoker) return 1;
      if (b.isJoker) return -1;
      final sCmp = a.suit.compareTo(b.suit);
      if (sCmp != 0) return sCmp;
      return a.rank.compareTo(b.rank);
    });
  }

  void sortHandByRank(int seat) {
    if (seat < 0 || seat >= players.length) return;
    players[seat].hand.sort((a, b) {
      if (a.isJoker && b.isJoker) return a.id.compareTo(b.id);
      if (a.isJoker) return 1;
      if (b.isJoker) return -1;
      final rCmp = a.rank.compareTo(b.rank);
      if (rCmp != 0) return rCmp;
      return a.suit.compareTo(b.suit);
    });
  }

  void setEmote(int seat, String emote) {
    if (seat < 0 || seat >= players.length) return;
    players[seat].emote = emote;
    players[seat].emoteTick++;
  }

  /// Draw 1 card from Stock Pile (الكومة).
  bool drawFromStock(int seat) {
    if (phase != 'draw' || seat != currentTurn) return false;
    if (stock.isEmpty) {
      _recycleDiscardIntoStock();
    }
    if (stock.isEmpty) {
      _finishStalemate();
      return true;
    }
    players[seat].hand.add(stock.removeLast());
    phase = 'play';
    _openedThisTurn = false;
    _pointsMeldedThisTurn = 0;
    statusMsgAr = '${players[seat].name} سحب ورقة من الكومة';
    statusMsgEn = '${players[seat].name} drew from stock';
    return true;
  }

  /// Draw top card from Discard Pile (سحب من الأرض).
  bool drawFromDiscard(int seat) {
    if (phase != 'draw' || seat != currentTurn || discard.isEmpty) return false;
    final top = discard.removeLast();
    players[seat].hand.add(top);
    phase = 'play';
    _openedThisTurn = false;
    _pointsMeldedThisTurn = 0;
    statusMsgAr = '${players[seat].name} سحب ${top.rankLabel}${top.suitSymbol} من الأرض';
    statusMsgEn = '${players[seat].name} took ${top.rankLabel}${top.suitSymbol} from discard';
    return true;
  }

  /// Melds one or more valid groups simultaneously (supports opening threshold
  /// across multiple groups in a single turn OR adding a single meld once open!).
  /// [groupCardIds] is a list of card-ID lists (or a single group).
  String? playMelds(int seat, List<List<int>> groupCardIds) {
    if (phase != 'play' || seat != currentTurn) return 'Not your turn';
    if (groupCardIds.isEmpty) return 'Select cards first';
    final p = players[seat];

    final usedIds = <int>{};
    final built = <HandMeld>[];
    var totalPts = 0;

    for (final ids in groupCardIds) {
      final cards = <HandCard>[];
      for (final cid in ids) {
        if (usedIds.contains(cid)) return 'Duplicate card selection';
        final found = p.hand.where((c) => c.id == cid).toList();
        if (found.isEmpty) return 'Card not in hand';
        cards.add(found.first);
        usedIds.add(cid);
      }
      final m = HandMeldValidator.validateMeld(
        cards,
        id: _meldIdSeq + built.length,
        ownerSeat: seat,
      );
      if (m == null) {
        return 'Invalid meld (needs 3-4 same rank or 3+ consecutive same suit)';
      }
      built.add(m);
      totalPts += m.points;
    }

    final remainingAfter = p.hand.length - usedIds.length;
    final isPureHandAttempt = !p.opened && remainingAfter <= 1;

    // Opening threshold check (51 / 30 / 0) — Pure Hand bypasses or exceeds!
    if (!p.opened && !_openedThisTurn && !isPureHandAttempt) {
      if (totalPts + _pointsMeldedThisTurn < openThreshold) {
        return 'Need at least $openThreshold pts to open (selected: $totalPts)';
      }
    }

    // Commit melds!
    final wasClosedBeforeTurn = !p.opened && !_openedThisTurn;
    for (final m in built) {
      _meldIdSeq++;
      tableMelds.add(m);
    }
    p.hand.removeWhere((c) => usedIds.contains(c.id));
    if (!p.opened) {
      p.opened = true;
      _openedThisTurn = true;
    }
    _pointsMeldedThisTurn += totalPts;

    statusMsgAr = '${p.name} نزّل ${built.length} مجموعة ($totalPts نقطة)';
    statusMsgEn = '${p.name} melded ${built.length} group(s) ($totalPts pts)';

    // If player emptied ALL cards onto the table -> Immediate Win!
    if (p.hand.isEmpty) {
      _finishRound(seat, pureHand: wasClosedBeforeTurn, jokerFinish: false);
    }
    return null;
  }

  /// Lay off 1 card onto an existing table meld (or swap out a Joker!).
  String? layOffCard(int seat, int cardId, int meldId) {
    if (phase != 'play' || seat != currentTurn) return 'Not your turn';
    final p = players[seat];
    if (!p.opened) return 'Open first before adding to table melds';

    final cIdx = p.hand.indexWhere((c) => c.id == cardId);
    final mIdx = tableMelds.indexWhere((m) => m.id == meldId);
    if (cIdx < 0 || mIdx < 0) return 'Card or meld not found';

    final card = p.hand[cIdx];
    final res = HandMeldValidator.tryLayOff(tableMelds[mIdx], card);
    if (res == null) return 'Card does not fit this meld';

    tableMelds[mIdx] = res.updatedMeld;
    p.hand.removeAt(cIdx);
    if (res.swappedJoker != null) {
      p.hand.add(res.swappedJoker!);
      statusMsgAr = '${p.name} بدّل الجوكر من الطاولة!';
      statusMsgEn = '${p.name} swapped a Joker from the table!';
    } else {
      statusMsgAr = '${p.name} أضاف ${card.rankLabel}${card.suitSymbol} على الطاولة';
      statusMsgEn = '${p.name} laid off ${card.rankLabel}${card.suitSymbol}';
    }

    if (p.hand.isEmpty) {
      _finishRound(seat, pureHand: false, jokerFinish: card.isJoker);
    }
    return null;
  }

  /// Discard 1 card to end turn — or close the round if it's your last card!
  bool discardCard(int seat, int cardId) {
    if (phase != 'play' || seat != currentTurn) return false;
    final p = players[seat];
    final idx = p.hand.indexWhere((c) => c.id == cardId);
    if (idx < 0) return false;

    final card = p.hand.removeAt(idx);
    discard.add(card);

    if (p.hand.isEmpty) {
      final isPure = _openedThisTurn && tableMelds.where((m) => m.ownerSeat == seat).isNotEmpty;
      _finishRound(seat, pureHand: isPure, jokerFinish: card.isJoker);
      return true;
    }

    // Advance turn
    currentTurn = (currentTurn + 1) % players.length;
    phase = 'draw';
    _openedThisTurn = false;
    _pointsMeldedThisTurn = 0;
    statusMsgAr = 'دور ${players[currentTurn].name}';
    statusMsgEn = '${players[currentTurn].name}\'s turn';
    return true;
  }

  void _recycleDiscardIntoStock() {
    if (discard.length <= 1) return;
    final top = discard.removeLast();
    stock.addAll(discard);
    discard
      ..clear()
      ..add(top);
    stock.shuffle(_rng);
  }

  void _finishStalemate() {
    // Lowest deadwood wins on stock exhaustion
    var bestSeat = 0;
    var bestPts = 999999;
    for (final p in players) {
      final pts = p.hand.fold<int>(0, (s, c) => s + c.deadwoodPoints);
      if (pts < bestPts) {
        bestPts = pts;
        bestSeat = p.seat;
      }
    }
    _finishRound(bestSeat, pureHand: false, jokerFinish: false);
  }

  void _finishRound(int winnerSeat, {required bool pureHand, required bool jokerFinish}) {
    _winnerSeat = winnerSeat;
    _pureHandWin = pureHand;
    _jokerFinish = jokerFinish;

    final mult = (pureHand ? 2 : 1) * (jokerFinish ? 2 : 1);
    final winnerBonus = pureHand ? -60 : -30;

    for (final p in players) {
      if (p.seat == winnerSeat) {
        p.lastRoundDelta = winnerBonus * (jokerFinish ? 2 : 1);
      } else {
        var raw = p.hand.fold<int>(0, (sum, c) => sum + c.deadwoodPoints);
        if (!p.opened && raw < 100) {
          // Authentic Hand penalty: never opened -> minimum 100 pts (or deadwood if higher)
          raw = math.max(raw, 100);
        }
        p.lastRoundDelta = raw * mult;
      }
      p.totalScore += p.lastRoundDelta;
    }

    phase = roundNumber >= totalRounds ? 'match_over' : 'round_over';
    final winName = players[winnerSeat].name;
    statusMsgAr = pureHand
        ? '🔥 هاند صافي! $winName فاز بالجولة (×$mult)'
        : '🏆 $winName قفّل الجولة!';
    statusMsgEn = pureHand
        ? '🔥 PURE HAND! $winName won the round (×$mult)'
        : '🏆 $winName won the round!';
  }

  /// Smart AI Bot Turn: draws strategically, opens when >= threshold, lays off,
  /// and discards highest ungrouped deadwood (never discarding a Joker unless closing!).
  void runBotTurn() {
    if (phase != 'draw' && phase != 'play') return;
    final p = players[currentTurn];
    if (!p.isBot) return;

    if (phase == 'draw') {
      // Check if top discard immediately helps form/improve a meld
      var takeDiscard = false;
      if (discard.isNotEmpty) {
        final top = discard.last;
        if (top.isJoker) {
          takeDiscard = true;
        } else if (p.opened) {
          for (final tm in tableMelds) {
            if (HandMeldValidator.tryLayOff(tm, top) != null) {
              takeDiscard = true;
              break;
            }
          }
        } else {
          final before = HandMeldValidator.extractGreedyMelds(p.hand)
              .fold<int>(0, (s, m) => s + m.points);
          final after = HandMeldValidator.extractGreedyMelds([...p.hand, top])
              .fold<int>(0, (s, m) => s + m.points);
          if (after >= openThreshold && after > before) {
            takeDiscard = true;
          }
        }
      }
      if (takeDiscard) {
        drawFromDiscard(p.seat);
      } else {
        drawFromStock(p.seat);
      }
    }

    if (phase != 'play') return;

    // Try melding if closed & meets threshold, or if already opened
    final greedy = HandMeldValidator.extractGreedyMelds(p.hand, ownerSeat: p.seat);
    final totalPts = greedy.fold<int>(0, (s, m) => s + m.points);
    if (greedy.isNotEmpty && (p.opened || totalPts >= openThreshold)) {
      // Keep at least 1 card to discard unless we can clear all
      final idsList = greedy.map((m) => m.cards.map((c) => c.id).toList()).toList();
      playMelds(p.seat, idsList);
      if (phase != 'play') return;
    }

    // Try laying off individual cards onto existing table melds
    if (p.opened) {
      var progress = true;
      while (progress && phase == 'play' && p.hand.length > 1) {
        progress = false;
        for (final c in List<HandCard>.from(p.hand)) {
          for (final tm in List<HandMeld>.from(tableMelds)) {
            if (layOffCard(p.seat, c.id, tm.id) == null) {
              progress = true;
              break;
            }
          }
          if (progress || phase != 'play') break;
        }
      }
    }

    if (phase != 'play' || p.hand.isEmpty) return;

    // Discard highest deadwood non-Joker card (or last card if 1 left)
    HandCard toDiscard = p.hand.first;
    var worstScore = -999;
    for (final c in p.hand) {
      if (c.isJoker && p.hand.length > 1) continue;
      final sc = c.deadwoodPoints;
      if (sc > worstScore) {
        worstScore = sc;
        toDiscard = c;
      }
    }
    discardCard(p.seat, toDiscard.id);
  }

  /// Anti-cheat sanitized JSON state tailored specifically for [viewerSeat].
  Map<String, Object?> viewForSeat(int viewerSeat) {
    final safeSeat = viewerSeat.clamp(0, players.length - 1);
    return {
      'phase': phase,
      'round': roundNumber,
      'totalRounds': totalRounds,
      'openThreshold': openThreshold,
      'partnership': partnership,
      'currentTurn': currentTurn,
      'viewerSeat': safeSeat,
      'stockCount': stock.length,
      'topDiscard': discard.isNotEmpty ? discard.last.toJson() : null,
      'discardCount': discard.length,
      'tableMelds': tableMelds.map((m) => m.toJson()).toList(),
      'myHand': players[safeSeat].hand.map((c) => c.toJson()).toList(),
      'winnerSeat': _winnerSeat,
      'pureHandWin': _pureHandWin,
      'jokerFinish': _jokerFinish,
      'statusAr': statusMsgAr,
      'statusEn': statusMsgEn,
      'players': players
          .map((p) => {
                'seat': p.seat,
                'name': p.name,
                'isBot': p.isBot,
                'connected': p.connected,
                'cardCount': p.hand.length,
                'opened': p.opened,
                'score': p.totalScore,
                'lastDelta': p.lastRoundDelta,
                'emote': p.emote,
                'emoteTick': p.emoteTick,
              })
          .toList(),
    };
  }
}
