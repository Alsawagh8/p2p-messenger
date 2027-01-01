import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'dart:math' as math;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'app_i18n.dart';

class ProCameraRecipient {
  final String id;
  final String name;
  const ProCameraRecipient({required this.id, required this.name});
}

class ProCameraResult {
  final String filePath;
  final String fileName;
  final String caption;
  final bool isVideo;
  final bool viewOnce;
  final List<String> extraRecipientIds;
  final String locationTag;
  ProCameraResult({
    required this.filePath,
    required this.fileName,
    required this.caption,
    required this.isVideo,
    this.viewOnce = false,
    this.extraRecipientIds = const [],
    this.locationTag = '',
  });
}

class _CamFilter {
  final Color badgeColor;
  final List<double> matrix;
  const _CamFilter(this.badgeColor, this.matrix);
}

const List<_CamFilter> _proFilters = [
  _CamFilter(Color(0xFFFFFFFF), [1,0,0,0,0, 0,1,0,0,0, 0,0,1,0,0, 0,0,0,1,0]),
  _CamFilter(Color(0xFFF59E0B), [1.15,0.05,0,0,10, 0.02,1.05,0,0,4, 0,0,0.85,0,-6, 0,0,0,1,0]),
  _CamFilter(Color(0xFF38BDF8), [0.88,0,0.04,0,-4, 0,1.02,0.04,0,2, 0.04,0.06,1.18,0,12, 0,0,0,1,0]),
  _CamFilter(Color(0xFFEC4899), [1.28,-0.08,-0.08,0,6, -0.08,1.28,-0.08,0,6, -0.08,-0.08,1.28,0,6, 0,0,0,1,0]),
  _CamFilter(Color(0xFF64748B), [0.33,0.59,0.11,0,0, 0.33,0.59,0.11,0,0, 0.33,0.59,0.11,0,0, 0,0,0,1,0]),
  _CamFilter(Color(0xFFB45309), [0.393,0.769,0.189,0,0, 0.349,0.686,0.168,0,0, 0.272,0.534,0.131,0,0, 0,0,0,1,0]),
  _CamFilter(Color(0xFFA855F7), [1.12,0.06,0.06,0,14, 0.04,1.12,0.06,0,14, 0.04,0.06,1.16,0,16, 0,0,0,1,0]),
];

class ProCameraScreen extends StatefulWidget {
  final bool startInVideoMode;
  final String initialCaption;
  const ProCameraScreen({super.key, this.startInVideoMode = false, this.initialCaption = ''});

  @override
  State<ProCameraScreen> createState() => _ProCameraScreenState();
}

class _ProCameraScreenState extends State<ProCameraScreen> with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _camIdx = 0;
  int _primaryBackIdx = 0;
  int _primaryFrontIdx = 1;
  int? _wideFrontIdx;
  bool _frontWideMode = false;
  bool _isVideoMode = false;
  bool _isRecording = false;
  int _recSeconds = 0;
  Timer? _recTimer;
  FlashMode _flashMode = FlashMode.off;
  bool _nightModeSupported = false;
  bool _nightModeEnabled = false;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  static List<double>? _savedBackStops;
  static List<double>? _savedFrontStops;
  List<double> _hardwareZoomStops = [];
  final ValueNotifier<double> _zoomNotifier = ValueNotifier<double>(1.0);
  double _baseZoom = 1.0;
  bool _zoomBusy = false;
  double? _queuedZoom;
  int _filterIndex = 0;
  bool _showFiltersBar = false;
  Offset? _focusPoint;
  Timer? _focusHideTimer;
  bool _frontFlashOverlay = false;
  bool _actionLock = false;
  String? _initError;

  Future<void> _loadCameraPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('saved_camera_flash_mode') ?? 'off';
      final mode = saved == 'torch'
          ? FlashMode.torch
          : (saved == 'auto' ? FlashMode.auto : FlashMode.off);
      bool nightOk = false;
      try {
        nightOk = await const MethodChannel('p2p_direct/native').invokeMethod<bool>('isNightModeSupported') ?? false;
      } catch (_) {}
      if (mounted) {
        setState(() {
          _flashMode = mode;
          _nightModeSupported = nightOk;
        });
      }
      if (_controller != null && _controller!.value.isInitialized) {
        try { await _controller!.setFlashMode(mode); } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _openSystemCameraApp() async {
    if (_actionLock || _isRecording) return;
    _actionLock = true;
    try {
      final picker = ImagePicker();
      final XFile? picked = _isVideoMode
          ? await picker.pickVideo(source: ImageSource.camera)
          : await picker.pickImage(source: ImageSource.camera);
      final path = picked?.path;
      if (path != null && path.isNotEmpty && File(path).existsSync() && mounted) {
        final finalPath = _isVideoMode ? path : await _applyColorFilterToPhoto(path);
        if (!mounted) return;
        final res = await Navigator.of(context).push<ProCameraResult>(
          MaterialPageRoute(
            builder: (_) => CapturedMediaReviewScreen(
              filePath: finalPath,
              isVideo: _isVideoMode,
              initialCaption: widget.initialCaption,
            ),
          ),
        );
        if (res != null && mounted) Navigator.of(context).pop(res);
      }
    } catch (_) {
    } finally {
      _actionLock = false;
    }
  }

  Future<void> _toggleNightMode() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final next = !_nightModeEnabled;
    setState(() => _nightModeEnabled = next);
    try {
      if (next) {
        if (_flashMode != FlashMode.off) {
          setState(() => _flashMode = FlashMode.off);
          try { await ctrl.setFlashMode(FlashMode.off); } catch (_) {}
        }
        final maxExp = await ctrl.getMaxExposureOffset();
        if (maxExp > 0) {
          await ctrl.setExposureOffset((maxExp * 0.65).clamp(0.0, maxExp));
        }
      } else {
        await ctrl.setExposureOffset(0.0);
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(WakelockPlus.enable());
    _isVideoMode = widget.startInVideoMode;
    unawaited(_loadCameraPreferences());
    _initCameras();
  }

  Future<void> _initCameras() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) setState(() => _initError = tr('لا توجد كاميرا متاحة', 'No camera available'));
        return;
      }
      final bIdx = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
      final frontIndices = <int>[];
      for (int i = 0; i < _cameras.length; i++) {
        if (_cameras[i].lensDirection == CameraLensDirection.front) frontIndices.add(i);
      }
      _primaryBackIdx = bIdx >= 0 ? bIdx : 0;
      _primaryFrontIdx = frontIndices.isNotEmpty ? frontIndices.first : _primaryBackIdx;
      _wideFrontIdx = null;
      _camIdx = _primaryBackIdx;
      await _startCamera(_camIdx);
    } catch (e) {
      if (mounted) setState(() => _initError = e.toString());
    }
  }

  Future<void> _startCamera(int index) async {
    final prev = _controller;
    _controller = null;
    if (mounted) setState(() {});
    await prev?.dispose();

    final cam = _cameras[index % _cameras.length];
    final ctrl = CameraController(cam, ResolutionPreset.high, enableAudio: true);
    try {
      await ctrl.initialize();
      _minZoom = await ctrl.getMinZoomLevel();
      _maxZoom = await ctrl.getMaxZoomLevel();
      if (_maxZoom < _minZoom) _maxZoom = _minZoom;
      final isFront = cam.lensDirection == CameraLensDirection.front;
      final prefs = await SharedPreferences.getInstance();

      if (isFront) {
        if (_savedFrontStops == null) {
          final cachedF = prefs.getStringList('cached_front_zoom_stops_v4');
          if (cachedF != null && cachedF.isNotEmpty) {
            _savedFrontStops = cachedF.map((e) => double.tryParse(e) ?? 1.0).toList();
          } else {
            List<double> fStops = [];
            try {
              final rawFront = await const MethodChannel('p2p_direct/native').invokeMethod<List<dynamic>>('getCameraZoomStops', {'isFront': true});
              fStops = rawFront?.map((e) => (e as num).toDouble()).toList() ?? [];
            } catch (_) {}
            fStops = fStops.where((s) => s >= _minZoom - 0.05 && s <= _maxZoom + 0.05).toList();
            if (_minZoom < 0.96 && !fStops.any((s) => s < 0.96)) {
              fStops.insert(0, double.parse(_minZoom.toStringAsFixed(1)));
            }
            if (!fStops.contains(1.0) && _minZoom <= 1.0 && _maxZoom >= 1.0) {
              fStops.add(1.0);
            }
            if (fStops.isEmpty) fStops.add(1.0);
            fStops = fStops.toSet().toList()..sort();
            _savedFrontStops = fStops;
            await prefs.setStringList('cached_front_zoom_stops_v4', fStops.map((e) => e.toString()).toList());
          }
        }
        _hardwareZoomStops = _savedFrontStops!;
      } else {
        if (_savedBackStops == null) {
          final cachedB = prefs.getStringList('cached_back_zoom_stops_v3');
          if (cachedB != null && cachedB.isNotEmpty) {
            _savedBackStops = cachedB.map((e) => double.tryParse(e) ?? 1.0).toList();
          } else {
            List<double> bStops = [];
            try {
              final rawStops = await const MethodChannel('p2p_direct/native').invokeMethod<List<dynamic>>('getCameraZoomStops', {'isFront': false});
              bStops = rawStops?.map((e) => (e as num).toDouble()).toList() ?? [];
            } catch (_) {}
            bStops = bStops.where((s) => s >= _minZoom - 0.05 && s <= _maxZoom + 0.05).toList();
            if (_minZoom < 0.85 && !bStops.any((s) => s < 0.95)) {
              bStops.insert(0, double.parse(_minZoom.toStringAsFixed(1)));
            }
            if (!bStops.contains(1.0) && _minZoom <= 1.0 && _maxZoom >= 1.0) {
              bStops.add(1.0);
            }
            if ((bStops.contains(5.0) || bStops.contains(10.0)) && !bStops.contains(2.0) && _maxZoom >= 2.0) {
              bStops.add(2.0);
            }
            if (bStops.contains(5.0) && !bStops.contains(10.0) && _maxZoom >= 10.0) {
              bStops.add(10.0);
            }
            if (bStops.length <= 1) {
              if (_minZoom < 0.85) bStops.add(double.parse(_minZoom.toStringAsFixed(1)));
              if (!bStops.contains(1.0)) bStops.add(1.0);
              if (_maxZoom >= 2.0) bStops.add(2.0);
              if (_maxZoom >= 3.0) bStops.add(3.0);
              if (_maxZoom >= 5.0) bStops.add(5.0);
              if (_maxZoom >= 10.0) bStops.add(10.0);
            }
            bStops = bStops.toSet().toList()..sort();
            _savedBackStops = bStops;
            await prefs.setStringList('cached_back_zoom_stops_v3', bStops.map((e) => e.toString()).toList());
          }
        }
        _hardwareZoomStops = _savedBackStops!;
      }

      // اختيار العدسة الافتراضية: الشخص الواحد (last stop) للأمامية، و 1.0x للخلفية
      final double initialTarget = isFront
          ? (_hardwareZoomStops.isNotEmpty ? _hardwareZoomStops.first : 1.0)
          : ((_minZoom <= 1.0 && _maxZoom >= 1.0) ? 1.0 : _minZoom);
      final clampedInitial = initialTarget.clamp(_minZoom, _maxZoom);
      _zoomNotifier.value = clampedInitial;
      try { await ctrl.setZoomLevel(clampedInitial); } catch (_) {}
      try { await ctrl.setFlashMode(_flashMode); } catch (_) {}
      if (!mounted) { await ctrl.dispose(); return; }
      if (_nightModeEnabled) {
        try {
          final maxExp = await ctrl.getMaxExposureOffset();
          if (maxExp > 0) {
            await ctrl.setExposureOffset((maxExp * 0.65).clamp(0.0, maxExp));
          }
        } catch (_) {}
      }
      setState(() { _controller = ctrl; _initError = null; });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller == ctrl && ctrl.value.isInitialized) {
          _setZoomInstant(clampedInitial);
        }
      });
      for (final delayMs in [180, 450]) {
        Future.delayed(Duration(milliseconds: delayMs), () async {
          if (!mounted || _controller != ctrl || !ctrl.value.isInitialized) return;
          try {
            final nudge = (clampedInitial + 0.004).clamp(_minZoom, _maxZoom);
            await ctrl.setZoomLevel(nudge);
            await ctrl.setZoomLevel(clampedInitial);
            _zoomNotifier.value = clampedInitial;
          } catch (_) {}
        });
      }
    } catch (e) {
      if (mounted) setState(() => _initError = e.toString());
    }
  }

  void _setZoomInstant(double target) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final double exactTarget = target < 0.95 ? _minZoom : target;
    final double clamped = exactTarget.clamp(_minZoom, _maxZoom);
    final double prevZoom = _zoomNotifier.value;
    _zoomNotifier.value = clamped;
    if (_zoomBusy) {
      _queuedZoom = clamped;
      return;
    }
    _zoomBusy = true;
    () async {
      try {
        if (clamped < 0.98 && prevZoom > 1.4 && _minZoom <= 1.0 && _maxZoom >= 1.0) {
          await ctrl.setZoomLevel(1.0);
        }
        await ctrl.setZoomLevel(clamped);
      } catch (_) {
        try { await ctrl.setZoomLevel(clamped); } catch (_) {}
      } finally {
        _zoomBusy = false;
        final q = _queuedZoom;
        _queuedZoom = null;
        if (q != null && (q - clamped).abs() > 0.005) {
          _setZoomInstant(q);
        }
      }
    }();
  }

  List<double> _buildDeviceZoomStops() {
    if (_hardwareZoomStops.isNotEmpty) return _hardwareZoomStops;
    final isFront = _cameras.isNotEmpty && _cameras[_camIdx].lensDirection == CameraLensDirection.front;
    if (isFront) {
      final stops = <double>[];
      if (_minZoom < 0.96) stops.add(double.parse(_minZoom.toStringAsFixed(1)));
      stops.add(1.0);
      return stops;
    }
    if (_maxZoom <= _minZoom + 0.05) return [];
    final stops = <double>[];
    if (_minZoom < 0.95) stops.add(double.parse(_minZoom.toStringAsFixed(1)));
    if (_minZoom <= 1.0 && _maxZoom >= 1.0) stops.add(1.0);
    for (final candidate in [2.0, 3.0, 5.0]) {
      if (candidate <= _maxZoom + 0.01) stops.add(candidate);
    }
    return stops;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final ctrl = _controller;
    if (state == AppLifecycleState.paused) {
      _controller = null;
      ctrl?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null || !_controller!.value.isInitialized) {
        _startCamera(_camIdx);
      }
    }
  }

  Future<void> _switchCamera() async {
    if (_primaryBackIdx == _primaryFrontIdx || _isRecording || _actionLock) return;
    _actionLock = true;
    try {
      final currentlyFront = _cameras.isNotEmpty && _cameras[_camIdx].lensDirection == CameraLensDirection.front;
      _frontWideMode = false;
      _camIdx = currentlyFront ? _primaryBackIdx : _primaryFrontIdx;
      await _startCamera(_camIdx);
    } finally {
      _actionLock = false;
    }
  }

  Future<void> _cycleFlash() async {
    final next = _flashMode == FlashMode.off
        ? FlashMode.torch
        : (_flashMode == FlashMode.torch ? FlashMode.auto : FlashMode.off);
    setState(() {
      _flashMode = next;
      if (next != FlashMode.off) _nightModeEnabled = false;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_camera_flash_mode', next == FlashMode.torch ? 'torch' : (next == FlashMode.auto ? 'auto' : 'off'));
    } catch (_) {}
    try {
      if (next != FlashMode.off) {
        await _controller?.setExposureOffset(0.0);
      }
      await _controller?.setFlashMode(next);
    } catch (_) {
      if (next == FlashMode.torch) {
        try { await _controller?.setFlashMode(FlashMode.always); } catch (_) {}
      }
    }
  }

  Future<void> _onTapFocus(TapDownDetails details, BoxConstraints box) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final dx = (details.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
    final dy = (details.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
    setState(() => _focusPoint = details.localPosition);
    _focusHideTimer?.cancel();
    _focusHideTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _focusPoint = null);
    });
    try {
      await ctrl.setFocusPoint(Offset(dx, dy));
      await ctrl.setExposurePoint(Offset(dx, dy));
    } catch (_) {}
  }

  Future<String> _applyColorFilterToPhoto(String rawPath) async {
    if (_filterIndex == 0) return rawPath;
    final bytes = await File(rawPath).readAsBytes();
    final src = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final paint = Paint()..colorFilter = ColorFilter.matrix(_proFilters[_filterIndex].matrix);
    canvas.drawImage(src, Offset.zero, paint);
    final outImg = await rec.endRecording().toImage(src.width, src.height);
    final byteData = await outImg.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return rawPath;
    final dir = await getTemporaryDirectory();
    final outFile = File('${dir.path}/flt_${DateTime.now().millisecondsSinceEpoch}.png');
    await outFile.writeAsBytes(byteData.buffer.asUint8List());
    return outFile.path;
  }

  Future<void> _capturePhoto() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || ctrl.value.isTakingPicture || _actionLock) return;
    _actionLock = true;
    final isFront = _cameras[_camIdx].lensDirection == CameraLensDirection.front;
    if (isFront && (_flashMode == FlashMode.always || _flashMode == FlashMode.torch)) {
      setState(() => _frontFlashOverlay = true);
      await Future.delayed(const Duration(milliseconds: 220));
    } else {
      try { await ctrl.setFlashMode(_flashMode); } catch (_) {}
    }
    try {
      final shot = await ctrl.takePicture();
      if (_frontFlashOverlay && mounted) setState(() => _frontFlashOverlay = false);
      final finalPath = await _applyColorFilterToPhoto(shot.path);
      if (!mounted) return;
      final res = await Navigator.of(context).push<ProCameraResult>(
        MaterialPageRoute(builder: (_) => CapturedMediaReviewScreen(filePath: finalPath, isVideo: false, initialCaption: widget.initialCaption)),
      );
      if (res != null && mounted) Navigator.of(context).pop(res);
    } catch (_) {
      if (_frontFlashOverlay && mounted) setState(() => _frontFlashOverlay = false);
    } finally {
      _actionLock = false;
    }
  }

  Future<void> _toggleVideoRecording() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _actionLock) return;
    _actionLock = true;
    try {
      if (!_isRecording) {
        if (_flashMode == FlashMode.always || _flashMode == FlashMode.torch) {
          try { await ctrl.setFlashMode(FlashMode.torch); } catch (_) {}
        }
        await ctrl.startVideoRecording();
        setState(() { _isRecording = true; _recSeconds = 0; });
        _recTimer?.cancel();
        _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted && _isRecording) {
            setState(() => _recSeconds++);
            if (_recSeconds >= 60) _toggleVideoRecording();
          }
        });
      } else {
        _recTimer?.cancel();
        final vid = await ctrl.stopVideoRecording();
        try { await ctrl.setFlashMode(_flashMode == FlashMode.torch ? FlashMode.torch : FlashMode.off); } catch (_) {}
        setState(() => _isRecording = false);
        if (!mounted) return;
        final res = await Navigator.of(context).push<ProCameraResult>(
          MaterialPageRoute(builder: (_) => CapturedMediaReviewScreen(filePath: vid.path, isVideo: true, initialCaption: widget.initialCaption)),
        );
        if (res != null && mounted) Navigator.of(context).pop(res);
      }
    } catch (_) {
      if (mounted) setState(() => _isRecording = false);
    } finally {
      _actionLock = false;
    }
  }

  @override
  void dispose() {
    unawaited(WakelockPlus.disable());
    WidgetsBinding.instance.removeObserver(this);
    _recTimer?.cancel();
    _focusHideTimer?.cancel();
    _zoomNotifier.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final ready = ctrl != null && ctrl.value.isInitialized;
    final stops = _buildDeviceZoomStops();

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            if (_isRecording) return;
            final vx = details.primaryVelocity ?? 0;
            if (vx.abs() > 220) setState(() => _isVideoMode = !_isVideoMode);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (ready)
                LayoutBuilder(
                  builder: (ctx, box) {
                    final previewSize = ctrl.value.previewSize;
                    final previewW = previewSize != null ? previewSize.height : box.maxWidth;
                    final previewH = previewSize != null ? previewSize.width : box.maxHeight;
                    return GestureDetector(
                      onDoubleTap: _switchCamera,
                      onTapDown: (d) => _onTapFocus(d, box),
                      onScaleStart: (_) => _baseZoom = _zoomNotifier.value,
                      onScaleUpdate: (d) {
                        if (d.pointerCount >= 2 || (d.scale - 1.0).abs() > 0.01) {
                          _setZoomInstant(_baseZoom * d.scale);
                        }
                      },
                      child: ClipRect(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: previewW,
                            height: previewH,
                            child: ColorFiltered(
                              colorFilter: ColorFilter.matrix(_proFilters[_filterIndex].matrix),
                              child: CameraPreview(ctrl),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                )
              else if (_initError != null)
                Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_initError!, style: const TextStyle(color: Colors.white70))))
              else
                const Center(child: CircularProgressIndicator(color: Colors.white)),

              if (_frontFlashOverlay) Container(color: Colors.white.withValues(alpha: 0.92)),

              if (_focusPoint != null)
                Positioned(
                  left: _focusPoint!.dx - 32,
                  top: _focusPoint!.dy - 32,
                  child: Container(width: 64, height: 64, decoration: BoxDecoration(border: Border.all(color: const Color(0xFFFACC15), width: 2), shape: BoxShape.circle)),
                ),

              // Top Bar (Close + Flash only)
              Positioned(
                top: 8, left: 12, right: 12,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      style: IconButton.styleFrom(backgroundColor: Colors.black45),
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    if (_isRecording)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(16)),
                        child: Text('00:${_recSeconds.toString().padLeft(2, '0')}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                      ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          style: IconButton.styleFrom(backgroundColor: Colors.black45),
                          tooltip: tr('كاميرا الهاتف الافتراضية', 'System Camera'),
                          icon: const Icon(Icons.camera_alt_outlined, color: Colors.white, size: 22),
                          onPressed: _openSystemCameraApp,
                        ),
                        const SizedBox(width: 8),
                        if (_nightModeSupported) ...[
                          IconButton(
                            style: IconButton.styleFrom(backgroundColor: Colors.black45),
                            tooltip: tr('التصوير الليلي', 'Night Mode'),
                            icon: Icon(
                              _nightModeEnabled ? Icons.nightlight_round : Icons.nightlight_outlined,
                              color: _nightModeEnabled ? const Color(0xFFFACC15) : Colors.white,
                              size: 22,
                            ),
                            onPressed: _toggleNightMode,
                          ),
                          const SizedBox(width: 8),
                        ],
                        IconButton(
                          style: IconButton.styleFrom(backgroundColor: Colors.black45),
                          icon: Icon(
                            _flashMode == FlashMode.off ? Icons.flash_off_rounded : (_flashMode == FlashMode.auto ? Icons.flash_auto_rounded : Icons.flash_on_rounded),
                            color: _flashMode == FlashMode.off ? Colors.white : const Color(0xFFFACC15),
                            size: 24,
                          ),
                          onPressed: _cycleFlash,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Bottom Controls (Filters bar, Zoom stops, Switch + Shutter + Filters button, Photo/Video tabs)
              Positioned(
                left: 0, right: 0, bottom: 12,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_showFiltersBar)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: SizedBox(
                          height: 52,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            itemCount: _proFilters.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 12),
                            itemBuilder: (_, idx) {
                              final selected = idx == _filterIndex;
                              final f = _proFilters[idx];
                              return GestureDetector(
                                onTap: () => setState(() => _filterIndex = idx),
                                child: Container(
                                  width: 46, height: 46,
                                  padding: const EdgeInsets.all(2.5),
                                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? const Color(0xFFFACC15) : Colors.white54, width: selected ? 2.5 : 1.2)),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(colors: [f.badgeColor, f.badgeColor.withValues(alpha: 0.45)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),

                    if (ready && stops.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: ValueListenableBuilder<double>(
                            valueListenable: _zoomNotifier,
                            builder: (_, zVal, __) {
                              final isFrontCam = _cameras.isNotEmpty && _cameras[_camIdx].lensDirection == CameraLensDirection.front;
                              final hasRealDualFront = stops.length >= 2 && stops.first < 0.98;
                              if (isFrontCam && !hasRealDualFront) return const SizedBox.shrink();
                              if (isFrontCam && hasRealDualFront) {
                                final wideZ = stops.first;
                                final singleZ = stops.last;
                                final isWideActive = (zVal - wideZ).abs() <= (zVal - singleZ).abs();
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(24)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      GestureDetector(
                                        onTap: () => _setZoomInstant(wideZ),
                                        child: Container(
                                          width: 38, height: 38,
                                          margin: const EdgeInsets.symmetric(horizontal: 3),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(shape: BoxShape.circle, color: isWideActive ? Colors.white24 : Colors.transparent),
                                          child: Icon(Icons.group_outlined, color: isWideActive ? const Color(0xFFFACC15) : Colors.white, size: 21),
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: () => _setZoomInstant(singleZ),
                                        child: Container(
                                          width: 38, height: 38,
                                          margin: const EdgeInsets.symmetric(horizontal: 3),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(shape: BoxShape.circle, color: !isWideActive ? Colors.white24 : Colors.transparent),
                                          child: Icon(Icons.person_outline_rounded, color: !isWideActive ? const Color(0xFFFACC15) : Colors.white, size: 21),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(24)),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: stops.map((s) {
                                    final active = (zVal - s).abs() < 0.35;
                                    final label = s < 1.0 ? '.${(s * 10).round()}' : (active ? '${zVal.toStringAsFixed(zVal == zVal.roundToDouble() ? 0 : 1)}x' : '${s.toInt()}');
                                    return GestureDetector(
                                      onTap: () => _setZoomInstant(s),
                                      child: Container(
                                        width: 34, height: 34,
                                        margin: const EdgeInsets.symmetric(horizontal: 2),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(shape: BoxShape.circle, color: active ? Colors.white24 : Colors.transparent),
                                        child: Text(label, style: TextStyle(color: active ? const Color(0xFFFACC15) : Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              );
                            },
                          ),
                        ),
                      ),

                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (_cameras.length > 1)
                              IconButton(
                                style: IconButton.styleFrom(backgroundColor: Colors.black45, padding: const EdgeInsets.all(12)),
                                icon: const Icon(Icons.sync_rounded, color: Colors.white, size: 26),
                                onPressed: _switchCamera,
                              )
                            else
                              const SizedBox(width: 48),
                            GestureDetector(
                              onTap: _isVideoMode ? _toggleVideoRecording : _capturePhoto,
                              child: Container(
                                width: 74, height: 74,
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3.5)),
                                child: Container(
                                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                  child: _isVideoMode
                                      ? Center(
                                          child: AnimatedContainer(
                                            duration: const Duration(milliseconds: 180),
                                            width: _isRecording ? 24 : 28,
                                            height: _isRecording ? 24 : 28,
                                            decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(_isRecording ? 6 : 20)),
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: _showFiltersBar || _filterIndex > 0 ? const Color(0xFFFACC15) : Colors.black45,
                                padding: const EdgeInsets.all(12),
                              ),
                              icon: Icon(
                                Icons.blur_circular_rounded,
                                color: _showFiltersBar || _filterIndex > 0 ? Colors.black : Colors.white,
                                size: 26,
                              ),
                              onPressed: () => setState(() => _showFiltersBar = !_showFiltersBar),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GestureDetector(
                          onTap: _isRecording ? null : () => setState(() => _isVideoMode = false),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                            child: Text(tr('صورة', 'Photo'), style: TextStyle(color: !_isVideoMode ? const Color(0xFFFACC15) : Colors.white70, fontWeight: !_isVideoMode ? FontWeight.bold : FontWeight.normal, fontSize: 15)),
                          ),
                        ),
                        GestureDetector(
                          onTap: _isRecording ? null : () => setState(() => _isVideoMode = true),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                            child: Text(tr('فيديو', 'Video'), style: TextStyle(color: _isVideoMode ? const Color(0xFFFACC15) : Colors.white70, fontWeight: _isVideoMode ? FontWeight.bold : FontWeight.normal, fontSize: 15)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StickerShapePainter extends CustomPainter {
  final String kind;
  const _StickerShapePainter(this.kind);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = const Color(0xFF10B981)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = const Color(0xFFECFDF5)
      ..style = PaintingStyle.fill;

    if (kind == 'arrow') {
      canvas.drawLine(Offset(w * 0.20, h * 0.80), Offset(w * 0.78, h * 0.22), stroke);
      final p = Path()
        ..moveTo(w * 0.82, h * 0.18)
        ..lineTo(w * 0.56, h * 0.22)
        ..lineTo(w * 0.78, h * 0.44)
        ..close();
      canvas.drawPath(p, Paint()..color = const Color(0xFF10B981));
    } else if (kind == 'circle') {
      canvas.drawCircle(Offset(w / 2, h / 2), w * 0.38, stroke);
    } else if (kind == 'box') {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.15, h * 0.15, w * 0.70, h * 0.70), const Radius.circular(14)), stroke);
    } else if (kind == 'bubble') {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.10, h * 0.16, w * 0.80, h * 0.54), const Radius.circular(18));
      canvas.drawRRect(r, fill);
      canvas.drawRRect(r, stroke);
      final tail = Path()
        ..moveTo(w * 0.28, h * 0.70)
        ..lineTo(w * 0.20, h * 0.88)
        ..lineTo(w * 0.44, h * 0.70);
      canvas.drawPath(tail, fill);
      canvas.drawPath(tail, stroke);
    } else if (kind == 'cloud') {
      final path = Path()
        ..addOval(Rect.fromCircle(center: Offset(w * 0.32, h * 0.48), radius: w * 0.18))
        ..addOval(Rect.fromCircle(center: Offset(w * 0.50, h * 0.36), radius: w * 0.22))
        ..addOval(Rect.fromCircle(center: Offset(w * 0.68, h * 0.48), radius: w * 0.18))
        ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.22, h * 0.44, w * 0.56, h * 0.24), const Radius.circular(14)));
      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
      canvas.drawCircle(Offset(w * 0.28, h * 0.78), 5.5, fill);
      canvas.drawCircle(Offset(w * 0.28, h * 0.78), 5.5, stroke);
      canvas.drawCircle(Offset(w * 0.20, h * 0.88), 3.5, fill);
      canvas.drawCircle(Offset(w * 0.20, h * 0.88), 3.5, stroke);
    } else if (kind == 'clock') {
      final c = Offset(w / 2, h / 2);
      final rad = w * 0.42;
      canvas.drawCircle(c, rad, Paint()..color = Colors.white);
      canvas.drawCircle(c, rad, stroke);
      for (int i = 0; i < 12; i++) {
        final a = (i * 30.0) * 3.14159265 / 180.0 - 1.5707963;
        final p1 = Offset(c.dx + rad * 0.78 * math.cos(a), c.dy + rad * 0.78 * math.sin(a));
        final p2 = Offset(c.dx + rad * 0.90 * math.cos(a), c.dy + rad * 0.90 * math.sin(a));
        canvas.drawLine(p1, p2, Paint()..color = const Color(0xFF0F172A)..strokeWidth = (i % 3 == 0 ? 3.2 : 1.8));
      }
      final now = DateTime.now();
      final minAng = (now.minute / 60.0) * 6.2831853 - 1.5707963;
      final hrAng = (((now.hour % 12) + now.minute / 60.0) / 12.0) * 6.2831853 - 1.5707963;
      canvas.drawLine(c, Offset(c.dx + rad * 0.48 * math.cos(hrAng), c.dy + rad * 0.48 * math.sin(hrAng)), Paint()..color = const Color(0xFF0F172A)..strokeWidth = 4.2..strokeCap = StrokeCap.round);
      canvas.drawLine(c, Offset(c.dx + rad * 0.72 * math.cos(minAng), c.dy + rad * 0.72 * math.sin(minAng)), Paint()..color = const Color(0xFFDC2626)..strokeWidth = 3.0..strokeCap = StrokeCap.round);
      canvas.drawCircle(c, 4.2, Paint()..color = const Color(0xFF047857));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _OverlayStickerItem {
  final String id;
  final String kind;
  final String payload;
  Offset pos;
  double scale;
  _OverlayStickerItem({required this.id, required this.kind, required this.payload, required this.pos, this.scale = 1.0});
}

class CapturedMediaReviewScreen extends StatefulWidget {
  final String filePath;
  final bool isVideo;
  final String initialCaption;
  final String recipientName;
  final List<ProCameraRecipient> availableRecipients;

  const CapturedMediaReviewScreen({
    super.key,
    required this.filePath,
    required this.isVideo,
    required this.initialCaption,
    this.recipientName = '',
    this.availableRecipients = const [],
  });

  @override
  State<CapturedMediaReviewScreen> createState() => CapturedMediaReviewScreenState();
}

class CapturedMediaReviewScreenState extends State<CapturedMediaReviewScreen> {
  late String _path;
  late bool _isVideo;
  late TextEditingController _capCtrl;
  VideoPlayerController? _vidCtrl;
  bool _viewOnce = false;
  final Set<String> _extraRecipientIds = {};
  static bool _seenPrivacySheet = false;
  final List<_OverlayStickerItem> _overlays = [];
  final GlobalKey _composeKey = GlobalKey();
  double _baseScale = 1.0;
  String _realLocationLabel = '';
  double? _realLat;
  double? _realLng;
  String _attachedLocationTag = '';
  bool _isInlineTextTyping = false;
  final TextEditingController _inlineTextCtrl = TextEditingController();
  Color _inlineTextColor = Colors.white;

  @override
  void initState() {
    super.initState();
    _path = widget.filePath;
    _isVideo = widget.isVideo;
    _capCtrl = TextEditingController(text: widget.initialCaption);
    _initVideoIfNeeded();
    _fetchRealLocation();
  }

  Future<void> _fetchRealLocation() async {
    try {
      final res = await const MethodChannel('p2p_direct/native').invokeMapMethod<String, dynamic>('requestAndGetLocation');
      if (mounted && res != null) {
        final lbl = (res['label'] ?? '').toString().trim();
        final lat = (res['lat'] as num?)?.toDouble();
        final lng = (res['lng'] as num?)?.toDouble();
        setState(() {
          if (lbl.isNotEmpty) _realLocationLabel = lbl;
          _realLat = lat;
          _realLng = lng;
        });
      }
    } catch (_) {}
  }

  void _initVideoIfNeeded() {
    _vidCtrl?.dispose();
    _vidCtrl = null;
    if (_isVideo) {
      _vidCtrl = VideoPlayerController.file(File(_path))
        ..initialize().then((_) {
          if (mounted) {
            setState(() {});
            _vidCtrl?.setLooping(true);
            _vidCtrl?.play();
          }
        });
    }
  }

  @override
  void dispose() {
    _vidCtrl?.dispose();
    _capCtrl.dispose();
    super.dispose();
  }
  String _formatNowTime() {
    final now = DateTime.now();
    final h12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final mm = now.minute.toString().padLeft(2, '0');
    final suffix = tr(now.hour >= 12 ? 'م' : 'ص', now.hour >= 12 ? 'PM' : 'AM');
    return '$h12:$mm $suffix';
  }

  Widget _buildStickerWidget(String kind, {double size = 90}) {
    const snapShadow = [
      Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 2)),
      Shadow(color: Colors.black54, blurRadius: 16, offset: Offset(0, 4)),
    ];
    if (kind == 'time') {
      return Text(
        _formatNowTime(),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w400,
          fontSize: size > 70 ? 34 : 18,
          shadows: snapShadow,
        ),
      );
    }
    if (kind == 'location') {
      final locTxt = _realLocationLabel.isNotEmpty ? _realLocationLabel : tr('تحديد الموقع...', 'Locating...');
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.location_pin, color: const Color(0xFFEF4444), size: size > 70 ? 30 : 18, shadows: snapShadow),
          const SizedBox(width: 4),
          Text(
            locTxt,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w400,
              fontSize: size > 70 ? 28 : 14,
              shadows: snapShadow,
            ),
          ),
        ],
      );
    }
    if (kind == 'place_badge') {
      final placeTxt = _realLocationLabel.isNotEmpty ? _realLocationLabel : tr('المنطقة الحالية', 'Current Area');
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            placeTxt,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w400,
              fontSize: size > 70 ? 32 : 15,
              letterSpacing: 0.4,
              shadows: snapShadow,
            ),
          ),
          Text(
            _formatNowTime(),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontWeight: FontWeight.w400,
              fontSize: size > 70 ? 18 : 11,
              shadows: snapShadow,
            ),
          ),
        ],
      );
    }
    return SizedBox(width: size, height: size, child: CustomPaint(painter: _StickerShapePainter(kind)));
  }

  void _addOverlay(String kind, String payload) {
    final sz = MediaQuery.of(context).size;
    setState(() {
      _overlays.add(_OverlayStickerItem(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        kind: kind,
        payload: payload,
        pos: Offset(sz.width * 0.35, sz.height * 0.35),
      ));
    });
  }

  Future<void> _bakeOverlaysIfAny() async {
    if (_isVideo || _overlays.isEmpty) return;
    try {
      final boundary = _composeKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final img = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null) {
        final dir = await getTemporaryDirectory();
        final out = File('${dir.path}/baked_${DateTime.now().millisecondsSinceEpoch}.png');
        await out.writeAsBytes(byteData.buffer.asUint8List());
        _path = out.path;
        _overlays.clear();
      }
    } catch (_) {}
  }

  Future<void> _openDirectPaintEditor() async {
    if (_isVideo) return;
    await _bakeOverlaysIfAny();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaintEditor.file(
          File(_path),
          initConfigs: PaintEditorInitConfigs(
            theme: ThemeData.dark(),
            configs: ProImageEditorConfigs(
              i18n: I18n(
                various: I18nVarious(loadingDialogMsg: tr('يرجى الانتظار...', 'Please wait...')),
                paintEditor: I18nPaintEditor(
                  bottomNavigationBarText: tr('رسم', 'Paint'),
                  done: tr('تم', 'Done'),
                  back: tr('رجوع', 'Back'),
                  undo: tr('تراجع', 'Undo'),
                  redo: tr('إعادة', 'Redo'),
                  eraser: tr('ممحاة', 'Eraser'),
                  lineWidth: tr('سمك الخط', 'Line width'),
                  freestyle: tr('حر', 'Freehand'),
                  arrow: tr('سهم', 'Arrow'),
                  line: tr('خط', 'Line'),
                  rectangle: tr('مربع', 'Rectangle'),
                  circle: tr('دائرة', 'Circle'),
                  dashLine: tr('متقطع', 'Dashed'),
                ),
              ),
            ),
            callbacks: ProImageEditorCallbacks(
              onImageEditingComplete: (bytes) async {
                final dir = await getTemporaryDirectory();
                final out = File('${dir.path}/paint_${DateTime.now().millisecondsSinceEpoch}.jpg');
                await out.writeAsBytes(bytes);
                if (mounted) {
                  setState(() => _path = out.path);
                  Navigator.of(context).pop();
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  void _openDirectTextDialog() {
    if (_isVideo) return;
    _inlineTextCtrl.clear();
    setState(() => _isInlineTextTyping = true);
  }

  void _commitInlineText() {
    final txt = _inlineTextCtrl.text.trim();
    if (txt.isNotEmpty) {
      _addOverlay('text:${_inlineTextColor.toARGB32()}', txt);
    }
    setState(() => _isInlineTextTyping = false);
  }

  Future<void> _openDirectStickersSheet() async {
    if (_isVideo) return;
    await _fetchRealLocation();
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    var customPaths = List<String>.from(prefs.getStringList('direct_custom_stickers_v1') ?? []);
    if (!mounted) return;
    const stickerKinds = ['time', 'clock', 'location', 'place_badge', 'arrow', 'circle', 'box', 'bubble', 'cloud'];
    final coffeeAssets = List.generate(12, (i) => 'assets/stickers/coffee/c${i + 1}.png');
    final charAssets = List.generate(12, (i) => 'assets/stickers/characters/ch${i + 1}.png');
    final celebAssets = List.generate(12, (i) => 'assets/stickers/celebration/ce${i + 1}.png');

    Widget buildAssetGrid(BuildContext sheetCtx, List<String> assets) {
      return GridView.builder(
        padding: const EdgeInsets.all(14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 12, crossAxisSpacing: 12),
        itemCount: assets.length,
        itemBuilder: (_, i) => GestureDetector(
          onTap: () {
            Navigator.pop(sheetCtx);
            _addOverlay('asset', assets[i]);
          },
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(16)),
            child: Image.asset(assets[i], fit: BoxFit.contain),
          ),
        ),
      );
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSState) => DefaultTabController(
          length: 5,
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.48,
            child: Column(
              children: [
                TabBar(
                  isScrollable: true,
                  indicatorColor: const Color(0xFF10B981),
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white54,
                  tabs: [
                    Tab(text: tr('الوقت والموقع', 'Time & Place')),
                    const Tab(text: '☕'),
                    const Tab(text: '🥳'),
                    const Tab(text: '🎉'),
                    Tab(text: tr('+ ملصقاتي', '+ My Stickers')),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      SingleChildScrollView(
                        padding: const EdgeInsets.all(14),
                        child: Wrap(
                          spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center,
                          children: stickerKinds.map((kind) => GestureDetector(
                            onTap: () {
                              Navigator.pop(ctx);
                              if (kind == 'location') {
                                final lbl = _realLocationLabel.isNotEmpty ? _realLocationLabel : tr('الموقع الحالي', 'Current Location');
                                if (_realLat != null && _realLng != null) {
                                  _attachedLocationTag = '[LOC:${_realLat!.toStringAsFixed(6)},${_realLng!.toStringAsFixed(6)}|$lbl]';
                                } else {
                                  _attachedLocationTag = '[LOC:0,0|$lbl]';
                                }
                              }
                              _addOverlay('widget', kind);
                            },
                            child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)), child: _buildStickerWidget(kind, size: 54)),
                          )).toList(),
                        ),
                      ),
                      buildAssetGrid(ctx, coffeeAssets),
                      buildAssetGrid(ctx, charAssets),
                      buildAssetGrid(ctx, celebAssets),
                      GridView.builder(
                        padding: const EdgeInsets.all(14),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 12, crossAxisSpacing: 12),
                        itemCount: customPaths.length + 2,
                        itemBuilder: (_, i) {
                          if (i == 0) {
                            return GestureDetector(
                              onTap: () async {
                                final pick = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true);
                                if (pick != null && pick.files.isNotEmpty) {
                                  final appDir = await getApplicationDocumentsDirectory();
                                  final stDir = Directory('${appDir.path}/custom_stickers');
                                  if (!await stDir.exists()) await stDir.create(recursive: true);
                                  int idx = 0;
                                  for (final f in pick.files) {
                                    if (f.path != null && File(f.path!).existsSync()) {
                                      final saved = await File(f.path!).copy('${stDir.path}/st_${DateTime.now().millisecondsSinceEpoch}_${idx++}.png');
                                      customPaths.insert(0, saved.path);
                                    }
                                  }
                                  await prefs.setStringList('direct_custom_stickers_v1', customPaths);
                                  setSState(() {});
                                }
                              },
                              child: Container(
                                decoration: BoxDecoration(color: const Color(0xFF047857).withValues(alpha: 0.25), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF10B981), width: 1.6)),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.add_photo_alternate_rounded, color: Color(0xFF34D399), size: 28),
                                    const SizedBox(height: 3),
                                    Text(tr('استيراد حزمة', 'Import Pack'), style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 10.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                                  ],
                                ),
                              ),
                            );
                          }
                          if (i == 1) {
                            return GestureDetector(
                              onTap: () async {
                                final pick = await FilePicker.platform.pickFiles(type: FileType.image);
                                if (pick == null || pick.files.single.path == null) return;
                                final srcPath = pick.files.single.path!;
                                if (!ctx.mounted) return;
                                final capCtrl = TextEditingController();
                                final caption = await showDialog<String>(
                                  context: ctx,
                                  builder: (dCtx) => AlertDialog(
                                    backgroundColor: const Color(0xFF111827),
                                    title: Text(tr('إنشاء ملصق ريأكشن مع نص', 'Create Meme Sticker'), style: const TextStyle(color: Colors.white, fontSize: 16)),
                                    content: TextField(
                                      controller: capCtrl,
                                      autofocus: true,
                                      style: const TextStyle(color: Colors.white),
                                      decoration: InputDecoration(
                                        hintText: tr('مثال: والله إنك كفو / روق / مقضية...', 'e.g. Reaction caption...'),
                                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                                      ),
                                    ),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(dCtx), child: Text(tr('إلغاء', 'Cancel'))),
                                      FilledButton(
                                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
                                        onPressed: () => Navigator.pop(dCtx, capCtrl.text.trim()),
                                        child: Text(tr('إنشاء وحفظ', 'Create')),
                                      ),
                                    ],
                                  ),
                                );
                                if (caption == null) return;
                                final appDir = await getApplicationDocumentsDirectory();
                                final stDir = Directory('${appDir.path}/custom_stickers');
                                if (!await stDir.exists()) await stDir.create(recursive: true);
                                final outFile = File('${stDir.path}/meme_${DateTime.now().millisecondsSinceEpoch}.png');
                                try {
                                  final rawBytes = await File(srcPath).readAsBytes();
                                  final codec = await ui.instantiateImageCodec(rawBytes, targetWidth: 320, targetHeight: 320);
                                  final frame = await codec.getNextFrame();
                                  final img = frame.image;
                                  final w = img.width.toDouble();
                                  final h = img.height.toDouble();
                                  final recorder = ui.PictureRecorder();
                                  final canvas = Canvas(recorder);
                                  final rrect = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), const Radius.circular(28));
                                  canvas.clipRRect(rrect);
                                  canvas.drawImage(img, Offset.zero, Paint());
                                  if (caption.isNotEmpty) {
                                    final strokeTp = TextPainter(
                                      text: TextSpan(
                                        text: caption,
                                        style: TextStyle(
                                          fontSize: (w * 0.13).clamp(18.0, 36.0),
                                          fontWeight: FontWeight.w900,
                                          foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = 4.5..color = Colors.black,
                                        ),
                                      ),
                                      textAlign: TextAlign.center,
                                      textDirection: TextDirection.rtl,
                                    )..layout(maxWidth: w - 16);
                                    final fillTp = TextPainter(
                                      text: TextSpan(
                                        text: caption,
                                        style: TextStyle(
                                          fontSize: (w * 0.13).clamp(18.0, 36.0),
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                        ),
                                      ),
                                      textAlign: TextAlign.center,
                                      textDirection: TextDirection.rtl,
                                    )..layout(maxWidth: w - 16);
                                    final dx = (w - fillTp.width) / 2;
                                    final dy = h - fillTp.height - 10;
                                    strokeTp.paint(canvas, Offset(dx, dy));
                                    fillTp.paint(canvas, Offset(dx, dy));
                                  }
                                  final pic = recorder.endRecording();
                                  final rendered = await pic.toImage(img.width, img.height);
                                  final pngData = await rendered.toByteData(format: ui.ImageByteFormat.png);
                                  if (pngData != null) {
                                    await outFile.writeAsBytes(pngData.buffer.asUint8List());
                                    customPaths.insert(0, outFile.path);
                                    await prefs.setStringList('direct_custom_stickers_v1', customPaths);
                                    setSState(() {});
                                  }
                                } catch (_) {}
                              },
                              child: Container(
                                decoration: BoxDecoration(color: const Color(0xFF1D4ED8).withValues(alpha: 0.25), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF60A5FA), width: 1.6)),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.auto_fix_high_rounded, color: Color(0xFF93C5FD), size: 28),
                                    const SizedBox(height: 3),
                                    Text(tr('إنشاء ملصق', 'Create Sticker'), style: const TextStyle(color: Color(0xFFBFDBFE), fontSize: 10.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                                  ],
                                ),
                              ),
                            );
                          }
                          final p = customPaths[i - 2];
                          return GestureDetector(
                            onTap: () {
                              Navigator.pop(ctx);
                              _addOverlay('file_sticker', p);
                            },
                            onLongPress: () async {
                              final del = await showDialog<bool>(
                                context: ctx,
                                builder: (dCtx) => AlertDialog(
                                  backgroundColor: const Color(0xFF111827),
                                  title: Text(tr('حذف الملصق؟', 'Delete sticker?'), style: const TextStyle(color: Colors.white, fontSize: 16)),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(dCtx, false), child: Text(tr('إلغاء', 'Cancel'))),
                                    FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)), onPressed: () => Navigator.pop(dCtx, true), child: Text(tr('حذف', 'Delete'))),
                                  ],
                                ),
                              );
                              if (del == true) {
                                customPaths.removeAt(i - 2);
                                await prefs.setStringList('direct_custom_stickers_v1', customPaths);
                                try { await File(p).delete(); } catch (_) {}
                                setSState(() {});
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(16)),
                              child: Image.file(File(p), fit: BoxFit.contain),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openDirectEmojiSheet() async {
    if (_isVideo) return;
    const categories = <String, List<String>>{
      '😀': ['😀','😃','😄','😁','😆','😅','😂','🤣','😊','😇','🙂','🙃','😉','😌','😍','🥰','😘','😗','😙','😚','😋','😛','😝','😜','🤪','🤨','🧐','🤓','😎','🥸','🤩','🥳','😏','😒','😞','😔','😟','😕','🙁','☹️','😣','😖','😫','😩','🥺','😢','😭','😤','😠','😡','🤬','🤯','😳','🥵','🥶','😱','😨','😰','😥','😓','🤗','🤔','🤭','🤫','🤥','😶','😐','😑','😬','🙄','😯','😦','😧','😮','😲','🥱','😴','🤤','😪','😵','🤐','🥴','🤢','🤮','🤧','😷','🤒','🤕','🤑','🤠','😈','👿','👹','👺','🤡','💩','👻','💀','☠️','👽','👾','🤖','🎃'],
      '👋': ['👋','🤚','🖐️','✋','🖖','👌','🤌','🤏','✌️','🤞','🤟','🤘','🤙','👈','👉','👆','🖕','👇','☝️','👍','👎','✊','👊','🤛','🤜','👏','🙌','👐','🤲','🤝','🙏','✍️','💅','🤳','💪','🦾','🦵','🦶','👂','🦻','👃','🧠','🦷','🦴','👀','👁️','👅','👄','👶','🧒','👦','👧','🧑','👨','👩','🧓','👴','👵','👮','🕵️','💂','👷','🤴','👸','👳','🧕','🤵','👰','🤰','🤱','👼','🎅','🤶','🦸','🦹','🧙','🧚','🧛','🧜','🧝','🧞','🧟','💆','💇','🚶','🏃','💃','🕺'],
      '❤️': ['❤️','🧡','💛','💚','💙','💜','🖤','🤍','🤎','💔','❣️','💕','💞','💓','💗','💖','💘','💝','💟','☮️','✝️','☪️','🕉️','☸️','✡️','🔯','🕎','☯️','☦️','🛐','⛎','♈','♉','♊','♋','♌','♍','♎','♏','♐','♑','♒','♓','🆔','⚛️','🉑','☢️','☣️','📴','📳','🈶','🈚','🈸','🈺','🈷️','✴️','🆚','💮','🉐','㊙️','㊗️','🈴','🈵','🈹','🈲','🅰️','🅱️','🆎','🆑','🅾️','🆘','❌','⭕','🛑','⛔','📛','🚫','💯','💢','♨️','🚷','🚯','🚳','🚱','🔞','📵','🚭','❗','❕','❓','❔','‼️','⁉️'],
      '🦁': ['🐶','🐱','🐭','🐹','🐰','🦊','🐻','🐼','🐨','🐯','🦁','🐮','🐷','🐽','🐸','🐵','🙈','🙉','🙊','🐒','🐔','🐧','🐦','🐤','🐣','🐥','🦆','🦅','🦉','🦇','🐺','🐗','🐴','🦄','🐝','🐛','🦋','🐌','🐞','🐜','🦟','🦗','🕷️','🕸️','🦂','🐢','🐍','🦎','🦖','🦕','🐙','🦑','🦐','🦞','🦀','🐡','🐠','🐟','🐬','🐳','🐋','🦈','🐊','🐅','🐆','🦓','🦍','🦧','🐘','🦛','🦏','🐪','🐫','🦒','🦘','🐃','🐂','🐄','🐎','🐖','🐏','🐑','🦙','🐐','🦌','🐕','🐩','🦮','🐈','🐓','🦃','🦚','🦜','🦢','🦩','🕊️','🐇','🦝','🦨','🦡','🦦','🦥','🐁','🐀','🐿️','🦔','🌹','🌺','🌸','🌼','🌻','🌷','🌱','🌲','🌳','🌴','🌵','🌾','🌿','☘️','🍀','🍁','🍂','🍃','☀️','🌤️','⛅','🌥️','☁️','🌦️','🌧️','⛈️','🌩️','🌨️','❄️','☃️','⛄','🌬️','💨','💧','💦','☔','☂️','🌊','🌫️','🌈','⭐','🌟','✨','⚡','☄️','💥','🔥','🌪️'],
      '☕': ['☕','🍵','🧋','🥤','🧃','🥛','🍼','🫖','🧉','🍺','🍻','🥂','🍷','🥃','🍸','🍹','🍾','🧊','🥄','🍴','🍽️','🥣','🥡','🥢','🧂','🥐','🥖','🥨','🥯','🥞','🧇','🧀','🍖','🍗','🥩','🥓','🍔','🍟','🍕','🌭','🥪','🌮','🌯','🥙','🧆','🥚','🍳','🥘','🍲','🥗','🍿','🧈','🥫','🍱','🍘','🍙','🍚','🍛','🍜','🍝','🍠','🍢','🍣','🍤','🍥','🥮','🍡','🥟','🥠','🦪','🍦','🍧','🍨','🍩','🍪','🎂','🍰','🧁','🥧','🍫','🍬','🍭','🍮','🍯','🍎','🍏','🍐','🍊','🍋','🍌','🍉','🍇','🍓','🍈','🍒','🍑','🥭','🍍','🥥','🥝','🍅','🍆','🥑','🥦','🥬','🥒','🌶️','🌽','🥕','🧄','🧅','🥔'],
      '⚽': ['⚽','🏀','🏈','⚾','🥎','🎾','🏐','🏉','🥏','🎱','🪀','🏓','🏸','🏒','🏑','🥍','🏏','🥅','⛳','🪁','🏹','🎣','🤿','🥊','🥋','🎽','🛹','🛷','⛸️','🥌','🎿','⛷️','🏂','🪂','🏋️','🤼','🤸','⛹️','🤺','🤾','🏌️','🏇','🧘','🏄','🏊','🤽','🚣','🧗','🚵','🚴','🏆','🥇','🥈','🥉','🏅','🎖️','🏵️','🎗️','🎫','🎟️','🎪','🤹','🎭','🩰','🎨','🎬','🎤','🎧','🎼','🎹','🥁','🎷','🎺','🎸','🪕','🎻','🎲','♟️','🎯','🎳','🎮','🎰','🧩'],
      '🕌': ['🕌','🕋','🕍','⛩️','⛪','🛕','🛐','📿','🧭','🗺️','🏔️','⛰️','🌋','🗻','🏕️','🏖️','🏜️','🏝️','🏞️','🏟️','🏛️','🏗️','🧱','🏘️','🏚️','🏠','🏡','🏢','🏣','🏤','🏥','🏦','🏨','🏩','🏪','🏫','🏬','🏭','🏯','🏰','💒','🗼','🗽','⛲','⛺','🌁','🌃','🏙️','🌄','🌅','🌆','🌇','🌉','🎠','🎡','🎢','💈','🚂','🚃','🚄','🚅','🚆','🚇','🚈','🚉','🚊','🚝','🚞','🚋','🚌','🚍','🚎','🚐','🚑','🚒','🚓','🚔','🚕','🚖','🚗','🚘','🚙','🚚','🚛','🚜','🏎️','🏍️','🛵','🦽','🦼','🛺','🚲','🛴','🚏','🛣️','🛤️','⛽','🚨','🚥','🚦','🛑','🚧','⚓','⛵','🛶','🚤','🛳️','⛴️','🛥️','🚢','✈️','🛩️','🛫','🛬','💺','🚁','🚟','🚠','🚡','🛰️','🚀','🛸'],
      '🇰🇼': ['🇰🇼','🇸🇦','🇦🇪','🇶🇦','🇧🇭','🇴🇲','🇯🇴','🇪🇬','🇮🇶','🇸🇾','🇱🇧','🇵🇸','🇾🇪','🇲🇦','🇩🇿','🇹🇳','🇱🇾','🇸🇩','🇹🇷','🇬🇧','🇺🇸','🇫🇷','🇩🇪','🇪🇸','🇮🇹','🇯🇵','🇰🇷','🇨🇳','🇮🇳','🇵🇰','🇧🇷','🇨🇦','🇦🇺','🏁','🚩','🎌','🏴','🏳️','🏳️‍🌈','📱','💻','🖥️','🖨️','⌨️','🖱️','📷','📸','📹','🎥','📞','☎️','📟','📠','📺','📻','🧭','⏱️','⏲️','⏰','🕰️','⏳','⌛','📡','🔋','🔌','💡','🔦','🕯️','🧯','🛢️','💸','💵','💴','💶','💷','💰','💳','💎','⚖️','🔧','🔨','⚒️','🛠️','⛏️','🔩','⚙️','🧱','⛓️','🧲','🔫','💣','🧨','🪓','🔪','🗡️','⚔️','🛡️','🚬','⚰️','⚱️','🏺','🔮','📿','🧿','💈','⚗️','🔭','🔬','🕳️','🩹','🩺','💊','💉','🩸','🧬','🦠','🧫','🧪','🌡️','🧹','🧺','🧻','🚽','🚰','🚿','🛁','🧼','🧽','🧴','🛎️','🔑','🗝️','🚪','🪑','🛋️','🛏️','🖼️','🛍️','🎁','🎈','🎏','🎀','🎊','🎉','🎎','🏮','🎐','🧧','✉️','📩','📨','📧','💌','📥','📤','📦','🏷️','📪','📫','📬','📭','📮','📯','📜','📃','📄','📑','🧾','📊','📈','📉','🗒️','🗓️','📆','📅','🗑️','📇','🗃️','🗳️','🗄️','📋','📁','📂','🗂️','🗞️','📰','📓','📔','📒','📕','📗','📘','📙','📚','📖','🔖','🧷','🔗','📎','🖇️','📐','📏','🧮','📌','📍','✂️','🖊️','🖋️','✒️','🖌️','🖍️','📝','✏️','🔍','🔎','🔏','🔐','🔒','🔓'],
    };
    final keys = categories.keys.toList();
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => DefaultTabController(
        length: keys.length,
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.46,
          child: Column(
            children: [
              TabBar(
                indicatorColor: const Color(0xFF10B981),
                tabs: keys.map((k) => Tab(child: Text(k, style: const TextStyle(fontSize: 22)))).toList(),
              ),
              Expanded(
                child: TabBarView(
                  children: keys.map((k) {
                    final list = categories[k]!;
                    return GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 8, crossAxisSpacing: 8),
                      itemCount: list.length,
                      itemBuilder: (_, i) => GestureDetector(
                        onTap: () {
                          Navigator.pop(ctx);
                          _addOverlay('emoji', list[i]);
                        },
                        child: Center(child: Text(list[i], style: const TextStyle(fontSize: 30))),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Future<void> _openCropAndTuneEditor() async {
    if (_isVideo) return;
    await _bakeOverlaysIfAny();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProImageEditor.file(
          File(_path),
          configs: ProImageEditorConfigs(
            mainEditor: const MainEditorConfigs(
              enableCloseButton: true,
              tools: [SubEditorMode.cropRotate, SubEditorMode.tune, SubEditorMode.filter, SubEditorMode.blur],
            ),
            i18n: I18n(
              various: I18nVarious(
                loadingDialogMsg: tr('يرجى الانتظار...', 'Please wait...'),
                closeEditorWarningTitle: tr('إغلاق المحرر؟', 'Close Editor?'),
                closeEditorWarningMessage: tr('هل تريد تجاهل التعديلات؟', 'Discard your changes?'),
                closeEditorWarningConfirmBtn: tr('نعم', 'Yes'),
                closeEditorWarningCancelBtn: tr('إلغاء', 'Cancel'),
              ),
              cropRotateEditor: I18nCropRotateEditor(
                bottomNavigationBarText: tr('قص وتدوير', 'Crop & Rotate'),
                rotate: tr('تدوير', 'Rotate'),
                flip: tr('قلب', 'Flip'),
                ratio: tr('الأبعاد', 'Ratio'),
                reset: tr('إعادة ضبط', 'Reset'),
                done: tr('تم', 'Done'),
                back: tr('رجوع', 'Back'),
              ),
              tuneEditor: I18nTuneEditor(
                bottomNavigationBarText: tr('ضبط الألوان', 'Tune'),
                brightness: tr('السطوع', 'Brightness'),
                contrast: tr('التباين', 'Contrast'),
                saturation: tr('التشبع', 'Saturation'),
                exposure: tr('التعريض', 'Exposure'),
                hue: tr('درجة اللون', 'Hue'),
                temperature: tr('الدفء', 'Warmth'),
                sharpness: tr('الحدة', 'Sharpness'),
                fade: tr('البهتان', 'Fade'),
                luminance: tr('الإضاءة', 'Luminance'),
                done: tr('تم', 'Done'),
                back: tr('رجوع', 'Back'),
              ),
              filterEditor: I18nFilterEditor(
                bottomNavigationBarText: tr('فلاتر', 'Filters'),
                done: tr('تم', 'Done'),
                back: tr('رجوع', 'Back'),
                filters: I18nFilters(
                  none: tr('بدون فلتر', 'None'),
                  addictiveBlue: tr('أزرق حيوي', 'Addictive Blue'),
                  addictiveRed: tr('أحمر حيوي', 'Addictive Red'),
                  aden: tr('هادئ', 'Aden'),
                  amaro: tr('مشرق', 'Amaro'),
                  ashby: tr('دافئ ناعم', 'Ashby'),
                  brannan: tr('كلاسيكي', 'Brannan'),
                  brooklyn: tr('ضبابي', 'Brooklyn'),
                  charmes: tr('وردي دافئ', 'Charmes'),
                  clarendon: tr('تباين عالٍ', 'Clarendon'),
                  crema: tr('كريمي', 'Crema'),
                  dogpatch: tr('عتيق', 'Dogpatch'),
                  earlybird: tr('ذهبي', 'Earlybird'),
                  f1977: tr('سبعينيات', '1977'),
                  gingham: tr('ناعم', 'Gingham'),
                  ginza: tr('دافئ لامع', 'Ginza'),
                  hefe: tr('غني', 'Hefe'),
                  helena: tr('معتدل', 'Helena'),
                  hudson: tr('بارد', 'Hudson'),
                  inkwell: tr('أبيض وأسود', 'B&W'),
                  juno: tr('زاهي', 'Juno'),
                  kelvin: tr('مشمس', 'Kelvin'),
                  lark: tr('طبيعي', 'Lark'),
                  loFi: tr('عميق', 'Lo-Fi'),
                  ludwig: tr('نقي', 'Ludwig'),
                  maven: tr('داكن دافئ', 'Maven'),
                  mayfair: tr('مضيء', 'Mayfair'),
                  moon: tr('قمري', 'Moon'),
                  nashville: tr('دافئ فاتح', 'Nashville'),
                  perpetua: tr('باستيل', 'Perpetua'),
                  reyes: tr('مغبر', 'Reyes'),
                  rise: tr('شروق', 'Rise'),
                  sierra: tr('ضبابي دافئ', 'Sierra'),
                  skyline: tr('سماوي', 'Skyline'),
                  slumber: tr('حالم', 'Slumber'),
                  stinson: tr('خفيف', 'Stinson'),
                  sutro: tr('سينمائي داكن', 'Sutro'),
                  toaster: tr('محمص', 'Toaster'),
                  valencia: tr('فالنسيا', 'Valencia'),
                  vesper: tr('مسائي', 'Vesper'),
                  walden: tr('مشرق ناعم', 'Walden'),
                  willow: tr('رمادي ناعم', 'Willow'),
                  xProII: tr('احترافي', 'X-Pro II'),
                ),
              ),
              blurEditor: I18nBlurEditor(bottomNavigationBarText: tr('تمويه', 'Blur'), done: tr('تم', 'Done'), back: tr('رجوع', 'Back')),
            ),
          ),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (bytes) async {
              final dir = await getTemporaryDirectory();
              final out = File('${dir.path}/crop_${DateTime.now().millisecondsSinceEpoch}.jpg');
              await out.writeAsBytes(bytes);
              if (mounted) {
                setState(() => _path = out.path);
                Navigator.of(context).pop();
              }
            },
          ),
        ),
      ),
    );
  }

  Future<void> _pickAnotherMedia() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.media);
    if (res != null && res.files.single.path != null && mounted) {
      final p = res.files.single.path!;
      final low = p.toLowerCase();
      setState(() {
        _path = p;
        _isVideo = low.endsWith('.mp4') || low.endsWith('.mov') || low.endsWith('.mkv') || low.endsWith('.webm');
        _overlays.clear();
      });
      _initVideoIfNeeded();
    }
  }
  Future<void> _showDirectViewOnceSheet() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111827) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62, height: 62,
                decoration: BoxDecoration(color: const Color(0xFF047857).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF059669), width: 2)),
                alignment: Alignment.center,
                child: const Text('1×', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w400, color: Color(0xFF059669))),
              ),
              const SizedBox(height: 14),
              Text(tr('حماية العرض لمرة واحدة في Direct', 'Direct Single-View Privacy'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              Row(children: [
                const Icon(Icons.auto_delete_outlined, color: Color(0xFF059669), size: 22),
                const SizedBox(width: 12),
                Expanded(child: Text(tr('تُحذف الصورة أو الفيديو تلقائياً من المحادثة فور إغلاقها بعد المشاهدة.', 'Photos and videos disappear from the chat immediately after being viewed once.'), style: const TextStyle(fontSize: 13.5, height: 1.4))),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                const Icon(Icons.shield_outlined, color: Color(0xFF059669), size: 22),
                const SizedBox(width: 12),
                Expanded(child: Text(tr('لا يمكن للمستلم حفظها أو إعادة توجيهها أو التقاط لقطة شاشة أثناء عرضها.', 'Recipients cannot save, forward, or capture a screenshot while viewing.'), style: const TextStyle(fontSize: 13.5, height: 1.4))),
              ]),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF047857), padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('فهمت', 'Got it'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openRecipientSelector() async {
    if (widget.availableRecipients.isEmpty) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111827) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Row(
                  children: [
                    Text(tr('إرسال إلى جهات اتصال إضافية', 'Send to additional chats'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('تم', 'Done'), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF047857)))),
                  ],
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.availableRecipients.length,
                  itemBuilder: (_, i) {
                    final r = widget.availableRecipients[i];
                    final checked = _extraRecipientIds.contains(r.id);
                    return CheckboxListTile(
                      value: checked,
                      activeColor: const Color(0xFF047857),
                      title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      onChanged: (v) {
                        setMState(() => v == true ? _extraRecipientIds.add(r.id) : _extraRecipientIds.remove(r.id));
                        if (mounted) setState(() {});
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveCopyToDevice() async {
    await _bakeOverlaysIfAny();
    try {
      final ext = _path.split('.').last;
      final dlDir = Directory('/storage/emulated/0/Download');
      if (!await dlDir.exists()) await dlDir.create(recursive: true);
      final dest = File('${dlDir.path}/Direct_${DateTime.now().millisecondsSinceEpoch}.$ext');
      await File(_path).copy(dest.path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(tr('تم حفظ النسخة في التنزيلات', 'Saved copy to Downloads'))));
      }
    } catch (_) {}
  }
  Widget _topCircleBtn({required IconData icon, required String tip, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: CircleAvatar(
        radius: 19,
        backgroundColor: Colors.black54,
        child: IconButton(
          padding: EdgeInsets.zero,
          icon: Icon(icon, color: Colors.white, size: 19),
          tooltip: tip,
          onPressed: onTap,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: Center(
              child: _isVideo
                  ? (_vidCtrl != null && _vidCtrl!.value.isInitialized
                      ? GestureDetector(
                          onTap: () => setState(() => _vidCtrl!.value.isPlaying ? _vidCtrl!.pause() : _vidCtrl!.play()),
                          child: Stack(alignment: Alignment.center, children: [
                            AspectRatio(aspectRatio: _vidCtrl!.value.aspectRatio, child: VideoPlayer(_vidCtrl!)),
                            if (!_vidCtrl!.value.isPlaying) const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 68),
                          ]),
                        )
                      : const CircularProgressIndicator(color: Colors.white))
                  : RepaintBoundary(
                      key: _composeKey,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Image.file(File(_path), fit: BoxFit.contain),
                          ..._overlays.map((ov) => Positioned(
                            left: ov.pos.dx,
                            top: ov.pos.dy,
                            child: GestureDetector(
                              onScaleStart: (_) => _baseScale = ov.scale,
                              onScaleUpdate: (d) {
                                setState(() {
                                  ov.pos += d.focalPointDelta;
                                  if (d.scale != 1.0) ov.scale = (_baseScale * d.scale).clamp(0.4, 4.0);
                                });
                              },
                              onLongPress: () => setState(() => _overlays.removeWhere((x) => x.id == ov.id)),
                              child: Transform.scale(
                                scale: ov.scale,
                                child: ov.kind == 'file_sticker'
                                    ? Image.file(File(ov.payload), width: 130, height: 130)
                                    : ov.kind == 'asset'
                                    ? Image.asset(ov.payload, width: 130, height: 130)
                                    : (ov.kind == 'widget'
                                        ? _buildStickerWidget(ov.payload, size: 96)
                                        : (ov.kind == 'emoji'
                                            ? Text(ov.payload, style: const TextStyle(fontSize: 54))
                                            : Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                                decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(10)),
                                                child: Text(
                                                  ov.payload,
                                                  style: TextStyle(
                                                    color: ov.kind.startsWith('text:') ? Color(int.tryParse(ov.kind.substring(5)) ?? 0xFFFFFFFF) : Colors.white,
                                                    fontSize: 24,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ))),
                              ),
                            ),
                          )),
                        ],
                      ),
                    ),
            ),
          ),
          Positioned(
            top: 0, left: 0, right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 19,
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const Spacer(),
                    ...[
                      if (_overlays.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                if (_overlays.isNotEmpty) {
                                  _overlays.removeLast();
                                }
                              });
                            },
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: const Color(0xFFDC2626).withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      _topCircleBtn(icon: Icons.edit_rounded, tip: tr('رسم بالقلم', 'Draw'), onTap: _openDirectPaintEditor),
                      _topCircleBtn(icon: Icons.title_rounded, tip: tr('إضافة نص', 'Text'), onTap: _openDirectTextDialog),
                      _topCircleBtn(icon: Icons.sticky_note_2_outlined, tip: tr('ملصقات وأشكال', 'Stickers & Shapes'), onTap: _openDirectStickersSheet),
                      _topCircleBtn(icon: Icons.emoji_emotions_outlined, tip: tr('إيموجي', 'Emoji'), onTap: _openDirectEmojiSheet),
                      _topCircleBtn(icon: Icons.tune_rounded, tip: tr('قص وتدوير وتعديل', 'Crop, Rotate & Tune'), onTap: _openCropAndTuneEditor),
                    ],
                    _topCircleBtn(icon: Icons.download_rounded, tip: tr('تحميل في الجهاز', 'Download'), onTap: _saveCopyToDevice),
                  ],
                ),
              ),
            ),
          ),
          if (_isInlineTextTyping)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.62),
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            TextButton(
                              onPressed: () => setState(() => _isInlineTextTyping = false),
                              child: Text(tr('إلغاء', 'Cancel'), style: const TextStyle(color: Colors.white70, fontSize: 15)),
                            ),
                            const Spacer(),
                            FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF047857)),
                              onPressed: _commitInlineText,
                              child: Text(tr('تم', 'Done'), style: const TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: 40,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [Colors.white, Colors.black, const Color(0xFF10B981), const Color(0xFFEF4444), const Color(0xFFFACC15), const Color(0xFF38BDF8)]
                              .map((c) => GestureDetector(
                                    onTap: () => setState(() => _inlineTextColor = c),
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 6),
                                      width: _inlineTextColor == c ? 32 : 26,
                                      height: _inlineTextColor == c ? 32 : 26,
                                      decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: TextField(
                              controller: _inlineTextCtrl,
                              autofocus: true,
                              textAlign: TextAlign.center,
                              maxLines: null,
                              style: TextStyle(color: _inlineTextColor, fontSize: 28, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintText: tr('اكتب على الصورة...', 'Type on photo...'),
                                hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 26),
                              ),
                              onSubmitted: (_) => _commitInlineText(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            bottom: 0, left: 0, right: 0,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black87, Colors.transparent])),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      decoration: BoxDecoration(color: const Color(0xFF111827), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white24)),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.add_photo_alternate_outlined, color: Colors.white70, size: 21),
                            tooltip: tr('تغيير أو إضافة وسائط', 'Change media'),
                            onPressed: _pickAnotherMedia,
                          ),
                          Expanded(
                            child: TextField(
                              controller: _capCtrl,
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(hintText: tr('إضافة شرح توضيحي...', 'Add a caption...'), hintStyle: const TextStyle(color: Colors.white54), border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11)),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: GestureDetector(
                              onTap: () async {
                                final next = !_viewOnce;
                                setState(() => _viewOnce = next);
                                if (next) {
                                  final prefs = await SharedPreferences.getInstance();
                                  final shown = prefs.getBool('direct_seen_vo_sheet_v1') ?? false;
                                  if (!shown) {
                                    await prefs.setBool('direct_seen_vo_sheet_v1', true);
                                    if (mounted) await _showDirectViewOnceSheet();
                                  }
                                }
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: _viewOnce ? const Color(0xFF059669) : Colors.white10, border: Border.all(color: _viewOnce ? const Color(0xFF34D399) : Colors.white54, width: 1.5)),
                                child: const Text('1×', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w400, fontSize: 13)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (widget.recipientName.isNotEmpty)
                          GestureDetector(
                            onTap: widget.availableRecipients.isNotEmpty ? _openRecipientSelector : null,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(color: const Color(0xFF1F2937), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white24)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_extraRecipientIds.isEmpty ? widget.recipientName : '${widget.recipientName} (+${_extraRecipientIds.length})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5)),
                                  if (widget.availableRecipients.isNotEmpty) ...[const SizedBox(width: 6), const Icon(Icons.group_add_rounded, color: Color(0xFF34D399), size: 16)],
                                ],
                              ),
                            ),
                          ),
                        const Spacer(),
                        FloatingActionButton(
                          mini: true,
                          backgroundColor: const Color(0xFF047857),
                          onPressed: () async {
                            final vc = _vidCtrl;
                            await _bakeOverlaysIfAny();
                            if (!context.mounted) return;
                            Navigator.of(context).pop(ProCameraResult(filePath: _path, fileName: _path.split('/').last, caption: _capCtrl.text.trim(), isVideo: _isVideo, viewOnce: _viewOnce, extraRecipientIds: _extraRecipientIds.toList(), locationTag: _attachedLocationTag));
                            if (vc != null) {
                              Future.delayed(const Duration(milliseconds: 220), () async {
                                try { await vc.pause(); await vc.dispose(); } catch (_) {}
                              });
                            }
                          },
                          child: const Icon(Icons.send_rounded, color: Colors.white),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
