/// Pure-Dart Realtime Hub supporting Rooms/Groups, User Presence, targeted
/// user delivery, and room broadcasts over WebSockets & SSE.
library;

import 'dart:async';
import 'dart:convert';

import 'web_types.dart';

/// Represents a connected real-time client managed by [QudsRealtimeHub].
class QudsHubConnection {
  QudsHubConnection({
    required this.connectionId,
    required this.sendFn,
    this.userId,
    Map<String, Object?> metadata = const {},
  }) : metadata = Map<String, Object?>.from(metadata);

  final String connectionId;
  final void Function(String encodedFrame) sendFn;
  String? userId;
  final Map<String, Object?> metadata;
  final Set<String> rooms = {};
  bool _closed = false;

  bool get isOpen => !_closed;

  void sendEvent(String event, Object? data, {String? room}) {
    if (_closed) return;
    final frame = jsonEncode({
      'event': event,
      if (room != null) 'room': room,
      'data': data,
      'ts': DateTime.now().toUtc().toIso8601String(),
    });
    sendFn(frame);
  }

  void markClosed() {
    _closed = true;
  }
}

/// Manages real-time connections, room memberships, user-to-connection mapping,
/// and targeted / group broadcasts.
class QudsRealtimeHub {
  QudsRealtimeHub({this.eventBus});

  final QudsWebEventBus? eventBus;
  final Map<String, QudsHubConnection> _connections = {};
  final Map<String, Set<String>> _rooms = {};
  final Map<String, Set<String>> _userConnections = {};
  int _seq = 0;

  /// Registers a live client connection and returns its [QudsHubConnection].
  QudsHubConnection connect(
    void Function(String encodedFrame) sendFn, {
    String? connectionId,
    String? userId,
    Map<String, Object?> metadata = const {},
  }) {
    final id = connectionId ?? 'conn_${++_seq}';
    final conn = QudsHubConnection(
      connectionId: id,
      sendFn: sendFn,
      userId: userId,
      metadata: metadata,
    );
    _connections[id] = conn;
    if (userId != null && userId.isNotEmpty) {
      _userConnections.putIfAbsent(userId, () => {}).add(id);
    }
    return conn;
  }

  /// Associates an existing [connectionId] with [userId] (e.g., after JWT auth).
  void bindUser(String connectionId, String userId) {
    final conn = _connections[connectionId];
    if (conn == null) return;
    if (conn.userId != null && conn.userId!.isNotEmpty) {
      _userConnections[conn.userId!]?.remove(connectionId);
    }
    conn.userId = userId;
    if (userId.isNotEmpty) {
      _userConnections.putIfAbsent(userId, () => {}).add(connectionId);
    }
  }

  /// Adds [connectionId] to [room].
  bool join(String connectionId, String room) {
    final conn = _connections[connectionId];
    if (conn == null || room.trim().isEmpty) return false;
    final r = room.trim();
    conn.rooms.add(r);
    _rooms.putIfAbsent(r, () => {}).add(connectionId);
    return true;
  }

  /// Removes [connectionId] from [room].
  bool leave(String connectionId, String room) {
    final conn = _connections[connectionId];
    if (conn == null) return false;
    final r = room.trim();
    conn.rooms.remove(r);
    final set = _rooms[r];
    final removed = set?.remove(connectionId) ?? false;
    if (set != null && set.isEmpty) _rooms.remove(r);
    return removed;
  }

  /// Cleans up all room and user memberships when a connection closes.
  void disconnect(String connectionId) {
    final conn = _connections.remove(connectionId);
    if (conn == null) return;
    conn.markClosed();
    for (final room in conn.rooms.toList()) {
      final set = _rooms[room];
      set?.remove(connectionId);
      if (set != null && set.isEmpty) _rooms.remove(room);
    }
    conn.rooms.clear();
    if (conn.userId != null) {
      final uSet = _userConnections[conn.userId!];
      uSet?.remove(connectionId);
      if (uSet != null && uSet.isEmpty) _userConnections.remove(conn.userId!);
    }
  }

  /// Broadcasts [event] + [data] to every connection in [room] (optionally
  /// skipping [exceptConnectionId]) and forwards to [eventBus] when attached.
  int broadcast(
    String room,
    String event,
    Object? data, {
    String? exceptConnectionId,
  }) {
    final r = room.trim();
    final ids = _rooms[r];
    var delivered = 0;
    if (ids != null) {
      for (final id in ids.toList()) {
        if (id == exceptConnectionId) continue;
        final conn = _connections[id];
        if (conn != null && conn.isOpen) {
          conn.sendEvent(event, data, room: r);
          delivered++;
        }
      }
    }
    if (eventBus != null) {
      delivered += eventBus!.publish(r, event, data);
    }
    return delivered;
  }

  /// Sends [event] + [data] to every active connection bound to [userId].
  int sendToUser(String userId, String event, Object? data) {
    final ids = _userConnections[userId];
    if (ids == null || ids.isEmpty) return 0;
    var delivered = 0;
    for (final id in ids.toList()) {
      final conn = _connections[id];
      if (conn != null && conn.isOpen) {
        conn.sendEvent(event, data);
        delivered++;
      }
    }
    return delivered;
  }

  /// Broadcasts [event] + [data] to every connected client on the hub.
  int broadcastAll(String event, Object? data) {
    var delivered = 0;
    for (final conn in _connections.values.toList()) {
      if (conn.isOpen) {
        conn.sendEvent(event, data);
        delivered++;
      }
    }
    return delivered;
  }

  List<String> rooms() => _rooms.keys.toList()..sort();

  /// Lists presence info for all members currently in [room].
  List<Map<String, Object?>> members(String room) {
    final ids = _rooms[room.trim()];
    if (ids == null) return const [];
    return [
      for (final id in ids)
        if (_connections[id] != null)
          {
            'connectionId': id,
            if (_connections[id]!.userId != null)
              'userId': _connections[id]!.userId,
            'metadata': _connections[id]!.metadata,
          },
    ];
  }

  int get connectionCount => _connections.length;

  Future<void> closeAll() async {
    for (final id in _connections.keys.toList()) {
      disconnect(id);
    }
  }
}
