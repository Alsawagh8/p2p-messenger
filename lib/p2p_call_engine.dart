import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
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
  set listener(void Function(String peerId, String kind, Map<String, dynamic> data)? fn) => _listener = fn;
  void dispatch(String peerId, String kind, Map<String, dynamic> data) => _listener?.call(peerId, kind, data);
}

class FastP2PCallScreen extends StatefulWidget {
  final String peerNodeId, peerName, peerAvatarPath;
  final bool isIncoming, isVideo, isArabic;
  final String? remoteOfferSdp;
  final Future<void> Function(String kind, Map<String, dynamic> payload) onSendSignal;
  const FastP2PCallScreen({super.key, required this.peerNodeId, required this.peerName, required this.peerAvatarPath, required this.isIncoming, required this.isVideo, this.remoteOfferSdp, required this.isArabic, required this.onSendSignal});
  @override
  State<FastP2PCallScreen> createState() => _FastP2PCallScreenState();
}

class _FastP2PCallScreenState extends State<FastP2PCallScreen> {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _player2 = AudioPlayer();
  bool _usePlayer2 = false;
  CameraController? _camCtrl;
  List<CameraDescription> _cameras = [];
  int _camIdx = 0;
  Uint8List? _remoteFrameBytes;
  bool _connected = false, _ringingIncoming = false, _muted = false, _speakerOn = false, _recordingNow = false, _capturingFrame = false, _disposed = false;
  int _seconds = 0, _chunkSeq = 0;
  Timer? _callTimer, _ringbackTimer, _voiceLoopTimer, _videoLoopTimer;
  String _tempDir = '';

  @override
  void initState() {
    super.initState();
    FastCallBus.instance.isScreenOpen = true;
    _ringingIncoming = widget.isIncoming;
    _speakerOn = widget.isVideo;
    final callCtx = AudioContext(android: AudioContextAndroid(isSpeakerphoneOn: true, contentType: AndroidContentType.music, usageType: AndroidUsageType.media, audioMode: AndroidAudioMode.normal, audioFocus: AndroidAudioFocus.none));
    _player.setAudioContext(callCtx);
    _player2.setAudioContext(callCtx);
    if (widget.isIncoming) {
      _nativeCallChannel.invokeMethod('startRingtone').catchError((_) {});
    } else {
      _startCallerDialTone();
    }
    _setupTunnelSession();
  }

  void _startCallerDialTone() {
    _ringbackTimer?.cancel();
    _nativeCallChannel.invokeMethod('playDialTone').catchError((_) {});
    _ringbackTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_connected && !_disposed && mounted) _nativeCallChannel.invokeMethod('playDialTone').catchError((_) {});
    });
  }

  Future<void> _setupTunnelSession() async {
    await [Permission.microphone, if (widget.isVideo) Permission.camera].request();
    if (_disposed) return;
    _tempDir = (await getTemporaryDirectory()).path;
    if (widget.isVideo) {
      try {
        _cameras = await availableCameras();
        if (_cameras.isNotEmpty) {
          _camIdx = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
          if (_camIdx < 0) _camIdx = 0;
          await _bindCamera(_cameras[_camIdx]);
        }
      } catch (_) {}
    }
    FastCallBus.instance.listener = (peerId, kind, data) async {
      if (peerId != widget.peerNodeId || _disposed || !mounted) return;
      if (kind == 'CALL_ANSWER') {
        _ringbackTimer?.cancel();
        _beginLiveMedia();
      } else if (kind == 'CALL_END') {
        _endCallCleanly(notifyPeer: false);
      } else if (kind == 'CALL_AUDIO') {
        final b64 = (data['b64'] ?? '').toString();
        if (b64.isNotEmpty && !_disposed) {
          final f = File('$_tempDir/in_call_${DateTime.now().microsecondsSinceEpoch}.wav');
          await f.writeAsBytes(base64Decode(b64));
          if (!_disposed) {
            final activeP = _usePlayer2 ? _player2 : _player;
            _usePlayer2 = !_usePlayer2;
            await activeP.setVolume(1.0);
            await activeP.play(DeviceFileSource(f.path));
          }
        }
      } else if (kind == 'CALL_VIDEO') {
        final b64 = (data['b64'] ?? '').toString();
        if (b64.isNotEmpty && !_disposed && mounted) setState(() => _remoteFrameBytes = base64Decode(b64));
      }
    };
    if (!widget.isIncoming) {
      await widget.onSendSignal('CALL_OFFER', {'video': widget.isVideo, 'sdp': 'IROH_V2_CALL_${DateTime.now().millisecondsSinceEpoch}'});
    }
  }

  Future<void> _bindCamera(CameraDescription desc) async {
    final prev = _camCtrl;
    _camCtrl = CameraController(desc, ResolutionPreset.low, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
    await _camCtrl!.initialize();
    await prev?.dispose();
    if (!_disposed && mounted) setState(() {});
  }

  void _beginLiveMedia() {
    if (_connected || _disposed) return;
    setState(() { _connected = true; _ringingIncoming = false; });
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) { if (!_disposed && mounted) setState(() => _seconds++); });
    _voiceLoopTimer?.cancel();
    _voiceLoopTimer = Timer.periodic(const Duration(milliseconds: 520), (_) async {
      if (!_connected || _muted || _recordingNow || _disposed || !mounted) return;
      _recordingNow = true;
      try {
        final path = '$_tempDir/out_chunk_${_chunkSeq++}.wav';
        await _recorder.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: path);
        await Future.delayed(const Duration(milliseconds: 420));
        final saved = await _recorder.stop();
        if (saved != null && File(saved).existsSync() && _connected && !_muted && !_disposed) {
          final bytes = await File(saved).readAsBytes();
          if (bytes.length > 200) await widget.onSendSignal('CALL_AUDIO', {'b64': base64Encode(bytes)});
          try { await File(saved).delete(); } catch (_) {}
        }
      } catch (_) {}
      _recordingNow = false;
    });
    if (widget.isVideo) {
      _videoLoopTimer?.cancel();
      _videoLoopTimer = Timer.periodic(const Duration(milliseconds: 650), (_) async {
        if (!_connected || _capturingFrame || _camCtrl == null || !_camCtrl!.value.isInitialized || _disposed || !mounted) return;
        _capturingFrame = true;
        try {
          final xFile = await _camCtrl!.takePicture();
          final bytes = await File(xFile.path).readAsBytes();
          if (!_disposed) await widget.onSendSignal('CALL_VIDEO', {'b64': base64Encode(bytes)});
          try { await File(xFile.path).delete(); } catch (_) {}
        } catch (_) {}
        _capturingFrame = false;
      });
    }
  }

  Future<void> _answerIncomingCall() async {
    _nativeCallChannel.invokeMethod('stopRingtone').catchError((_) {});
    await widget.onSendSignal('CALL_ANSWER', {'video': widget.isVideo});
    _beginLiveMedia();
  }

  void _endCallCleanly({bool notifyPeer = true}) {
    _nativeCallChannel.invokeMethod('stopRingtone').catchError((_) {});
    _ringbackTimer?.cancel(); _callTimer?.cancel(); _voiceLoopTimer?.cancel(); _videoLoopTimer?.cancel();
    if (notifyPeer) widget.onSendSignal('CALL_END', {});
    if (mounted) Navigator.of(context).pop();
  }

  String _fmtDuration(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _disposed = true;
    _connected = false;
    FastCallBus.instance.isScreenOpen = false;
    FastCallBus.instance.listener = null;
    _nativeCallChannel.invokeMethod('stopRingtone').catchError((_) {});
    _ringbackTimer?.cancel(); _callTimer?.cancel(); _voiceLoopTimer?.cancel(); _videoLoopTimer?.cancel();
    Future.delayed(const Duration(milliseconds: 700), () {
      try { _camCtrl?.dispose(); } catch (_) {}
      try { _recorder.dispose(); } catch (_) {}
      try { _player.dispose(); _player2.dispose(); } catch (_) {}
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.isVideo && _remoteFrameBytes != null) Image.memory(_remoteFrameBytes!, fit: BoxFit.cover, gaplessPlayback: true),
          Container(color: (widget.isVideo && _remoteFrameBytes != null) ? Colors.black26 : Colors.transparent),
          if (widget.isVideo && _camCtrl != null && _camCtrl!.value.isInitialized)
            Positioned(top: 52, right: 16, width: 112, height: 158, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: CameraPreview(_camCtrl!))),
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Column(
                    children: [
                      if (!widget.isVideo || _remoteFrameBytes == null)
                        CircleAvatar(radius: 52, backgroundColor: const Color(0xFF1E293B), backgroundImage: widget.peerAvatarPath.isNotEmpty && File(widget.peerAvatarPath).existsSync() ? FileImage(File(widget.peerAvatarPath)) : null, child: (widget.peerAvatarPath.isEmpty || !File(widget.peerAvatarPath).existsSync()) ? Text(widget.peerName.isNotEmpty ? widget.peerName[0].toUpperCase() : '?', style: const TextStyle(fontSize: 38, color: Colors.white)) : null),
                      const SizedBox(height: 18),
                      Text(widget.peerName, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text(_connected ? _fmtDuration(_seconds) : (_ringingIncoming ? (ar ? (widget.isVideo ? 'مكالمة فيديو واردة...' : 'مكالمة صوتية واردة...') : 'Incoming call...') : (ar ? 'جاري الاتصال...' : 'Calling via Iroh...')), style: TextStyle(color: _connected ? const Color(0xFF4ADE80) : Colors.white70, fontSize: 16)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 42),
                  child: _ringingIncoming
                      ? Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                          FloatingActionButton.large(heroTag: 'rej', backgroundColor: Colors.redAccent, onPressed: () => _endCallCleanly(), child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 34)),
                          FloatingActionButton.large(heroTag: 'acc', backgroundColor: const Color(0xFF22C55E), onPressed: _answerIncomingCall, child: const Icon(Icons.call_rounded, color: Colors.white, size: 34)),
                        ])
                      : Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                          IconButton.filled(style: IconButton.styleFrom(backgroundColor: _muted ? Colors.white : Colors.white12, padding: const EdgeInsets.all(16)), icon: Icon(_muted ? Icons.mic_off_rounded : Icons.mic_rounded, color: _muted ? Colors.black : Colors.white), onPressed: () => setState(() => _muted = !_muted)),
                          if (widget.isVideo && _cameras.length > 1) IconButton.filled(style: IconButton.styleFrom(backgroundColor: Colors.white12, padding: const EdgeInsets.all(16)), icon: const Icon(Icons.cameraswitch_rounded, color: Colors.white), onPressed: () async { _camIdx = (_camIdx + 1) % _cameras.length; await _bindCamera(_cameras[_camIdx]); }),
                          IconButton.filled(style: IconButton.styleFrom(backgroundColor: _speakerOn ? Colors.white : Colors.white12, padding: const EdgeInsets.all(16)), icon: Icon(_speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded, color: _speakerOn ? Colors.black : Colors.white), onPressed: () async { setState(() => _speakerOn = !_speakerOn); final ctx = AudioContext(android: AudioContextAndroid(isSpeakerphoneOn: _speakerOn, contentType: AndroidContentType.music, usageType: _speakerOn ? AndroidUsageType.media : AndroidUsageType.voiceCommunication, audioMode: AndroidAudioMode.normal, audioFocus: AndroidAudioFocus.none)); await _player.setAudioContext(ctx); await _player2.setAudioContext(ctx); }),
                          FloatingActionButton.large(heroTag: 'end', backgroundColor: Colors.redAccent, onPressed: () => _endCallCleanly(), child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 34)),
                        ]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
