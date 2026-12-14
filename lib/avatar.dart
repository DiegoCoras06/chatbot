import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'portrait_stage.dart';
import 'speech_motion.dart';

part 'avatar_model.dart';

enum AvatarMode {
  ready('Lista para conversar'),
  listening('Escuchando'),
  thinking('Reflexionando'),
  speaking('Hablando'),
  questioning('Respuesta lista'),
  encouraging('Retroalimentación lista'),
  interrupted('Voz detenida'),
  error('Revisa la conexión o el audio');

  const AvatarMode(this.label);
  final String label;

  Color get light => switch (this) {
    AvatarMode.thinking => _violet,
    AvatarMode.interrupted || AvatarMode.error => _red,
    _ => _cyan,
  };

  static AvatarMode resolve({
    bool speaking = false,
    bool listening = false,
    bool thinking = false,
    bool error = false,
    bool interrupted = false,
    bool feedback = false,
    bool hasTurn = false,
  }) {
    if (speaking) return AvatarMode.speaking;
    if (listening) return AvatarMode.listening;
    if (thinking) return AvatarMode.thinking;
    if (error) return AvatarMode.error;
    if (interrupted) return AvatarMode.interrupted;
    if (feedback) return AvatarMode.encouraging;
    return hasTurn ? AvatarMode.questioning : AvatarMode.ready;
  }
}

const _cyan = Color(0xFF00D9FF);
const _violet = Color(0xFF8B5CF6);
const _red = Color(0xFFFF4655);

class MentorPortrait extends StatelessWidget {
  const MentorPortrait({super.key});

  @override
  Widget build(BuildContext context) => const PortraitStage(economy: true);
}

class SocratesStage extends StatefulWidget {
  const SocratesStage({
    super.key,
    this.mode = AvatarMode.ready,
    this.speech,
    this.lightweight = false,
    this.useModel = false,
  });

  final AvatarMode mode;
  final SpeechMotion? speech;
  final bool lightweight;
  final bool useModel;

  @override
  State<SocratesStage> createState() => _SocratesStageState();
}

class _SocratesStageState extends State<SocratesStage>
    with SingleTickerProviderStateMixin {
  static final _model = _AvatarMesh.load();
  late final _ticker = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 48),
  );
  late final _lifecycle = AppLifecycleListener(
    onStateChange: (_) => _updateAnimation(),
  );
  final _gaze = ValueNotifier(Offset.zero);
  final _state = _RenderState();
  bool _reduce = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    // Register the observer before the model finishes loading.
    _lifecycle;
    widget.speech?.addListener(_updateAnimation);
    if (!widget.useModel) return;
    _model.then((_) {
      if (!mounted) return;
      _loaded = true;
      _updateAnimation();
    }, onError: (Object _, StackTrace _) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    _updateAnimation();
  }

  @override
  void didUpdateWidget(covariant SocratesStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speech != widget.speech) {
      oldWidget.speech?.removeListener(_updateAnimation);
      widget.speech?.addListener(_updateAnimation);
    }
    _updateAnimation();
  }

  void _updateAnimation() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final foreground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    final animate =
        _loaded &&
        foreground &&
        ((!_reduce && !widget.lightweight) || widget.speech?.active == true);
    if (animate && !_ticker.isAnimating) _ticker.repeat();
    if (!animate && _ticker.isAnimating) _ticker.stop();
    if (!foreground) _gaze.value = Offset.zero;
  }

  @override
  void dispose() {
    widget.speech?.removeListener(_updateAnimation);
    _lifecycle.dispose();
    _ticker.dispose();
    _gaze.dispose();
    super.dispose();
  }

  void _point(Offset at, Size size) {
    if (_reduce || size.isEmpty) return;
    _gaze.value = Offset(
      ((at.dx / size.width) * 2 - 1).clamp(-1.0, 1.0),
      ((at.dy / size.height) * 2 - 1).clamp(-1.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      return Stack(
        fit: StackFit.expand,
        children: [
          if (!widget.useModel)
            PortraitStage(speech: widget.speech, economy: widget.lightweight)
          else
            FutureBuilder<_AvatarMesh>(
              future: _model,
              builder: (context, snapshot) {
                final mesh = snapshot.data;
                if (mesh == null) return const MentorPortrait();
                return Semantics(
                  image: true,
                  label: 'Mentora humanoide tridimensional',
                  child: MouseRegion(
                    onHover: (event) => _point(event.localPosition, size),
                    onExit: (_) => _gaze.value = Offset.zero,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (event) => _point(event.localPosition, size),
                      onPanEnd: (_) => _gaze.value = Offset.zero,
                      onPanCancel: () => _gaze.value = Offset.zero,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _AvatarPainter(
                            mesh: mesh,
                            ticker: _ticker,
                            gaze: _gaze,
                            state: _state,
                            mode: widget.mode,
                            speech: widget.speech,
                            reduced: _reduce,
                            lightweight: widget.lightweight,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          Positioned(
            left: 10,
            top: 10,
            right: 58,
            child: Align(
              alignment: Alignment.centerLeft,
              child: ListenableBuilder(
                listenable: widget.speech ?? _gaze,
                builder: (context, _) {
                  final mode = widget.speech?.active == true
                      ? AvatarMode.speaking
                      : widget.mode;
                  return Semantics(
                    liveRegion: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surface.withValues(alpha: .85),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: mode.light.withValues(alpha: .45),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, size: 7, color: mode.light),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                mode.label,
                                style: TextStyle(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurface,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _Point {
  const _Point(this.x, this.y, this.z);
  static const zero = _Point(0, 0, 0);
  final double x, y, z;

  _Point operator +(_Point o) => _Point(x + o.x, y + o.y, z + o.z);
  _Point operator -(_Point o) => _Point(x - o.x, y - o.y, z - o.z);
  _Point operator *(double scale) => _Point(x * scale, y * scale, z * scale);
  _Point cross(_Point o) =>
      _Point(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  _Point get unit {
    final len = math.sqrt(x * x + y * y + z * z);
    return len > .000001 ? this * (1 / len) : const _Point(0, 0, 1);
  }

  _Point rotate(double sy, double cy, double sx, double cx, double roll) {
    final horizontal = x * cy + z * sy;
    final depth = z * cy - x * sy;
    final vertical = y * cx - depth * sx;
    final c = math.cos(roll), s = math.sin(roll);
    return _Point(
      horizontal * c - vertical * s,
      horizontal * s + vertical * c,
      y * sx + depth * cx,
    );
  }
}

class _RenderState {
  double open = 0, width = 1;
}

class _FramePoint {
  const _FramePoint(this.x, this.y, this.depth, this.color);
  final double x, y, depth;
  final int color;
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter({
    required this.mesh,
    required this.ticker,
    required this.gaze,
    required this.state,
    required this.mode,
    required this.speech,
    required this.reduced,
    required this.lightweight,
  }) : super(repaint: Listenable.merge([ticker, gaze, speech]));

  final _AvatarMesh mesh;
  final Animation<double> ticker;
  final ValueNotifier<Offset> gaze;
  final _RenderState state;
  final AvatarMode mode;
  final SpeechMotion? speech;
  final bool reduced, lightweight;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = reduced || lightweight ? 0.0 : ticker.value * 48;
    final still = reduced || lightweight;
    final speaking = speech?.active == true;
    final activeMode = speaking ? AvatarMode.speaking : mode;
    final pose = speech?.sample() ?? const MouthPose.closed();
    state.open = speaking ? state.open + (pose.open - state.open) * .62 : 0;
    state.width = speaking ? state.width + (pose.width - state.width) * .55 : 1;
    final yaw =
        -.23 + gaze.value.dx * .39 + (still ? 0 : math.sin(t * .79) * .11);
    final pitch =
        .015 -
        gaze.value.dy * .17 +
        (mode == AvatarMode.thinking ? .09 : 0) +
        (still ? 0 : math.sin(t * 1.27) * (speaking ? .029 : .017));
    final roll = mode == AvatarMode.listening
        ? .105
        : mode == AvatarMode.questioning
        ? -.035
        : 0.0;
    final sy = math.sin(yaw),
        cy = math.cos(yaw),
        sx = math.sin(pitch),
        cx = math.cos(pitch);
    final breath = still ? 0.0 : math.sin(t * 1.48 + math.sin(t * .28)) * .016;
    final blink = still ? 0.0 : _blink(t);
    final scale = math.min(size.width / 2.88, size.height / 2.91);
    final center = Offset(size.width * .51, size.height * .43);
    final weights = [
      state.open,
      math.max(0.0, (1 - state.width) * 2.5),
      math.max(0.0, (state.width - 1) * 2.7),
      blink,
      mode == AvatarMode.questioning
          ? .83
          : mode == AvatarMode.listening
          ? .37
          : 0.0,
      mode == AvatarMode.encouraging ? .72 : .05,
    ];

    _scene(canvas, size, scale, activeMode, t, state.open, lightweight);
    final points = <_FramePoint>[];
    const pivot = _Point(0, .46, 0);
    for (final vertex in mesh.vertices) {
      var p = vertex.position;
      var n = vertex.normal;
      if (vertex.head) {
        for (var i = 0; i < weights.length; i++) {
          if (weights[i] > .001) p += vertex.morphs[i] * weights[i];
        }
        p =
            pivot +
            (p - pivot).rotate(sy, cy, sx, cx, roll) +
            _Point(0, -breath, 0);
        n = n.rotate(sy, cy, sx, cx, roll);
      } else {
        p = _Point(p.x * (1 + breath * .7), p.y - breath, p.z);
      }
      final perspective = 5.4 / (5.4 - p.z);
      points.add(
        _FramePoint(
          center.dx + p.x * scale * perspective,
          center.dy + p.y * scale * perspective,
          p.z,
          _shade(n, vertex),
        ),
      );
    }
    final visible = <(double, _FramePoint, _FramePoint, _FramePoint)>[];
    for (final (ia, ib, ic) in mesh.faces) {
      final a = points[ia], b = points[ib], c = points[ic];
      if ((b.x - a.x) * (c.y - a.y) > (b.y - a.y) * (c.x - a.x)) {
        visible.add((a.depth + b.depth + c.depth, a, b, c));
      }
    }
    visible.sort((a, b) => a.$1.compareTo(b.$1));
    final xy = Float32List(visible.length * 6);
    final colors = Int32List(visible.length * 3);
    var index = 0;
    void put(_FramePoint p) {
      xy[index * 2] = p.x;
      xy[index * 2 + 1] = p.y;
      colors[index++] = p.color;
    }

    for (final (_, a, b, c) in visible) {
      put(a);
      put(b);
      put(c);
    }
    if (colors.isNotEmpty) {
      canvas.drawVertices(
        ui.Vertices.raw(ui.VertexMode.triangles, xy, colors: colors),
        BlendMode.srcOver,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarPainter old) =>
      mode != old.mode ||
      reduced != old.reduced ||
      speech != old.speech ||
      lightweight != old.lightweight ||
      mesh != old.mesh;
}

double _blink(double t) {
  for (final time in const [
    .97,
    4.12,
    8.85,
    11.41,
    15.92,
    21.63,
    24.21,
    28.9,
    33.01,
    36.14,
    39.8,
    45.6,
  ]) {
    final distance = (time - t).abs();
    if (distance < .093) return 1 - distance / .093;
  }
  return 0;
}

int _shade(_Point n, _AvatarVertex vertex) {
  if (vertex.emissive) return vertex.color.toARGB32();
  final light = (-n.x * .38 - n.y * .45 + n.z * .71).clamp(0.0, 1.0);
  final rim = (n.x * .71 - n.y * .18 + n.z * .33).clamp(0.0, 1.0);
  final gain = .43 + light * .57;
  final blue = rim * rim * rim * .19;
  final c = vertex.color;
  final r = (c.r * gain + light * .031).clamp(0.0, 1.0);
  final g = (c.g * gain + blue * .65).clamp(0.0, 1.0);
  final b = (c.b * gain + blue).clamp(0.0, 1.0);
  return 0xff000000 |
      ((r * 255).round() << 16) |
      ((g * 255).round() << 8) |
      (b * 255).round();
}

void _scene(
  Canvas canvas,
  Size size,
  double scale,
  AvatarMode mode,
  double time,
  double opening,
  bool lightweight,
) {
  final bounds = Offset.zero & size;
  final paint = Paint()
    ..shader = const RadialGradient(
      center: Alignment(.27, -.26),
      radius: .86,
      colors: [Color(0xFF122C3D), Color(0xFF10152B), Color(0xFF050A14)],
    ).createShader(bounds);
  canvas.drawRect(bounds, paint);
  paint.shader = null;
  if (lightweight) return;
  for (var i = 0; i < 32; i++) {
    final x = (i * 53 % 101) / 101 * size.width;
    final y =
        ((i * 31 % 97) / 97 * size.height + time * (i % 3 + 1)) % size.height;
    paint.color = i % 4 == 0
        ? const Color(0x657C67DE)
        : const Color(0x4661CFEA);
    canvas.drawCircle(Offset(x, y), i.isEven ? .9 : .55, paint);
  }
  final ring = Rect.fromCircle(
    center: Offset(size.width * .51, size.height * .45),
    radius: scale * 1.03,
  );
  paint
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = const Color(0x5077D8F8);
  canvas.drawOval(ring, paint);
  paint.color = mode.light.withValues(alpha: .6);
  canvas.drawArc(
    ring.inflate(scale * .09),
    -2.68 + time * .10,
    1.1,
    false,
    paint,
  );
  paint.color = _violet.withValues(alpha: .58);
  canvas.drawArc(
    ring.inflate(scale * .19),
    .5 - time * .058,
    .86,
    false,
    paint,
  );
  if (mode == AvatarMode.speaking || mode == AvatarMode.listening) {
    paint
      ..strokeWidth = 1.55
      ..strokeCap = StrokeCap.round
      ..color = mode.light.withValues(alpha: .8);
    for (final side in [-1, 1]) {
      for (var i = 0; i < 6; i++) {
        final x = size.width * .5 + side * (scale * (.93 + i * .068));
        final mid = size.height * .65;
        final envelope = 1 - (i - 2.5).abs() / 4;
        final h = (2 + opening * 15 * envelope) * (scale / 92).clamp(.55, 1.4);
        canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), paint);
      }
    }
  }
}
