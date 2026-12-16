import 'package:flutter/material.dart';

import 'app_motion.dart';

/// CountUpText — animates a numeric value from zero (or its previous
/// value) to the target whenever it changes. The signature motion of
/// premium finance apps: numbers that arrive, not appear.
///
/// [format] turns the interpolated double into display text, so the
/// caller controls currency/percent/plain formatting.
class CountUpText extends StatefulWidget {
  const CountUpText({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.duration = const Duration(milliseconds: 700),
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final double value;
  final String Function(double value) format;
  final TextStyle? style;
  final Duration duration;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  State<CountUpText> createState() => _CountUpTextState();
}

class _CountUpTextState extends State<CountUpText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late Animation<double> _animation =
      Tween<double>(begin: 0, end: widget.value).animate(
    CurvedAnimation(parent: _controller, curve: AppMotion.emphasized),
  );
  double _previousValue = 0;

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(CountUpText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _previousValue = _animation.value;
      _animation = Tween<double>(
        begin: _previousValue,
        end: widget.value,
      ).animate(
        CurvedAnimation(parent: _controller, curve: AppMotion.emphasized),
      );
      _controller
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeOf(context)?.disableAnimations == true) {
      return Text(
        widget.format(widget.value),
        style: widget.style,
        textAlign: widget.textAlign,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      );
    }
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) => Text(
        widget.format(_animation.value),
        style: widget.style,
        textAlign: widget.textAlign,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      ),
    );
  }
}
