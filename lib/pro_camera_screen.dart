import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:video_player/video_player.dart';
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

enum _DualMode { off, pip, splitHorizontal, splitVertical }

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

class _CamEffectItem {
  final String ar;
  final String en;
  final IconData icon;
  final Color color;
  const _CamEffectItem(this.ar, this.en, this.icon, this.color);
}

const List<_CamEffectItem> _camEffects = [
  _CamEffectItem('بدون', 'None', Icons.block_rounded, Color(0xFF94A3B8)),
  _CamEffectItem('سينمائي', 'Cinema', Icons.movie_filter_rounded, Color(0xFF1E293B)),
  _CamEffectItem('هالة', 'Halo', Icons.wb_sunny_rounded, Color(0xFFF59E0B)),
  _CamEffectItem('غروب', 'Sunset', Icons.gradient_rounded, Color(0xFFF97316)),
  _CamEffectItem('نيون', 'Neon', Icons.bolt_rounded, Color(0xFF8B5CF6)),
  _CamEffectItem('تظليل', 'Vignette', Icons.vignette_rounded, Color(0xFF334155)),
  _CamEffectItem('نجوم', 'Sparkle', Icons.auto_awesome_rounded, Color(0xFFEC4899)),
];

const List<_CamEffectItem> _camBackgrounds = [
  _CamEffectItem('بدون', 'None', Icons.crop_free_rounded, Color(0xFF94A3B8)),
  _CamEffectItem('بولارويد', 'Polaroid', Icons.photo_album_rounded, Color(0xFFF8FAFC)),
  _CamEffectItem('ليلي', 'Midnight', Icons.nights_stay_rounded, Color(0xFF0F172A)),
  _CamEffectItem('باستيل', 'Pastel', Icons.palette_rounded, Color(0xFF60A5FA)),
  _CamEffectItem('ذهبي', 'Gold', Icons.workspace_premium_rounded, Color(0xFFD97706)),
  _CamEffectItem('بطاقة', 'Card', Icons.style_rounded, Color(0xFFE2E8F0)),
];

class ProCameraScreen extends StatefulWidget {
  final bool startInVideoMode;
  final String initialCaption;
  const ProCameraScreen({super.key, this.startInVideoMode = false, this.initialCaption = ''});

  @override
  State<ProCameraScreen> createState() => _ProCameraScreenState();
}

class _ProCameraScreenState extends State<ProCameraScreen> with WidgetsBindingObserver {
  final GlobalKey _composeKey = GlobalKey();
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  CameraController? _secondaryController;
  int _camIdx = 0;
  bool _isVideoMode = false;
  bool _isRecording = false;
  int _recSeconds = 0;
  Timer? _recTimer;
  FlashMode _flashMode = FlashMode.auto;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  final ValueNotifier<double> _zoomNotifier = ValueNotifier<double>(1.0);
  double _baseZoom = 1.0;
  bool _zoomBusy = false;
  double? _queuedZoom;
  int _filterIndex = 0;
  bool _showFiltersBar = false;
  bool _creativeStudioOpen = false;
  int _creativeTab = 0; // 0 = Effects, 1 = Backgrounds
  int _effectIndex = 0;
  int _bgIndex = 0;
  _DualMode _dualMode = _DualMode.off;
  bool _capturingDual = false;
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

  int _findOppositeCameraIndex() {
    if (_cameras.length < 2) return 0;
    final curDir = _cameras[_camIdx % _cameras.length].lensDirection;
    for (int i = 0; i < _cameras.length; i++) {
      if (_cameras[i].lensDirection != curDir) return i;
    }
    return (_camIdx + 1) % _cameras.length;
  }

  Future<void> _startCamera(int index) async {
    final prev = _controller;
    final prevSec = _secondaryController;
    _controller = null;
    _secondaryController = null;
    if (mounted) setState(() {});
    await prev?.dispose();
    await prevSec?.dispose();

    final cam = _cameras[index % _cameras.length];
    final ctrl = CameraController(cam, ResolutionPreset.veryHigh, enableAudio: true, imageFormatGroup: ImageFormatGroup.jpeg);
    try {
      await ctrl.initialize();
      _minZoom = await ctrl.getMinZoomLevel();
      _maxZoom = await ctrl.getMaxZoomLevel();
      if (_maxZoom < _minZoom) _maxZoom = _minZoom;
      _zoomNotifier.value = (_minZoom <= 1.0 && _maxZoom >= 1.0) ? 1.0 : _minZoom;
      try { await ctrl.setZoomLevel(_zoomNotifier.value); } catch (_) {}
      try { await ctrl.setFlashMode(_flashMode); } catch (_) {}
      if (!mounted) { await ctrl.dispose(); return; }
      setState(() { _controller = ctrl; _initError = null; });
      if (_dualMode != _DualMode.off && _cameras.length > 1) {
        unawaited(_tryStartSecondaryCamera());
      }
    } catch (e) {
      if (mounted) setState(() => _initError = e.toString());
    }
  }

  Future<void> _tryStartSecondaryCamera() async {
    if (_cameras.length < 2) return;
    try {
      final secIdx = _findOppositeCameraIndex();
      final secCtrl = CameraController(_cameras[secIdx], ResolutionPreset.medium, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await secCtrl.initialize();
      if (!mounted || _dualMode == _DualMode.off) {
        await secCtrl.dispose();
        return;
      }
      setState(() => _secondaryController = secCtrl);
    } catch (_) {
      // Hardware allows single active stream at a time; Dual-Snap sequential capture will handle it seamlessly
    }
  }

  Future<void> _cycleDualMode() async {
    if (_cameras.length < 2 || _isRecording) return;
    final next = _dualMode == _DualMode.off
        ? _DualMode.pip
        : (_dualMode == _DualMode.pip
            ? _DualMode.splitHorizontal
            : (_dualMode == _DualMode.splitHorizontal ? _DualMode.splitVertical : _DualMode.off));
    setState(() => _dualMode = next);
    if (next == _DualMode.off) {
      final s = _secondaryController;
      _secondaryController = null;
      await s?.dispose();
      if (mounted) setState(() {});
    } else if (_secondaryController == null) {
      await _tryStartSecondaryCamera();
    }
  }

  void _setZoomInstant(double target) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final clamped = target.clamp(_minZoom, _maxZoom);
    _zoomNotifier.value = clamped;
    if (_zoomBusy) {
      _queuedZoom = clamped;
      return;
    }
    _zoomBusy = true;
    ctrl.setZoomLevel(clamped).whenComplete(() {
      _zoomBusy = false;
      final q = _queuedZoom;
      _queuedZoom = null;
      if (q != null && (q - clamped).abs() > 0.005) {
        _setZoomInstant(q);
      }
    });
  }

  List<double> _buildDeviceZoomStops() {
    if (_maxZoom <= _minZoom + 0.05) return [];
    final stops = <double>[];
    if (_minZoom < 0.95) stops.add(double.parse(_minZoom.toStringAsFixed(1)));
    if (_minZoom <= 1.0 && _maxZoom >= 1.0) stops.add(1.0);
    for (final candidate in [2.0, 3.0, 5.0, 8.0, 10.0]) {
      if (candidate <= _maxZoom + 0.01) stops.add(candidate);
    }
    if (stops.length == 1 && _maxZoom > 1.2) stops.add(double.parse(_maxZoom.toStringAsFixed(1)));
    return stops;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      ctrl.dispose();
      _secondaryController?.dispose();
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
        ? FlashMode.torch
        : (_flashMode == FlashMode.torch ? FlashMode.auto : FlashMode.off);
    setState(() => _flashMode = next);
    try {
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
  Future<String> _composeDualImages(String mainPath, String secPath) async {
    final b1 = await File(mainPath).readAsBytes();
    final b2 = await File(secPath).readAsBytes();
    final img1 = await (await ui.instantiateImageCodec(b1)).getNextFrame();
    final img2 = await (await ui.instantiateImageCodec(b2)).getNextFrame();
    final w = img1.image.width.toDouble();
    final h = img1.image.height.toDouble();
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final paint = Paint()..colorFilter = ColorFilter.matrix(_proFilters[_filterIndex].matrix);

    if (_dualMode == _DualMode.pip) {
      canvas.drawImage(img1.image, Offset.zero, paint);
      final pipW = w * 0.32;
      final pipH = h * 0.30;
      final rect = RRect.fromRectAndRadius(Rect.fromLTWH(w - pipW - w * 0.05, h * 0.08, pipW, pipH), const Radius.circular(28));
      canvas.save();
      canvas.clipRRect(rect);
      canvas.drawImageRect(img2.image, Rect.fromLTWH(0, 0, img2.image.width.toDouble(), img2.image.height.toDouble()), rect.outerRect, paint);
      canvas.restore();
      canvas.drawRRect(rect, Paint()..style = PaintingStyle.stroke..strokeWidth = 6..color = Colors.white);
    } else if (_dualMode == _DualMode.splitHorizontal) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h / 2));
      canvas.drawImageRect(img1.image, Rect.fromLTWH(0, 0, w, h), Rect.fromLTWH(0, 0, w, h / 2), paint);
      canvas.restore();
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, h / 2, w, h / 2));
      canvas.drawImageRect(img2.image, Rect.fromLTWH(0, 0, img2.image.width.toDouble(), img2.image.height.toDouble()), Rect.fromLTWH(0, h / 2, w, h / 2), paint);
      canvas.restore();
    } else {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w / 2, h));
      canvas.drawImageRect(img1.image, Rect.fromLTWH(0, 0, w, h), Rect.fromLTWH(0, 0, w / 2, h), paint);
      canvas.restore();
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(w / 2, 0, w / 2, h));
      canvas.drawImageRect(img2.image, Rect.fromLTWH(0, 0, img2.image.width.toDouble(), img2.image.height.toDouble()), Rect.fromLTWH(w / 2, 0, w / 2, h), paint);
      canvas.restore();
    }

    final out = await rec.endRecording().toImage(img1.image.width, img1.image.height);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return mainPath;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/dual_${DateTime.now().millisecondsSinceEpoch}.png');
    await f.writeAsBytes(data.buffer.asUint8List());
    return f.path;
  }

  Future<String> _applyFilterEffectAndBg(String rawPath) async {
    if (_filterIndex == 0 && _effectIndex == 0 && _bgIndex == 0) return rawPath;
    final bytes = await File(rawPath).readAsBytes();
    final src = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    final w = src.width.toDouble();
    final h = src.height.toDouble();
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);

    // 1. Background layer if selected
    Rect targetRect = Rect.fromLTWH(0, 0, w, h);
    if (_bgIndex > 0) {
      final bgColors = <List<Color>>[
        [Colors.black, Colors.black],
        [const Color(0xFFF8FAFC), const Color(0xFFE2E8F0)],
        [const Color(0xFF090D16), const Color(0xFF1E293B)],
        [const Color(0xFFBAE6FD), const Color(0xFFFBCFE8)],
        [const Color(0xFF1C1917), const Color(0xFF78350F)],
        [const Color(0xFFFFFFFF), const Color(0xFFF1F5F9)],
      ][_bgIndex];
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), bgColors),
      );
      final padX = w * 0.08;
      final padTop = h * 0.08;
      final padBottom = _bgIndex == 1 ? h * 0.18 : h * 0.08;
      targetRect = Rect.fromLTWH(padX, padTop, w - padX * 2, h - padTop - padBottom);
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(targetRect, Radius.circular(_bgIndex == 1 ? 8 : 36)));
    }

    // 2. Main filtered photo
    final paint = Paint()..colorFilter = ColorFilter.matrix(_proFilters[_filterIndex].matrix);
    canvas.drawImageRect(src, Rect.fromLTWH(0, 0, w, h), targetRect, paint);
    if (_bgIndex > 0) {
      canvas.restore();
      if (_bgIndex == 4) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(targetRect, const Radius.circular(36)),
          Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = const Color(0xFFFACC15),
        );
      }
    }

    // 3. Creative Effect overlay if selected
    if (_effectIndex == 1) {
      final barH = h * 0.11;
      final barPaint = Paint()..color = Colors.black;
      canvas.drawRect(Rect.fromLTWH(0, 0, w, barH), barPaint);
      canvas.drawRect(Rect.fromLTWH(0, h - barH, w, barH), barPaint);
    } else if (_effectIndex == 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..shader = ui.Gradient.radial(Offset(w / 2, h / 2), w * 0.75, [Colors.transparent, const Color(0x55F59E0B)]),
      );
    } else if (_effectIndex == 3) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [const Color(0x44F97316), const Color(0x33EC4899)]),
      );
    } else if (_effectIndex == 4) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(16, 16, w - 32, h - 32), const Radius.circular(28)),
        Paint()..style = PaintingStyle.stroke..strokeWidth = 14..color = const Color(0xFFA855F7),
      );
    } else if (_effectIndex == 5) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..shader = ui.Gradient.radial(Offset(w / 2, h / 2), w * 0.65, [Colors.transparent, Colors.black.withValues(alpha: 0.65)]),
      );
    } else if (_effectIndex == 6) {
      final starPaint = Paint()..color = Colors.white.withValues(alpha: 0.85);
      for (int i = 0; i < 24; i++) {
        final sx = ((i * 197) % 100) / 100.0 * w;
        final sy = ((i * 313) % 100) / 100.0 * h;
        canvas.drawCircle(Offset(sx, sy), (i % 3 + 2) * 3.0, starPaint);
      }
    }

    final outImg = await rec.endRecording().toImage(src.width, src.height);
    final byteData = await outImg.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return rawPath;
    final dir = await getTemporaryDirectory();
    final outFile = File('${dir.path}/fx_${DateTime.now().millisecondsSinceEpoch}.png');
    await outFile.writeAsBytes(byteData.buffer.asUint8List());
    return outFile.path;
  }

  Future<void> _capturePhoto() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || ctrl.value.isTakingPicture || _capturingDual) return;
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
      String workingPath = shot.path;

      // Dual camera capture (either simultaneous or automatic fast Dual-Snap)
      if (_dualMode != _DualMode.off && _cameras.length > 1) {
        if (_secondaryController != null && _secondaryController!.value.isInitialized) {
          final shot2 = await _secondaryController!.takePicture();
          workingPath = await _composeDualImages(workingPath, shot2.path);
        } else {
          setState(() => _capturingDual = true);
          final oppIdx = _findOppositeCameraIndex();
          await _startCamera(oppIdx);
          await Future.delayed(const Duration(milliseconds: 350));
          if (_controller != null && _controller!.value.isInitialized) {
            final shot2 = await _controller!.takePicture();
            workingPath = await _composeDualImages(workingPath, shot2.path);
          }
          await _startCamera(_camIdx);
          if (mounted) setState(() => _capturingDual = false);
        }
      }

      final finalPath = await _applyFilterEffectAndBg(workingPath);
      if (!mounted) return;
      final res = await Navigator.of(context).push<ProCameraResult>(
        MaterialPageRoute(
          builder: (_) => _CapturedMediaReviewScreen(filePath: finalPath, isVideo: false, initialCaption: widget.initialCaption),
        ),
      );
      if (res != null && mounted) Navigator.of(context).pop(res);
    } catch (_) {
      if (_frontFlashOverlay && mounted) setState(() => _frontFlashOverlay = false);
      if (_capturingDual && mounted) setState(() => _capturingDual = false);
    }
  }

  Future<void> _toggleVideoRecording() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (!_isRecording) {
      try {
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
      } catch (_) {}
    } else {
      _recTimer?.cancel();
      try {
        final vid = await ctrl.stopVideoRecording();
        try { await ctrl.setFlashMode(_flashMode == FlashMode.torch ? FlashMode.torch : FlashMode.off); } catch (_) {}
        setState(() => _isRecording = false);
        if (!mounted) return;
        final res = await Navigator.of(context).push<ProCameraResult>(
          MaterialPageRoute(
            builder: (_) => _CapturedMediaReviewScreen(filePath: vid.path, isVideo: true, initialCaption: widget.initialCaption),
          ),
        );
        if (res != null && mounted) Navigator.of(context).pop(res);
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
    _zoomNotifier.dispose();
    _controller?.dispose();
    _secondaryController?.dispose();
    super.dispose();
  }

  Widget _buildLiveEffectAndBgOverlay() {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_bgIndex > 0)
            Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: _bgIndex == 1
                      ? Colors.white
                      : (_bgIndex == 2
                          ? const Color(0xFF0F172A)
                          : (_bgIndex == 3
                              ? const Color(0xFFFBCFE8)
                              : (_bgIndex == 4 ? const Color(0xFFD97706) : const Color(0xFFE2E8F0)))),
                  width: 22,
                ),
              ),
            ),
          if (_effectIndex == 1)
            Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(height: 54, color: Colors.black),
                Container(height: 54, color: Colors.black),
              ],
            ),
          if (_effectIndex == 2)
            Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(colors: [Colors.transparent, Color(0x44F59E0B)], radius: 0.9),
              ),
            ),
          if (_effectIndex == 3)
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0x33F97316), Color(0x22EC4899)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          if (_effectIndex == 4)
            Container(
              margin: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFA855F7), width: 3),
              ),
            ),
          if (_effectIndex == 5)
            Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: 0.6)], radius: 0.85),
              ),
            ),
          if (_effectIndex == 6)
            const Positioned(
              top: 70, left: 26, right: 26,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(Icons.auto_awesome_rounded, color: Colors.white70, size: 22),
                  Icon(Icons.star_rounded, color: Color(0xFFFACC15), size: 20),
                  Icon(Icons.auto_awesome_rounded, color: Colors.white70, size: 22),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final ready = ctrl != null && ctrl.value.isInitialized;
    final stops = _buildDeviceZoomStops();
    final activeCreativeList = _creativeTab == 0 ? _camEffects : _camBackgrounds;
    final activeCreativeIdx = _creativeTab == 0 ? _effectIndex : _bgIndex;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            if (_isRecording || _creativeStudioOpen) return;
            final vx = details.primaryVelocity ?? 0;
            if (vx.abs() > 220) {
              setState(() => _isVideoMode = !_isVideoMode);
            }
          },
          child: RepaintBoundary(
            key: _composeKey,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Full-Screen Camera Viewfinder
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

                // Dual Camera Live Overlay Preview
                if (ready && _dualMode != _DualMode.off)
                  IgnorePointer(
                    child: _dualMode == _DualMode.pip
                        ? Align(
                            alignment: Alignment.topRight,
                            child: Container(
                              width: 112, height: 152,
                              margin: const EdgeInsets.only(top: 68, right: 16),
                              decoration: BoxDecoration(
                                color: Colors.black87,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: _secondaryController != null && _secondaryController!.value.isInitialized
                                    ? CameraPreview(_secondaryController!)
                                    : Center(child: Icon(Icons.person_rounded, color: Colors.white70, size: 36)),
                              ),
                            ),
                          )
                        : (_dualMode == _DualMode.splitHorizontal
                            ? Align(
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  height: MediaQuery.of(context).size.height * 0.44,
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    border: Border(top: BorderSide(color: Colors.white, width: 2)),
                                  ),
                                  child: _secondaryController != null && _secondaryController!.value.isInitialized
                                      ? CameraPreview(_secondaryController!)
                                      : const Center(child: Icon(Icons.cameraswitch_rounded, color: Colors.white70, size: 42)),
                                ),
                              )
                            : Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  width: MediaQuery.of(context).size.width * 0.5,
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    border: Border(left: BorderSide(color: Colors.white, width: 2)),
                                  ),
                                  child: _secondaryController != null && _secondaryController!.value.isInitialized
                                      ? CameraPreview(_secondaryController!)
                                      : const Center(child: Icon(Icons.cameraswitch_rounded, color: Colors.white70, size: 42)),
                                ),
                              )),
                  ),

                // Live Effects & Backgrounds Layer
                _buildLiveEffectAndBgOverlay(),

                if (_frontFlashOverlay) Container(color: Colors.white.withValues(alpha: 0.92)),

                if (_capturingDual)
                  Container(
                    color: Colors.black54,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(20)),
                        child: Text(tr('جارٍ التقاط الكاميرا المزدوجة...', 'Capturing Dual Camera...'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),

                if (_focusPoint != null)
                  Positioned(
                    left: _focusPoint!.dx - 32,
                    top: _focusPoint!.dy - 32,
                    child: Container(
                      width: 64, height: 64,
                      decoration: BoxDecoration(border: Border.all(color: const Color(0xFFFACC15), width: 2), shape: BoxShape.circle),
                    ),
                  ),

                // 2. Clean Top Bar (No 1080p text; Dual Camera + Flash + Filters on left)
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
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(24)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_cameras.length > 1)
                              IconButton(
                                icon: Icon(
                                  _dualMode == _DualMode.off
                                      ? Icons.picture_in_picture_alt_outlined
                                      : (_dualMode == _DualMode.pip
                                          ? Icons.picture_in_picture_alt_rounded
                                          : (_dualMode == _DualMode.splitHorizontal
                                              ? Icons.splitscreen_rounded
                                              : Icons.vertical_split_rounded)),
                                  color: _dualMode == _DualMode.off ? Colors.white : const Color(0xFFFACC15),
                                  size: 22,
                                ),
                                onPressed: _cycleDualMode,
                              ),
                            IconButton(
                              icon: Icon(
                                _flashMode == FlashMode.off ? Icons.flash_off_rounded : (_flashMode == FlashMode.auto ? Icons.flash_auto_rounded : Icons.flash_on_rounded),
                                color: _flashMode == FlashMode.off ? Colors.white : const Color(0xFFFACC15),
                                size: 22,
                              ),
                              onPressed: _cycleFlash,
                            ),
                            IconButton(
                              icon: Icon(Icons.blur_circular_rounded, color: _showFiltersBar || _filterIndex > 0 ? const Color(0xFFFACC15) : Colors.white, size: 24),
                              onPressed: () => setState(() => _showFiltersBar = !_showFiltersBar),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 3. Bottom Controls
                Positioned(
                  left: 0, right: 0, bottom: 12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Filter circles bar (when top filter button is toggled)
                      if (_showFiltersBar)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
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
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(color: selected ? const Color(0xFFFACC15) : Colors.white54, width: selected ? 2.5 : 1.2),
                                    ),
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

                      // Creative Studio Carousel (Effects / Backgrounds when bottom-right sparkle icon is tapped)
                      if (_creativeStudioOpen)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: SizedBox(
                            height: 70,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              itemCount: activeCreativeList.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 12),
                              itemBuilder: (_, idx) {
                                final selected = idx == activeCreativeIdx;
                                final item = activeCreativeList[idx];
                                return GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      if (_creativeTab == 0) {
                                        _effectIndex = idx;
                                      } else {
                                        _bgIndex = idx;
                                      }
                                    });
                                  },
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 46, height: 46,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: item.color.withValues(alpha: 0.85),
                                          border: Border.all(color: selected ? const Color(0xFFFACC15) : Colors.white54, width: selected ? 2.5 : 1.2),
                                        ),
                                        child: Icon(item.icon, color: idx == 1 && _creativeTab == 1 ? Colors.black87 : Colors.white, size: 22),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(tr(item.ar, item.en), style: TextStyle(color: selected ? const Color(0xFFFACC15) : Colors.white, fontSize: 10.5, fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),

                      // Zoom Stops Pill (only when creative studio is closed)
                      if (ready && stops.isNotEmpty && !_creativeStudioOpen)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: ValueListenableBuilder<double>(
                              valueListenable: _zoomNotifier,
                              builder: (_, zVal, __) => Container(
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
                              ),
                            ),
                          ),
                        ),

                      // Shutter Row: [Effects Sparkle Icon on Bottom-Right] - [Shutter] - [Switch Camera]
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
                                onTap: (_isVideoMode && !_creativeStudioOpen) ? _toggleVideoRecording : _capturePhoto,
                                child: Container(
                                  width: 74, height: 74,
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3.5)),
                                  child: Container(
                                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                    child: (_isVideoMode && !_creativeStudioOpen)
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
                              // Bottom-Right Effects Icon (icon only, no label)
                              IconButton(
                                style: IconButton.styleFrom(
                                  backgroundColor: _creativeStudioOpen || _effectIndex > 0 || _bgIndex > 0 ? const Color(0xFFFACC15) : Colors.black45,
                                  padding: const EdgeInsets.all(12),
                                ),
                                icon: Icon(
                                  Icons.auto_awesome_rounded,
                                  color: _creativeStudioOpen || _effectIndex > 0 || _bgIndex > 0 ? Colors.black : Colors.white,
                                  size: 26,
                                ),
                                onPressed: () => setState(() => _creativeStudioOpen = !_creativeStudioOpen),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Bottom Tabs: either [Effects | Backgrounds] when studio is open, or [Photo | Video]
                      if (_creativeStudioOpen)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: () => setState(() => _creativeTab = 0),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                child: Text(
                                  tr('التأثيرات', 'Effects'),
                                  style: TextStyle(color: _creativeTab == 0 ? const Color(0xFFFACC15) : Colors.white70, fontWeight: _creativeTab == 0 ? FontWeight.bold : FontWeight.normal, fontSize: 15),
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => setState(() => _creativeTab = 1),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                child: Text(
                                  tr('الخلفيات', 'Backgrounds'),
                                  style: TextStyle(color: _creativeTab == 1 ? const Color(0xFFFACC15) : Colors.white70, fontWeight: _creativeTab == 1 ? FontWeight.bold : FontWeight.normal, fontSize: 15),
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: _isRecording ? null : () => setState(() => _isVideoMode = false),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                child: Text(
                                  tr('صورة', 'Photo'),
                                  style: TextStyle(color: !_isVideoMode ? const Color(0xFFFACC15) : Colors.white70, fontWeight: !_isVideoMode ? FontWeight.bold : FontWeight.normal, fontSize: 15),
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: _isRecording ? null : () => setState(() => _isVideoMode = true),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                child: Text(
                                  tr('فيديو', 'Video'),
                                  style: TextStyle(color: _isVideoMode ? const Color(0xFFFACC15) : Colors.white70, fontWeight: _isVideoMode ? FontWeight.bold : FontWeight.normal, fontSize: 15),
                                ),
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
      ),
    );
  }
}

class _CapturedMediaReviewScreen extends StatefulWidget {
  final String filePath;
  final bool isVideo;
  final String initialCaption;
  const _CapturedMediaReviewScreen({required this.filePath, required this.isVideo, required this.initialCaption});

  @override
  State<_CapturedMediaReviewScreen> createState() => _CapturedMediaReviewScreenState();
}

class _CapturedMediaReviewScreenState extends State<_CapturedMediaReviewScreen> {
  late String _path;
  late TextEditingController _capCtrl;
  VideoPlayerController? _vidCtrl;

  @override
  void initState() {
    super.initState();
    _path = widget.filePath;
    _capCtrl = TextEditingController(text: widget.initialCaption);
    if (widget.isVideo) {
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

  Future<void> _openEditor() async {
    if (widget.isVideo) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProImageEditor.file(
          File(_path),
          configs: ProImageEditorConfigs(
            i18n: I18n(
              various: I18nVarious(
                loadingDialogMsg: tr('يرجى الانتظار...', 'Please wait...'),
                closeEditorWarningTitle: tr('إغلاق المحرر؟', 'Close Editor?'),
                closeEditorWarningMessage: tr('هل تريد تجاهل التعديلات؟', 'Discard your changes?'),
                closeEditorWarningConfirmBtn: tr('نعم', 'Yes'),
                closeEditorWarningCancelBtn: tr('إلغاء', 'Cancel'),
              ),
              paintEditor: I18nPaintEditor(bottomNavigationBarText: tr('رسم', 'Paint')),
              textEditor: I18nTextEditor(bottomNavigationBarText: tr('نص', 'Text'), inputHintText: tr('اكتب نصاً...', 'Enter text...')),
              cropRotateEditor: I18nCropRotateEditor(bottomNavigationBarText: tr('قص وتدوير', 'Crop/Rotate')),
              tuneEditor: I18nTuneEditor(bottomNavigationBarText: tr('ضبط', 'Tune')),
              filterEditor: I18nFilterEditor(bottomNavigationBarText: tr('فلاتر', 'Filter')),
              blurEditor: I18nBlurEditor(bottomNavigationBarText: tr('تمويه', 'Blur')),
            ),
          ),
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
                  ? (_vidCtrl != null && _vidCtrl!.value.isInitialized
                      ? GestureDetector(
                          onTap: () {
                            setState(() {
                              _vidCtrl!.value.isPlaying ? _vidCtrl!.pause() : _vidCtrl!.play();
                            });
                          },
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              AspectRatio(aspectRatio: _vidCtrl!.value.aspectRatio, child: VideoPlayer(_vidCtrl!)),
                              if (!_vidCtrl!.value.isPlaying)
                                const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 68),
                            ],
                          ),
                        )
                      : const CircularProgressIndicator(color: Colors.white))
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
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FloatingActionButton(
                    mini: true,
                    backgroundColor: const Color(0xFF047857),
                    onPressed: () {
                      _vidCtrl?.pause();
                      Navigator.of(context).pop(ProCameraResult(filePath: _path, fileName: name, caption: _capCtrl.text.trim(), isVideo: widget.isVideo));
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
