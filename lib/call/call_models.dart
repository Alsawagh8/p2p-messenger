enum DirectCallPhase { idle, dialing, ringing, connecting, active, ended }

class WaitingCallOffer {
  final String fromId;
  final String fromName;
  final bool isVideo;
  final bool isGroup;
  final String roomId;
  final String groupId;
  final String groupName;
  final Map<String, dynamic> rawPayload;
  final int receivedAtMs;

  const WaitingCallOffer({
    required this.fromId,
    required this.fromName,
    required this.isVideo,
    required this.isGroup,
    this.roomId = '',
    this.groupId = '',
    this.groupName = '',
    required this.rawPayload,
    required this.receivedAtMs,
  });
}

class CallTimingPolicy {
  CallTimingPolicy._();
  static const Duration ringTimeout = Duration(seconds: 45);
  static const int staleSignalThresholdMs = 18000;
  static const int preWarmCooldownMs = 12000;
}
