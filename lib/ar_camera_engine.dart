import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:face_detection_tflite/face_detection_tflite.dart';
import 'package:flutter/material.dart';

class TrackedFaceData {
  final Rect normFaceRect;
  final Offset normLeftEye;
  final Offset normRightEye;
  final double headAngleRad;
  const TrackedFaceData({
    required this.normFaceRect,
    required this.normLeftEye,
    required this.normRightEye,
    required this.headAngleRad,
  });
}

class OpenArVisionProcessor {
  FaceDetector? _faceDetector;
  bool _initialized = false;
  bool _busy = false;
  int _lastMs = 0;
  ui.Image? latestMask;
  TrackedFaceData? latestFace;

  Future<void> ensureInit() async {
    if (_initialized) return;
    _initialized = true;
    try {
      _faceDetector = FaceDetector();
      await _faceDetector!.initialize();
    } catch (_) {}
  }

  Uint8List _yuvToRgbResized(CameraImage image, int rot, bool isFront, int dstW, int dstH) {
    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];
    final srcW = image.width;
    final srcH = image.height;
    final yStride = yPlane.bytesPerRow;
    final uvStride = uPlane.bytesPerRow;
    final uvPix = uPlane.bytesPerPixel ?? 1;
    final out = Uint8List(dstW * dstH * 3);
    int p = 0;

    for (int dy = 0; dy < dstH; dy++) {
      for (int dx = 0; dx < dstW; dx++) {
        final outX = isFront ? (dstW - 1 - dx) : dx;
        final nx = outX / (dstW - 1);
        final ny = dy / (dstH - 1);
        double sxF, syF;
        if (rot == 90) {
          sxF = ny;
          syF = 1.0 - nx;
        } else if (rot == 270) {
          sxF = 1.0 - ny;
          syF = nx;
        } else if (rot == 180) {
          sxF = 1.0 - nx;
          syF = 1.0 - ny;
        } else {
          sxF = nx;
          syF = ny;
        }
        final sx = (sxF * (srcW - 1)).round().clamp(0, srcW - 1);
        final sy = (syF * (srcH - 1)).round().clamp(0, srcH - 1);
        final y = yPlane.bytes[sy * yStride + sx] & 0xFF;
        final uvIdx = (sy >> 1) * uvStride + (sx >> 1) * uvPix;
        final u = (uPlane.bytes[uvIdx] & 0xFF) - 128;
        final v = (vPlane.bytes[uvIdx] & 0xFF) - 128;
        out[p++] = (y + 1.370705 * v).round().clamp(0, 255);
        out[p++] = (y - 0.337633 * u - 0.698001 * v).round().clamp(0, 255);
        out[p++] = (y + 1.732446 * u).round().clamp(0, 255);
      }
    }
    return out;
  }

  Uint8List _encodeRgbToBmp(Uint8List rgb, int w, int h) {
    final rowSize = (w * 3 + 3) & ~3;
    final pixSize = rowSize * h;
    final fileSize = 54 + pixSize;
    final bd = ByteData(fileSize);
    bd.setUint8(0, 0x42);
    bd.setUint8(1, 0x4D);
    bd.setUint32(2, fileSize, Endian.little);
    bd.setUint32(10, 54, Endian.little);
    bd.setUint32(14, 40, Endian.little);
    bd.setInt32(18, w, Endian.little);
    bd.setInt32(22, -h, Endian.little);
    bd.setUint16(26, 1, Endian.little);
    bd.setUint16(28, 24, Endian.little);
    bd.setUint32(34, pixSize, Endian.little);
    final bytes = bd.buffer.asUint8List();
    for (int y = 0; y < h; y++) {
      int srcRow = y * w * 3;
      int dstRow = 54 + y * rowSize;
      for (int x = 0; x < w; x++) {
        bytes[dstRow + x * 3] = rgb[srcRow + x * 3 + 2];
        bytes[dstRow + x * 3 + 1] = rgb[srcRow + x * 3 + 1];
        bytes[dstRow + x * 3 + 2] = rgb[srcRow + x * 3];
      }
    }
    return bytes;
  }

  Future<ui.Image> _buildPersonMaskFromFace(TrackedFaceData? face) async {
    const mw = 96;
    const mh = 160;
    final rgba = Uint8List(mw * mh * 4);
    final cx = face != null ? face.normFaceRect.center.dx : 0.50;
    final cy = face != null ? face.normFaceRect.center.dy : 0.38;
    final fw = face != null ? face.normFaceRect.width.clamp(0.22, 0.65) : 0.36;
    final fh = face != null ? face.normFaceRect.height.clamp(0.22, 0.65) : 0.32;
    final torsoCy = (cy + fh * 1.35).clamp(0.45, 0.96);

    for (int y = 0; y < mh; y++) {
      final ny = y / (mh - 1);
      for (int x = 0; x < mw; x++) {
        final nx = x / (mw - 1);
        final dHead = math.sqrt(math.pow((nx - cx) / (fw * 0.66), 2) + math.pow((ny - cy) / (fh * 0.68), 2));
        final dTorso = math.sqrt(math.pow((nx - cx) / (fw * 1.35), 2) + math.pow((ny - torsoCy) / (fh * 1.25), 2));
        final d = math.min(dHead, dTorso);
        int alpha = 0;
        if (d < 0.85) {
          alpha = 255;
        } else if (d < 1.12) {
          alpha = ((1.12 - d) / 0.27 * 255).round().clamp(0, 255);
        }
        final idx = (y * mw + x) * 4;
        rgba[idx] = 255;
        rgba[idx + 1] = 255;
        rgba[idx + 2] = 255;
        rgba[idx + 3] = alpha;
      }
    }
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(rgba, mw, mh, ui.PixelFormat.rgba8888, c.complete);
    return c.future;
  }

  Future<void> processFrame({
    required CameraImage image,
    required CameraDescription cam,
    required bool needMask,
    required bool needFace,
    required VoidCallback onUpdated,
  }) async {
    if (_busy || (!needMask && !needFace) || image.planes.length < 3) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastMs < 65) return;
    _lastMs = now;
    _busy = true;

    try {
      await ensureInit();
      final isFront = cam.lensDirection == CameraLensDirection.front;

      if (_faceDetector != null) {
        const fw = 192;
        const fh = 256;
        final rgb = _yuvToRgbResized(image, cam.sensorOrientation, isFront, fw, fh);
        final bmp = _encodeRgbToBmp(rgb, fw, fh);
        final faces = await _faceDetector!.detectFaces(bmp, mode: FaceDetectionMode.fast);
        if (faces.isNotEmpty) {
          final f = faces.first;
          final bb = f.boundingBox;
          final rect = Rect.fromLTWH(bb.left / fw, bb.top / fh, bb.width / fw, bb.height / fh);
          final lePt = f.landmarks[FaceLandmarkType.leftEye];
          final rePt = f.landmarks[FaceLandmarkType.rightEye];
          final le = lePt != null ? Offset(lePt.x / fw, lePt.y / fh) : Offset(rect.left + rect.width * 0.32, rect.top + rect.height * 0.38);
          final re = rePt != null ? Offset(rePt.x / fw, rePt.y / fh) : Offset(rect.left + rect.width * 0.68, rect.top + rect.height * 0.38);
          final angle = math.atan2(re.dy - le.dy, (re.dx - le.dx).abs().clamp(0.05, 1.0));
          final raw = TrackedFaceData(normFaceRect: rect, normLeftEye: le, normRightEye: re, headAngleRad: angle);
          if (latestFace == null) {
            latestFace = raw;
          } else {
            const a = 0.55;
            final p = latestFace!;
            latestFace = TrackedFaceData(
              normFaceRect: Rect.lerp(p.normFaceRect, raw.normFaceRect, a)!,
              normLeftEye: Offset.lerp(p.normLeftEye, raw.normLeftEye, a)!,
              normRightEye: Offset.lerp(p.normRightEye, raw.normRightEye, a)!,
              headAngleRad: p.headAngleRad * (1 - a) + raw.headAngleRad * a,
            );
          }
        }
      }

      if (needMask) {
        final maskImg = await _buildPersonMaskFromFace(latestFace);
        latestMask?.dispose();
        latestMask = maskImg;
      }

      onUpdated();
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  void dispose() {
    latestMask?.dispose();
    latestMask = null;
    try { _faceDetector?.dispose(); } catch (_) {}
  }
}

class LiveFaceArPainter extends CustomPainter {
  final TrackedFaceData? face;
  final int effectIndex;
  LiveFaceArPainter({required this.face, required this.effectIndex});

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
        canvas.drawCircle(Offset(p.dx - 12, p.dy), 14, hp);
        canvas.drawCircle(Offset(p.dx + 12, p.dy), 14, hp);
        canvas.drawPath(Path()..moveTo(p.dx - 25, p.dy + 4)..lineTo(p.dx + 25, p.dy + 4)..lineTo(p.dx, p.dy + 32)..close(), hp);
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
        final r = (i % 2 == 0) ? 24.0 : 18.0;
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
    final faceRect = Rect.fromLTWH(
      f.normFaceRect.left * size.width,
      f.normFaceRect.top * size.height,
      f.normFaceRect.width * size.width,
      f.normFaceRect.height * size.height,
    );
    final faceW = faceRect.width;
    final faceH = faceRect.height;

    if (effectIndex == 2) {
      final le = Offset(f.normLeftEye.dx * size.width, f.normLeftEye.dy * size.height);
      final re = Offset(f.normRightEye.dx * size.width, f.normRightEye.dy * size.height);
      final centerEyes = Offset((le.dx + re.dx) / 2, (le.dy + re.dy) / 2);
      final eyeDist = ((le - re).distance).clamp(faceW * 0.28, faceW * 0.65);

      canvas.save();
      canvas.translate(centerEyes.dx, centerEyes.dy);
      canvas.rotate(f.headAngleRad);
      final lensW = eyeDist * 0.95;
      final lensH = lensW * 0.56;
      final gap = eyeDist * 0.16;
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
      canvas.translate(faceRect.center.dx, faceRect.top - faceH * 0.12);
      canvas.rotate(f.headAngleRad);
      final cw = faceW * 0.88;
      final ch = faceH * 0.44;
      final crownPath = Path()
        ..moveTo(-cw / 2, ch * 0.35)..lineTo(-cw * 0.44, -ch * 0.45)..lineTo(-cw * 0.20, ch * 0.02)
        ..lineTo(0, -ch * 0.65)..lineTo(cw * 0.20, ch * 0.02)..lineTo(cw * 0.44, -ch * 0.45)..lineTo(cw / 2, ch * 0.35)..close();
      canvas.drawPath(crownPath, Paint()..shader = ui.Gradient.linear(Offset(0, -ch), Offset(0, ch), [const Color(0xFFFEF08A), const Color(0xFFF59E0B), const Color(0xFFB45309)]));
      canvas.drawPath(crownPath, Paint()..style = PaintingStyle.stroke..strokeWidth = 3.0..color = const Color(0xFF78350F));
      canvas.drawCircle(Offset(0, -ch * 0.12), 6, Paint()..color = const Color(0xFFEF4444));
      canvas.restore();
    } else if (effectIndex == 4) {
      canvas.save();
      canvas.translate(faceRect.center.dx, faceRect.top - faceH * 0.04);
      canvas.rotate(f.headAngleRad);
      final ew = faceW * 0.25, eh = faceH * 0.65, spread = faceW * 0.22;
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
