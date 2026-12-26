import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';

class TrackedFaceData {
  final Rect boundingBox;
  final Offset? leftEye;
  final Offset? rightEye;
  final double headAngleZ;
  final Size imageSize;
  const TrackedFaceData({
    required this.boundingBox,
    this.leftEye,
    this.rightEye,
    required this.headAngleZ,
    required this.imageSize,
  });
}

class LiveArProcessor {
  final SelfieSegmenter _segmenter = SelfieSegmenter(mode: SegmenterMode.stream, enableRawSizeMask: true);
  final FaceDetector _faceDetector = FaceDetector(options: FaceDetectorOptions(enableLandmarks: true, performanceMode: FaceDetectorMode.fast));
  bool _busy = false;
  int _lastProcessedMs = 0;
  ui.Image? latestMask;
  TrackedFaceData? latestFace;

  InputImage? _buildInputImage(CameraImage image, CameraDescription cam) {
    final rotation = InputImageRotationValue.fromRawValue(cam.sensorOrientation) ?? InputImageRotation.rotation0deg;
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null || image.planes.isEmpty) return null;
    if (Platform.isAndroid && image.planes.length == 3) {
      final yP = image.planes[0], uP = image.planes[1], vP = image.planes[2];
      final w = image.width, h = image.height;
      final nv21 = Uint8List(w * h * 3 ~/ 2);
      int pos = 0;
      for (int r = 0; r < h; r++) {
        nv21.setRange(pos, pos + w, yP.bytes, r * yP.bytesPerRow);
        pos += w;
      }
      for (int r = 0; r < h ~/ 2; r++) {
        for (int c = 0; c < w ~/ 2; c++) {
          nv21[pos++] = vP.bytes[r * vP.bytesPerRow + c * (vP.bytesPerPixel ?? 1)];
          nv21[pos++] = uP.bytes[r * uP.bytesPerRow + c * (uP.bytesPerPixel ?? 1)];
        }
      }
      return InputImage.fromBytes(
        bytes: nv21,
        metadata: InputImageMetadata(size: Size(w.toDouble(), h.toDouble()), rotation: rotation, format: InputImageFormat.nv21, bytesPerRow: w),
      );
    }
    return InputImage.fromBytes(
      bytes: image.planes.first.bytes,
      metadata: InputImageMetadata(size: Size(image.width.toDouble(), image.height.toDouble()), rotation: rotation, format: format, bytesPerRow: image.planes.first.bytesPerRow),
    );
  }

  Future<void> processFrame({
    required CameraImage image,
    required CameraDescription cam,
    required bool needMask,
    required bool needFace,
    required VoidCallback onUpdated,
  }) async {
    if (_busy || (!needMask && !needFace)) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastProcessedMs < 85) return;
    _lastProcessedMs = nowMs;
    _busy = true;
    try {
      final input = _buildInputImage(image, cam);
      if (input == null) return;
      if (needMask) {
        final mask = await _segmenter.processImage(input);
        if (mask != null) {
          final mw = mask.width, mh = mask.height;
          final rgba = Uint8List(mw * mh * 4);
          for (int i = 0; i < mw * mh; i++) {
            final conf = mask.confidences[i];
            final alpha = conf > 0.55 ? 255 : (conf < 0.25 ? 0 : ((conf - 0.25) / 0.30 * 255).round());
            rgba[i * 4] = 255; rgba[i * 4 + 1] = 255; rgba[i * 4 + 2] = 255; rgba[i * 4 + 3] = alpha;
          }
          final c = Completer<ui.Image>();
          ui.decodeImageFromPixels(rgba, mw, mh, ui.PixelFormat.rgba8888, c.complete);
          final img = await c.future;
          latestMask?.dispose();
          latestMask = img;
        }
      }
      if (needFace) {
        final faces = await _faceDetector.processImage(input);
        if (faces.isNotEmpty) {
          final f = faces.first;
          final rot = input.metadata?.rotation ?? InputImageRotation.rotation0deg;
          final rawW = image.width.toDouble(), rawH = image.height.toDouble();
          final uprightSize = (rot == InputImageRotation.rotation90deg || rot == InputImageRotation.rotation270deg) ? Size(rawH, rawW) : Size(rawW, rawH);
          final lEye = f.landmarks[FaceLandmarkType.leftEye]?.position;
          final rEye = f.landmarks[FaceLandmarkType.rightEye]?.position;
          latestFace = TrackedFaceData(
            boundingBox: f.boundingBox,
            leftEye: lEye != null ? Offset(lEye.x.toDouble(), lEye.y.toDouble()) : null,
            rightEye: rEye != null ? Offset(rEye.x.toDouble(), rEye.y.toDouble()) : null,
            headAngleZ: f.headEulerAngleZ ?? 0.0,
            imageSize: uprightSize,
          );
        } else {
          latestFace = null;
        }
      }
      onUpdated();
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  Future<void> dispose() async {
    latestMask?.dispose();
    await _segmenter.close();
    await _faceDetector.close();
  }
}

class LiveFaceArPainter extends CustomPainter {
  final TrackedFaceData? face;
  final int effectIndex;
  final bool isFrontCamera;
  LiveFaceArPainter({required this.face, required this.effectIndex, required this.isFrontCamera});

  Offset _mapPoint(Offset pt, Size srcSize, Size dstSize) {
    final scale = math.max(dstSize.width / srcSize.width, dstSize.height / srcSize.height);
    final dx = (dstSize.width - srcSize.width * scale) / 2;
    final dy = (dstSize.height - srcSize.height * scale) / 2;
    double x = pt.dx * scale + dx;
    if (isFrontCamera) x = dstSize.width - x;
    return Offset(x, pt.dy * scale + dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (effectIndex == 5) {
      final hp = Paint()..color = const Color(0xEEFF2D55);
      for (final p in [
        Offset(size.width * 0.14, size.height * 0.16),
        Offset(size.width * 0.84, size.height * 0.15),
        Offset(size.width * 0.12, size.height * 0.42),
        Offset(size.width * 0.86, size.height * 0.40),
        Offset(size.width * 0.18, size.height * 0.68),
        Offset(size.width * 0.82, size.height * 0.66),
      ]) {
        canvas.drawCircle(Offset(p.dx - 11, p.dy), 13, hp);
        canvas.drawCircle(Offset(p.dx + 11, p.dy), 13, hp);
        canvas.drawPath(Path()..moveTo(p.dx - 23, p.dy + 4)..lineTo(p.dx + 23, p.dy + 4)..lineTo(p.dx, p.dy + 30)..close(), hp);
      }
      return;
    }
    if (effectIndex == 6) {
      final sp = Paint()..color = const Color(0xFFFACC15);
      final spWhite = Paint()..color = Colors.white;
      final stars = [
        Offset(size.width * 0.15, size.height * 0.14), Offset(size.width * 0.82, size.height * 0.18),
        Offset(size.width * 0.25, size.height * 0.30), Offset(size.width * 0.75, size.height * 0.34),
        Offset(size.width * 0.12, size.height * 0.52), Offset(size.width * 0.88, size.height * 0.50),
        Offset(size.width * 0.22, size.height * 0.70), Offset(size.width * 0.78, size.height * 0.72),
      ];
      for (int i = 0; i < stars.length; i++) {
        final c = stars[i];
        final r = (i % 2 == 0) ? 22.0 : 16.0;
        final starPath = Path()
          ..moveTo(c.dx, c.dy - r)..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)..close();
        canvas.drawPath(starPath, i % 2 == 0 ? sp : spWhite);
      }
      return;
    }

    final f = face;
    if (f == null) return;
    final faceRect = Rect.fromPoints(_mapPoint(f.boundingBox.topLeft, f.imageSize, size), _mapPoint(f.boundingBox.bottomRight, f.imageSize, size));
    final faceW = faceRect.width.abs();
    final faceH = faceRect.height.abs();
    final angleRad = (isFrontCamera ? f.headAngleZ : -f.headAngleZ) * math.pi / 180.0;

    if (effectIndex == 2) {
      Offset centerEyes;
      double eyeDist;
      if (f.leftEye != null && f.rightEye != null) {
        final le = _mapPoint(f.leftEye!, f.imageSize, size);
        final re = _mapPoint(f.rightEye!, f.imageSize, size);
        centerEyes = Offset((le.dx + re.dx) / 2, (le.dy + re.dy) / 2);
        eyeDist = (le - re).distance;
      } else {
        centerEyes = Offset(faceRect.center.dx, faceRect.top + faceH * 0.38);
        eyeDist = faceW * 0.42;
      }
      canvas.save();
      canvas.translate(centerEyes.dx, centerEyes.dy);
      canvas.rotate(angleRad);
      final lensW = eyeDist * 0.95, lensH = lensW * 0.56, gap = eyeDist * 0.16;
      final lensFill = Paint()..color = const Color(0xF0090D16);
      final goldFrame = Paint()..style = PaintingStyle.stroke..strokeWidth = 4.0..color = const Color(0xFFFACC15);
      final leftR = RRect.fromRectAndRadius(Rect.fromLTWH(-gap / 2 - lensW, -lensH / 2, lensW, lensH), const Radius.circular(12));
      final rightR = RRect.fromRectAndRadius(Rect.fromLTWH(gap / 2, -lensH / 2, lensW, lensH), const Radius.circular(12));
      canvas.drawRRect(leftR, lensFill); canvas.drawRRect(leftR, goldFrame);
      canvas.drawRRect(rightR, lensFill); canvas.drawRRect(rightR, goldFrame);
      canvas.drawLine(Offset(-gap / 2, -lensH * 0.15), Offset(gap / 2, -lensH * 0.15), goldFrame);
      canvas.restore();
    } else if (effectIndex == 3) {
      canvas.save();
      canvas.translate(faceRect.center.dx, faceRect.top - faceH * 0.14);
      canvas.rotate(angleRad);
      final cw = faceW * 0.85, ch = faceH * 0.42;
      final crownPath = Path()
        ..moveTo(-cw / 2, ch * 0.35)..lineTo(-cw * 0.44, -ch * 0.45)..lineTo(-cw * 0.20, ch * 0.02)
        ..lineTo(0, -ch * 0.65)..lineTo(cw * 0.20, ch * 0.02)..lineTo(cw * 0.44, -ch * 0.45)..lineTo(cw / 2, ch * 0.35)..close();
      canvas.drawPath(crownPath, Paint()..shader = ui.Gradient.linear(Offset(0, -ch), Offset(0, ch), [const Color(0xFFFEF08A), const Color(0xFFF59E0B), const Color(0xFFB45309)]));
      canvas.drawPath(crownPath, Paint()..style = PaintingStyle.stroke..strokeWidth = 3.0..color = const Color(0xFF78350F));
      canvas.drawCircle(Offset(0, -ch * 0.12), 6, Paint()..color = const Color(0xFFEF4444));
      canvas.restore();
    } else if (effectIndex == 4) {
      canvas.save();
      canvas.translate(faceRect.center.dx, faceRect.top - faceH * 0.05);
      canvas.rotate(angleRad);
      final ew = faceW * 0.24, eh = faceH * 0.65, spread = faceW * 0.22;
      final outer = Paint()..color = Colors.white, inner = Paint()..color = const Color(0xFFF472B6);
      canvas.drawOval(Rect.fromCenter(center: Offset(-spread, -eh * 0.48), width: ew, height: eh), outer);
      canvas.drawOval(Rect.fromCenter(center: Offset(-spread, -eh * 0.46), width: ew * 0.52, height: eh * 0.72), inner);
      canvas.drawOval(Rect.fromCenter(center: Offset(spread, -eh * 0.48), width: ew, height: eh), outer);
      canvas.drawOval(Rect.fromCenter(center: Offset(spread, -eh * 0.46), width: ew * 0.52, height: eh * 0.72), inner);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant LiveFaceArPainter oldDelegate) => true;
}
