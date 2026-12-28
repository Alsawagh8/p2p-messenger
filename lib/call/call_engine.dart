import 'dart:async';
import 'package:flutter/foundation.dart';
import 'call_models.dart';
import 'call_native_bridge.dart';
import 'call_signaling_coordinator.dart';

export 'call_models.dart';
export 'call_native_bridge.dart';
export 'call_signaling_coordinator.dart';
export 'call_waiting_banner.dart';

class DirectCallEngine extends ChangeNotifier {
  DirectCallEngine._();
  static final DirectCallEngine instance = DirectCallEngine._();

  final CallSignalingCoordinator signaling = CallSignalingCoordinator();

  DirectCallPhase phase = DirectCallPhase.idle;
  String activeRoomId = '';
  String activeGroupId = '';
  String activePeerId = '';
  bool isGroupCall = false;
  bool isVideoCall = false;
  bool isIncomingCall = false;
  bool peerIsInCallWaiting = false;
  bool isCallOnHold = false;
  VoidCallback? onAcceptWaitingWithHold;
  VoidCallback? onAcceptWaitingEndCurrent;
  VoidCallback? onDeclineWaiting;

  WaitingCallOffer? waitingCall;
  Timer? _ringTimeoutTimer;
  Timer? _waitingExpiryTimer;

  bool get isBusy =>
      phase == DirectCallPhase.dialing ||
      phase == DirectCallPhase.ringing ||
      phase == DirectCallPhase.connecting ||
      phase == DirectCallPhase.active;

  bool isSignalStale(Map<String, dynamic> data) => signaling.isSignalStale(data);
  bool isRoomDeclined(String roomId) => signaling.isRoomDeclined(roomId);
  void markRoomDeclined(String roomId) => signaling.markRoomDeclined(roomId);
  bool hasRingAck(String peerId) => signaling.hasRingAck(peerId);

  void preWarmPeers(Iterable<String> peerIds, void Function(String peerId) wakeFn) =>
      signaling.preWarmPeers(peerIds, wakeFn);

  void beginOutgoing({
    required String roomId,
    required bool isGroup,
    required bool isVideo,
    String peerId = '',
    String groupId = '',
    VoidCallback? onTimeout,
  }) {
    _cancelTimers();
    signaling.resetSessionAcks();
    peerIsInCallWaiting = false;
    phase = DirectCallPhase.dialing;
    activeRoomId = roomId;
    activePeerId = peerId;
    activeGroupId = groupId;
    isGroupCall = isGroup;
    isVideoCall = isVideo;
    isIncomingCall = false;
    notifyListeners();

    _ringTimeoutTimer = Timer(CallTimingPolicy.ringTimeout, () {
      if (phase == DirectCallPhase.dialing || phase == DirectCallPhase.ringing) {
        onTimeout?.call();
        endSession(wasOutside: false);
      }
    });
  }

  void beginIncoming({
    required String roomId,
    required bool isGroup,
    required bool isVideo,
    required bool wasOutside,
    String peerId = '',
    String groupId = '',
    VoidCallback? onTimeout,
  }) {
    _cancelTimers();
    signaling.resetSessionAcks();
    peerIsInCallWaiting = false;
    phase = DirectCallPhase.ringing;
    activeRoomId = roomId;
    activePeerId = peerId;
    activeGroupId = groupId;
    isGroupCall = isGroup;
    isVideoCall = isVideo;
    isIncomingCall = true;
    unawaited(CallNativeBridge.syncState(
      ringing: true,
      lockScreen: true,
      wasOutside: wasOutside,
    ));
    notifyListeners();

    _ringTimeoutTimer = Timer(CallTimingPolicy.ringTimeout, () {
      if (phase == DirectCallPhase.ringing) {
        onTimeout?.call();
        endSession(wasOutside: wasOutside);
      }
    });
  }

  void markConnected() {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    peerIsInCallWaiting = false;
    phase = DirectCallPhase.active;
    unawaited(CallNativeBridge.stopRingtone());
    notifyListeners();
  }

  void recordRingAck(String peerId) {
    signaling.recordRingAck(peerId);
    if (phase == DirectCallPhase.dialing) {
      phase = DirectCallPhase.ringing;
      notifyListeners();
    }
  }

  void markPeerInCallWaiting(String peerId) {
    if (peerId == activePeerId || isGroupCall) {
      peerIsInCallWaiting = true;
      notifyListeners();
    }
  }

  void presentCallWaiting(WaitingCallOffer offer) {
    waitingCall = offer;
    unawaited(CallNativeBridge.playWaitingBeep());
    _waitingExpiryTimer?.cancel();
    _waitingExpiryTimer = Timer(CallTimingPolicy.ringTimeout, () {
      if (waitingCall?.fromId == offer.fromId) {
        dismissWaitingCall();
      }
    });
    notifyListeners();
  }

  void dismissWaitingCall() {
    _waitingExpiryTimer?.cancel();
    _waitingExpiryTimer = null;
    waitingCall = null;
    notifyListeners();
  }

  void endSession({required bool wasOutside, String? declinedRoomId}) {
    if (declinedRoomId != null && declinedRoomId.isNotEmpty) {
      signaling.markRoomDeclined(declinedRoomId);
    }
    _cancelTimers();
    signaling.resetSessionAcks();
    peerIsInCallWaiting = false;
    isCallOnHold = false;
    phase = DirectCallPhase.idle;
    activeRoomId = '';
    activePeerId = '';
    activeGroupId = '';
    isGroupCall = false;
    isVideoCall = false;
    isIncomingCall = false;
    unawaited(CallNativeBridge.syncState(
      ringing: false,
      lockScreen: false,
      wasOutside: wasOutside,
    ));
    notifyListeners();
  }

  void _cancelTimers() {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
  }
}
