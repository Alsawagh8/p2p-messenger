import 'dart:typed_data';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:video_player/video_player.dart';
import 'app_i18n.dart';

class ProCameraResult {
  final String filePath;
  final String fileName;
  final String caption;
  final bool isVideo;
  ProCameraResult({required this.filePath, required this.fileName, required this.caption, required this.isVideo});
}

enum _DualMode { off, circleBottomRight, circleTopRight, splitHorizontal, splitVertical }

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

class _CamCreativeOption {
  final String ar;
  final String en;
  final IconData icon;
  final List<Color> colors;
  const _CamCreativeOption(this.ar, this.en, this.icon, this.colors);
}

const List<_CamCreativeOption> _snapEffects = [
  _CamCreativeOption('بدون', 'None', Icons.block_rounded, [Color(0xFF64748B), Color(0xFF475569)]),
  _CamCreativeOption('بورتريه', 'Portrait', Icons.blur_on_rounded, [Color(0xFF0EA5E9), Color(0xFF2563EB)]),
  _CamCreativeOption('نظارات', 'Sunglasses', Icons.visibility_rounded, [Color(0xFF1E293B), Color(0xFF0F172A)]),
  _CamCreativeOption('تاج ملكي', 'Crown', Icons.workspace_premium_rounded, [Color(0xFFF59E0B), Color(0xFFD97706)]),
  _CamCreativeOption('أذني أرنب', 'Bunny', Icons.cruelty_free_rounded, [Color(0xFFF472B6), Color(0xFFEC4899)]),
  _CamCreativeOption('قلوب', 'Hearts', Icons.favorite_rounded, [Color(0xFFEF4444), Color(0xFFDC2626)]),
  _CamCreativeOption('نجوم', 'Sparkles', Icons.auto_awesome_rounded, [Color(0xFFA855F7), Color(0xFF7C3AED)]),
];

const List<_CamCreativeOption> _proBackgrounds = [
  _CamCreativeOption('بدون', 'None', Icons.crop_free_rounded, [Color(0xFF64748B), Color(0xFF475569)]),
  _CamCreativeOption('بورتريه ضبابي', 'Blur BG', Icons.lens_blur_rounded, [Color(0xFF38BDF8), Color(0xFF0284C7)]),
  _CamCreativeOption('بحر وشاطئ', 'Beach', Icons.beach_access_rounded, [Color(0xFF0284C7), Color(0xFFFDE047)]),
  _CamCreativeOption('مدينة ليلية', 'City Night', Icons.location_city_rounded, [Color(0xFF090D16), Color(0xFF312E81)]),
  _CamCreativeOption('جبال وطبيعة', 'Mountains', Icons.landscape_rounded, [Color(0xFF065F46), Color(0xFF34D399)]),
  _CamCreativeOption('غروب الشمس', 'Sunset', Icons.wb_twilight_rounded, [Color(0xFFEA580C), Color(0xFFBE185D)]),
  _CamCreativeOption('استوديو حديث', 'Studio', Icons.apartment_rounded, [Color(0xFF334155), Color(0xFF94A3B8)]),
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
  bool _showDualDialog = false;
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
    } catch (_) {}
  }

  Future<void> _selectDualMode(_DualMode mode) async {
    setState(() {
      _dualMode = mode;
      _showDualDialog = false;
    });
    if (mode == _DualMode.off) {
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
      if (q != null && (q - clamped).abs() > 0.005) _setZoomInstant(q);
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
    if (_showDualDialog) {
      setState(() => _showDualDialog = false);
      return;
    }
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

    if (_dualMode == _DualMode.circleBottomRight || _dualMode == _DualMode.circleTopRight) {
      canvas.drawImage(img1.image, Offset.zero, paint);
      final d = w * 0.34;
      final cx = w - d / 2 - w * 0.06;
      final cy = _dualMode == _DualMode.circleBottomRight ? (h - d / 2 - h * 0.14) : (d / 2 + h * 0.10);
      final oval = Rect.fromCircle(center: Offset(cx, cy), radius: d / 2);
      canvas.save();
      canvas.clipPath(Path()..addOval(oval));
      canvas.drawImageRect(img2.image, Rect.fromLTWH(0, 0, img2.image.width.toDouble(), img2.image.height.toDouble()), oval, paint);
      canvas.restore();
      canvas.drawOval(oval, Paint()..style = PaintingStyle.stroke..strokeWidth = 6..color = Colors.white);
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

  void _paintRealisticSceneBackground(Canvas canvas, double w, double h, int idx) {
    if (idx == 2) {
      // Beach & Sea
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.58), Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h * 0.58), [const Color(0xFF0284C7), const Color(0xFF7DD3FC)]));
      canvas.drawCircle(Offset(w * 0.78, h * 0.18), w * 0.09, Paint()..color = const Color(0xFFFEF08A));
      canvas.drawRect(Rect.fromLTWH(0, h * 0.56, w, h * 0.22), Paint()..shader = ui.Gradient.linear(Offset(0, h * 0.56), Offset(0, h * 0.78), [const Color(0xFF0369A1), const Color(0xFF2DD4BF)]));
      canvas.drawRect(Rect.fromLTWH(0, h * 0.76, w, h * 0.24), Paint()..shader = ui.Gradient.linear(Offset(0, h * 0.76), Offset(0, h), [const Color(0xFFFDE68A), const Color(0xFFD97706)]));
    } else if (idx == 3) {
      // City Night
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [const Color(0xFF020617), const Color(0xFF1E1B4B)]));
      final bPaint = Paint()..color = const Color(0xFF0F172A);
      final winPaint = Paint()..color = const Color(0xFFFACC15);
      final heights = [0.45, 0.62, 0.38, 0.70, 0.52, 0.65, 0.42];
      final bw = w / heights.length;
      for (int i = 0; i < heights.length; i++) {
        final bh = h * heights[i];
        canvas.drawRect(Rect.fromLTWH(i * bw + 4, h - bh, bw - 8, bh), bPaint);
        for (double wy = h - bh + 24; wy < h - 30; wy += 36) {
          canvas.drawRect(Rect.fromLTWH(i * bw + 16, wy, 10, 14), winPaint);
          canvas.drawRect(Rect.fromLTWH(i * bw + bw - 28, wy + 12, 10, 14), winPaint);
        }
      }
    } else if (idx == 4) {
      // Mountains & Nature
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [const Color(0xFF38BDF8), const Color(0xFFBAE6FD)]));
      final m1 = Path()..moveTo(0, h * 0.78)..lineTo(w * 0.28, h * 0.34)..lineTo(w * 0.62, h * 0.78)..close();
      final m2 = Path()..moveTo(w * 0.35, h * 0.78)..lineTo(w * 0.72, h * 0.28)..lineTo(w, h * 0.78)..close();
      canvas.drawPath(m1, Paint()..color = const Color(0xFF334155));
      canvas.drawPath(m2, Paint()..color = const Color(0xFF1E293B));
      canvas.drawRect(Rect.fromLTWH(0, h * 0.75, w, h * 0.25), Paint()..shader = ui.Gradient.linear(Offset(0, h * 0.75), Offset(0, h), [const Color(0xFF15803D), const Color(0xFF064E3B)]));
    } else if (idx == 5) {
      // Sunset Horizon
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [const Color(0xFF4C1D95), const Color(0xFFDB2777), const Color(0xFFF97316), const Color(0xFFFACC15)]));
      canvas.drawCircle(Offset(w * 0.5, h * 0.62), w * 0.18, Paint()..color = const Color(0xFFFEF08A));
    } else {
      // Modern Studio
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = ui.Gradient.radial(Offset(w * 0.5, h * 0.42), w * 0.85, [const Color(0xFF64748B), const Color(0xFF1E293B), const Color(0xFF0F172A)]));
    }
  }

  Future<String> _processPhotoWithAIAndEffects(String rawPath) async {
    if (_filterIndex == 0 && _effectIndex == 0 && _bgIndex == 0) return rawPath;
    final bytes = await File(rawPath).readAsBytes();
    final src = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    final w = src.width.toDouble();
    final h = src.height.toDouble();

    // Run real ML Kit Selfie Segmentation when Portrait Bokeh or AI Background is selected
    SegmentationMask? segMask;
    if (_effectIndex == 1 || _bgIndex > 0) {
      try {
        final segmenter = SelfieSegmenter(mode: SegmenterMode.single, enableRawSizeMask: true);
        segMask = await segmenter.processImage(InputImage.fromFilePath(rawPath));
        await segmenter.close();
      } catch (_) {}
    }

    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final filterPaint = Paint()..colorFilter = ColorFilter.matrix(_proFilters[_filterIndex].matrix);

    if (segMask != null && (_effectIndex == 1 || _bgIndex > 0)) {
      // 1. Draw Background (Blurred original for Portrait, or Realistic Scenery for Backgrounds)
      if (_bgIndex >= 2) {
        _paintRealisticSceneBackground(canvas, w, h, _bgIndex);
      } else {
        final blurPaint = Paint()
          ..colorFilter = ColorFilter.matrix(_proFilters[_filterIndex].matrix)
          ..imageFilter = ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22);
        canvas.drawImage(src, Offset.zero, blurPaint);
      }

      // 2. Build person alpha mask from ML Kit confidence values
      final mw = segMask.width;
      final mh = segMask.height;
      final rgba = Uint8List(mw * mh * 4);
      for (int i = 0; i < mw * mh; i++) {
        final conf = segMask.confidences[i];
        final alpha = conf > 0.55 ? 255 : (conf < 0.25 ? 0 : ((conf - 0.25) / 0.30 * 255).round());
        rgba[i * 4] = 255;
        rgba[i * 4 + 1] = 255;
        rgba[i * 4 + 2] = 255;
        rgba[i * 4 + 3] = alpha;
      }
      final maskCompleter = Completer<ui.Image>();
      ui.decodeImageFromPixels(rgba, mw, mh, ui.PixelFormat.rgba8888, maskCompleter.complete);
      final maskImg = await maskCompleter.future;

      // 3. Composite sharp foreground person over background
      canvas.saveLayer(Rect.fromLTWH(0, 0, w, h), Paint());
      canvas.drawImage(src, Offset.zero, filterPaint);
      canvas.drawImageRect(
        maskImg,
        Rect.fromLTWH(0, 0, mw.toDouble(), mh.toDouble()),
        Rect.fromLTWH(0, 0, w, h),
        Paint()..blendMode = BlendMode.dstIn,
      );
      canvas.restore();
    } else {
      canvas.drawImage(src, Offset.zero, filterPaint);
    }

    // 4. Snapchat-style AR overlays
    if (_effectIndex == 2) {
      // Sunglasses
      final gPaint = Paint()..color = const Color(0xEE0F172A);
      final rim = Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = const Color(0xFFFACC15);
      final r1 = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.24, h * 0.36, w * 0.22, h * 0.09), const Radius.circular(18));
      final r2 = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.54, h * 0.36, w * 0.22, h * 0.09), const Radius.circular(18));
      canvas.drawRRect(r1, gPaint); canvas.drawRRect(r1, rim);
      canvas.drawRRect(r2, gPaint); canvas.drawRRect(r2, rim);
      canvas.drawLine(Offset(w * 0.46, h * 0.39), Offset(w * 0.54, h * 0.39), rim);
    } else if (_effectIndex == 3) {
      // Royal Crown
      final crown = Path()
        ..moveTo(w * 0.32, h * 0.24)
        ..lineTo(w * 0.36, h * 0.14)
        ..lineTo(w * 0.44, h * 0.20)
        ..lineTo(w * 0.50, h * 0.12)
        ..lineTo(w * 0.56, h * 0.20)
        ..lineTo(w * 0.64, h * 0.14)
        ..lineTo(w * 0.68, h * 0.24)
        ..close();
      canvas.drawPath(crown, Paint()..color = const Color(0xFFFACC15));
      canvas.drawPath(crown, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = const Color(0xFFB45309));
    } else if (_effectIndex == 4) {
      // Bunny Ears
      final earOuter = Paint()..color = Colors.white;
      final earInner = Paint()..color = const Color(0xFFF472B6);
      canvas.drawOval(Rect.fromLTWH(w * 0.33, h * 0.08, w * 0.11, h * 0.22), earOuter);
      canvas.drawOval(Rect.fromLTWH(w * 0.355, h * 0.11, w * 0.06, h * 0.16), earInner);
      canvas.drawOval(Rect.fromLTWH(w * 0.56, h * 0.08, w * 0.11, h * 0.22), earOuter);
      canvas.drawOval(Rect.fromLTWH(w * 0.585, h * 0.11, w * 0.06, h * 0.16), earInner);
    } else if (_effectIndex == 5) {
      // Floating Hearts
      final hp = Paint()..color = const Color(0xEEEF4444);
      for (final pt in [Offset(w * 0.20, h * 0.22), Offset(w * 0.80, h * 0.20), Offset(w * 0.16, h * 0.42), Offset(w * 0.84, h * 0.38)]) {
        canvas.drawCircle(Offset(pt.dx - 12, pt.dy), 16, hp);
        canvas.drawCircle(Offset(pt.dx + 12, pt.dy), 16, hp);
        final tri = Path()..moveTo(pt.dx - 27, pt.dy + 5)..lineTo(pt.dx + 27, pt.dy + 5)..lineTo(pt.dx, pt.dy + 38)..close();
        canvas.drawPath(tri, hp);
      }
    } else if (_effectIndex == 6) {
      // Sparkles
      final sp = Paint()..color = const Color(0xFFFACC15);
      for (int i = 0; i < 26; i++) {
        final sx = ((i * 197) % 90 + 5) / 100.0 * w;
        final sy = ((i * 313) % 85 + 5) / 100.0 * h;
        canvas.drawCircle(Offset(sx, sy), (i % 3 + 2) * 3.5, sp);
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

      final finalPath = await _processPhotoWithAIAndEffects(workingPath);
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
        if (_secondaryController != null && _secondaryController!.value.isInitialized) {
          try { await _secondaryController!.startVideoRecording(); } catch (_) {}
        }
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
        if (_secondaryController != null && _secondaryController!.value.isRecordingVideo) {
          try { await _secondaryController!.stopVideoRecording(); } catch (_) {}
        }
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
          if (_bgIndex >= 2)
            Positioned(
              top: 66, left: 0, right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14)),
                  child: Text(
                    tr(_proBackgrounds[_bgIndex].ar, _proBackgrounds[_bgIndex].en),
                    style: const TextStyle(color: Color(0xFFFACC15), fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          if (_effectIndex == 2)
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 68, height: 34, decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFACC15), width: 2))),
                  Container(width: 16, height: 3, color: const Color(0xFFFACC15)),
                  Container(width: 68, height: 34, decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFACC15), width: 2))),
                ],
              ),
            ),
          if (_effectIndex == 3)
            const Positioned(top: 110, left: 0, right: 0, child: Icon(Icons.workspace_premium_rounded, color: Color(0xFFFACC15), size: 64)),
          if (_effectIndex == 4)
            const Positioned(top: 105, left: 0, right: 0, child: Icon(Icons.cruelty_free_rounded, color: Colors.white, size: 64)),
          if (_effectIndex == 5)
            const Positioned(
              top: 120, left: 36, right: 36,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(Icons.favorite_rounded, color: Colors.redAccent, size: 32),
                  Icon(Icons.favorite_rounded, color: Colors.pinkAccent, size: 28),
                ],
              ),
            ),
          if (_effectIndex == 6)
            const Positioned(
              top: 120, left: 36, right: 36,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(Icons.auto_awesome_rounded, color: Color(0xFFFACC15), size: 30),
                  Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 26),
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
    final activeCreativeList = _creativeTab == 0 ? _snapEffects : _proBackgrounds;
    final activeCreativeIdx = _creativeTab == 0 ? _effectIndex : _bgIndex;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            if (_isRecording || _creativeStudioOpen || _showDualDialog) return;
            final vx = details.primaryVelocity ?? 0;
            if (vx.abs() > 220) setState(() => _isVideoMode = !_isVideoMode);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Full-Screen Viewfinder (with live Portrait Bokeh blur if Portrait effect or Blur BG is active)
              if (ready)
                LayoutBuilder(
                  builder: (ctx, box) {
                    final previewSize = ctrl.value.previewSize;
                    final previewW = previewSize != null ? previewSize.height : box.maxWidth;
                    final previewH = previewSize != null ? previewSize.width : box.maxHeight;
                    final isPortraitBlur = _effectIndex == 1 || _bgIndex == 1;
                    Widget camWidget = ColorFiltered(
                      colorFilter: ColorFilter.matrix(_proFilters[_filterIndex].matrix),
                      child: CameraPreview(ctrl),
                    );
                    if (isPortraitBlur) {
                      camWidget = Stack(
                        fit: StackFit.expand,
                        children: [
                          ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12), child: camWidget),
                          Center(
                            child: ClipOval(
                              child: SizedBox(width: previewW * 0.72, height: previewH * 0.68, child: camWidget),
                            ),
                          ),
                        ],
                      );
                    }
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
                          child: SizedBox(width: previewW, height: previewH, child: camWidget),
                        ),
                      ),
                    );
                  },
                )
              else if (_initError != null)
                Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_initError!, style: const TextStyle(color: Colors.white70))))
              else
                const Center(child: CircularProgressIndicator(color: Colors.white)),

              // Dual Camera Overlay (Works for Video & Photo)
              if (ready && _dualMode != _DualMode.off)
                IgnorePointer(
                  child: (_dualMode == _DualMode.circleBottomRight || _dualMode == _DualMode.circleTopRight)
                      ? Align(
                          alignment: _dualMode == _DualMode.circleBottomRight ? Alignment.bottomRight : Alignment.topRight,
                          child: Container(
                            width: 118, height: 118,
                            margin: EdgeInsets.only(
                              top: _dualMode == _DualMode.circleTopRight ? 68 : 0,
                              bottom: _dualMode == _DualMode.circleBottomRight ? 165 : 0,
                              right: 16,
                            ),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black87,
                              border: Border.all(color: Colors.white, width: 2.5),
                            ),
                            child: ClipOval(
                              child: _secondaryController != null && _secondaryController!.value.isInitialized
                                  ? CameraPreview(_secondaryController!)
                                  : const Center(child: Icon(Icons.person_rounded, color: Colors.white70, size: 38)),
                            ),
                          ),
                        )
                      : (_dualMode == _DualMode.splitHorizontal
                          ? Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                height: MediaQuery.of(context).size.height * 0.44,
                                decoration: const BoxDecoration(color: Colors.black54, border: Border(top: BorderSide(color: Colors.white, width: 2))),
                                child: _secondaryController != null && _secondaryController!.value.isInitialized
                                    ? CameraPreview(_secondaryController!)
                                    : const Center(child: Icon(Icons.cameraswitch_rounded, color: Colors.white70, size: 42)),
                              ),
                            )
                          : Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                width: MediaQuery.of(context).size.width * 0.5,
                                decoration: const BoxDecoration(color: Colors.black54, border: Border(left: BorderSide(color: Colors.white, width: 2))),
                                child: _secondaryController != null && _secondaryController!.value.isInitialized
                                    ? CameraPreview(_secondaryController!)
                                    : const Center(child: Icon(Icons.cameraswitch_rounded, color: Colors.white70, size: 42)),
                              ),
                            )),
                ),

              _buildLiveEffectAndBgOverlay(),

              if (_frontFlashOverlay) Container(color: Colors.white.withValues(alpha: 0.92)),

              // Center Popup Dialog for Choosing Dual Camera Layout Mode
              if (_showDualDialog)
                Center(
                  child: Container(
                    width: 280,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xEE111827),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Colors.white24, width: 1.2),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(tr('وضع الكاميرا المزدوجة', 'Dual Camera Mode'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 12),
                        for (final item in [
                          [_DualMode.off, Icons.crop_square_rounded, tr('إيقاف', 'Off')],
                          [_DualMode.circleBottomRight, Icons.lens_rounded, tr('دائرة أسفل اليمين', 'Circle Bottom-Right')],
                          [_DualMode.circleTopRight, Icons.radio_button_checked_rounded, tr('دائرة أعلى اليمين', 'Circle Top-Right')],
                          [_DualMode.splitHorizontal, Icons.splitscreen_rounded, tr('انقسام أفقي (أعلى / أسفل)', 'Split Top / Bottom')],
                          [_DualMode.splitVertical, Icons.vertical_split_rounded, tr('انقسام عمودي (يمين / يسار)', 'Split Left / Right')],
                        ])
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _selectDualMode(item[0] as _DualMode),
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: _dualMode == item[0] ? const Color(0xFF2563EB).withValues(alpha: 0.35) : Colors.white10,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _dualMode == item[0] ? const Color(0xFFFACC15) : Colors.transparent, width: 1.5),
                              ),
                              child: Row(
                                children: [
                                  Icon(item[1] as IconData, color: _dualMode == item[0] ? const Color(0xFFFACC15) : Colors.white70, size: 22),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(item[2] as String, style: TextStyle(color: Colors.white, fontWeight: _dualMode == item[0] ? FontWeight.bold : FontWeight.normal, fontSize: 13.5))),
                                  if (_dualMode == item[0]) const Icon(Icons.check_circle_rounded, color: Color(0xFFFACC15), size: 20),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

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
                  child: Container(width: 64, height: 64, decoration: BoxDecoration(border: Border.all(color: const Color(0xFFFACC15), width: 2), shape: BoxShape.circle)),
                ),

              // 2. Clean Top Bar (Filters on left, Dual Camera + Flash)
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
                                _dualMode == _DualMode.off ? Icons.picture_in_picture_alt_outlined : Icons.picture_in_picture_alt_rounded,
                                color: _dualMode == _DualMode.off ? Colors.white : const Color(0xFFFACC15),
                                size: 22,
                              ),
                              onPressed: () => setState(() => _showDualDialog = !_showDualDialog),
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
                                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? const Color(0xFFFACC15) : Colors.white54, width: selected ? 2.5 : 1.2)),
                                  child: Container(
                                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [f.badgeColor, f.badgeColor.withValues(alpha: 0.45)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),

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
                                        gradient: LinearGradient(colors: item.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                                        border: Border.all(color: selected ? const Color(0xFFFACC15) : Colors.white54, width: selected ? 2.5 : 1.2),
                                      ),
                                      child: Icon(item.icon, color: Colors.white, size: 22),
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
                    if (_creativeStudioOpen)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          GestureDetector(
                            onTap: () => setState(() => _creativeTab = 0),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              child: Text(tr('التأثيرات', 'Effects'), style: TextStyle(color: _creativeTab == 0 ? const Color(0xFFFACC15) : Colors.white70, fontWeight: _creativeTab == 0 ? FontWeight.bold : FontWeight.normal, fontSize: 15)),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _creativeTab = 1),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              child: Text(tr('الخلفيات', 'Backgrounds'), style: TextStyle(color: _creativeTab == 1 ? const Color(0xFFFACC15) : Colors.white70, fontWeight: _creativeTab == 1 ? FontWeight.bold : FontWeight.normal, fontSize: 15)),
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
