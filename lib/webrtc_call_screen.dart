import 'call/call_engine.dart';
import 'app_i18n.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

typedef CallSignalCallback = void Function(
    String peerNodeId, String kind, Map<String, dynamic> payload);

class WebRtcCallBus {
  WebRtcCallBus._();
  static final WebRtcCallBus instance = WebRtcCallBus._();
  static String? pendingAction;

  CallSignalCallback? listener;
  VoidCallback? onAnswerFromBanner;
  VoidCallback? onDeclineFromBanner;
  bool isScreenOpen = false;
  bool wasAnswered = false;
  bool openedFromBackground = false;
  bool lastCallIsVideo = false;
  String? lastOfferId;

  void dispatch(String peerNodeId, String kind, Map<String, dynamic> payload) {
    listener?.call(peerNodeId, kind, payload);
  }
}

class WebRtcCallScreen extends StatefulWidget {
  final String peerNodeId;
  final String peerName;
  final String peerAvatarPath;
  final bool isIncoming;
  final bool isVideo;
  final String? remoteOfferSdp;
  final bool isArabic;
  final Future<void> Function(String kind, Map<String, dynamic> payload) onSendSignal;

  const WebRtcCallScreen({
    super.key,
    required this.peerNodeId,
    required this.peerName,
    required this.peerAvatarPath,
    required this.isIncoming,
    required this.isVideo,
    this.remoteOfferSdp,
    required this.isArabic,
    required this.onSendSignal,
  });

  @override
  State<WebRtcCallScreen> createState() => _WebRtcCallScreenState();
}

class _WebRtcCallScreenState extends State<WebRtcCallScreen> {
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  final List<RTCIceCandidate> _pendingCandidates = [];
  final List<Map<String, dynamic>> _localIcePayloads = [];

  bool _connected = false;
  bool _ringingIncoming = false;
  bool _muted = false;
  bool _onHold = false;
  bool _speakerOn = false;
  bool _hasRemoteVideo = false;
  bool _isFrontCam = true;
  bool _disposed = false;
  int _seconds = 0;
  Timer? _callTimer;
  Timer? _ringbackTimer;

  @override
  void initState() {
    super.initState();
    WebRtcCallBus.instance.isScreenOpen = true;
    WebRtcCallBus.instance.wasAnswered = false;
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setCallScreenLockMode', {'enabled': true, 'wasOutside': false}));
    if (!widget.isVideo && !_speakerOn) {
      unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setProximitySensor', {'enabled': true}));
    }
    WebRtcCallBus.instance.lastCallIsVideo = widget.isVideo;
    unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
    unawaited(WakelockPlus.enable());
    _ringingIncoming = widget.isIncoming;
    _speakerOn = widget.isVideo;
    if (!widget.isIncoming) {
      unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setCallAudioRoute', {'speaker': _speakerOn}));
    }

    WebRtcCallBus.instance.onAnswerFromBanner = () {
      if (!_disposed && _ringingIncoming) {
        setState(() => _ringingIncoming = false);
        _answerIncomingCall();
      }
    };
    WebRtcCallBus.instance.onDeclineFromBanner = () {
      if (!_disposed) _hangup(notifyPeer: true);
    };

    if (WebRtcCallBus.pendingAction == 'answer') {
      WebRtcCallBus.pendingAction = null;
      Future.delayed(const Duration(milliseconds: 300), () {
        WebRtcCallBus.instance.onAnswerFromBanner?.call();
      });
    } else if (WebRtcCallBus.pendingAction == 'decline') {
      WebRtcCallBus.pendingAction = null;
      Future.delayed(const Duration(milliseconds: 100), () {
        WebRtcCallBus.instance.onDeclineFromBanner?.call();
      });
    }

    unawaited(_initWebRtc());
  }

  Future<void> _initWebRtc() async {
    await Future.wait([
      _localRenderer.initialize(),
      _remoteRenderer.initialize(),
    ]);
    var micGranted = await Permission.microphone.isGranted;
    if (!micGranted) {
      micGranted = (await Permission.microphone.request()).isGranted;
    }
    if (!micGranted) return;
    if (widget.isVideo) {
      if (!await Permission.camera.isGranted) {
        await Permission.camera.request();
      }
    }

    final config = <String, dynamic>{
      'iceServers': [
        {'urls': 'stun:google.com'},
        {'urls': 'stun:google.com'},
        {'urls': 'stun:google.com'},
        {'urls': 'stun:cloudflare.com'},
        {
          'urls': 'turn:openrelay.metered.ca:80',
          'username': 'openrelayproject',
          'credential': 'openrelayproject',
        },
        {
          'urls': 'turn:openrelay.metered.ca:443',
          'username': 'openrelayproject',
          'credential': 'openrelayproject',
        },
        {
          'urls': 'turns:openrelay.metered.ca:443?transport=tcp',
          'username': 'openrelayproject',
          'credential': 'openrelayproject',
        },
      ],
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
      'iceCandidatePoolSize': 4,
    };

    _pc = await createPeerConnection(config);

    _pc!.onIceCandidate = (RTCIceCandidate c) {
      if (c.candidate != null && !_disposed) {
        final candMap = {
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        };
        _localIcePayloads.add(candMap);
        unawaited(widget.onSendSignal('CALL_ICE', candMap));
      }
    };

    _pc!.onTrack = (RTCTrackEvent event) {
      if (_disposed) return;
      if (event.streams.isNotEmpty) {
        for (final at in event.streams[0].getAudioTracks()) {
          at.enabled = true;
        }
        _remoteRenderer.srcObject = event.streams[0];
        unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setCallAudioRoute', {'speaker': _speakerOn}));
        if (event.track.kind == 'video' && mounted) {
          setState(() => _hasRemoteVideo = true);
        }
      }
    };

    bool _restartingIce = false;
    _pc!.onConnectionState = (RTCPeerConnectionState state) async {
      if (_disposed || !mounted) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _restartingIce = false;
        _markConnected();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        if (!widget.isIncoming && !_restartingIce && _pc != null) {
          _restartingIce = true;
          try {
            final restartOffer = await _pc!.createOffer({'iceRestart': true});
            final optSdp = _optimizeSdp(restartOffer.sdp ?? '');
            await _pc!.setLocalDescription(RTCSessionDescription(optSdp, restartOffer.type));
            unawaited(widget.onSendSignal('CALL_ICE_RESTART', {'sdp': optSdp, 'video': widget.isVideo}));
          } catch (_) {}
        }
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _hangup(notifyPeer: false);
      }
    };

    WebRtcCallBus.instance.listener = (peerId, kind, data) async {
      if (_disposed || peerId != widget.peerNodeId || _pc == null) return;
      if (kind == 'CALL_RING') {
        if (!_connected && !DirectCallEngine.instance.hasRingAck(widget.peerNodeId)) {
          DirectCallEngine.instance.recordRingAck(widget.peerNodeId);
          unawaited(const MethodChannel('p2p_direct/native').invokeMethod('playRingbackTone'));
        }
      } else if (kind == 'CALL_ICE_RESTART') {
        final sdp = _optimizeSdp((data['sdp'] ?? '').toString());
        if (sdp.isNotEmpty) {
          await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
          final rawAns = await _pc!.createAnswer();
          final optAns = _optimizeSdp(rawAns.sdp ?? '');
          await _pc!.setLocalDescription(RTCSessionDescription(optAns, rawAns.type));
          unawaited(widget.onSendSignal('CALL_ANSWER', {'video': widget.isVideo, 'sdp': optAns}));
        }
      } else if (kind == 'CALL_ANSWER') {
        if (!_connected) {
          final sdp = _optimizeSdp((data['sdp'] ?? '').toString());
          if (sdp.isNotEmpty) {
            await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
            for (final cand in _pendingCandidates) {
              await _pc!.addCandidate(cand);
            }
            _pendingCandidates.clear();
            for (final locCand in _localIcePayloads) {
              unawaited(widget.onSendSignal('CALL_ICE', locCand));
            }
          }
          _markConnected();
        }
        unawaited(widget.onSendSignal('CALL_CONNECTED', {}));
        Future.delayed(const Duration(milliseconds: 250), () {
          if (!_disposed && _connected) unawaited(widget.onSendSignal('CALL_CONNECTED', {}));
        });
        Future.delayed(const Duration(milliseconds: 550), () {
          if (!_disposed && _connected) unawaited(widget.onSendSignal('CALL_CONNECTED', {}));
        });
      } else if (kind == 'CALL_CONNECTED') {
        _markConnected();
      } else if (kind == 'CALL_ICE') {
        final candStr = (data['candidate'] ?? '').toString();
        if (candStr.isNotEmpty) {
          final cand = RTCIceCandidate(
            candStr,
            data['sdpMid']?.toString(),
            int.tryParse('${data['sdpMLineIndex'] ?? 0}') ?? 0,
          );
          final remoteDesc = await _pc!.getRemoteDescription();
          if (remoteDesc != null) {
            await _pc!.addCandidate(cand);
          } else {
            _pendingCandidates.add(cand);
          }
        }
      } else if (kind == 'CALL_HOLD') {
        if (mounted) setState(() => _onHold = (data['hold'] == true));
      } else if (kind == 'CALL_END') {
        _hangup(notifyPeer: false);
      }
    };

    if (!widget.isIncoming) {
      try {
        await _attachLocalMedia(enableVideo: widget.isVideo);
      } catch (_) {}
      final rawOffer = await _pc!.createOffer();
      final optOfferSdp = _optimizeSdp(rawOffer.sdp ?? '');
      final offer = RTCSessionDescription(optOfferSdp, rawOffer.type);
      await _pc!.setLocalDescription(offer);
      await _boostSendersUnlimitedQuality();
      final stableCallId = '${DateTime.now().millisecondsSinceEpoch}_${widget.peerNodeId}';
      Map<String, dynamic> buildFreshOffer() => {
        'callId': stableCallId,
        'video': widget.isVideo,
        'sdp': optOfferSdp,
        'sentMs': DateTime.now().millisecondsSinceEpoch,
      };
      _ringbackTimer?.cancel();
      _ringbackTimer = Timer.periodic(const Duration(milliseconds: 3200), (_) {
        if (!_disposed && !_connected) {
          if (DirectCallEngine.instance.hasRingAck(widget.peerNodeId)) {
            unawaited(const MethodChannel('p2p_direct/native').invokeMethod('playRingbackTone'));
          } else {
            unawaited(widget.onSendSignal('CALL_OFFER', buildFreshOffer()));
          }
        }
      });
      unawaited(widget.onSendSignal('CALL_OFFER', buildFreshOffer()));
      for (final dMs in [450, 1100, 2000]) {
        Future.delayed(Duration(milliseconds: dMs), () {
          if (!_disposed && !_connected && !DirectCallEngine.instance.hasRingAck(widget.peerNodeId)) {
            unawaited(widget.onSendSignal('CALL_OFFER', buildFreshOffer()));
          }
        });
      }
    }
  }

  String _optimizeSdp(String sdp) {
    if (sdp.isEmpty) return sdp;
    final lines = sdp.split('\r\n');
    final vp8Pts = <String>{};
    final av1Pts = <String>[];
    final opusPts = <String>[];

    for (final line in lines) {
      final m = RegExp(r'^a=rtpmap:(\d+)\s+([A-Za-z0-9_-]+)/').firstMatch(line);
      if (m != null) {
        final pt = m.group(1)!;
        final codec = m.group(2)!.toUpperCase();
        if (codec == 'VP8') vp8Pts.add(pt);
        if (codec == 'AV1' || codec == 'AV1X') av1Pts.add(pt);
        if (codec == 'OPUS') opusPts.add(pt);
      }
    }

    // Remove associated RTX/red/ulpfec payload types tied to VP8
    final extraRemove = <String>{};
    for (final line in lines) {
      final m = RegExp(r'^a=fmtp:(\d+)\s+apt=(\d+)').firstMatch(line);
      if (m != null && vp8Pts.contains(m.group(2))) {
        extraRemove.add(m.group(1)!);
      }
    }
    vp8Pts.addAll(extraRemove);

    final out = <String>[];
    for (final line in lines) {
      // Remove any bandwidth limit lines (b=AS: / b=TIAS:) so calls have zero internet speed cap
      if (line.startsWith('b=AS:') || line.startsWith('b=TIAS:')) continue;

      if (line.startsWith('m=video ')) {
        final parts = line.split(' ');
        if (parts.length > 3) {
          final header = parts.sublist(0, 3);
          final payloads = parts.sublist(3).where((pt) => !vp8Pts.contains(pt)).toList();
          final prioritized = <String>[
            ...av1Pts.where((pt) => payloads.contains(pt)),
            ...payloads.where((pt) => !av1Pts.contains(pt)),
          ];
          out.add([...header, ...prioritized].join(' '));
          continue;
        }
      }

      final ptMatch = RegExp(r'^a=(?:rtpmap|fmtp|rtcp-fb):(\d+)\b').firstMatch(line);
      if (ptMatch != null && vp8Pts.contains(ptMatch.group(1))) {
        continue;
      }

      if (line.startsWith('a=fmtp:')) {
        final fm = RegExp(r'^a=fmtp:(\d+)\s+(.*)$').firstMatch(line);
        if (fm != null) {
          final pt = fm.group(1)!;
          final params = fm.group(2)!;
          if (av1Pts.contains(pt)) {
            out.add('a=fmtp:$pt $params;x-google-min-bitrate=1500;x-google-start-bitrate=5000;x-google-max-bitrate=30000');
            continue;
          }
          if (opusPts.contains(pt)) {
            out.add('a=fmtp:$pt $params;maxaveragebitrate=48000;stereo=0;sprop-stereo=0;useinbandfec=1;usedtx=1');
            continue;
          }
        }
      }

      out.add(line);
    }
    return out.join('\r\n');
  }

  Future<void> _boostSendersUnlimitedQuality() async {
    if (_pc == null) return;
    try {
      final senders = await _pc!.getSenders();
      for (final s in senders) {
        final kind = s.track?.kind;
        final params = s.parameters;
        if (params.encodings != null && params.encodings!.isNotEmpty) {
          for (final enc in params.encodings!) {
            if (kind == 'video') {
              enc.maxBitrate = 30000000; // 30 Mbps ceiling (effectively uncapped)
              enc.minBitrate = 1200000;  // 1.2 Mbps floor to preserve 560p+ clarity
              enc.maxFramerate = 30;
              enc.scaleResolutionDownBy = 1.0;
            } else if (kind == 'audio') {
              enc.maxBitrate = 510000;   // Opus maximum 510 kbps fullband audio
            }
          }
          if (kind == 'video') {
            params.degradationPreference = RTCDegradationPreference.MAINTAIN_RESOLUTION;
          }
          await s.setParameters(params);
        }
      }
    } catch (_) {}
  }

  Future<void> _attachLocalMedia({required bool enableVideo}) async {
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': enableVideo
          ? {
              'facingMode': 'user',
              'width': {'ideal': 1920, 'min': 996, 'max': 1920},
              'height': {'ideal': 1080, 'min': 560, 'max': 1080},
              'frameRate': {'ideal': 30, 'min': 24, 'max': 30},
            }
          : false,
    });
    for (final t in _localStream!.getAudioTracks()) {
      t.enabled = true;
    }
    _localRenderer.srcObject = _localStream;
    for (final track in _localStream!.getTracks()) {
      await _pc!.addTrack(track, _localStream!);
    }
    await Helper.setSpeakerphoneOn(_speakerOn);
    if (mounted) setState(() {});
  }

  Future<void> _answerIncomingCall() async {
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('stopSystemRingtone'));
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setCallAudioRoute', {'speaker': _speakerOn}));
    int waitMs = 0;
    while (_pc == null && !_disposed && waitMs < 2500) {
      await Future.delayed(const Duration(milliseconds: 100));
      waitMs += 100;
    }
    if (_pc == null || _disposed) return;
    try {
      await _attachLocalMedia(enableVideo: widget.isVideo);
    } catch (_) {}
    try {
      final offerSdp = _optimizeSdp(widget.remoteOfferSdp ?? '');
      if (offerSdp.isNotEmpty) {
        await _pc!.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));
        for (final cand in _pendingCandidates) {
          await _pc!.addCandidate(cand);
        }
        _pendingCandidates.clear();
        final rawAnswer = await _pc!.createAnswer();
        final optAnsSdp = _optimizeSdp(rawAnswer.sdp ?? '');
        final answer = RTCSessionDescription(optAnsSdp, rawAnswer.type);
        await _pc!.setLocalDescription(answer);
        await _boostSendersUnlimitedQuality();
        final ansPayload = {
          'video': widget.isVideo,
          'sdp': optAnsSdp,
        };
        unawaited(widget.onSendSignal('CALL_ANSWER', ansPayload));
        for (int i = 1; i <= 3; i++) {
          Future.delayed(Duration(milliseconds: 600 * i), () {
            if (!_disposed && _connected) {
              unawaited(widget.onSendSignal('CALL_ANSWER', ansPayload));
            }
          });
        }
      }
    } catch (_) {}
    Future.delayed(const Duration(seconds: 8), () {
      if (mounted && !_disposed && !_connected) {
        _hangup(notifyPeer: false);
      }
    });
  }

  void _markConnected() {
    if (_connected || _disposed) return;
    _ringbackTimer?.cancel();
    _ringbackTimer = null;
    WebRtcCallBus.instance.wasAnswered = true;
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setCallAudioRoute', {'speaker': _speakerOn}));
    unawaited(Helper.setSpeakerphoneOn(_speakerOn));
    setState(() {
      _connected = true;
      _ringingIncoming = false;
    });
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_disposed) setState(() => _seconds++);
    });
  }

  Future<void> _hangup({required bool notifyPeer}) async {
    if (_disposed) return;
    _ringbackTimer?.cancel();
    _ringbackTimer = null;
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('stopSystemRingtone'));
    if (notifyPeer) {
      unawaited(widget.onSendSignal('CALL_END', {}));
    }
    final wasOut = WebRtcCallBus.instance.openedFromBackground;
    WebRtcCallBus.instance.openedFromBackground = false;
    await const MethodChannel('p2p_direct/native').invokeMethod('setCallScreenLockMode', {'enabled': false, 'wasOutside': wasOut});
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (mounted) {
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WebRtcCallBus.instance.onAnswerFromBanner = null;
    WebRtcCallBus.instance.onDeclineFromBanner = null;
    final wasOut = WebRtcCallBus.instance.openedFromBackground;
    WebRtcCallBus.instance.openedFromBackground = false;
    WebRtcCallBus.instance.isScreenOpen = false;
    WebRtcCallBus.instance.listener = null;
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setProximitySensor', {'enabled': false}));
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setCallScreenLockMode', {'enabled': false, 'wasOutside': wasOut}));
    _callTimer?.cancel();
    unawaited(Helper.setSpeakerphoneOn(false));
    unawaited(WakelockPlus.disable());
    unawaited(SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]));
    try {
      _localStream?.getTracks().forEach((t) => t.stop());
      unawaited(_localStream?.dispose());
    } catch (_) {}
    unawaited(_pc?.close());
    unawaited(_localRenderer.dispose());
    unawaited(_remoteRenderer.dispose());
    super.dispose();
  }

  String _fmtDuration(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    final statusText = _connected
        ? _fmtDuration(_seconds)
        : (_ringingIncoming
            ? (widget.isVideo
                ? (tr('مكالمة فيديو واردة...', 'Incoming video call...'))
                : (tr('مكالمة صوتية واردة...', 'Incoming voice call...')))
            : (tr('جاري الاتصال...', 'Calling...')));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(tr('المكالمة ما زالت جارية — اضغط زر الإنهاء الأحمر للإغلاق', 'Call is active — tap the red end button to hang up')),
          ),
        );
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: SafeArea(
          child: Stack(
            children: [
              AnimatedBuilder(
                animation: DirectCallEngine.instance,
                builder: (ctx, _) {
                  final wCall = DirectCallEngine.instance.waitingCall;
                  if (wCall == null) return const SizedBox.shrink();
                  return Positioned(
                    top: 12,
                    left: 14,
                    right: 14,
                    child: Material(
                      color: const Color(0xFF1E293B),
                      elevation: 10,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              tr('📞 ${wCall.fromName} يتصل بك الآن', '📞 ${wCall.fromName} is calling you'),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                TextButton.icon(
                                  onPressed: () { DirectCallEngine.instance.onDeclineWaiting?.call(); DirectCallEngine.instance.dismissWaitingCall(); },
                                  icon: const Icon(Icons.call_end_rounded, color: Colors.redAccent, size: 18),
                                  label: Text(tr('رفض', 'Decline'), style: const TextStyle(color: Colors.redAccent)),
                                ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF16A34A), foregroundColor: Colors.white),
                                  onPressed: () async {
                                    if (!_onHold && _pc != null) {
                                      _onHold = true;
                                      unawaited(widget.onSendSignal('CALL_HOLD', {'hold': true}));
                                    }
                                    await _hangup(notifyPeer: true);
                                    DirectCallEngine.instance.onAcceptWaitingWithHold?.call();
                                  },
                                  icon: const Icon(Icons.phone_paused_rounded, size: 18),
                                  label: Text(tr('تعليق الحالية والرد', 'Hold & Answer')),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (widget.isVideo && _hasRemoteVideo)
                Positioned.fill(
                  child: RTCVideoView(
                    _remoteRenderer,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                ),
              if (widget.isVideo && _localStream != null)
                Positioned(
                  top: 20,
                  right: 20,
                  width: 112,
                  height: 156,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: RTCVideoView(
                      _localRenderer,
                      mirror: _isFrontCam,
                      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                    ),
                  ),
                ),
              Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 56),
                    child: Column(
                      children: [
                        if (!widget.isVideo || !_hasRemoteVideo)
                          CircleAvatar(
                            radius: 52,
                            backgroundColor: const Color(0xFF1E293B),
                            backgroundImage: widget.peerAvatarPath.isNotEmpty
                                ? FileImage(File(widget.peerAvatarPath))
                                : null,
                            child: widget.peerAvatarPath.isEmpty
                                ? Text(
                                    widget.peerName.isNotEmpty
                                        ? widget.peerName[0].toUpperCase()
                                        : '?',
                                    style: const TextStyle(
                                        fontSize: 38, color: Colors.white),
                                  )
                                : null,
                          ),
                        const SizedBox(height: 16),
                        Text(
                          widget.peerName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          statusText,
                          style: TextStyle(
                            color: _connected ? Colors.white : Colors.white70,
                            fontWeight: _connected ? FontWeight.w600 : FontWeight.normal,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 42),
                    child: _ringingIncoming
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GestureDetector(
                                    onTap: () => _hangup(notifyPeer: true),
                                    child: Container(
                                      width: 72,
                                      height: 72,
                                      decoration: const BoxDecoration(
                                        color: Colors.red,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.call_end_rounded,
                                          color: Colors.white, size: 32),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(tr('رفض', 'Decline'),
                                      style: const TextStyle(
                                          color: Colors.white70, fontSize: 13)),
                                ],
                              ),
                              _SwipeCircleAnswerButton(
                                isVideo: widget.isVideo,
                                label: tr('اسحب للأعلى أو اليمين للرد', 'Swipe up or right to answer'),
                                onAnswer: () {
                                  setState(() => _ringingIncoming = false);
                                  _answerIncomingCall();
                                },
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                    backgroundColor:
                                        _muted ? Colors.white : Colors.white24),
                                icon: Icon(
                                  _muted
                                      ? Icons.mic_off_rounded
                                      : Icons.mic_rounded,
                                  color: _muted ? Colors.black : Colors.white,
                                ),
                                onPressed: () {
                                  setState(() => _muted = !_muted);
                                  _localStream?.getAudioTracks().forEach((t) {
                                    t.enabled = !_muted;
                                  });
                                },
                              ),
                              if (widget.isVideo)
                                IconButton.filled(
                                  style: IconButton.styleFrom(
                                      backgroundColor: Colors.white24),
                                  icon: const Icon(Icons.cameraswitch_rounded,
                                      color: Colors.white),
                                  onPressed: () async {
                                    final vTracks =
                                        _localStream?.getVideoTracks() ?? [];
                                    if (vTracks.isNotEmpty) {
                                      await Helper.switchCamera(vTracks.first);
                                      if (mounted) setState(() => _isFrontCam = !_isFrontCam);
                                    }
                                  },
                                ),
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                    backgroundColor: _speakerOn
                                        ? Colors.white
                                        : Colors.white24),
                                icon: Icon(
                                  Icons.volume_up_rounded,
                                  color: _speakerOn ? Colors.black : Colors.white,
                                ),
                                onPressed: () async {
                                  setState(() => _speakerOn = !_speakerOn);
                                  await Helper.setSpeakerphoneOn(_speakerOn);
                                  if (!widget.isVideo) {
                                    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setProximitySensor', {'enabled': !_speakerOn}));
                                  }
                                },
                              ),
                              FloatingActionButton(
                                heroTag: 'end_webrtc',
                                backgroundColor: Colors.red,
                                onPressed: () => _hangup(notifyPeer: true),
                                child: const Icon(Icons.call_end_rounded,
                                    color: Colors.white),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwipeCircleAnswerButton extends StatefulWidget {
  final bool isVideo;
  final String label;
  final VoidCallback onAnswer;

  const _SwipeCircleAnswerButton({
    required this.isVideo,
    required this.label,
    required this.onAnswer,
  });

  @override
  State<_SwipeCircleAnswerButton> createState() => _SwipeCircleAnswerButtonState();
}

class _SwipeCircleAnswerButtonState extends State<_SwipeCircleAnswerButton> {
  double _dx = 0;
  double _dy = 0;
  bool _triggered = false;

  void _checkTrigger() {
    if (_triggered) return;
    if (_dy < -42 || _dx > 42) {
      _triggered = true;
      widget.onAnswer();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onPanUpdate: (d) {
            setState(() {
              _dx = (_dx + d.delta.dx).clamp(0.0, 75.0);
              _dy = (_dy + d.delta.dy).clamp(-75.0, 0.0);
            });
            _checkTrigger();
          },
          onPanEnd: (_) {
            if (!_triggered) {
              setState(() {
                _dx = 0;
                _dy = 0;
              });
            }
          },
          child: Transform.translate(
            offset: Offset(_dx, _dy),
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: Color(0xFF22C55E),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: Color(0x6622C55E), blurRadius: 16, spreadRadius: 2)
                ],
              ),
              child: Icon(
                widget.isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                color: Colors.white,
                size: 32,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(widget.label,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }
}
