import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'app_motion.dart';

/// Skeleton shimmer system — placeholder blocks that breathe with a
/// soft traveling highlight while real content loads. Premium apps
/// never show spinners for content areas; they show the shape of
/// what's coming.
class AppSkeleton extends StatefulWidget {
  const AppSkeleton({
    super.key,
    this.width,
    this.height = 14,
    this.radius = AppRadius.sm,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<AppSkeleton> createState() => _AppSkeletonState();
}

class _AppSkeletonState extends State<AppSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.surfaceContainerHighest;
    final highlight = scheme.brightness == Brightness.dark
        ? Color.alphaBlend(
            Colors.white.withValues(alpha: 0.08), base)
        : Color.alphaBlend(
            Colors.white.withValues(alpha: 0.65), base);

    if (MediaQuery.maybeOf(context)?.disableAnimations == true) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [base, highlight, base],
              stops: [
                (t - 0.3).clamp(0.0, 1.0),
                t,
                (t + 0.3).clamp(0.0, 1.0),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Skeleton shaped like a KPI summary card.
class AppSkeletonCard extends StatelessWidget {
  const AppSkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSkeleton(width: 80, height: 10),
          SizedBox(height: AppSpacing.md),
          AppSkeleton(width: 110, height: 20),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(width: 50, height: 10),
        ],
      ),
    );
  }
}

/// Skeleton shaped like a list tile (two text lines + trailing amount).
class AppSkeletonTile extends StatelessWidget {
  const AppSkeletonTile({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          AppSkeleton(width: 36, height: 36, radius: AppRadius.pill),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSkeleton(width: 140, height: 12),
                SizedBox(height: AppSpacing.xs),
                AppSkeleton(width: 90, height: 10),
              ],
            ),
          ),
          AppSkeleton(width: 64, height: 12),
        ],
      ),
    );
  }
}

/// Composite loading state: a grid of skeleton cards — drop-in
/// replacement for spinner-based loading on dashboards.
class AppSkeletonDashboard extends StatelessWidget {
  const AppSkeletonDashboard({super.key, this.columns = 2});

  final int columns;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.md,
          crossAxisSpacing: AppSpacing.md,
          childAspectRatio: 1.7,
          children: const [
            AppSkeletonCard(),
            AppSkeletonCard(),
            AppSkeletonCard(),
            AppSkeletonCard(),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        const AppSkeleton(width: 160, height: 14),
        const SizedBox(height: AppSpacing.md),
        const AppSkeleton(height: 180, radius: AppRadius.lg),
        const SizedBox(height: AppSpacing.xxl),
        const AppSkeletonTile(),
        const AppSkeletonTile(),
        const AppSkeletonTile(),
      ],
    );
  }
}

/// Composite loading state: a list of skeleton tiles — drop-in for
/// list pages.
class AppSkeletonList extends StatelessWidget {
  const AppSkeletonList({super.key, this.count = 5});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FadeInSlide(
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: AppRadius.cardRadius,
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          children: [
            for (var i = 0; i < count; i++) ...[
              const AppSkeletonTile(),
              if (i < count - 1) const Divider(height: 1),
            ],
          ],
        ),
      ),
    );
  }
}
