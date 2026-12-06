import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../core/theme.dart';

List<LatLng> circleBounds(LatLng c, double radius) {
  final dLat = radius / 111320.0;
  final dLng = radius / (111320.0 * math.cos(c.latitude * math.pi / 180).abs().clamp(0.01, 1.0));
  return [LatLng(c.latitude + dLat, c.longitude + dLng), LatLng(c.latitude - dLat, c.longitude - dLng)];
}

LatLngBounds _boundsFor(LatLng center, int radius, LatLng? user) {
  final r = math.max(radius.toDouble(), 35.0);
  final corners = circleBounds(center, r);
  var minLat = corners[1].latitude;
  var maxLat = corners[0].latitude;
  var minLng = corners[1].longitude;
  var maxLng = corners[0].longitude;
  if (user != null) {
    minLat = math.min(minLat, user.latitude);
    maxLat = math.max(maxLat, user.latitude);
    minLng = math.min(minLng, user.longitude);
    maxLng = math.max(maxLng, user.longitude);
  }
  return LatLngBounds(
    southwest: LatLng(minLat, minLng),
    northeast: LatLng(maxLat, maxLng),
  );
}

class MapIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const MapIconButton({super.key, required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      elevation: 1.5,
      shadowColor: const Color(0x44000000),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(width: 32, height: 32, child: Icon(icon, size: 17, color: AppColors.primary)),
      ),
    );
  }
}

// Gaya gelap Google Maps yang serasi dengan palet gelap Presentia.
const _darkMapStyle = '['
    '{"elementType":"geometry","stylers":[{"color":"#162120"}]},'
    '{"elementType":"labels.text.stroke","stylers":[{"color":"#0F1615"}]},'
    '{"elementType":"labels.text.fill","stylers":[{"color":"#8FA39E"}]},'
    '{"featureType":"road","elementType":"geometry","stylers":[{"color":"#243432"}]},'
    '{"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#2C423F"}]},'
    '{"featureType":"water","elementType":"geometry","stylers":[{"color":"#0D1D24"}]},'
    '{"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#152A26"}]},'
    '{"featureType":"transit","elementType":"geometry","stylers":[{"color":"#1D2D2B"}]}'
    ']';

/// Peta geofence proyek (Google Maps) dengan lingkaran radius dan posisi pekerja.
class ProjectMap extends StatefulWidget {
  final LatLng? center;
  final int radius;
  final LatLng? user;
  final double? userAccuracy;
  final double height;
  final bool interactive;
  final Widget? topLeft;

  const ProjectMap({
    super.key,
    required this.center,
    required this.radius,
    this.user,
    this.userAccuracy,
    this.height = 240,
    this.interactive = true,
    this.topLeft,
  });

  @override
  State<ProjectMap> createState() => _ProjectMapState();
}

class _ProjectMapState extends State<ProjectMap> {
  GoogleMapController? _controller;
  bool _fittedUser = false;
  BitmapDescriptor? _projectIcon;
  BitmapDescriptor? _userIcon;
  double _lastDpr = 0;
  bool _lastDark = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if ((dpr - _lastDpr).abs() > 0.01 || dark != _lastDark) {
      _lastDpr = dpr;
      _lastDark = dark;
      _buildIcons(dpr, dark);
    }
  }

  @override
  void didUpdateWidget(covariant ProjectMap old) {
    super.didUpdateWidget(old);
    if (old.radius != widget.radius && _lastDpr > 0) {
      _buildProjectIcon(_lastDpr, _lastDark);
    }
    if (_controller != null && widget.center != null) {
      final centerChanged = old.center != widget.center || old.radius != widget.radius;
      final firstUser = !_fittedUser && widget.user != null;
      if (centerChanged || firstUser) {
        if (firstUser) _fittedUser = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera(animate: false));
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }

  Future<void> _buildIcons(double dpr, bool dark) async {
    final results = await Future.wait([
      _renderProjectMarker(widget.radius, dpr, dark),
      _renderUserDot(dpr),
    ]);
    if (!mounted) return;
    setState(() {
      _projectIcon = results[0];
      _userIcon = results[1];
    });
  }

  Future<void> _buildProjectIcon(double dpr, bool dark) async {
    final icon = await _renderProjectMarker(widget.radius, dpr, dark);
    if (!mounted) return;
    setState(() => _projectIcon = icon);
  }

  Future<void> _fitCamera({required bool animate, int attempt = 0}) async {
    final c = _controller;
    final center = widget.center;
    if (!mounted || c == null || center == null) return;
    try {
      final update = widget.radius <= 0 && (widget.user == null || widget.user == center)
          ? CameraUpdate.newLatLngZoom(center, 16)
          : CameraUpdate.newLatLngBounds(_boundsFor(center, widget.radius, widget.user), 40);
      if (animate) {
        await c.animateCamera(update);
      } else {
        await c.moveCamera(update);
      }
    } catch (_) {
      // Ukuran peta kadang belum siap di frame pertama; coba ulang singkat.
      if (attempt < 2) {
        Future<void>.delayed(const Duration(milliseconds: 250), () => _fitCamera(animate: false, attempt: attempt + 1));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.center;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: widget.height,
        child: c == null
            ? Container(
                color: AppColors.divider,
                alignment: Alignment.center,
                child: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : Stack(children: [
                GoogleMap(
                  initialCameraPosition: CameraPosition(target: c, zoom: 16),
                  mapType: MapType.normal,
                  style: _lastDark ? _darkMapStyle : null,
                  myLocationEnabled: false,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  mapToolbarEnabled: false,
                  compassEnabled: false,
                  tiltGesturesEnabled: false,
                  rotateGesturesEnabled: false,
                  scrollGesturesEnabled: widget.interactive,
                  zoomGesturesEnabled: widget.interactive,
                  gestureRecognizers: widget.interactive
                      ? <Factory<OneSequenceGestureRecognizer>>{
                          Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
                        }
                      : const <Factory<OneSequenceGestureRecognizer>>{},
                  onMapCreated: (controller) {
                    _controller = controller;
                    _fittedUser = widget.user != null;
                    WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera(animate: false));
                  },
                  circles: {
                    if (widget.radius > 0)
                      Circle(
                        circleId: const CircleId('project_radius'),
                        center: c,
                        radius: widget.radius.toDouble(),
                        fillColor: const Color(0x260E6B63),
                        strokeColor: const Color(0xAA0E6B63),
                        strokeWidth: 2,
                      ),
                    if (widget.user != null && (widget.userAccuracy ?? 0) > 0)
                      Circle(
                        circleId: const CircleId('user_accuracy'),
                        center: widget.user!,
                        radius: widget.userAccuracy!,
                        fillColor: const Color(0x1A2F6BE0),
                        strokeColor: const Color(0x002F6BE0),
                        strokeWidth: 0,
                      ),
                  },
                  markers: {
                    Marker(
                      markerId: const MarkerId('project_center'),
                      position: c,
                      icon: _projectIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueCyan),
                      anchor: widget.radius > 0 ? const Offset(0.5, 0.34) : const Offset(0.5, 0.5),
                    ),
                    if (widget.user != null)
                      Marker(
                        markerId: const MarkerId('user_pos'),
                        position: widget.user!,
                        icon: _userIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
                        anchor: const Offset(0.5, 0.5),
                      ),
                  },
                ),
                if (widget.topLeft != null) Positioned(left: 8, top: 8, child: widget.topLeft!),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: MapIconButton(
                    icon: Icons.my_location_rounded,
                    onTap: () => _fitCamera(animate: true),
                  ),
                ),
              ]),
      ),
    );
  }
}

/// Menggambar penanda titik proyek (kotak teal berikon + label radius) menjadi bitmap beresolusi layar.
Future<BitmapDescriptor> _renderProjectMarker(int radius, double dpr, bool dark) async {
  final scale = dpr.clamp(1.0, 3.0);
  const w = 104.0;
  final h = radius > 0 ? 64.0 : 42.0;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(scale);

  // Kotak ikon proyek
  const boxSize = 34.0;
  const boxLeft = (w - boxSize) / 2;
  const boxTop = 4.0;
  final rrect = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, boxSize, boxSize).shift(const Offset(boxLeft, boxTop)), const Radius.circular(10));
  canvas.drawRRect(rrect.shift(const Offset(0, 2)), Paint()..color = const Color(0x33000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
  canvas.drawRRect(rrect, Paint()..color = dark ? const Color(0xFF0E776E) : const Color(0xFF0E6B63));
  canvas.drawRRect(
    rrect,
    Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );

  // Ikon gedung (Material Icons.apartment_rounded)
  final iconPainter = TextPainter(textDirection: TextDirection.ltr)
    ..text = TextSpan(
      text: String.fromCharCode(Icons.apartment_rounded.codePoint),
      style: TextStyle(
        fontSize: 18,
        fontFamily: Icons.apartment_rounded.fontFamily,
        package: Icons.apartment_rounded.fontPackage,
        color: Colors.white,
      ),
    )
    ..layout();
  iconPainter.paint(
    canvas,
    Offset(boxLeft + (boxSize - iconPainter.width) / 2, boxTop + (boxSize - iconPainter.height) / 2),
  );

  // Label radius di bawah kotak ikon
  if (radius > 0) {
    final pillBg = dark ? const Color(0xFF162120) : Colors.white;
    final pillBorder = dark ? const Color(0xFF214F49) : const Color(0xFFBFDCD8);
    final pillText = dark ? const Color(0xFF2AA89B) : const Color(0xFF0E6B63);
    final textPainter = TextPainter(textDirection: TextDirection.ltr)
      ..text = TextSpan(
        text: 'Radius $radius m',
        style: TextStyle(fontFamily: 'Inter', fontSize: 10, fontWeight: FontWeight.w600, color: pillText),
      )
      ..layout();
    final pillW = textPainter.width + 14;
    final pillH = textPainter.height + 6;
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH((w - pillW) / 2, boxTop + boxSize + 5, pillW, pillH),
      const Radius.circular(6),
    );
    canvas.drawRRect(pillRect, Paint()..color = pillBg);
    canvas.drawRRect(
      pillRect,
      Paint()
        ..color = pillBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    textPainter.paint(canvas, Offset((w - textPainter.width) / 2, boxTop + boxSize + 8));
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage((w * scale).ceil(), (h * scale).ceil());
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return BitmapDescriptor.bytes(byteData!.buffer.asUint8List(), imagePixelRatio: scale);
}

/// Menggambar titik biru posisi pengguna dengan tepi putih.
Future<BitmapDescriptor> _renderUserDot(double dpr) async {
  final scale = dpr.clamp(1.0, 3.0);
  const size = 24.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(scale);

  const center = Offset(size / 2, size / 2);
  canvas.drawCircle(center, 9, Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5));
  canvas.drawCircle(center, 9, Paint()..color = Colors.white);
  canvas.drawCircle(center, 6.2, Paint()..color = AppColors.blue);

  final picture = recorder.endRecording();
  final image = await picture.toImage((size * scale).ceil(), (size * scale).ceil());
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return BitmapDescriptor.bytes(byteData!.buffer.asUint8List(), imagePixelRatio: scale);
}
