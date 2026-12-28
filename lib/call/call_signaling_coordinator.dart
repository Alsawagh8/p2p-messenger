import 'call_models.dart';

class CallSignalingCoordinator {
  final Set<String> _ackedPeerIds = <String>{};
  final Set<String> _declinedRoomIds = <String>{};
  final Map<String, int> _lastPreWarmMs = <String, int>{};

  void resetSessionAcks() => _ackedPeerIds.clear();

  void recordRingAck(String peerId) {
    if (peerId.isNotEmpty) _ackedPeerIds.add(peerId);
  }

  bool hasRingAck(String peerId) => _ackedPeerIds.contains(peerId);

  bool isSignalStale(Map<String, dynamic> data) {
    final sentMs = int.tryParse('${data['sentMs'] ?? 0}') ?? 0;
    if (sentMs <= 0) return false;
    return (DateTime.now().millisecondsSinceEpoch - sentMs) >
        CallTimingPolicy.staleSignalThresholdMs;
  }

  bool isRoomDeclined(String roomId) =>
      roomId.isNotEmpty && _declinedRoomIds.contains(roomId);

  void markRoomDeclined(String roomId) {
    if (roomId.isEmpty) return;
    _declinedRoomIds.add(roomId);
    if (_declinedRoomIds.length > 60) {
      _declinedRoomIds.remove(_declinedRoomIds.first);
    }
  }

  void preWarmPeers(Iterable<String> peerIds, void Function(String peerId) wakeFn) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final id in peerIds) {
      if (id.isEmpty) continue;
      final prev = _lastPreWarmMs[id] ?? 0;
      if (now - prev >= CallTimingPolicy.preWarmCooldownMs) {
        _lastPreWarmMs[id] = now;
        try {
          wakeFn(id);
        } catch (_) {}
      }
    }
  }
}
