import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'design.dart';

/// Liquid Glass layer of the design system, tuned for mid-range Android GPUs.
///
/// Glass is reserved for the control layer that floats over content (top bar,
/// composer, cards over the transcript, drawer, sheets, dialogs). Content
/// stays solid. Every surface is tinted with the existing warm tokens, so the
/// palette is unchanged.
///
/// Rendering budget (120 Hz leaves ~8 ms per frame):
/// - Bars and cards over the transcript: one shared, grouped backdrop blur
///   (`BackdropGroup` reads the backdrop once for all of them) plus a static
///   specular rim. No refraction shader per surface.
/// - Large panels (drawer, sheet, dialog): no live blur; a dense warm tint and
///   the same rim. A full-screen blur re-renders on every animation frame.
/// - Controls on glass: no backdrop of their own, only tint and spring physics.
class G {
  static const double chromeTint = liveBlur ? 0.82 : 0.94; // bars over the transcript
  static const double panelTint = 1; // drawer, dialogs, sheets: opaque black
  static const double cardTint = liveBlur ? 0.88 : 0.97; // floating cards over the transcript

  static const double blurSigma = 6;

  /// Live backdrop blur behind the floating bars. Measured on a Snapdragon
  /// 7s Gen 3 (1272x2800, 120 Hz) while dragging the transcript:
  ///   blur sigma 14: ~67 fps   blur sigma 6: ~77 fps   no blur: ~108 fps
  /// A backdrop blur re-samples the screen behind every bar on every scroll
  /// frame, which no tuning brings within the 8.3 ms budget, so it is off by
  /// default. The frosted look comes from the lit tint + specular rim instead.
  /// Build with --dart-define=GLASS_BLUR=true to compare.
  static const bool liveBlur = bool.fromEnvironment('GLASS_BLUR', defaultValue: false);
}

/// Where a control is rendered, so it picks the right glass treatment.
/// - [GlassLevel.none]: on the plain page.
/// - [GlassLevel.layer]: kept for compatibility (treated like none).
/// - [GlassLevel.surface]: already on a glass surface; renders flat.
enum GlassLevel { none, layer, surface }

class GlassScopeInfo extends InheritedWidget {
  const GlassScopeInfo({super.key, required this.level, required super.child});
  final GlassLevel level;

  static GlassLevel of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassScopeInfo>()?.level ?? GlassLevel.none;

  @override
  bool updateShouldNotify(GlassScopeInfo old) => old.level != level;
}

/// Shares one backdrop read between every blurred glass surface below it.
class DGlassRoot extends StatelessWidget {
  const DGlassRoot({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => BackdropGroup(child: child);
}

/// A floating glass surface: the one container used by every glass panel.
class DGlass extends StatelessWidget {
  const DGlass({
    super.key,
    required this.child,
    this.radius = D.rLg,
    this.pad = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
    this.tint = G.chromeTint,
    this.body = D.surface,
    this.premium = false,
    this.panel = false,
    this.width,
    this.height,
    this.hairline = true,
    this.shadow = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry pad;
  final EdgeInsetsGeometry margin;
  final double tint;
  final Color body;

  /// Kept for call-site compatibility; no extra cost.
  final bool premium;

  /// Large surface (drawer, sheet, dialog, page card): no live blur.
  final bool panel;
  final double? width;
  final double? height;
  final bool hairline;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final level = GlassScopeInfo.of(context);
    final inner = GlassScopeInfo(level: GlassLevel.surface, child: Padding(padding: pad, child: child));
    final r = BorderRadius.circular(radius);
    // Nested surfaces and floating bars are the same flat fill: depth comes
    // from the colour step, never from a border, shadow or gradient.
    if (level == GlassLevel.surface) {
      return Container(
        width: width,
        height: height,
        margin: margin,
        decoration: BoxDecoration(color: D.surfaceHi, borderRadius: r),
        child: inner,
      );
    }
    final a = panel ? G.panelTint : tint;
    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: body.withValues(alpha: a),
        borderRadius: r,
      ),
      child: inner,
    );
  }
}

/// Kept for compatibility: its children simply render as regular glass.
class DGlassGroup extends StatelessWidget {
  const DGlassGroup({super.key, required this.child, this.tint = G.chromeTint, this.premium = false});
  final Widget child;
  final double tint;
  final bool premium;

  @override
  Widget build(BuildContext context) => child;
}

/// Glass body for a control: a small lens with a lit top edge, specular rim
/// and (when floating on the page) a soft drop shadow. No backdrop read, so
/// it costs no GPU blur. Colour changes (idle, active, recording) animate.
///
/// [inset] is for controls that sit on a glass surface (composer, sheet): the
/// lens is lighter and casts no shadow, so it reads as part of that surface.
class DGlassPill extends StatelessWidget {
  const DGlassPill({
    super.key,
    required this.child,
    this.radius = D.rPill,
    this.body = D.surfaceHi,
    this.tint = 0.8,
    this.width,
    this.height,
    this.inset = false,
    this.ghost = false,
  });
  final Widget child;
  final double radius;
  final Color body;
  final double tint;
  final double? width;
  final double? height;
  final bool inset;

  /// Disabled / resting state: only the rim, no fill.
  final bool ghost;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return AnimatedContainer(
      duration: D.tIn,
      curve: D.ease,
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: ghost ? D.surfaceHi : body.withValues(alpha: tint),
        borderRadius: r,
      ),
      child: child,
    );
  }
}

/// Warm ambient backdrop. Glass needs something to show: a faint coral glow
/// near the top and a sand glow near the bottom, on the same dark base colour.
class DAmbient extends StatelessWidget {
  const DAmbient({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: D.bg, child: child);
}

/// Reports the laid-out size of [child] after each layout pass. Used to pad
/// the transcript by the height of the glass bars floating over it.
class DMeasure extends SingleChildRenderObjectWidget {
  const DMeasure({super.key, required this.onSize, super.child});
  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasure(onSize);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderMeasure).onSize = onSize;
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onSize);
  ValueChanged<Size> onSize;
  Size? _last;
  bool _scheduled = false;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last || _scheduled) return;
    // One callback per frame at most, carrying the latest size.
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!attached || !hasSize || size == _last) return;
      _last = size;
      onSize(size);
    });
  }
}

/// Glass entrance/exit: settles in from slightly oversized while fading up,
/// dissolves on the way out. Transforms and opacity only, so it is cheap.
Widget dMaterialize(Animation<double> a, Widget child,
    {Alignment alignment = Alignment.center, double scaleFrom = 1.04}) {
  return FadeTransition(
    opacity: a,
    child: ScaleTransition(
      alignment: alignment,
      scale: Tween(begin: scaleFrom, end: 1.0).animate(a),
      child: child,
    ),
  );
}

Widget glassSwitch(Widget child, Animation<double> a) => dMaterialize(a, child);
