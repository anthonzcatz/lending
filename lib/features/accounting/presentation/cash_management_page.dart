import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';

/// CashManagementPage — cash-on-hand KPI, per-bank balances and
/// recent cash movements, all from the cash-position endpoint.
class CashManagementPage extends ConsumerWidget {
  const CashManagementPage({super.key});

  static double _num(Map<String, dynamic> payload, List<String> keys) {
    for (final key in keys) {
      final value = payload[key];
      if (value is num) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value.replaceAll(',', ''));
        if (parsed != null) return parsed;
      }
    }
    return 0;
  }

  static List<Map<String, dynamic>> _rows(
    Map<String, dynamic> payload,
    List<String> keys,
  ) {
    for (final key in keys) {
      final value = payload[key];
      if (value is List) {
        return value
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
    return const [];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final position = ref.watch(cashPositionProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Cash management',
      maxWidth: 860,
      onRefresh: () async {
        ref.invalidate(cashPositionProvider);
        await ref.read(cashPositionProvider.future);
      },
      child: position.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(cashPositionProvider),
        ),
        data: (payload) {
          final banks = _rows(
              payload, const ['banks', 'bank_accounts', 'accounts']);
          final movements = _rows(payload,
              const ['movements', 'recent_movements', 'transactions']);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Cash on hand ──────────────────────────────────────
              SizedBox(
                width: double.infinity,
                child: AppSummaryCard(
                  label: 'Cash on hand',
                  value: _num(
                      payload, const ['cash_on_hand', 'cash', 'on_hand']),
                  icon: Icons.payments_outlined,
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),

              // ── Per-bank balances ─────────────────────────────────
              const AppSectionHeader(title: 'Bank balances'),
              banks.isEmpty
                  ? const AppEmptyState(
                      title: 'No bank balances reported',
                      height: 120,
                    )
                  : Container(
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border:
                            Border.all(color: scheme.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          for (final bank in banks)
                            AppTransactionTile(
                              title: (bank['bank_name'] ??
                                      bank['name'] ??
                                      'Bank')
                                  .toString(),
                              subtitle: (bank['account_name'] ??
                                      bank['account_no'] ??
                                      '')
                                  .toString(),
                              amount: _num(bank,
                                  const ['balance', 'amount']),
                            ),
                        ],
                      ),
                    ),
              const SizedBox(height: AppSpacing.xxl),

              // ── Recent movements ──────────────────────────────────
              const AppSectionHeader(title: 'Recent movements'),
              movements.isEmpty
                  ? const AppEmptyState(
                      title: 'No recent movements',
                      height: 120,
                    )
                  : Container(
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border:
                            Border.all(color: scheme.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          for (final move in movements)
                            AppTransactionTile(
                              title: (move['description'] ??
                                      move['memo'] ??
                                      move['type'] ??
                                      'Movement')
                                  .toString(),
                              subtitle: Formatters.apiDate(
                                (move['date'] ??
                                        move['transacted_at'] ??
                                        move['created_at'])
                                    ?.toString(),
                              ),
                              amount: _num(
                                  move, const ['amount', 'value']),
                            ),
                        ],
                      ),
                    ),
            ],
          );
        },
      ),
    );
  }
}
