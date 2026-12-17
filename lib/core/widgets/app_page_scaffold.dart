import 'package:flutter/material.dart';

import '../theme/app_dimensions.dart';
import '../theme/app_spacing.dart';

/// Consistent page scaffold for every dedicated route (§C5):
/// app bar + back arrow, centered body capped at a readable max width,
/// optional pull-to-refresh and floating action.
class AppPageScaffold extends StatelessWidget {
  const AppPageScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions,
    this.onRefresh,
    this.floatingAction,
    this.bottomNavigationBar,
    this.scrollable = true,
    this.padding = const EdgeInsets.all(AppSpacing.pagePadding),
    this.maxWidth = AppDimensions.wideContentMaxWidth,
    this.showBack = true,
  });

  final String title;
  final Widget child;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;
  final Widget? floatingAction;
  final Widget? bottomNavigationBar;
  final bool scrollable;
  final EdgeInsets padding;
  final double maxWidth;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    Widget body = child;
    if (scrollable) {
      body = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: child,
          ),
        ),
      );
      if (onRefresh != null) {
        body = RefreshIndicator(onRefresh: onRefresh!, child: body);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        automaticallyImplyLeading: false,
        leading: showBack && canPop
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null,
        actions: actions,
      ),
      body: SafeArea(child: body),
      floatingActionButton: floatingAction,
      bottomNavigationBar: bottomNavigationBar,
    );
  }
}
