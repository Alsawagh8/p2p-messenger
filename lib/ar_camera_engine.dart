import 'dart:async';
import 'dart:convert';
import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';

typedef _TrackNativeFn = Pointer<Utf8> Function(
  Pointer<Uint8>, Pointer<Uint8>, Pointer<Uint8>,
  Int32, Int32, Int32, Int32, Int32, Int32, Int32,
  Pointer<Uint8>, Int32, Int32,
);
typedef _TrackDartFn = Pointer<Utf8> Function(
  Pointer<Uint8>, Pointer<Uint8>, Pointer<Uint8>,
  int, int, int, int, int, int, int,
  Pointer<Uint8>, int, int,
);
typedef _FreeNativeFn = Void Function(Pointer<Utf8>);
typedef _FreeDartFn = void Function(Pointer<Utf8>);

class TrackedFaceData {
  final Rect normFaceRect; // normalized 0..1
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

class OpenRustArProcessor {
  static DynamicLibrary? _lib;
  static _TrackDartFn? _trackFn;
  static _FreeDartFn? _freeFn;

  static void _ensureLoaded() {
    if (_trackFn != null) return;
    if (Platform.isAndroid) {
      _lib = DynamicLibrary.open('libp2p_rust_core.so');
      _trackFn = _lib!.lookupFunction<_TrackNativeFn, _TrackDartFn>('p2p_track_face_and_mask');
      _freeFn = _lib!.lookupFunction<_FreeNativeFn, _FreeDartFn>('p2p_free_string');
    }
  }

  bool _busy = false;
  int _lastMs = 0;
  ui.Image? latestMask;
  TrackedFaceData? latestFace;

  Future<void> processFrame({
    required CameraImage image,
    required CameraDescription cam,
    required bool needMask,
    required bool needFace,
    required VoidCallback onUpdated,
  }) async {
    if (_busy || (!needMask && !needFace) || image.planes.length < 3) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastMs < 55) return; // ~18 FPS ultra-smooth tracking
    _lastMs = now;
    _busy = true;

    try {
      _ensureLoaded();
      if (_trackFn == null || _freeFn == null) return;

      final yBytes = image.planes[0].bytes;
      final uBytes = image.planes[1].bytes;
      final vBytes = image.planes[2].bytes;
      const mw = 96;
      const mh = 160;

      final pY = calloc<Uint8>(yBytes.length);
      final pU = calloc<Uint8>(uBytes.length);
      final pV = calloc<Uint8>(vBytes.length);
      final pMask = calloc<Uint8>(mw * mh * 4);

      try {
        pY.asTypedList(yBytes.length).setAll(0, yBytes);
        pU.asTypedList(uBytes.length).setAll(0, uBytes);
        pV.asTypedList(vBytes.length).setAll(0, vBytes);

        final isFront = cam.lensDirection == CameraLensDirection.front ? 1 : 0;
        final resPtr = _trackFn!(
          pY, pU, pV,
          image.width, image.height,
          image.planes[0].bytesPerRow,
          image.planes[1].bytesPerRow,
          image.planes[1].bytesPerPixel ?? 1,
          cam.sensorOrientation,
          isFront,
          pMask, mw, mh,
        );
        final jsonStr = resPtr.toDartString();
        _freeFn!(resPtr);

        final map = jsonDecode(jsonStr) as Map<String, dynamic>;
        final found = map['found'] == true;
        if (found) {
          final fx = (map['fx'] as num).toDouble();
          final fy = (map['fy'] as num).toDouble();
          final fw = (map['fw'] as num).toDouble();
          final fh = (map['fh'] as num).toDouble();
          final lex = (map['lex'] as num).toDouble();
          final ley = (map['ley'] as num).toDouble();
          final rex = (map['rex'] as num).toDouble();
          final rey = (map['rey'] as num).toDouble();
          final angle = math.atan2(rey - ley, (rex - lex).abs().clamp(0.05, 1.0));

          final rawFace = TrackedFaceData(
            normFaceRect: Rect.fromLTWH(fx, fy, fw, fh),
            normLeftEye: Offset(lex, ley),
            normRightEye: Offset(rex, rey),
            headAngleRad: angle,
          );

          if (latestFace == null) {
            latestFace = rawFace;
          } else {
            // Smooth exponential filter to eliminate jitter
            const a = 0.45;
            final prev = latestFace!;
            latestFace = TrackedFaceData(
              normFaceRect: Rect.lerp(prev.normFaceRect, rawFace.normFaceRect, a)!,
              normLeftEye: Offset.lerp(prev.normLeftEye, rawFace.normLeftEye, a)!,
              normRightEye: Offset.lerp(prev.normRightEye, rawFace.normRightEye, a)!,
              headAngleRad: prev.headAngleRad * (1 - a) + rawFace.headAngleRad * a,
            );
          }
        }

        if (needMask) {
          final rgba = Uint8List.fromList(pMask.asTypedList(mw * mh * 4));
          final c = Completer<ui.Image>();
          ui.decodeImageFromPixels(rgba, mw, mh, ui.PixelFormat.rgba8888, c.complete);
          final img = await c.future;
          latestMask?.dispose();
          latestMask = img;
        }
      } finally {
        calloc.free(pY);
        calloc.free(pU);
        calloc.free(pV);
        calloc.free(pMask);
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
  }
}

class LiveFaceArPainter extends CustomPainter {
  final TrackedFaceData? face;
  final int effectIndex;
  LiveFaceArPainter({required this.face, required this.effectIndex});

  @override
  void paint(Canvas canvas, Size size) {
    if (effectIndex == 5) {
      // Full-screen vibrant Hearts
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
      // Full-screen large 4-point Sparkle Stars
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
      // Automatic Eye-Tracking Sunglasses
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
      // Automatic Head-Tracking Royal Gold Crown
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
      // Automatic Head-Tracking Bunny Ears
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
