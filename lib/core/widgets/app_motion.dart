import 'dart:async';

import 'package:flutter/material.dart';

/// Motion primitives — the shared vocabulary for every animation in
/// the app. Durations and curves are intentionally restrained: fast
/// enough to feel instant, slow enough to be perceived as crafted.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 300);
  static const Duration slow = Duration(milliseconds: 500);

  /// Standard entrance curve — decelerate into place.
  static const Curve entrance = Curves.easeOutCubic;

  /// Press/exit curve — accelerate away.
  static const Curve exit = Curves.easeInCubic;

  /// Emphasized curve for larger movements (sheets, hero elements).
  static const Curve emphasized = Curves.easeOutQuart;
}

/// PressableScale — micro-interaction wrapper that compresses its
/// child slightly while pressed. Use on cards and tappable surfaces
/// where a full ink ripple alone feels flat. The scale is subtle
/// (2.5%) — premium motion is felt more than seen.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.975,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool enabled;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.fast,
    reverseDuration: AppMotion.medium,
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 1,
    end: widget.scale,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && widget.onTap != null;
    if (MediaQuery.maybeOf(context)?.disableAnimations == true) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: active ? widget.onTap : null,
        child: widget.child,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: active ? (_) => _controller.forward() : null,
      onTapUp: active
          ? (_) {
              _controller.reverse();
              widget.onTap!();
            }
          : null,
      onTapCancel: active ? () => _controller.reverse() : null,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

/// FadeInSlide — one-shot entrance animation: fades in while drifting
/// upward a short distance. Apply to sections of a page so content
/// doesn't pop in. [delay] staggers siblings; use [Stagger] helper or
/// compute delays manually (`index * 60ms`).
class FadeInSlide extends StatefulWidget {
  const FadeInSlide({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 12,
    this.duration = AppMotion.slow,
  });

  final Widget child;
  final Duration delay;
  final double offset;
  final Duration duration;

  @override
  State<FadeInSlide> createState() => _FadeInSlideState();
}

class _FadeInSlideState extends State<FadeInSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.6, curve: Curves.easeOut),
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: Offset(0, widget.offset / 100),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _controller, curve: AppMotion.entrance));

  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _delayTimer = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeOf(context)?.disableAnimations == true) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// Convenience: compute the stagger delay for the item at [index] —
/// quick cascade for the first items, then flat so long lists don't
/// feel slow.
Duration staggerDelay(int index, {int stepMs = 60, int maxMs = 360}) {
  final ms = index * stepMs;
  return Duration(milliseconds: ms > maxMs ? maxMs : ms);
}
