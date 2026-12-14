import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'speech_motion.dart';

const mentorAsset = 'assets/images/pearl-mentor.png';

/// Projects the original portrait as a shallow depth mesh. The mouth opening
/// separates the photographed lips without replacing their texture.
class PortraitStage extends StatefulWidget {
  const PortraitStage({
    super.key,
    this.speech,
    this.economy = false,
    this.sequenceFrame,
    this.interactive = true,
  });

  final SpeechMotion? speech;
  final bool economy;
  final int? sequenceFrame;
  final bool interactive;
  static const lastSequenceFrame = 18;

  @override
  State<PortraitStage> createState() => _PortraitStageState();
}

class _PortraitStageState extends State<PortraitStage>
    with SingleTickerProviderStateMixin {
  final _gaze = ValueNotifier(Offset.zero);
  late final _ticker = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  late final AppLifecycleListener _lifecycle;
  ImageStream? _stream;
  ImageInfo? _image;
  bool _reduce = false;
  late final _listener = ImageStreamListener((image, synchronous) {
    final old = _image;
    _image = image;
    old?.dispose();
    if (!synchronous && mounted) setState(() {});
  }, onError: (Object _, StackTrace? _) {});

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _syncTicker());
    widget.speech?.addListener(_syncTicker);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    final stream = const AssetImage(
      mentorAsset,
    ).resolve(createLocalImageConfiguration(context));
    if (_stream?.key != stream.key) {
      _stream?.removeListener(_listener);
      _stream = stream;
      stream.addListener(_listener);
    }
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant PortraitStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speech != widget.speech) {
      oldWidget.speech?.removeListener(_syncTicker);
      widget.speech?.addListener(_syncTicker);
    }
    _syncTicker();
  }

  void _syncTicker() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final visible = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    final active =
        visible &&
        ((!_reduce && !widget.economy) || widget.speech?.active == true);
    if (active && !_ticker.isAnimating) _ticker.repeat();
    if (!active && _ticker.isAnimating) _ticker.stop();
  }

  @override
  void dispose() {
    widget.speech?.removeListener(_syncTicker);
    _lifecycle.dispose();
    _stream?.removeListener(_listener);
    _image?.dispose();
    _ticker.dispose();
    _gaze.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      void move(Offset p) {
        if (_reduce || bounds.maxWidth == 0 || bounds.maxHeight == 0) return;
        _gaze.value = Offset(
          (2 * p.dx / bounds.maxWidth - 1).clamp(-1.0, 1.0),
          (2 * p.dy / bounds.maxHeight - 1).clamp(-1.0, 1.0),
        );
      }

      return Semantics(
        image: true,
        label: widget.interactive
            ? 'Retrato interactivo de la mentora'
            : 'Retrato de la mentora',
        child: MouseRegion(
          onHover: widget.interactive
              ? (event) => move(event.localPosition)
              : null,
          onExit: (_) => _gaze.value = Offset.zero,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: widget.interactive
                ? (event) => move(event.localPosition)
                : null,
            onPanEnd: widget.interactive
                ? (_) => _gaze.value = Offset.zero
                : null,
            onPanCancel: widget.interactive
                ? () => _gaze.value = Offset.zero
                : null,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _PortraitPainter(
                  image: _image?.image,
                  ticker: _ticker,
                  gaze: _gaze,
                  speech: widget.speech,
                  reduced: _reduce || widget.economy,
                  compact: widget.speech != null,
                  dark: Theme.of(context).brightness == Brightness.dark,
                  sequenceFrame: _reduce ? null : widget.sequenceFrame,
                ),
                size: bounds.biggest,
              ),
            ),
          ),
        ),
      );
    },
  );
}

// The rows follow the original upper and lower lip contour. Both surface
// patches share the seam in repose. During speech they expose the cavity.
const _xs = <double>[
  0,
  240,
  480,
  620,
  680,
  714,
  748,
  781,
  816,
  851,
  880,
  910,
  963,
  1100,
  1350,
  1600,
];
const _upperRows = <double>[
  0,
  420,
  770,
  970,
  1000,
  1019,
  1035,
  1052,
  1071,
  1080,
  1180,
  1260,
  1292,
  1318,
];
const _lowerRows = <double>[
  1318,
  1337,
  1373,
  1412,
  1475,
  1560,
  1750,
  2010,
  2400,
];

double _lipContour(double x) {
  final t = ((x - 816) / 100).clamp(-1.0, 1.0);
  return 1318 + 9 * (1 - t * t) + 2 * t;
}

double _lipEnvelope(double x) {
  final t = ((x - 810) / 106).clamp(-1.0, 1.0);
  return math.pow(1 - t * t, 1.12).toDouble();
}

class _PortraitPainter extends CustomPainter {
  _PortraitPainter({
    required this.image,
    required this.ticker,
    required this.gaze,
    required this.speech,
    required this.reduced,
    required this.compact,
    required this.dark,
    required this.sequenceFrame,
  }) : super(repaint: Listenable.merge([ticker, gaze, speech]));

  final ui.Image? image;
  final Animation<double> ticker;
  final ValueNotifier<Offset> gaze;
  final SpeechMotion? speech;
  final bool reduced, compact, dark;
  final int? sequenceFrame;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final stageLight = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-.15, -.16),
        radius: .81,
        colors: dark
            ? const [Color(0xFF455673), Color(0xFF202C42), Color(0xFF161E2F)]
            : const [Color(0xFFFEFFFF), Color(0xFFE7EDF8), Color(0xFFCBD6E9)],
      ).createShader(rect);
    canvas.drawRect(rect, stageLight);

    final frame = sequenceFrame;
    final progress = (frame ?? 0) / PortraitStage.lastSequenceFrame;
    final zoom = frame == null ? 1.0 : .93 + .23 * progress;
    final scale = math.min(size.width / 1330, size.height / 1430) * zoom;
    final center = Offset(
      size.width * .5,
      size.height * (compact ? .44 : .5 + progress * .042),
    );
    final rim = Rect.fromCircle(
      center: center.translate(0, -48 * scale),
      radius: scale * 553,
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = dark ? const Color(0xBA96B6D8) : const Color(0xFFEFF5FF);
    canvas.drawOval(rim, ring);
    ring.color = dark ? const Color(0x686A86AD) : const Color(0xFFF9FCFF);
    canvas.drawOval(rim.inflate(22 * scale), ring);
    final photo = image;
    if (photo == null) return;

    final seconds = ticker.value * 12;
    final time = ticker.value * 2 * math.pi;
    final talking = speech?.active == true;
    final blinkDistance = math.min(
      (seconds - 3.4).abs(),
      (seconds - 8.7).abs(),
    );
    final blink = reduced || frame != null
        ? 0.0
        : (1.0 - blinkDistance / .12).clamp(0.0, 1.0);
    final yaw =
        gaze.value.dx * .12 +
        (reduced ? 0 : math.sin(time) * (talking ? .057 : .038)) +
        (frame == null ? 0 : -.12 + .27 * progress);
    final pitch =
        -gaze.value.dy * .09 +
        progress * .075 +
        (talking && !reduced ? .018 * math.sin(seconds * 2.3) : 0);
    final float = reduced ? 0.0 : math.sin(time) * 9;
    final mouth = speech?.sample() ?? const MouthPose.closed();

    Offset project(double x, double y, {bool lower = false, bool lip = false}) {
      final envelope = _lipEnvelope(x);
      final depthY = (y - _lipContour(x)).abs();
      final jaw = envelope * math.exp(-depthY / (lower ? 81 : 32));
      final open = mouth.open * jaw * (lower ? 48 : -12);
      final mouthWidth = (mouth.width - 1) * .66 * math.exp(-depthY / 63);
      final px =
          x -
          806 +
          (x - 810).clamp(-125.0, 125.0) *
              mouthWidth *
              math.max(0.0, 1 - (x - 810).abs() / 240);
      final eyeDistance = math.min((x - 671).abs(), (x - 950).abs());
      final lid = blink == 0
          ? 0.0
          : blink *
                math.exp(
                  -math.pow(eyeDistance / 65, 4) - math.pow((y - 1035) / 40, 2),
                );
      final py = y - 1010 + open - (y - 1035) * lid * .94;
      final face = math.exp(
        -math.pow(px / 440, 2) - math.pow((y - 1020) / 600, 2),
      );
      final z = 215 * face + (lip ? -2 : 0);
      final rotatedX = px * math.cos(yaw) + z * math.sin(yaw);
      final rotatedZ = z * math.cos(yaw) - px * math.sin(yaw);
      final rotatedY = py * math.cos(pitch) - rotatedZ * math.sin(pitch);
      final perspective = 5700 / (5700 - rotatedZ);
      return center +
          Offset(rotatedX * perspective, (rotatedY + float) * perspective) *
              scale;
    }

    if (mouth.open > .005) {
      final cavity = Path();
      var first = true;
      for (final x in _xs.where((x) => x >= 680 && x <= 963)) {
        final p = project(x, _lipContour(x), lip: true);
        if (first) {
          cavity.moveTo(p.dx, p.dy);
          first = false;
        } else {
          cavity.lineTo(p.dx, p.dy);
        }
      }
      for (final x in _xs.reversed.where((x) => x >= 680 && x <= 963)) {
        final p = project(x, _lipContour(x), lower: true, lip: true);
        cavity.lineTo(p.dx, p.dy);
      }
      cavity.close();
      final bounds = cavity.getBounds();
      if (!bounds.isEmpty) {
        canvas.drawPath(
          cavity,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF47303D), Color(0xFF291D2B), Color(0xFF89535F)],
            ).createShader(bounds),
        );
      }
    }

    final imagePaint = Paint()
      ..filterQuality = FilterQuality.medium
      ..shader = ui.ImageShader(
        photo,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.identity().storage,
      );
    void surface(List<double> rows, bool lower) {
      final vertices = Float32List(rows.length * _xs.length * 2);
      final uv = Float32List(vertices.length);
      final triangles = <int>[];
      var cursor = 0;
      for (var row = 0; row < rows.length; row++) {
        for (var column = 0; column < _xs.length; column++) {
          final x = _xs[column], anchor = rows[row];
          final y = anchor == 1318 ? _lipContour(x) : anchor;
          final p = project(x, y, lower: lower);
          vertices[cursor] = p.dx;
          uv[cursor++] = x * photo.width / 1600;
          vertices[cursor] = p.dy;
          uv[cursor++] = y * photo.height / 2400;
          if (row == rows.length - 1 || column == _xs.length - 1) continue;
          final a = row * _xs.length + column, b = a + _xs.length;
          triangles.addAll([a, a + 1, b, a + 1, b + 1, b]);
        }
      }
      canvas.drawVertices(
        ui.Vertices.raw(
          ui.VertexMode.triangles,
          vertices,
          textureCoordinates: uv,
          indices: Uint16List.fromList(triangles),
        ),
        BlendMode.srcOver,
        imagePaint,
      );
    }

    canvas.save();
    canvas.clipRect(rect);
    surface(_upperRows, false);
    surface(_lowerRows, true);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PortraitPainter old) =>
      old.image != image ||
      old.reduced != reduced ||
      old.dark != dark ||
      old.compact != compact ||
      old.sequenceFrame != sequenceFrame ||
      old.speech != speech;
}
