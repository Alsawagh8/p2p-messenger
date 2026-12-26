import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'app_i18n.dart';

class ProCameraResult {
  final String filePath;
  final String fileName;
  final String caption;
  final bool isVideo;
  ProCameraResult({
    required this.filePath,
    required this.fileName,
    required this.caption,
    required this.isVideo,
  });
}

class _CamFilter {
  final String arName;
  final String enName;
  final List<double> matrix;
  const _CamFilter(this.arName, this.enName, this.matrix);
}

const List<_CamFilter> _proFilters = [
  _CamFilter('طبيعي', 'Normal', [
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0,
  ]),
  _CamFilter('دافئ', 'Warm', [
    1.15, 0.05, 0.0, 0, 10,
    0.02, 1.05, 0.0, 0, 4,
    0.0, 0.0, 0.85, 0, -6,
    0, 0, 0, 1, 0,
  ]),
  _CamFilter('بارد', 'Cool', [
    0.88, 0.0, 0.04, 0, -4,
    0.0, 1.02, 0.04, 0, 2,
    0.04, 0.06, 1.18, 0, 12,
    0, 0, 0, 1, 0,
  ]),
  _CamFilter('زاهي', 'Vivid', [
    1.28, -0.08, -0.08, 0, 6,
    -0.08, 1.28, -0.08, 0, 6,
    -0.08, -0.08, 1.28, 0, 6,
    0, 0, 0, 1, 0,
  ]),
  _CamFilter('أبيض وأسود', 'B&W', [
    0.33, 0.59, 0.11, 0, 0,
    0.33, 0.59, 0.11, 0, 0,
    0.33, 0.59, 0.11, 0, 0,
    0, 0, 0, 1, 0,
  ]),
  _CamFilter('كلاسيكي', 'Sepia', [
    0.393, 0.769, 0.189, 0, 0,
    0.349, 0.686, 0.168, 0, 0,
    0.272, 0.534, 0.131, 0, 0,
    0, 0, 0, 1, 0,
  ]),
  _CamFilter('ليلي ناعم', 'Glow', [
    1.12, 0.06, 0.06, 0, 14,
    0.04, 1.12, 0.06, 0, 14,
    0.04, 0.06, 1.16, 0, 16,
    0, 0, 0, 1, 0,
  ]),
];

class ProCameraScreen extends StatefulWidget {
  final bool startInVideoMode;
  final String initialCaption;
  const ProCameraScreen({
    super.key,
    this.startInVideoMode = false,
    this.initialCaption = '',
  });

  @override
  State<ProCameraScreen> createState() => _ProCameraScreenState();
}

class _ProCameraScreenState extends State<ProCameraScreen> with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _camIdx = 0;
  bool _isVideoMode = false;
  bool _isRecording = false;
  int _recSeconds = 0;
  Timer? _recTimer;
  FlashMode _flashMode = FlashMode.auto;
  double _minZoom = 1.0;
  double _maxZoom = 8.0;
  double _currentZoom = 1.0;
  double _baseZoom = 1.0;
  int _filterIndex = 0;
  Offset? _focusPoint;
  Timer? _focusHideTimer;
  bool _frontFlashOverlay = false;
  String? _initError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isVideoMode = widget.startInVideoMode;
    _initCameras();
  }

  Future<void> _initCameras() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) setState(() => _initError = tr('لا توجد كاميرا متاحة', 'No camera available'));
        return;
      }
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
    final ctrl = CameraController(
      cam,
      ResolutionPreset.veryHigh, // 1080p Full HD
      enableAudio: true,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await ctrl.initialize();
      _minZoom = await ctrl.getMinZoomLevel();
      _maxZoom = (await ctrl.getMaxZoomLevel()).clamp(1.0, 8.0);
      _currentZoom = _minZoom;
      try {
        await ctrl.setFlashMode(_flashMode);
      } catch (_) {}
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _initError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _initError = e.toString());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      ctrl.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _startCamera(_camIdx);
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isRecording) return;
    _camIdx = (_camIdx + 1) % _cameras.length;
    await _startCamera(_camIdx);
  }

  Future<void> _cycleFlash() async {
    final next = _flashMode == FlashMode.off
        ? FlashMode.auto
        : (_flashMode == FlashMode.auto
            ? FlashMode.always
            : (_flashMode == FlashMode.always ? FlashMode.torch : FlashMode.off));
    setState(() => _flashMode = next);
    try {
      await _controller?.setFlashMode(next);
    } catch (_) {}
  }

  Future<void> _onTapFocus(TapDownDetails details, BoxConstraints box) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final dx = (details.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
    final dy = (details.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
    setState(() => _focusPoint = details.localPosition);
    _focusHideTimer?.cancel();
    _focusHideTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _focusPoint = null);
    });
    try {
      await ctrl.setFocusPoint(Offset(dx, dy));
      await ctrl.setExposurePoint(Offset(dx, dy));
    } catch (_) {}
  }

  Future<String> _applyFilterToImageFile(String rawPath) async {
    if (_filterIndex == 0) return rawPath;
    final bytes = await File(rawPath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final src = frame.image;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..colorFilter = ColorFilter.matrix(_proFilters[_filterIndex].matrix);
    canvas.drawImage(src, Offset.zero, paint);
    final pic = recorder.endRecording();
    final outImg = await pic.toImage(src.width, src.height);
    final byteData = await outImg.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return rawPath;
    final dir = await getTemporaryDirectory();
    final outFile = File('${dir.path}/cam_flt_${DateTime.now().millisecondsSinceEpoch}.png');
    await outFile.writeAsBytes(byteData.buffer.asUint8List());
    return outFile.path;
  }

  Future<void> _capturePhoto() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || ctrl.value.isTakingPicture) return;
    final isFront = _cameras[_camIdx].lensDirection == CameraLensDirection.front;
    if (isFront && (_flashMode == FlashMode.always || _flashMode == FlashMode.on)) {
      setState(() => _frontFlashOverlay = true);
      await Future.delayed(const Duration(milliseconds: 220));
    }
    try {
      final shot = await ctrl.takePicture();
      if (_frontFlashOverlay && mounted) setState(() => _frontFlashOverlay = false);
      final filteredPath = await _applyFilterToImageFile(shot.path);
      if (!mounted) return;
      final res = await Navigator.of(context).push<ProCameraResult>(
        MaterialPageRoute(
          builder: (_) => _CapturedMediaReviewScreen(
            filePath: filteredPath,
            isVideo: false,
            initialCaption: widget.initialCaption,
          ),
        ),
      );
      if (res != null && mounted) {
        Navigator.of(context).pop(res);
      }
    } catch (_) {
      if (_frontFlashOverlay && mounted) setState(() => _frontFlashOverlay = false);
    }
  }

  Future<void> _toggleVideoRecording() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (!_isRecording) {
      try {
        await ctrl.startVideoRecording();
        setState(() {
          _isRecording = true;
          _recSeconds = 0;
        });
        _recTimer?.cancel();
        _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted && _isRecording) {
            setState(() => _recSeconds++);
            if (_recSeconds >= 60) {
              _toggleVideoRecording();
            }
          }
        });
      } catch (_) {}
    } else {
      _recTimer?.cancel();
      try {
        final vid = await ctrl.stopVideoRecording();
        setState(() => _isRecording = false);
        if (!mounted) return;
        final res = await Navigator.of(context).push<ProCameraResult>(
          MaterialPageRoute(
            builder: (_) => _CapturedMediaReviewScreen(
              filePath: vid.path,
              isVideo: true,
              initialCaption: widget.initialCaption,
            ),
          ),
        );
        if (res != null && mounted) {
          Navigator.of(context).pop(res);
        }
      } catch (_) {
        if (mounted) setState(() => _isRecording = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recTimer?.cancel();
    _focusHideTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final ready = ctrl != null && ctrl.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (ready)
              LayoutBuilder(
                builder: (ctx, box) => GestureDetector(
                  onDoubleTap: _switchCamera,
                  onTapDown: (d) => _onTapFocus(d, box),
                  onScaleStart: (_) => _baseZoom = _currentZoom,
                  onScaleUpdate: (d) async {
                    final z = (_baseZoom * d.scale).clamp(_minZoom, _maxZoom);
                    if ((z - _currentZoom).abs() > 0.02) {
                      setState(() => _currentZoom = z);
                      try {
                        await ctrl.setZoomLevel(z);
                      } catch (_) {}
                    }
                  },
                  child: Center(
                    child: ColorFiltered(
                      colorFilter: ColorFilter.matrix(_proFilters[_filterIndex].matrix),
                      child: CameraPreview(ctrl),
                    ),
                  ),
                ),
              )
            else if (_initError != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_initError!, style: const TextStyle(color: Colors.white70)),
                ),
              )
            else
              const Center(child: CircularProgressIndicator(color: Colors.white)),

            if (_frontFlashOverlay)
              Container(color: Colors.white.withValues(alpha: 0.92)),

            if (_focusPoint != null)
              Positioned(
                left: _focusPoint!.dx - 32,
                top: _focusPoint!.dy - 32,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFFACC15), width: 2),
                    shape: BoxShape.circle,
                  ),
                ),
              ),

            // Top bar: Close, 1080p badge, Flash, Switch camera
            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _isRecording ? Colors.red : Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _isRecording
                          ? 'REC 00:${_recSeconds.toString().padLeft(2, '0')}'
                          : '1080p HD • ${_currentZoom.toStringAsFixed(1)}x',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        icon: Icon(
                          _flashMode == FlashMode.off
                              ? Icons.flash_off_rounded
                              : (_flashMode == FlashMode.auto
                                  ? Icons.flash_auto_rounded
                                  : (_flashMode == FlashMode.torch
                                      ? Icons.highlight_rounded
                                      : Icons.flash_on_rounded)),
                          color: _flashMode == FlashMode.off ? Colors.white : const Color(0xFFFACC15),
                        ),
                        onPressed: _cycleFlash,
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        icon: const Icon(Icons.cameraswitch_rounded, color: Colors.white),
                        onPressed: _switchCamera,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Bottom controls: Live Filters + Mode switcher + Shutter
            Positioned(
              left: 0,
              right: 0,
              bottom: 14,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _proFilters.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final selected = idx == _filterIndex;
                        final f = _proFilters[idx];
                        return GestureDetector(
                          onTap: () => setState(() => _filterIndex = idx),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected ? const Color(0xFF2563EB) : Colors.black54,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: selected ? Colors.white : Colors.white24,
                                width: 1.2,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                tr(f.arName, f.enName),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: _isRecording ? null : () => setState(() => _isVideoMode = false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(
                            color: !_isVideoMode ? Colors.white24 : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            tr('صورة', 'Photo'),
                            style: TextStyle(
                              color: !_isVideoMode ? Colors.white : Colors.white60,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      GestureDetector(
                        onTap: _isRecording ? null : () => setState(() => _isVideoMode = true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(
                            color: _isVideoMode ? Colors.white24 : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            tr('فيديو', 'Video'),
                            style: TextStyle(
                              color: _isVideoMode ? Colors.white : Colors.white60,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GestureDetector(
                    onTap: _isVideoMode ? _toggleVideoRecording : _capturePhoto,
                    child: Container(
                      width: 76,
                      height: 76,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          color: _isVideoMode ? Colors.red : Colors.white,
                          borderRadius: BorderRadius.circular(_isRecording ? 10 : 40),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CapturedMediaReviewScreen extends StatefulWidget {
  final String filePath;
  final bool isVideo;
  final String initialCaption;
  const _CapturedMediaReviewScreen({
    required this.filePath,
    required this.isVideo,
    required this.initialCaption,
  });

  @override
  State<_CapturedMediaReviewScreen> createState() => _CapturedMediaReviewScreenState();
}

class _CapturedMediaReviewScreenState extends State<_CapturedMediaReviewScreen> {
  late String _path;
  late TextEditingController _capCtrl;

  @override
  void initState() {
    super.initState();
    _path = widget.filePath;
    _capCtrl = TextEditingController(text: widget.initialCaption);
  }

  @override
  void dispose() {
    _capCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditor() async {
    if (widget.isVideo) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProImageEditor.file(
          File(_path),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (bytes) async {
              final dir = await getTemporaryDirectory();
              final out = File('${dir.path}/edited_${DateTime.now().millisecondsSinceEpoch}.jpg');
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

  @override
  Widget build(BuildContext context) {
    final name = _path.split('/').last;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          if (!widget.isVideo)
            IconButton(
              icon: const Icon(Icons.tune_rounded),
              tooltip: tr('تعديل الصورة', 'Edit Photo'),
              onPressed: _openEditor,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: widget.isVideo
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.videocam_rounded, color: Colors.white, size: 72),
                        const SizedBox(height: 10),
                        Text(name, style: const TextStyle(color: Colors.white70)),
                      ],
                    )
                  : Image.file(File(_path), fit: BoxFit.contain),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _capCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: tr('أضف تعليقاً...', 'Add a caption...'),
                        hintStyle: const TextStyle(color: Colors.white54),
                        filled: true,
                        fillColor: const Color(0xFF1E293B),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FloatingActionButton(
                    mini: true,
                    backgroundColor: const Color(0xFF2563EB),
                    onPressed: () {
                      Navigator.of(context).pop(
                        ProCameraResult(
                          filePath: _path,
                          fileName: name,
                          caption: _capCtrl.text.trim(),
                          isVideo: widget.isVideo,
                        ),
                      );
                    },
                    child: const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
