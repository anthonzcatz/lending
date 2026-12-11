import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/investors/application/investor_providers.dart';
import 'package:lending_app/features/investors/data/investor_repository.dart';

/// ProfitDistributionPage — posted profit distributions per investor,
/// plus a "New distribution" bottom sheet that posts a period's
/// distributable profit for pro-rata allocation by the API.
class ProfitDistributionPage extends ConsumerWidget {
  const ProfitDistributionPage({super.key});

  Future<void> _newDistribution(
      BuildContext context, WidgetRef ref) async {
    final posted = await AppBottomSheet.show<bool>(
      context,
      title: 'New distribution',
      child: const _DistributionSheet(),
    );
    if (posted == true && context.mounted) {
      ref.invalidate(distributionsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Distribution recorded')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(distributionQueryProvider);
    final list = ref.watch(distributionsProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Profit distribution',
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(distributionsProvider);
        await ref.read(distributionsProvider.future);
      },
      actions: [
        TextButton.icon(
          onPressed: () => _newDistribution(context, ref),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('New distribution'),
        ),
      ],
      child: list.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(distributionsProvider),
        ),
        data: (page) => page.items.isEmpty
            ? const AppEmptyState(
                title: 'No distributions yet',
                message:
                    'Post a period\u2019s profit to distribute it among investors.',
                icon: Icons.payments_outlined,
                height: 300,
              )
            : Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        for (final d in page.items)
                          AppTransactionTile(
                            title: d.investorName.isEmpty
                                ? 'Investor #${d.investorId}'
                                : d.investorName,
                            subtitle:
                                '${d.period} · ${d.sharePercent.toStringAsFixed(1)}% · ${Formatters.date(d.distributedAt)}',
                            amount: d.amount,
                            status: d.status,
                          ),
                      ],
                    ),
                  ),
                  AppPagination(
                    page: page.page,
                    lastPage: page.lastPage,
                    total: page.total,
                    perPage: page.perPage,
                    onPageChanged: (p) => ref
                        .read(distributionQueryProvider.notifier)
                        .state = query.copyWith(page: p),
                  ),
                ],
              ),
      ),
    );
  }
}

class _DistributionSheet extends ConsumerStatefulWidget {
  const _DistributionSheet();

  @override
  ConsumerState<_DistributionSheet> createState() =>
      _DistributionSheetState();
}

class _DistributionSheetState
    extends ConsumerState<_DistributionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _period = TextEditingController();
  final _totalProfit = TextEditingController();

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _period.dispose();
    _totalProfit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(investorRepositoryProvider).distribute(
            period: _period.text.trim(),
            totalProfit:
                double.parse(_totalProfit.text.replaceAll(',', '')),
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            Text(
              _error!,
              style:
                  TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          AppTextField(
            label: 'Period (YYYY-MM)',
            required: true,
            controller: _period,
            hint: '2025-01',
            validator: (v) {
              final value = v?.trim() ?? '';
              if (value.isEmpty) return 'Period is required';
              if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(value)) {
                return 'Use YYYY-MM format';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Total profit',
            required: true,
            controller: _totalProfit,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            prefixIcon: Icons.payments_outlined,
            validator: (v) => Validators.amount(v, min: 1),
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppPrimaryButton(
            label: 'Distribute',
            icon: Icons.send_outlined,
            loading: _saving,
            expand: true,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
