import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

const MethodChannel _nativeCallChannel = MethodChannel('p2p_direct/native');

class FastCallBus {
  FastCallBus._();
  static final FastCallBus instance = FastCallBus._();
  bool isScreenOpen = false;
  String lastOfferId = '';
  void Function(String peerId, String kind, Map<String, dynamic> data)? _listener;

  set listener(void Function(String peerId, String kind, Map<String, dynamic> data)? fn) {
    _listener = fn;
  }

  void dispatch(String peerId, String kind, Map<String, dynamic> data) {
    _listener?.call(peerId, kind, data);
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
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  bool _connected = false;
  bool _ringingIncoming = false;
  bool _muted = false;
  bool _speakerOn = false;
  int _seconds = 0;
  int _chunkSeq = 0;
  Timer? _callTimer;
  Timer? _ringbackTimer;
  Timer? _voiceLoopTimer;
  bool _recordingNow = false;
  String _tempDir = '';

  @override
  void initState() {
    super.initState();
    FastCallBus.instance.isScreenOpen = true;
    _ringingIncoming = widget.isIncoming;
    _speakerOn = widget.isVideo;
    if (widget.isIncoming) {
      _nativeCallChannel.invokeMethod('startRingtone').catchError((_) {});
    } else {
      _startCallerDialTone();
    }
    _initCall();
  }

  void _startCallerDialTone() {
    _ringbackTimer?.cancel();
    _nativeCallChannel.invokeMethod('playDialTone').catchError((_) {});
    _ringbackTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_connected && mounted) {
        _nativeCallChannel.invokeMethod('playDialTone').catchError((_) {});
      }
    });
  }

  Future<void> _initCall() async {
    await [Permission.microphone, if (widget.isVideo) Permission.camera].request();
    _tempDir = (await getTemporaryDirectory()).path;
    FastCallBus.instance.listener = (peerId, kind, data) async {
      if (peerId != widget.peerNodeId || !mounted) return;
      if (kind == 'CALL_ANSWER') {
        _ringbackTimer?.cancel();
        _markConnected();
      } else if (kind == 'CALL_END') {
        _hangup(sendSignal: false);
      } else if (kind == 'CALL_AUDIO') {
        final b64 = (data['b64'] ?? '').toString();
        if (b64.isNotEmpty) {
          final f = File('$_tempDir/in_call_${DateTime.now().microsecondsSinceEpoch}.m4a');
          await f.writeAsBytes(base64Decode(b64));
          await _player.play(DeviceFileSource(f.path));
        }
      }
    };
    if (!widget.isIncoming) {
      await widget.onSendSignal('CALL_OFFER', {'video': widget.isVideo, 'sdp': 'IROH_DIRECT_CALL_${DateTime.now().millisecondsSinceEpoch}'});
    }
  }

  void _markConnected() {
    if (_connected) return;
    setState(() {
      _connected = true;
      _ringingIncoming = false;
    });
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
    _startLiveVoiceStream();
  }

  void _startLiveVoiceStream() {
    _voiceLoopTimer?.cancel();
    _voiceLoopTimer = Timer.periodic(const Duration(milliseconds: 550), (_) async {
      if (!_connected || _muted || _recordingNow || !mounted) return;
      _recordingNow = true;
      try {
        final path = '$_tempDir/out_chunk_${_chunkSeq++}.m4a';
        await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 16000), path: path);
        await Future.delayed(const Duration(milliseconds: 450));
        final saved = await _recorder.stop();
        if (saved != null && File(saved).existsSync() && _connected && !_muted) {
          final bytes = await File(saved).readAsBytes();
          if (bytes.length > 200) {
            await widget.onSendSignal('CALL_AUDIO', {'b64': base64Encode(bytes)});
          }
          try { await File(saved).delete(); } catch (_) {}
        }
      } catch (_) {}
      _recordingNow = false;
    });
  }

  Future<void> _acceptCall() async {
    _nativeCallChannel.invokeMethod('stopRingtone').catchError((_) {});
    await widget.onSendSignal('CALL_ANSWER', {'video': widget.isVideo});
    _markConnected();
  }

  void _hangup({bool sendSignal = true}) {
    _nativeCallChannel.invokeMethod('stopRingtone').catchError((_) {});
    _ringbackTimer?.cancel();
    _callTimer?.cancel();
    _voiceLoopTimer?.cancel();
    if (sendSignal) widget.onSendSignal('CALL_END', {});
    if (mounted) Navigator.of(context).pop();
  }

  String _fmtDuration(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    FastCallBus.instance.isScreenOpen = false;
    FastCallBus.instance.listener = null;
    _nativeCallChannel.invokeMethod('stopRingtone').catchError((_) {});
    _ringbackTimer?.cancel();
    _callTimer?.cancel();
    _voiceLoopTimer?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 48),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 52,
                    backgroundColor: const Color(0xFF1E293B),
                    backgroundImage: widget.peerAvatarPath.isNotEmpty && File(widget.peerAvatarPath).existsSync() ? FileImage(File(widget.peerAvatarPath)) : null,
                    child: (widget.peerAvatarPath.isEmpty || !File(widget.peerAvatarPath).existsSync()) ? Text(widget.peerName.isNotEmpty ? widget.peerName[0].toUpperCase() : '?', style: const TextStyle(fontSize: 38, color: Colors.white)) : null,
                  ),
                  const SizedBox(height: 18),
                  Text(widget.peerName, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    _connected ? _fmtDuration(_seconds) : (_ringingIncoming ? (ar ? (widget.isVideo ? 'مكالمة فيديو واردة...' : 'مكالمة صوتية واردة...') : 'Incoming call...') : (ar ? 'جاري الاتصال المشفر عبر Iroh...' : 'Calling via Iroh...')),
                    style: TextStyle(color: _connected ? const Color(0xFF4ADE80) : Colors.white70, fontSize: 16),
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
                        FloatingActionButton.large(heroTag: 'rej', backgroundColor: Colors.redAccent, onPressed: () => _hangup(), child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 34)),
                        FloatingActionButton.large(heroTag: 'acc', backgroundColor: const Color(0xFF22C55E), onPressed: _acceptCall, child: const Icon(Icons.call_rounded, color: Colors.white, size: 34)),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: _muted ? Colors.white : Colors.white12, padding: const EdgeInsets.all(16)),
                          icon: Icon(_muted ? Icons.mic_off_rounded : Icons.mic_rounded, color: _muted ? Colors.black : Colors.white),
                          onPressed: () => setState(() => _muted = !_muted),
                        ),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: _speakerOn ? Colors.white : Colors.white12, padding: const EdgeInsets.all(16)),
                          icon: Icon(_speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded, color: _speakerOn ? Colors.black : Colors.white),
                          onPressed: () async {
                            setState(() => _speakerOn = !_speakerOn);
                            await _player.setAudioContext(AudioContext(android: AudioContextAndroid(usageType: _speakerOn ? AndroidUsageType.media : AndroidUsageType.voiceCommunication, audioMode: _speakerOn ? AndroidAudioMode.normal : AndroidAudioMode.inCommunication)));
                          },
                        ),
                        FloatingActionButton.large(heroTag: 'end', backgroundColor: Colors.redAccent, onPressed: () => _hangup(), child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 34)),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
