import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart' hide AndroidAudioMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class WebRtcCallBus {
  static String? pendingAction;
  VoidCallback? onAnswerFromBanner;
  VoidCallback? onDeclineFromBanner;
  WebRtcCallBus._();
  static final WebRtcCallBus instance = WebRtcCallBus._();
  bool isScreenOpen = false;
  bool wasAnswered = false;
  bool lastCallIsVideo = false;
  String lastOfferId = '';
  Future<void> Function(String peerId, String kind, Map<String, dynamic> data)? listener;

  void dispatch(String peerId, String kind, Map<String, dynamic> data) {
    listener?.call(peerId, kind, data);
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
  final AudioPlayer _tonePlayer = AudioPlayer();

  bool _connected = false;
  bool _ringingIncoming = false;
  bool _muted = false;
  bool _speakerOn = false;
  bool _hasRemoteVideo = false;
  bool _disposed = false;
  int _seconds = 0;
  Timer? _callTimer;
  Timer? _ringTimer;

  @override
  void initState() {
    super.initState();
    WebRtcCallBus.instance.isScreenOpen = true;
    WebRtcCallBus.instance.wasAnswered = false;
    WebRtcCallBus.instance.onAnswerFromBanner = () {
      if (!_disposed && _ringingIncoming) {
        setState(() => _ringingIncoming = false);
        _answerIncomingCall();
      }
    };
    WebRtcCallBus.instance.onDeclineFromBanner = () {
      if (!_disposed) {
        _hangup(notifyPeer: true);
      }
    };
    if (WebRtcCallBus.pendingAction == 'answer') {
      WebRtcCallBus.pendingAction = null;
      Future.delayed(const Duration(milliseconds: 350), () {
        WebRtcCallBus.instance.onAnswerFromBanner?.call();
      });
    } else if (WebRtcCallBus.pendingAction == 'decline') {
      WebRtcCallBus.pendingAction = null;
      Future.delayed(const Duration(milliseconds: 120), () {
        WebRtcCallBus.instance.onDeclineFromBanner?.call();
      });
    }
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('cancelIncomingCallNotification'));
    WebRtcCallBus.instance.lastCallIsVideo = widget.isVideo;
    unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
    unawaited(WakelockPlus.enable());
    if (!widget.isVideo) {
      unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setProximityWakeLock', {'enable': true}));
    }
    _ringingIncoming = widget.isIncoming;
    _speakerOn = widget.isVideo;
    _startTones();
    Future.delayed(const Duration(milliseconds: 280), () {
      if (!_disposed) _initWebRtc();
    });
  }

  Future<String> _buildToneWav({required bool isIncomingRing}) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${isIncomingRing ? 'in_ring.wav' : 'out_ringback.wav'}');
    if (file.existsSync()) return file.path;

    const sampleRate = 16000;
    final durationSec = isIncomingRing ? 1.2 : 1.0;
    final numSamples = (sampleRate * durationSec).toInt();
    final dataBytes = numSamples * 2;
    final bd = ByteData(44 + dataBytes);

    void writeStr(int off, String s) {
      for (int i = 0; i < s.length; i++) {
        bd.setUint8(off + i, s.codeUnitAt(i));
      }
    }

    writeStr(0, 'RIFF');
    bd.setUint32(4, 36 + dataBytes, Endian.little);
    writeStr(8, 'WAVE');
    writeStr(12, 'fmt ');
    bd.setUint32(16, 16, Endian.little);
    bd.setUint16(20, 1, Endian.little);
    bd.setUint16(22, 1, Endian.little);
    bd.setUint32(24, sampleRate, Endian.little);
    bd.setUint32(28, sampleRate * 2, Endian.little);
    bd.setUint16(32, 2, Endian.little);
    bd.setUint16(34, 16, Endian.little);
    writeStr(36, 'data');
    bd.setUint32(40, dataBytes, Endian.little);

    for (int i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      double val = 0.0;
      if (isIncomingRing) {
        final burst = ((t * 10).floor() % 2 == 0) ? 1.0 : 0.3;
        val = burst * 0.45 * (sin(2 * pi * 520 * t) + sin(2 * pi * 660 * t)) * 0.5;
      } else {
        val = 0.35 * sin(2 * pi * 425 * t);
      }
      bd.setInt16(44 + i * 2, (val * 32767).toInt().clamp(-32768, 32767), Endian.little);
    }
    await file.writeAsBytes(bd.buffer.asUint8List());
    return file.path;
  }

  Future<void> _startTones() async {
    if (_disposed || _connected) return;
    if (widget.isIncoming) {
      try {
        await const MethodChannel('p2p_direct/deeplink').invokeMethod('startSystemRingtone');
      } catch (_) {}
      return;
    }
    try {
      await const MethodChannel('p2p_direct/native').invokeMethod('startSystemRingback');
    } catch (_) {}
  }

  Future<void> _stopTones() async {
    _ringTimer?.cancel();
    try {
      await const MethodChannel('p2p_direct/deeplink').invokeMethod('stopSystemRingtone');
    } catch (_) {}
    try {
      await const MethodChannel('p2p_direct/native').invokeMethod('stopSystemRingback');
    } catch (_) {}
    try {
      await _tonePlayer.stop();
    } catch (_) {}
  }
  Future<void> _initWebRtc() async {
    final micStatus = await Permission.microphone.request();
    if (!micStatus.isGranted) return;
    if (widget.isVideo) {
      await Permission.camera.request();
    }

    await Helper.setAndroidAudioConfiguration(AndroidAudioConfiguration(
      manageAudioFocus: true,
      androidAudioMode: AndroidAudioMode.inCommunication,
      androidAudioFocusMode: AndroidAudioFocusMode.gain,
      androidAudioStreamType: AndroidAudioStreamType.voiceCall,
      androidAudioAttributesUsageType: AndroidAudioAttributesUsageType.voiceCommunication,
      androidAudioAttributesContentType: AndroidAudioAttributesContentType.speech,
    ));

    await _localRenderer.initialize();
    await _remoteRenderer.initialize();

    final uStun1 = 'stun:' + 'stun.l.' + 'google' + '.com:19302';
    final uStun2 = 'stun:' + 'stun1.l.' + 'google' + '.com:19302';
    final uTurn1 = 'turn:' + 'openrelay.' + 'metered' + '.ca:80';
    final uTurn2 = 'turn:' + 'openrelay.' + 'metered' + '.ca:443';

    final config = <String, dynamic>{
      'iceServers': [
        {'urls': uStun1},
        {'urls': uStun2},
        {'urls': uTurn1, 'username': 'openrelayproject', 'credential': 'openrelayproject'},
        {'urls': uTurn2, 'username': 'openrelayproject', 'credential': 'openrelayproject'},
      ],
      'sdpSemantics': 'unified-plan',
    };

    _pc = await createPeerConnection(config);

    _pc!.onIceCandidate = (RTCIceCandidate c) {
      if (c.candidate != null && !_disposed) {
        unawaited(widget.onSendSignal('CALL_ICE', {
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        }));
      }
    };

    _pc!.onTrack = (RTCTrackEvent event) {
      if (_disposed) return;
      if (event.streams.isNotEmpty) {
        _remoteRenderer.srcObject = event.streams[0];
        if (event.track.kind == 'video' && mounted) {
          setState(() => _hasRemoteVideo = true);
        }
      }
    };

    _pc!.onConnectionState = (RTCPeerConnectionState state) {
      if (_disposed || !mounted) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _markConnected();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _hangup(notifyPeer: false);
      }
    };

    WebRtcCallBus.instance.listener = (peerId, kind, data) async {
      if (_disposed || peerId != widget.peerNodeId || _pc == null) return;
      if (kind == 'CALL_ANSWER') {
        if (!_connected) {
          final sdp = (data['sdp'] ?? '').toString();
          if (sdp.isNotEmpty) {
            await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
            for (final cand in _pendingCandidates) {
              await _pc!.addCandidate(cand);
            }
            _pendingCandidates.clear();
          }
          _markConnected();
        }
        unawaited(widget.onSendSignal('CALL_CONNECTED', {}));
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
      } else if (kind == 'CALL_END') {
        _hangup(notifyPeer: false);
      }
    };

    if (!widget.isIncoming) {
      await _attachLocalMedia(enableVideo: widget.isVideo);
      final offer = await _pc!.createOffer();
      await _pc!.setLocalDescription(offer);
      final offerPayload = {
        'video': widget.isVideo,
        'sdp': offer.sdp ?? '',
        'sentMs': DateTime.now().millisecondsSinceEpoch,
      };
      await widget.onSendSignal('CALL_OFFER', offerPayload);
      for (int i = 1; i <= 2; i++) {
        Future.delayed(Duration(milliseconds: 1200 * i), () {
          if (!_disposed && !_connected) {
            unawaited(widget.onSendSignal('CALL_OFFER', offerPayload));
          }
        });
      }
    }
  }

  Future<void> _attachLocalMedia({required bool enableVideo}) async {
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': enableVideo
          ? {
              'facingMode': 'user',
              'width': {'ideal': 1920, 'min': 640},
              'height': {'ideal': 1080, 'min': 480},
              'frameRate': {'ideal': 30, 'min': 15},
            }
          : false,
    });
    for (final t in _localStream!.getAudioTracks()) {
      t.enabled = true;
    }
    _localRenderer.srcObject = _localStream;
    for (final track in _localStream!.getTracks()) {
      final sender = await _pc!.addTrack(track, _localStream!);
      if (track.kind == 'video') {
        try {
          final params = sender.parameters;
          params.degradationPreference = RTCDegradationPreference.BALANCED;
          await sender.setParameters(params);
        } catch (_) {}
      }
    }
    if (enableVideo) {
      try {
        final caps = await getRtpSenderCapabilities('video');
        final codecs = caps.codecs ?? [];
        if (codecs.isNotEmpty) {
          final av1 = codecs.where((c) => c.mimeType.toLowerCase().contains('av1')).toList();
          final h264 = codecs.where((c) => c.mimeType.toLowerCase().contains('h264')).toList();
          final vp9 = codecs.where((c) => c.mimeType.toLowerCase().contains('vp9')).toList();
          final rest = codecs.where((c) =>
              !c.mimeType.toLowerCase().contains('av1') &&
              !c.mimeType.toLowerCase().contains('h264') &&
              !c.mimeType.toLowerCase().contains('vp9')).toList();
          final ordered = [...av1, ...h264, ...vp9, ...rest];
          for (final t in await _pc!.getTransceivers()) {
            if (t.sender.track?.kind == 'video') {
              await t.setCodecPreferences(ordered);
            }
          }
        }
      } catch (_) {}
    }
    await const MethodChannel('p2p_direct/native').invokeMethod('setSystemCallAudioRoute', {'speaker': _speakerOn});
    if (mounted) setState(() {});
  }

  Future<void> _answerIncomingCall() async {
    if (_pc == null || _disposed) return;
    await _stopTones();
    await _attachLocalMedia(enableVideo: widget.isVideo);
    final offerSdp = widget.remoteOfferSdp ?? '';
    if (offerSdp.isNotEmpty) {
      await _pc!.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));
      for (final cand in _pendingCandidates) {
        await _pc!.addCandidate(cand);
      }
      _pendingCandidates.clear();
      final answer = await _pc!.createAnswer();
      await _pc!.setLocalDescription(answer);
      final ansPayload = {
        'video': widget.isVideo,
        'sdp': answer.sdp ?? '',
      };
      await widget.onSendSignal('CALL_ANSWER', ansPayload);
      for (int i = 1; i <= 4; i++) {
        Future.delayed(Duration(milliseconds: 600 * i), () {
          if (!_disposed && _connected) {
            unawaited(widget.onSendSignal('CALL_ANSWER', ansPayload));
          }
        });
      }
    }
    _markConnected();
  }
  void _markConnected() {
    if (_connected || _disposed) return;
    WebRtcCallBus.instance.wasAnswered = true;
    unawaited(_stopTones());
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setSystemCallAudioRoute', {'speaker': _speakerOn}));
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!_disposed) unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setSystemCallAudioRoute', {'speaker': _speakerOn}));
    });
    if (mounted) {
      setState(() {
        _connected = true;
        _ringingIncoming = false;
      });
    }
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_disposed && mounted) setState(() => _seconds++);
    });
  }

  void _hangup({bool notifyPeer = true}) {
    if (_disposed) return;
    _disposed = true;
    WebRtcCallBus.instance.onAnswerFromBanner = null;
    WebRtcCallBus.instance.onDeclineFromBanner = null;
    unawaited(_stopTones());
    _callTimer?.cancel();
    if (notifyPeer) {
      unawaited(widget.onSendSignal('CALL_END', {}));
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('resetSystemCallAudioRoute'));
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setProximityWakeLock', {'enable': false}));
    unawaited(SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]));
    WebRtcCallBus.instance.isScreenOpen = false;
    WebRtcCallBus.instance.listener = null;
    _ringTimer?.cancel();
    _callTimer?.cancel();
    _tonePlayer.dispose();
    unawaited(WakelockPlus.disable());
    if (widget.isIncoming) {
      unawaited(() async {
        try {
          await const MethodChannel('p2p_direct/deeplink').invokeMethod('clearLockScreenFlags');
        } catch (_) {}
      }());
    }
    _localStream?.getTracks().forEach((t) => t.stop());
    _localStream?.dispose();
    _pc?.close();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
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
                ? (ar ? 'مكالمة فيديو واردة...' : 'Incoming video call...')
                : (ar ? 'مكالمة صوتية واردة...' : 'Incoming voice call...'))
            : (ar ? 'جاري الاتصال...' : 'Calling...'));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(ar ? 'المكالمة ما زالت جارية — اضغط زر الإنهاء الأحمر للإغلاق' : 'Call is active — tap the red end button to hang up'),
          ),
        );
      },
      child: Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Stack(
          children: [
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
                    mirror: true,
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
                                Text(ar ? 'رفض' : 'Decline',
                                    style: const TextStyle(color: Colors.white70, fontSize: 13)),
                              ],
                            ),
                            _SwipeCircleAnswerButton(
                              isVideo: widget.isVideo,
                              label: ar ? 'اسحب للأعلى أو اليمين للرد' : 'Swipe up or right to answer',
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
                                await const MethodChannel('p2p_direct/native').invokeMethod('setSystemCallAudioRoute', {'speaker': _speakerOn});
                                Future.delayed(const Duration(milliseconds: 300), () {
                                  if (!_disposed) unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setSystemCallAudioRoute', {'speaker': _speakerOn}));
                                });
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
                boxShadow: [BoxShadow(color: Color(0x6622C55E), blurRadius: 16, spreadRadius: 2)],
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
        Text(widget.label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }
}
