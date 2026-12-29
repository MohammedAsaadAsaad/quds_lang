import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'hand_audio.dart';
import 'hand_rules.dart';
import 'hand_table_painter.dart';
import 'lan_transport.dart';

/// Complete, interactive 60 FPS Offline LAN / Hotspot & Solo Arab Hand (هاند)
/// Card Table SDUI Widget (`ui.handTable`).
class QudsHandTableWidget extends StatefulWidget {
  const QudsHandTableWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final Future<void> Function(String action, [Map<String, Object?> payload])
      onAction;

  @override
  State<QudsHandTableWidget> createState() => _QudsHandTableWidgetState();
}

class _QudsHandTableWidgetState extends State<QudsHandTableWidget> {
  late HandAudioController _audio;
  final QudsLanTransport _lan = QudsLanTransport(gameId: 'quds_hand_v1');

  // Authoritative engine (owned by Host or Solo mode)
  HandGameEngine? _hostEngine;
  final Map<String, int> _clientSeatMap = <String, int>{};

  // Current view snapshot rendered by BOTH Host (seat 0) and LAN Clients!
  Map<String, Object?>? _view;
  int _mySeat = 0;

  // Lobby & Connection State
  List<LanDiscoveredRoom> _rooms = const [];
  final TextEditingController _ipCtrl = TextEditingController();
  String _connStatus = 'idle'; // idle, hosting, scanning, connecting, connected, failed
  String _bannerToast = '';
  Timer? _toastTimer;
  Timer? _botTimer;

  // Local Card Selection & Multi-Meld Staging (makes reaching 51 pts effortless!)
  final List<int> _selectedIds = <int>[];
  final List<List<int>> _stagedGroups = <List<int>>[];
  bool _sortByRank = false;
  bool _reportedMatchEnd = false;

  bool get _isAr => '${widget.node['lang'] ?? 'ar'}' != 'en';
  String _t(String ar, String en) => _isAr ? ar : en;
  String get _mode => '${widget.node['mode'] ?? 'solo'}';
  String get _playerName {
    final raw = '${widget.node['playerName'] ?? ''}'.trim();
    return raw.isNotEmpty ? raw : _t('لاعب قدس', 'Quds Player');
  }

  String get _roomName {
    final raw = '${widget.node['roomName'] ?? ''}'.trim();
    return raw.isNotEmpty ? raw : _t('ديوانية الهاند', 'Hand Majlis');
  }

  int get _playerCount =>
      ((widget.node['playerCount'] as num?)?.toInt() ?? 4).clamp(2, 4);
  bool get _partnership =>
      widget.node['partnership'] == true && _playerCount == 4;
  int get _openThreshold =>
      ((widget.node['openThreshold'] as num?)?.toInt() ?? 51).clamp(0, 60);
  int get _totalRounds =>
      ((widget.node['totalRounds'] as num?)?.toInt() ?? 5).clamp(1, 9);
  HandTableTheme get _theme =>
      HandTableTheme.resolve('${widget.node['theme'] ?? 'emerald'}');

  @override
  void initState() {
    super.initState();
    _audio = HandAudioController(
      sfxEnabled: widget.node['sfx'] != false,
      hapticsEnabled: widget.node['haptics'] != false,
    );
    _wireTransport();
    _bootMode();
  }

  @override
  void didUpdateWidget(covariant QudsHandTableWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _audio.configure(
      sfx: widget.node['sfx'] != false,
      haptics: widget.node['haptics'] != false,
    );
  }

  void _wireTransport() {
    _lan.onRoomsUpdated = (rooms) {
      if (!mounted) return;
      setState(() => _rooms = rooms);
    };
    _lan.onConnectionChanged = (st) {
      if (!mounted) return;
      setState(() => _connStatus = st);
    };
    _lan.onClientConnected = (cid) {
      // Wait for client's 'hello' with player name
    };
    _lan.onClientDisconnected = (cid) {
      final seat = _clientSeatMap.remove(cid);
      final eng = _hostEngine;
      if (seat != null && eng != null && seat < eng.players.length) {
        eng.players[seat].connected = false;
        eng.players[seat].isBot = true; // Seamless AI Bot takeover on disconnect!
        _lan.currentPlayers =
            eng.players.where((p) => !p.isBot && p.connected).length;
        _syncHostViews();
        _scheduleBotIfNeeded();
      }
    };
    _lan.onHostMessage = _onHostReceived;
    _lan.onClientMessage = _onClientReceived;
  }

  Future<void> _bootMode() async {
    _selectedIds.clear();
    _stagedGroups.clear();
    _reportedMatchEnd = false;

    if (_mode == 'solo') {
      final eng = HandGameEngine(
        playerCount: _playerCount,
        partnership: _partnership,
        openThreshold: _openThreshold,
        totalRounds: _totalRounds,
      );
      eng.players[0].name = _playerName;
      eng.players[0].isBot = false;
      final botNamesAr = ['أبو طارق (بوت)', 'سالم (بوت)', 'كريم (بوت)'];
      final botNamesEn = ['Tariq (AI)', 'Salem (AI)', 'Kareem (AI)'];
      for (var i = 1; i < eng.players.length; i++) {
        eng.players[i].name = _isAr ? botNamesAr[i - 1] : botNamesEn[i - 1];
        eng.players[i].isBot = true;
      }
      _hostEngine = eng;
      _mySeat = 0;
      eng.startRound(resetMatch: true);
      _audio.playDealOrDraw();
      _syncHostViews();
      _scheduleBotIfNeeded();
      return;
    }

    if (_mode == 'host') {
      final eng = HandGameEngine(
        playerCount: _playerCount,
        partnership: _partnership,
        openThreshold: _openThreshold,
        totalRounds: _totalRounds,
      );
      eng.players[0].name = _playerName;
      eng.players[0].isBot = false;
      final botNamesAr = ['أبو طارق (بوت)', 'سالم (بوت)', 'كريم (بوت)'];
      final botNamesEn = ['Tariq (AI)', 'Salem (AI)', 'Kareem (AI)'];
      for (var i = 1; i < eng.players.length; i++) {
        eng.players[i].name = _isAr ? botNamesAr[i - 1] : botNamesEn[i - 1];
        eng.players[i].isBot = true;
      }
      _hostEngine = eng;
      _mySeat = 0;
      _syncHostViews();
      await _lan.startHost(
        hostPlayerName: _playerName,
        title: _roomName,
        maxSeats: _playerCount,
      );
      if (mounted) setState(() {});
      return;
    }

    if (_mode == 'join') {
      setState(() => _connStatus = 'scanning');
      await _lan.startDiscovery();
      final gw = QudsLanTransport.guessHotspotGateway(_lan.localIps);
      if (gw != null && _ipCtrl.text.isEmpty) {
        _ipCtrl.text = gw;
      }
      if (mounted) setState(() {});
    }
  }

  void _onHostReceived(String clientId, Map<String, Object?> msg) {
    final eng = _hostEngine;
    if (eng == null) return;
    final kind = '${msg['kind'] ?? ''}';

    if (kind == 'hello') {
      final pName = '${msg['name'] ?? 'لاعب'}'.trim();
      var assigned = _clientSeatMap[clientId];
      if (assigned == null) {
        // Find first bot/empty seat
        for (var i = 1; i < eng.players.length; i++) {
          if (eng.players[i].isBot) {
            assigned = i;
            break;
          }
        }
      }
      if (assigned == null) {
        _lan.sendToClient(clientId, {'kind': 'rejected', 'reason': 'Room full'});
        return;
      }
      _clientSeatMap[clientId] = assigned;
      eng.players[assigned].name = pName.isEmpty ? 'اللاعب ${assigned + 1}' : pName;
      eng.players[assigned].isBot = false;
      eng.players[assigned].connected = true;
      eng.players[assigned].clientId = clientId;
      _lan.currentPlayers =
          eng.players.where((p) => !p.isBot && p.connected).length;
      _lan.sendToClient(clientId, {
        'kind': 'welcome',
        'seat': assigned,
        'roomName': _roomName,
      });
      _showToast(_t('انضم ${eng.players[assigned].name} إلى الطاولة!',
          '${eng.players[assigned].name} joined the table!'));
      _audio.playMeld();
      _syncHostViews();
      return;
    }

    final seat = _clientSeatMap[clientId];
    if (seat == null) return;

    if (kind == 'action') {
      _executeActionOnHost(seat, msg);
    } else if (kind == 'emote') {
      eng.setEmote(seat, '${msg['text'] ?? '🔥'}');
      _audio.playCardTap();
      _syncHostViews();
    }
  }

  void _onClientReceived(Map<String, Object?> msg) {
    if (!mounted) return;
    final kind = '${msg['kind'] ?? ''}';
    if (kind == 'welcome') {
      setState(() {
        _mySeat = (msg['seat'] as num?)?.toInt() ?? 1;
        _connStatus = 'connected';
      });
      _audio.playMeld();
      return;
    }
    if (kind == 'rejected') {
      _showToast(_t('الغرفة ممتلئة!', 'Room is full!'));
      _lan.stopAll();
      setState(() => _connStatus = 'failed');
      return;
    }
    if (kind == 'error') {
      _audio.playError();
      _showToast('${msg['message'] ?? ''}');
      return;
    }
    if (kind == 'state') {
      final snap = msg['view'];
      if (snap is Map) {
        final next = snap.map((k, v) => MapEntry('$k', v));
        final prevPhase = '${_view?['phase'] ?? ''}';
        final nextPhase = '${next['phase'] ?? ''}';
        setState(() {
          _view = next;
          // Prune selections of cards no longer in hand
          final myIds = _myHandCards().map((c) => c.id).toSet();
          _selectedIds.removeWhere((id) => !myIds.contains(id));
          _stagedGroups.removeWhere((g) => g.any((id) => !myIds.contains(id)));
        });
        if (prevPhase != nextPhase &&
            (nextPhase == 'round_over' || nextPhase == 'match_over')) {
          _audio.playWin();
          _notifyParentRoundStats(next);
        }
      }
    }
  }

  void _executeActionOnHost(int seat, Map<String, Object?> msg) {
    final eng = _hostEngine;
    if (eng == null) return;
    final act = '${msg['act'] ?? ''}';
    String? err;

    switch (act) {
      case 'draw_stock':
        if (eng.drawFromStock(seat)) {
          _audio.playDealOrDraw();
        }
        break;
      case 'draw_discard':
        if (eng.drawFromDiscard(seat)) {
          _audio.playDealOrDraw();
        }
        break;
      case 'meld':
        final rawGroups = (msg['groups'] as List?) ?? const [];
        final groups = rawGroups
            .whereType<List>()
            .map((g) => g.whereType<num>().map((n) => n.toInt()).toList())
            .where((g) => g.isNotEmpty)
            .toList();
        err = eng.playMelds(seat, groups);
        if (err == null) _audio.playMeld();
        break;
      case 'layoff':
        final cid = (msg['cardId'] as num?)?.toInt() ?? -1;
        final mid = (msg['meldId'] as num?)?.toInt() ?? -1;
        err = eng.layOffCard(seat, cid, mid);
        if (err == null) _audio.playMeld();
        break;
      case 'discard':
        final cid = (msg['cardId'] as num?)?.toInt() ?? -1;
        if (eng.discardCard(seat, cid)) {
          _audio.playDiscard();
        }
        break;
      case 'sort':
        final byRank = msg['byRank'] == true;
        if (byRank) {
          eng.sortHandByRank(seat);
        } else {
          eng.sortHandBySuit(seat);
        }
        break;
      case 'next_round':
        if (seat == 0 && eng.phase == 'round_over') {
          eng.startRound(resetMatch: false);
          _audio.playDealOrDraw();
        } else if (seat == 0 && eng.phase == 'match_over') {
          _reportedMatchEnd = false;
          eng.startRound(resetMatch: true);
          _audio.playDealOrDraw();
        }
        break;
    }

    if (err != null) {
      if (seat == _mySeat) {
        _audio.playError();
        _showToast(err);
      } else {
        final cid = eng.players[seat].clientId;
        if (cid.isNotEmpty) {
          _lan.sendToClient(cid, {'kind': 'error', 'message': err});
        }
      }
      return;
    }

    if (seat == _mySeat) {
      _selectedIds.clear();
      _stagedGroups.clear();
    }
    _syncHostViews();
    if (eng.isRoundOver) {
      _audio.playWin();
      _notifyParentRoundStats(eng.viewForSeat(_mySeat));
    } else {
      _scheduleBotIfNeeded();
    }
  }

  void _syncHostViews() {
    final eng = _hostEngine;
    if (eng == null) return;
    final myView = eng.viewForSeat(_mySeat);
    if (mounted) {
      setState(() => _view = myView);
    }
    for (final entry in _clientSeatMap.entries) {
      _lan.sendToClient(entry.key, {
        'kind': 'state',
        'view': eng.viewForSeat(entry.value),
      });
    }
  }

  void _scheduleBotIfNeeded() {
    _botTimer?.cancel();
    final eng = _hostEngine;
    if (eng == null || (eng.phase != 'draw' && eng.phase != 'play')) return;
    if (!eng.players[eng.currentTurn].isBot) return;

    _botTimer = Timer(const Duration(milliseconds: 780), () {
      if (!mounted || _hostEngine == null) return;
      _hostEngine!.runBotTurn();
      _audio.playDiscard();
      _syncHostViews();
      if (_hostEngine!.isRoundOver) {
        _audio.playWin();
        _notifyParentRoundStats(_hostEngine!.viewForSeat(_mySeat));
      } else {
        _scheduleBotIfNeeded();
      }
    });
  }

  void _dispatchPlayerAction(Map<String, Object?> payload) {
    if (_hostEngine != null) {
      _executeActionOnHost(_mySeat, payload);
    } else {
      _lan.sendToHost({'kind': 'action', ...payload});
    }
  }

  void _sendEmote(String emote) {
    _audio.playCardTap();
    if (_hostEngine != null) {
      _hostEngine!.setEmote(_mySeat, emote);
      _syncHostViews();
    } else {
      _lan.sendToHost({'kind': 'emote', 'text': emote});
    }
  }

  void _notifyParentRoundStats(Map<String, Object?> v) {
    final action = '${widget.node['onEvent'] ?? ''}'.trim();
    if (action.isEmpty) return;
    final phase = '${v['phase'] ?? ''}';
    final winSeat = (v['winnerSeat'] as num?)?.toInt() ?? -1;
    final iWon = winSeat == _mySeat;
    if (phase == 'match_over' && !_reportedMatchEnd) {
      _reportedMatchEnd = true;
      widget.onAction(action, {
        'event': 'match_finished',
        'won': iWon,
        'pureHand': v['pureHandWin'] == true,
        'round': v['round'] ?? 1,
      });
    } else if (phase == 'round_over') {
      widget.onAction(action, {
        'event': 'round_finished',
        'won': iWon,
        'pureHand': v['pureHandWin'] == true,
        'round': v['round'] ?? 1,
      });
    }
  }

  void _showToast(String msg) {
    if (!mounted) return;
    _toastTimer?.cancel();
    setState(() => _bannerToast = msg);
    _toastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _bannerToast = '');
    });
  }

  List<HandCard> _myHandCards() {
    final raw = (_view?['myHand'] as List?) ?? const [];
    return raw.whereType<Map>().map(HandCard.fromJson).toList();
  }

  List<HandMeld> _tableMelds() {
    final raw = (_view?['tableMelds'] as List?) ?? const [];
    return raw.whereType<Map>().map(HandMeld.fromJson).toList();
  }

  List<Map<Object?, Object?>> _playersList() {
    final raw = (_view?['players'] as List?) ?? const [];
    return raw.whereType<Map>().toList();
  }

  Future<void> _connectManual(String rawAddr) async {
    var ip = rawAddr.trim();
    var port = _lan.defaultWsPort;
    if (ip.contains(':')) {
      final parts = ip.split(':');
      ip = parts[0].trim();
      port = int.tryParse(parts[1].trim()) ?? port;
    }
    if (ip.isEmpty) {
      _showToast(_t('أدخل عنوان IP الخاص بالمضيف', 'Enter Host IP address'));
      return;
    }
    setState(() => _connStatus = 'connecting');
    final ok = await _lan.connectToHost(ip, port: port);
    if (ok) {
      _lan.sendToHost({'kind': 'hello', 'name': _playerName});
    } else {
      _audio.playError();
      _showToast(_t('تعذّر الاتصال بـ $ip:$port', 'Could not reach $ip:$port'));
      await _lan.startDiscovery();
    }
  }

  Future<void> _quickHotspotConnect() async {
    final ips = await QudsLanTransport.detectLocalIpv4Addresses();
    final gw = QudsLanTransport.guessHotspotGateway(ips) ?? '192.168.43.1';
    _ipCtrl.text = gw;
    await _connectManual(gw);
  }

  void _handleSmartHint() {
    final hand = _myHandCards();
    final stagedSet = _stagedGroups.expand((e) => e).toSet();
    final avail = hand.where((c) => !stagedSet.contains(c.id)).toList();
    final best = HandMeldValidator.findBestMeld(avail);
    if (best != null) {
      _audio.playCardTap();
      setState(() {
        _selectedIds
          ..clear()
          ..addAll(best.map((c) => c.id));
      });
      final m = HandMeldValidator.validateMeld(best);
      _showToast(_t(
        'تم تحديد ${m?.type == 'run' ? 'سيريا' : 'مجموعة'} (${m?.points ?? 0} نقطة)!',
        'Highlighted ${m?.type == 'run' ? 'Run' : 'Set'} (${m?.points ?? 0} pts)!',
      ));
    } else {
      _audio.playError();
      _showToast(_t('لا توجد مجموعة جاهزة في يدك حالياً', 'No complete meld in hand yet'));
    }
  }

  void _handleStageGroup() {
    final hand = _myHandCards();
    final selCards = hand.where((c) => _selectedIds.contains(c.id)).toList();
    final valid = HandMeldValidator.validateMeld(selCards);
    if (valid == null) {
      _audio.playError();
      _showToast(_t('اختر 3+ أوراق متسلسلة أو متشابهة أولاً',
          'Select a valid Set (3-4) or Run (3+) first'));
      return;
    }
    _audio.playCardTap();
    setState(() {
      _stagedGroups.add(List<int>.from(_selectedIds));
      _selectedIds.clear();
    });
  }

  void _handleCommitMeld() {
    final groups = <List<int>>[..._stagedGroups];
    if (_selectedIds.isNotEmpty) {
      groups.add(List<int>.from(_selectedIds));
    }
    if (groups.isEmpty) {
      _audio.playError();
      _showToast(_t('اختر أوراق المجموعة أولاً', 'Select cards to meld first'));
      return;
    }
    _dispatchPlayerAction({'act': 'meld', 'groups': groups});
  }

  void _handleDiscard() {
    if (_selectedIds.length != 1) {
      _audio.playError();
      _showToast(_t('اختر ورقة واحدة فقط للرمي', 'Select exactly 1 card to discard'));
      return;
    }
    _dispatchPlayerAction({'act': 'discard', 'cardId': _selectedIds.first});
  }

  void _handleExit() {
    _botTimer?.cancel();
    _lan.stopAll();
    final action = '${widget.node['onEvent'] ?? ''}'.trim();
    if (action.isNotEmpty) {
      widget.onAction(action, {'event': 'exit_table'});
    }
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _toastTimer?.cancel();
    _ipCtrl.dispose();
    _lan.stopAll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = _theme;
    final phase = '${_view?['phase'] ?? 'lobby'}';

    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          painter: HandFeltBackgroundPainter(theme: theme),
        ),
        if (_mode == 'host' && phase == 'lobby')
          _buildHostLobby(theme)
        else if (_mode == 'join' && (_view == null || phase == 'lobby'))
          _buildJoinLobby(theme)
        else
          _buildActiveTable(theme),

        if (_bannerToast.isNotEmpty)
          Positioned(
            top: 46,
            left: 14,
            right: 14,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xE6061A13),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.goldAccent, width: 1.2),
                  ),
                  child: Text(
                    _bannerToast,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFFEF3C7),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildHostLobby(HandTableTheme theme) {
    final players = _playersList();
    final ipText = '${_lan.hostIp}:${_lan.hostPort}';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _miniBtn(_t('خروج', 'Exit'), const Color(0xFF334155), Colors.white, _handleExit),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _t('استضافة غرفة هاند (LAN / Hotspot)', 'Host Hand Room (LAN / Hotspot)'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.goldAccent,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Live Host Address & Hotspot Instructions Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xCC061811),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.goldAccent.withValues(alpha: 0.7)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.wifi_tethering_rounded, color: theme.goldAccent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _roomName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _t('مباشر ●', 'LIVE ●'),
                        style: const TextStyle(
                          color: Color(0xFF022C22),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: ipText));
                    _showToast(_t('تم نسخ عنوان الغرفة: $ipText', 'Copied room address: $ipText'));
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B291E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF34D399)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _t('عنوان المضيف (IP:Port):', 'Host Address (IP:Port):'),
                                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                ipText,
                                style: const TextStyle(
                                  color: Color(0xFFFEF08A),
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.copy_rounded, color: Color(0xFF34D399), size: 20),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _t(
                    'شغّل نقطة الاتصال (Hotspot) أو اتصل بنفس شبكة Wi-Fi — سيظهر اسم غرفتك تلقائياً لدى الأجهزة الأخرى بدون إنترنت!',
                    'Turn on Mobile Hotspot or share Wi-Fi — friends will auto-discover your room offline!',
                  ),
                  style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          Text(
            _t('المقاعد على الطاولة (${players.length} لاعبين)', 'Table Seats (${players.length} Players)'),
            style: const TextStyle(
              color: Color(0xFFA7F3D0),
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),

          ...players.map((p) {
            final isBot = p['isBot'] == true;
            final seat = (p['seat'] as num?)?.toInt() ?? 0;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xBB071C14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isBot ? const Color(0xFF334155) : const Color(0xFF10B981),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    seat == 0
                        ? Icons.stars_rounded
                        : (isBot ? Icons.smart_toy_rounded : Icons.smartphone_rounded),
                    color: seat == 0
                        ? theme.goldAccent
                        : (isBot ? const Color(0xFF94A3B8) : const Color(0xFF34D399)),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${p['name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    seat == 0
                        ? _t('المضيف', 'Host')
                        : (isBot
                            ? _t('سيكمل كبوت ذكي', 'AI Bot Fill')
                            : _t('متصل LAN ✓', 'LAN Joined ✓')),
                    style: TextStyle(
                      color: isBot ? const Color(0xFF94A3B8) : const Color(0xFF34D399),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: const Color(0xFF022C22),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () {
              final eng = _hostEngine;
              if (eng == null) return;
              eng.startRound(resetMatch: true);
              _audio.playDealOrDraw();
              _syncHostViews();
              _scheduleBotIfNeeded();
            },
            icon: const Icon(Icons.play_arrow_rounded, size: 24),
            label: Text(
              _t('ابدأ لعبة الهاند الآن', 'START HAND MATCH NOW'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJoinLobby(HandTableTheme theme) {
    final waitingInRoom = _connStatus == 'connected' && _view != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _miniBtn(_t('خروج', 'Exit'), const Color(0xFF334155), Colors.white, _handleExit),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _t('الانضمام لغرفة محلية (LAN / Hotspot)', 'Join LAN / Hotspot Room'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.goldAccent,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (waitingInRoom) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xCC061811),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF10B981), width: 1.5),
              ),
              child: Column(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 38),
                  const SizedBox(height: 8),
                  Text(
                    _t('تم الاتصال بالمضيف بنجاح! (مقعدك #${_mySeat + 1})',
                        'Connected to Host! (Seat #${_mySeat + 1})'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _t('بانتظار ضغط المضيف على "ابدأ اللعب"...',
                        'Waiting for Host to start the round...'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                  ),
                ],
              ),
            ),
          ] else ...[
            // Hotspot 1-Tap Quick Connect
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.goldAccent,
                foregroundColor: const Color(0xFF1F1604),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              onPressed: _quickHotspotConnect,
              icon: const Icon(Icons.wifi_find_rounded),
              label: Text(
                _t('اتصال سريع بهوتسبوت المضيف (تلقائي)', 'Quick-Connect to Hotspot Host (.1)'),
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(height: 12),

            // Auto-Discovered LAN Rooms
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xCC061811),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF1E3A2F)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.radar_rounded, color: Color(0xFF34D399), size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _t('الغرف المكتشفة على الشبكة (${_rooms.length})',
                              'Discovered LAN Rooms (${_rooms.length})'),
                          style: const TextStyle(
                            color: Color(0xFFA7F3D0),
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_rooms.isEmpty)
                    Text(
                      _t('جارٍ البحث تلقائياً عن أي جهاز مضيف على نفس الشبكة أو الهوتسبوت...',
                          'Scanning Wi-Fi / Hotspot for active Hand host rooms...'),
                      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                    )
                  else
                    ..._rooms.map((r) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0C261C),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF10B981)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.roomName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      '${r.hostName} · ${r.address} · ${r.players}/${r.maxPlayers}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFF94A3B8),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _miniBtn(
                                _t('انضم', 'Join'),
                                const Color(0xFF10B981),
                                const Color(0xFF022C22),
                                () => _connectManual(r.address),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),

            const SizedBox(height: 12),
            // Manual IP Fallback
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xCC061811),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF1E3A2F)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _t('أو أدخل IP المضيف يدوياً', 'Or Enter Host IP Manually'),
                    style: const TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ipCtrl,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: '192.168.43.1',
                            hintStyle: const TextStyle(color: Color(0xFF64748B)),
                            isDense: true,
                            filled: true,
                            fillColor: const Color(0xFF0B2219),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFF10B981)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _miniBtn(
                        _connStatus == 'connecting'
                            ? '...'
                            : _t('اتصال', 'Connect'),
                        const Color(0xFF0EA5E9),
                        Colors.white,
                        () => _connectManual(_ipCtrl.text),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveTable(HandTableTheme theme) {
    final v = _view!;
    final phase = '${v['phase'] ?? 'draw'}';
    final curTurn = (v['currentTurn'] as num?)?.toInt() ?? 0;
    final myTurn = curTurn == _mySeat;
    final round = (v['round'] as num?)?.toInt() ?? 1;
    final totalRounds = (v['totalRounds'] as num?)?.toInt() ?? 5;
    final openThr = (v['openThreshold'] as num?)?.toInt() ?? 51;
    final stockCount = (v['stockCount'] as num?)?.toInt() ?? 0;
    final topDiscardMap = v['topDiscard'];
    final topDiscard = topDiscardMap is Map ? HandCard.fromJson(topDiscardMap) : null;
    final players = _playersList();
    final melds = _tableMelds();
    final myHand = _myHandCards();
    final myPlayer = _mySeat < players.length ? players[_mySeat] : null;
    final amOpened = myPlayer?['opened'] == true;

    // Validate live selection & staged points
    final selCards = myHand.where((c) => _selectedIds.contains(c.id)).toList();
    final selMeld = HandMeldValidator.validateMeld(selCards);
    final stagedPts = _stagedGroups.fold<int>(0, (sum, g) {
      final gc = myHand.where((c) => g.contains(c.id)).toList();
      return sum + (HandMeldValidator.validateMeld(gc)?.points ?? 0);
    });
    final totalReadyPts = stagedPts + (selMeld?.points ?? 0);
    final stagedIdSet = _stagedGroups.expand((e) => e).toSet();

    final opponents = players
        .where((p) => ((p['seat'] as num?)?.toInt() ?? -1) != _mySeat)
        .toList();

    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            // 1. Compact Top HUD Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: const BoxDecoration(
                color: Color(0xCC04120C),
                border: Border(bottom: BorderSide(color: Color(0x44EAB308))),
              ),
              child: Row(
                children: [
                  _miniBtn(_t('خروج', 'Exit'), const Color(0xFF1E293B), Colors.white, _handleExit),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _t(
                        'جولة $round/$totalRounds · نزول $openThr · ${v['statusAr'] ?? ''}',
                        'R$round/$totalRounds · Open $openThr · ${v['statusEn'] ?? ''}',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFFEF3C7),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (final em in const ['🔥', '👏', '😅', '⏳'])
                    GestureDetector(
                      onTap: () => _sendEmote(em),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(em, style: const TextStyle(fontSize: 15)),
                      ),
                    ),
                ],
              ),
            ),

            // 2. Opponents Strip around the Table
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Row(
                children: opponents.map((op) {
                  final seat = (op['seat'] as num?)?.toInt() ?? 0;
                  final active = seat == curTurn && (phase == 'draw' || phase == 'play');
                  final opened = op['opened'] == true;
                  final emote = '${op['emote'] ?? ''}';
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xDD113A2A)
                            : const Color(0xAA061811),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: active ? theme.goldAccent : const Color(0xFF1E3A2F),
                          width: active ? 1.8 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${op['name'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: active ? theme.goldAccent : Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (emote.isNotEmpty)
                                Text(emote, style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '🃏 ${op['cardCount'] ?? 0}',
                                style: const TextStyle(
                                  color: Color(0xFFCBD5E1),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${opened ? '✓ ' : ''}${op['score'] ?? 0}',
                                style: TextStyle(
                                  color: opened
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFFFACC15),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            // 3. Center Royal Felt Arena: Stock + Discard + Table Melds
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  children: [
                    // Stock & Discard Piles Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Stock Pile (الكومة)
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            HandCardTile(
                              theme: theme,
                              faceDown: true,
                              width: 54,
                              height: 76,
                              highlightGlow: myTurn && phase == 'draw',
                              onTap: myTurn && phase == 'draw'
                                  ? () => _dispatchPlayerAction({'act': 'draw_stock'})
                                  : null,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _t('الكومة ($stockCount)', 'Stock ($stockCount)'),
                              style: TextStyle(
                                color: myTurn && phase == 'draw'
                                    ? theme.goldAccent
                                    : const Color(0xFFCBD5E1),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 24),
                        // Discard Pile (الأرض)
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            topDiscard != null
                                ? HandCardTile(
                                    card: topDiscard,
                                    theme: theme,
                                    width: 54,
                                    height: 76,
                                    highlightGlow: (myTurn && phase == 'draw') ||
                                        (myTurn &&
                                            phase == 'play' &&
                                            _selectedIds.length == 1),
                                    onTap: () {
                                      if (myTurn && phase == 'draw') {
                                        _dispatchPlayerAction({'act': 'draw_discard'});
                                      } else if (myTurn &&
                                          phase == 'play' &&
                                          _selectedIds.length == 1) {
                                        _handleDiscard();
                                      }
                                    },
                                  )
                                : GestureDetector(
                                    onTap: () {
                                      if (myTurn &&
                                          phase == 'play' &&
                                          _selectedIds.length == 1) {
                                        _handleDiscard();
                                      }
                                    },
                                    child: Container(
                                      width: 54,
                                      height: 76,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: theme.goldAccent.withValues(alpha: 0.45),
                                          width: 1.5,
                                        ),
                                        color: const Color(0x33000000),
                                      ),
                                      child: Center(
                                        child: Text(
                                          _t('الأرض', 'Discard'),
                                          style: const TextStyle(
                                            color: Color(0xFF94A3B8),
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                            const SizedBox(height: 3),
                            Text(
                              myTurn && phase == 'play' && _selectedIds.length == 1
                                  ? _t('اضغط للرمي ↓', 'Tap to Discard ↓')
                                  : _t('الأرض', 'Discard'),
                              style: TextStyle(
                                color: myTurn && phase == 'play' && _selectedIds.length == 1
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFFCBD5E1),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Table Melds Area (المجموعات النازلة على الطاولة)
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0x33000000),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.goldAccent.withValues(alpha: 0.22),
                          ),
                        ),
                        child: melds.isEmpty
                            ? Center(
                                child: Text(
                                  myTurn && phase == 'draw'
                                      ? _t('دورك! اسحب ورقة من الكومة أو الأرض',
                                          'Your Turn! Draw from Stock or Discard')
                                      : _t('المجموعات النازلة ستظهر هنا',
                                          'Table melds will appear here'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xAAFEF3C7),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            : SingleChildScrollView(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: melds.map((m) {
                                    final canTapLayOff = myTurn &&
                                        phase == 'play' &&
                                        amOpened &&
                                        _selectedIds.length == 1;
                                    return GestureDetector(
                                      onTap: canTapLayOff
                                          ? () => _dispatchPlayerAction({
                                                'act': 'layoff',
                                                'cardId': _selectedIds.first,
                                                'meldId': m.id,
                                              })
                                          : null,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: canTapLayOff
                                              ? const Color(0x4410B981)
                                              : const Color(0x44000000),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: canTapLayOff
                                                ? const Color(0xFF34D399)
                                                : theme.goldAccent.withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: m.cards
                                              .map((c) => Padding(
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 1),
                                                    child: HandCardTile(
                                                      card: c,
                                                      theme: theme,
                                                      width: 34,
                                                      height: 48,
                                                    ),
                                                  ))
                                              .toList(),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Bottom Private Hand Tray + Tactical Controls
            Container(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              decoration: BoxDecoration(
                color: const Color(0xDD04140E),
                border: Border(
                  top: BorderSide(
                    color: myTurn ? theme.goldAccent : const Color(0x4410B981),
                    width: myTurn ? 1.8 : 1.0,
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Turn indicator + Live Meld Points Validator Pill
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          myTurn
                              ? (phase == 'draw'
                                  ? _t('★ دورك — اسحب ورقة الآن', '★ YOUR TURN — DRAW A CARD')
                                  : _t('★ دورك — نزّل أو ارمِ ورقة', '★ YOUR TURN — MELD OR DISCARD'))
                              : _t('بانتظار دورك · نقاطك: ${myPlayer?['score'] ?? 0}',
                                  'Waiting · Your Score: ${myPlayer?['score'] ?? 0}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: myTurn ? theme.goldAccent : const Color(0xFF94A3B8),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (totalReadyPts > 0 || _stagedGroups.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: (!amOpened && totalReadyPts < openThr)
                                ? const Color(0xFF92400E)
                                : const Color(0xFF059669),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _t(
                              'مجهّز: $totalReadyPts نقطة${_stagedGroups.isNotEmpty ? ' (${_stagedGroups.length}+)' : ''}',
                              'Ready: $totalReadyPts pts',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Fanned Scrollable Private Hand (14–15 cards)
                  SizedBox(
                    height: 86,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: myHand.map((c) {
                          final isSel = _selectedIds.contains(c.id);
                          final isStaged = stagedIdSet.contains(c.id);
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: HandCardTile(
                              card: c,
                              theme: theme,
                              width: 48,
                              height: 70,
                              selected: isSel,
                              staged: isStaged,
                              onTap: () {
                                if (isStaged) {
                                  // Unstage the group containing this card
                                  _audio.playCardTap();
                                  setState(() {
                                    _stagedGroups.removeWhere((g) => g.contains(c.id));
                                  });
                                  return;
                                }
                                _audio.playCardTap();
                                setState(() {
                                  if (isSel) {
                                    _selectedIds.remove(c.id);
                                  } else {
                                    _selectedIds.add(c.id);
                                  }
                                });
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Action Buttons Row (Zero-overflow Wrap/Row)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _miniBtn(
                          _sortByRank
                              ? _t('فرز: لون', 'Sort: Suit')
                              : _t('فرز: رقم', 'Sort: Rank'),
                          const Color(0xFF1E293B),
                          Colors.white,
                          () {
                            _sortByRank = !_sortByRank;
                            _dispatchPlayerAction(
                                {'act': 'sort', 'byRank': _sortByRank});
                          },
                        ),
                        const SizedBox(width: 6),
                        _miniBtn(
                          _t('تلميح 💡', 'Hint 💡'),
                          const Color(0xFF0F766E),
                          Colors.white,
                          _handleSmartHint,
                        ),
                        if (myTurn && phase == 'play') ...[
                          const SizedBox(width: 6),
                          _miniBtn(
                            _t('+ جهّز', '+ Stage'),
                            const Color(0xFF0284C7),
                            Colors.white,
                            _handleStageGroup,
                          ),
                          const SizedBox(width: 6),
                          _miniBtn(
                            _t('نزّل ✓', 'Meld ✓'),
                            const Color(0xFF10B981),
                            const Color(0xFF022C22),
                            _handleCommitMeld,
                          ),
                          const SizedBox(width: 6),
                          _miniBtn(
                            _t('ارمِ ↑', 'Discard ↑'),
                            const Color(0xFFD97706),
                            Colors.white,
                            _handleDiscard,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // 5. Round-Over / Match-Over Scoreboard Modal Overlay
        if (phase == 'round_over' || phase == 'match_over')
          Container(
            color: const Color(0xCC020B08),
            child: Center(
              child: Container(
                margin: const EdgeInsets.all(18),
                padding: const EdgeInsets.all(16),
                constraints: const BoxConstraints(maxWidth: 380),
                decoration: BoxDecoration(
                  color: const Color(0xFF071E15),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: theme.goldAccent, width: 1.8),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      phase == 'match_over'
                          ? _t('🏆 انتهت المباراة!', '🏆 MATCH FINISHED!')
                          : _t('🎉 نهاية الجولة $round', '🎉 ROUND $round COMPLETE'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.goldAccent,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isAr ? '${v['statusAr'] ?? ''}' : '${v['statusEn'] ?? ''}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    ...players.map((p) {
                      final delta = (p['lastDelta'] as num?)?.toInt() ?? 0;
                      final tot = (p['score'] as num?)?.toInt() ?? 0;
                      final isWin = (p['seat'] as num?)?.toInt() ==
                          (v['winnerSeat'] as num?)?.toInt();
                      return Container(
                        margin: const EdgeInsets.only(bottom: 5),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: isWin
                              ? const Color(0x4410B981)
                              : const Color(0x55000000),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isWin
                                ? const Color(0xFF34D399)
                                : const Color(0xFF1E3A2F),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${isWin ? '👑 ' : ''}${p['name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Text(
                              delta >= 0 ? '+$delta' : '$delta',
                              style: TextStyle(
                                color: delta < 0
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFFF87171),
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '$tot',
                              style: TextStyle(
                                color: theme.goldAccent,
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _miniBtn(
                          _t('خروج', 'Menu'),
                          const Color(0xFF334155),
                          Colors.white,
                          _handleExit,
                        ),
                        if (_mySeat == 0) ...[
                          const SizedBox(width: 10),
                          _miniBtn(
                            phase == 'match_over'
                                ? _t('مباراة جديدة ▶', 'New Match ▶')
                                : _t('الجولة التالية ▶', 'Next Round ▶'),
                            const Color(0xFF10B981),
                            const Color(0xFF022C22),
                            () => _dispatchPlayerAction({'act': 'next_round'}),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _miniBtn(String label, Color bg, Color fg, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: fg,
            fontSize: 11.8,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
