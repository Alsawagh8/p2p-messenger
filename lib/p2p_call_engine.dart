import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

String deriveCallTopic(String nodeId) {
  final bytes = utf8.encode('p2p_direct_call_v2:$nodeId');
  int h1 = 0x811c9dc5;
  int h2 = 0x1b873593;
  for (final b in bytes) {
    h1 ^= b;
    h1 = (h1 * 0x01000193) & 0xffffffff;
    h2 ^= (b + 17);
    h2 = (h2 * 0x85ebca6b) & 0xffffffff;
  }
  return 'p2pc_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
}

class InstantCallSignaler {
  InstantCallSignaler._();
  static final InstantCallSignaler instance = InstantCallSignaler._();

  bool _running = false;
  String _myNodeId = '';
  void Function(Map<String, dynamic> packet)? onSignalPacket;

  void start(String myNodeId, void Function(Map<String, dynamic> packet) onPacket) {
    _myNodeId = myNodeId;
    onSignalPacket = onPacket;
    if (_running || myNodeId.isEmpty) return;
    _running = true;
    unawaited(_listenLoop());
  }

  Future<void> _listenLoop() async {
    final topic = deriveCallTopic(_myNodeId);
    while (_running) {
      HttpClient? client;
      try {
        client = HttpClient()..idleTimeout = const Duration(minutes: 5);
        final req = await client.getUrl(Uri.https('ntfy.sh', '$topic/json'));
        final resp = await req.close();
        await for (final line
            in resp.transform(utf8.decoder).transform(const LineSplitter())) {
          if (line.trim().isEmpty) continue;
          try {
            final obj = jsonDecode(line) as Map<String, dynamic>;
            if (obj['event'] == 'message') {
              final rawMsg = (obj['message'] ?? '').toString();
              if (rawMsg.startsWith('{')) {
                final pkt = jsonDecode(rawMsg) as Map<String, dynamic>;
                onSignalPacket?.call(pkt);
              }
            }
          } catch (_) {}
        }
      } catch (_) {
        await Future.delayed(const Duration(seconds: 3));
      } finally {
        try {
          client?.close(force: true);
        } catch (_) {}
      }
    }
  }

  Future<void> sendFastSignal(String targetNodeId, Map<String, dynamic> envelope) async {
    try {
      final topic = deriveCallTopic(targetNodeId);
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final req = await client.postUrl(Uri.https('ntfy.sh', topic));
      req.headers.set('Title', 'c');
      req.headers.set('Priority', 'urgent');
      req.write(jsonEncode(envelope));
      final resp = await req.close();
      await resp.drain();
      client.close();
    } catch (_) {}
  }
}

class FastCallBus {
  FastCallBus._();
  static final FastCallBus instance = FastCallBus._();
  final List<Map<String, dynamic>> _queue = [];
  void Function(String peerId, String kind, Map<String, dynamic> data)? _listener;

  set listener(void Function(String peerId, String kind, Map<String, dynamic> data)? fn) {
    _listener = fn;
    if (fn != null && _queue.isNotEmpty) {
      final copy = List<Map<String, dynamic>>.from(_queue);
      _queue.clear();
      for (final item in copy) {
        fn(item['peerId'] as String, item['kind'] as String,
            item['data'] as Map<String, dynamic>);
      }
    }
  }

  void dispatch(String peerId, String kind, Map<String, dynamic> data) {
    if (_listener != null) {
      _listener!(peerId, kind, data);
    } else if (kind == 'CALL_ICE' || kind == 'CALL_ANSWER') {
      _queue.add({'peerId': peerId, 'kind': kind, 'data': data});
    }
  }
}

class FastP2PCallScreen extends StatefulWidget {
  final String peerNodeId;
  final String peerName;
  final String peerAvatarPath;
  final bool isIncoming;
  final bool isVideo;
  final String? remoteOfferSdp;
  final bool isArabic;
  final Future<void> Function(String kind, Map<String, dynamic> payload) onSendSignal;

  const FastP2PCallScreen({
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
  State<FastP2PCallScreen> createState() => _FastP2PCallScreenState();
}

class _FastP2PCallScreenState extends State<FastP2PCallScreen> {
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _remoteDescSet = false;
  bool _connected = false;
  bool _ringingIncoming = false;
  bool _muted = false;
  bool _speakerOn = true;
  int _seconds = 0;
  Timer? _callTimer;
  Timer? _ringTimer;

  @override
  void initState() {
    super.initState();
    _ringingIncoming = widget.isIncoming;
    _speakerOn = widget.isVideo;
    _startRingFeedback();
    _bootCall();
  }

  void _startRingFeedback() {
    _ringTimer?.cancel();
    _ringTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
      if (!mounted || _connected) {
        _ringTimer?.cancel();
        return;
      }
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.heavyImpact();
    });
  }

  Future<void> _flushCandidates() async {
    if (_pc == null || !_remoteDescSet) return;
    final list = List<RTCIceCandidate>.from(_pendingCandidates);
    _pendingCandidates.clear();
    for (final c in list) {
      try {
        await _pc!.addCandidate(c);
      } catch (_) {}
    }
  }

  Future<void> _bootCall() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
    await Permission.microphone.request();
    if (widget.isVideo) {
      await Permission.camera.request();
    }

    FastCallBus.instance.listener = (peerId, kind, data) async {
      if (peerId != widget.peerNodeId || !mounted) return;
      if (kind == 'CALL_ANSWER') {
        final sdp = (data['sdp'] ?? '').toString();
        if (_pc != null && sdp.isNotEmpty) {
          await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
          _remoteDescSet = true;
          await _flushCandidates();
          _markConnected();
        }
      } else if (kind == 'CALL_ICE') {
        final cand = data['candidate'] as Map<String, dynamic>?;
        if (cand != null) {
          final ice = RTCIceCandidate(
            cand['candidate']?.toString(),
            cand['sdpMid']?.toString(),
            cand['sdpMLineIndex'] as int?,
          );
          if (_pc != null && _remoteDescSet) {
            await _pc!.addCandidate(ice);
          } else {
            _pendingCandidates.add(ice);
          }
        }
      } else if (kind == 'CALL_END') {
        _hangup(sendSignal: false);
      }
    };

    if (!widget.isIncoming) {
      await _startWebRtc(isCaller: true);
    }
  }

  void _markConnected() {
    if (_connected) return;
    _ringTimer?.cancel();
    setState(() {
      _connected = true;
      _ringingIncoming = false;
    });
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  Future<void> _startWebRtc({required bool isCaller}) async {
    await WebRTC.initialize(options: {
      'androidAudioConfiguration': AndroidAudioConfiguration.communication.toMap(),
    });

    _pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:google.com'},
        {'urls': 'stun:google.com'},
        {'urls': 'stun:cloudflare.com'},
      ],
      'sdpSemantics': 'unified-plan',
    });

    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': widget.isVideo ? {'facingMode': 'user'} : false,
    });
    _localRenderer.srcObject = _localStream;

    for (final t in _localStream!.getTracks()) {
      t.enabled = true;
      await _pc!.addTrack(t, _localStream!);
    }

    _pc!.onTrack = (RTCTrackEvent ev) {
      if (ev.streams.isNotEmpty && mounted) {
        final stream = ev.streams[0];
        for (final at in stream.getAudioTracks()) {
          at.enabled = true;
        }
        setState(() {
          _remoteRenderer.srcObject = stream;
        });
        _markConnected();
      }
    };

    _pc!.onIceCandidate = (RTCIceCandidate cand) {
      if (cand.candidate != null) {
        widget.onSendSignal('CALL_ICE', {
          'candidate': {
            'candidate': cand.candidate,
            'sdpMid': cand.sdpMid,
            'sdpMLineIndex': cand.sdpMLineIndex,
          }
        });
      }
    };

    _pc!.onConnectionState = (RTCPeerConnectionState st) {
      if (st == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _markConnected();
      } else if (st == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          st == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _hangup(sendSignal: false);
      }
    };

    for (final t in _localStream!.getAudioTracks()) {
      await Helper.setMicrophoneMute(false, t);
    }
    await Helper.setSpeakerphoneOn(_speakerOn);

    if (isCaller) {
      final offer = await _pc!.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': widget.isVideo,
      });
      await _pc!.setLocalDescription(offer);
      await widget.onSendSignal('CALL_OFFER', {
        'video': widget.isVideo,
        'sdp': offer.sdp,
      });
    } else if (widget.remoteOfferSdp != null) {
      await _pc!.setRemoteDescription(
          RTCSessionDescription(widget.remoteOfferSdp!, 'offer'));
      _remoteDescSet = true;
      await _flushCandidates();
      final answer = await _pc!.createAnswer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': widget.isVideo,
      });
      await _pc!.setLocalDescription(answer);
      await widget.onSendSignal('CALL_ANSWER', {
        'sdp': answer.sdp,
      });
      _markConnected();
    }
  }

  Future<void> _acceptCall() async {
    _ringTimer?.cancel();
    setState(() => _ringingIncoming = false);
    await _startWebRtc(isCaller: false);
  }

  Future<void> _hangup({bool sendSignal = true}) async {
    if (sendSignal) {
      unawaited(widget.onSendSignal('CALL_END', {}));
    }
    FastCallBus.instance.listener = null;
    _ringTimer?.cancel();
    _callTimer?.cancel();
    try {
      for (final t in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _localStream?.dispose();
      await _pc?.close();
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    FastCallBus.instance.listener = null;
    _ringTimer?.cancel();
    _callTimer?.cancel();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  String _fmt(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    final status = _ringingIncoming
        ? (ar
            ? (widget.isVideo ? 'مكالمة فيديو واردة...' : 'مكالمة صوتية واردة...')
            : (widget.isVideo ? 'Incoming video call...' : 'Incoming voice call...'))
        : (_connected
            ? _fmt(_seconds)
            : (ar ? 'جارٍ الرنين والاتصال المباشر...' : 'Ringing P2P...'));

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Stack(
          children: [
            if (!widget.isVideo)
              SizedBox(width: 1, height: 1, child: RTCVideoView(_remoteRenderer)),
            if (widget.isVideo && _connected)
              Positioned.fill(
                child: RTCVideoView(
                  _remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            if (widget.isVideo && !_ringingIncoming)
              Positioned(
                top: 20,
                right: 20,
                width: 110,
                height: 155,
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
                  padding: const EdgeInsets.only(top: 52),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 46,
                        backgroundColor: const Color(0xFF2563EB),
                        backgroundImage: (widget.peerAvatarPath.isNotEmpty &&
                                File(widget.peerAvatarPath).existsSync())
                            ? FileImage(File(widget.peerAvatarPath))
                            : null,
                        child: (widget.peerAvatarPath.isEmpty ||
                                !File(widget.peerAvatarPath).existsSync())
                            ? Text(
                                widget.peerName.isNotEmpty
                                    ? widget.peerName[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                    fontSize: 34,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold),
                              )
                            : null,
                      ),
                      const SizedBox(height: 16),
                      Text(widget.peerName,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text(status,
                          style: const TextStyle(
                              color: Color(0xFF93C5FD), fontSize: 15)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 42),
                  child: _ringingIncoming
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            FloatingActionButton.large(
                              heroTag: 'reject_call_btn',
                              backgroundColor: Colors.redAccent,
                              onPressed: () => _hangup(sendSignal: true),
                              child: const Icon(Icons.call_end_rounded,
                                  color: Colors.white, size: 32),
                            ),
                            FloatingActionButton.large(
                              heroTag: 'accept_call_btn',
                              backgroundColor: const Color(0xFF16A34A),
                              onPressed: _acceptCall,
                              child: Icon(
                                widget.isVideo
                                    ? Icons.videocam_rounded
                                    : Icons.call_rounded,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton.filled(
                              style: IconButton.styleFrom(
                                  backgroundColor: Colors.white12,
                                  padding: const EdgeInsets.all(16)),
                              icon: Icon(
                                  _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                                  color: Colors.white),
                              onPressed: () async {
                                setState(() => _muted = !_muted);
                                for (final t in _localStream?.getAudioTracks() ??
                                    <MediaStreamTrack>[]) {
                                  t.enabled = !_muted;
                                  await Helper.setMicrophoneMute(_muted, t);
                                }
                              },
                            ),
                            if (widget.isVideo)
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                    backgroundColor: Colors.white12,
                                    padding: const EdgeInsets.all(16)),
                                icon: const Icon(Icons.cameraswitch_rounded,
                                    color: Colors.white),
                                onPressed: () async {
                                  final tracks = _localStream?.getVideoTracks() ??
                                      <MediaStreamTrack>[];
                                  if (tracks.isNotEmpty) {
                                    await Helper.switchCamera(tracks.first);
                                  }
                                },
                              )
                            else
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                    backgroundColor: Colors.white12,
                                    padding: const EdgeInsets.all(16)),
                                icon: Icon(
                                    _speakerOn
                                        ? Icons.volume_up_rounded
                                        : Icons.hearing_rounded,
                                    color: Colors.white),
                                onPressed: () async {
                                  setState(() => _speakerOn = !_speakerOn);
                                  await Helper.setSpeakerphoneOn(_speakerOn);
                                },
                              ),
                            FloatingActionButton.large(
                              heroTag: 'end_call_btn',
                              backgroundColor: Colors.redAccent,
                              onPressed: () => _hangup(sendSignal: true),
                              child: const Icon(Icons.call_end_rounded,
                                  color: Colors.white, size: 32),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
