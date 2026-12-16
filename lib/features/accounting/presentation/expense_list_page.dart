import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_filter_panel.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';
import 'package:lending_app/features/accounting/data/accounting_repository.dart';
import 'package:lending_app/shared/models/accounting.dart';

/// ExpenseListPage — searchable, category-filtered, paginated expense
/// register. FAB opens a bottom-sheet form that posts to the API.
class ExpenseListPage extends ConsumerWidget {
  const ExpenseListPage({super.key});

  static const _categories = [
    'office',
    'salary',
    'utilities',
    'travel',
    'supplies',
    'other',
  ];

  Future<void> _newExpense(
      BuildContext context, WidgetRef ref) async {
    final created = await AppBottomSheet.show<bool>(
      context,
      title: 'New expense',
      child: const _ExpenseSheet(categories: _categories),
    );
    if (created == true && context.mounted) {
      ref.invalidate(expenseListProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expense recorded')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(expenseQueryProvider);
    final list = ref.watch(expenseListProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Expenses',
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(expenseListProvider);
        await ref.read(expenseListProvider.future);
      },
      floatingAction: FloatingActionButton.extended(
        onPressed: () => _newExpense(context, ref),
        icon: const Icon(Icons.add, size: 20),
        label: const Text('New expense'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            hint: 'Search description or vendor',
            onChanged: (v) => ref
                .read(expenseQueryProvider.notifier)
                .state = query.copyWith(search: v, page: 1),
          ),
          const SizedBox(height: AppSpacing.md),
          AppFilterPanel(
            filters: const [
              AppFilterOption(
                key: 'category',
                label: 'Category',
                options: _categories,
              ),
            ],
            values: query.filters,
            onChanged: (v) => ref
                .read(expenseQueryProvider.notifier)
                .state = query.copyWith(filters: v, page: 1),
            onClear: () => ref
                .read(expenseQueryProvider.notifier)
                .state = const ListQuery(),
          ),
          list.when(
            loading: () => const AppLoadingState(height: 300),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(expenseListProvider),
            ),
            data: (page) => page.items.isEmpty
                ? AppEmptyState(
                    title: 'No expenses found',
                    message: query.search.isEmpty &&
                            query.filters.values.every((v) => v.isEmpty)
                        ? 'Record your first expense to get started.'
                        : 'No expenses match the current filters.',
                    icon: Icons.receipt_long_outlined,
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
                            for (var i = 0; i < page.items.length; i++) ...[
                              _ExpenseTile(expense: page.items[i]),
                              if (i < page.items.length - 1)
                                const Divider(height: 1),
                            ],
                          ],
                        ),
                      ),
                      AppPagination(
                        page: page.page,
                        lastPage: page.lastPage,
                        total: page.total,
                        perPage: page.perPage,
                        onPageChanged: (p) => ref
                            .read(expenseQueryProvider.notifier)
                            .state = query.copyWith(page: p),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => context.push(Routes.expenseDetail(expense.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    expense.description.isEmpty
                        ? Formatters.titleCase(expense.category)
                        : expense.description,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      AppStatusBadge(
                        status: expense.status == 'voided'
                            ? 'voided'
                            : expense.category,
                        label: expense.status == 'voided'
                            ? 'Voided'
                            : Formatters.titleCase(expense.category),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          '${expense.vendor ?? '—'} · ${Formatters.date(expense.date)}',
                          style: theme.textTheme.labelMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(
              Formatters.peso(expense.amount),
              style: theme.textTheme.titleSmall?.copyWith(
                decoration: expense.status == 'voided'
                    ? TextDecoration.lineThrough
                    : null,
                color: expense.status == 'voided'
                    ? scheme.onSurfaceVariant
                    : null,
              ),
            ),
            Icon(Icons.chevron_right,
                size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _ExpenseSheet extends ConsumerStatefulWidget {
  const _ExpenseSheet({required this.categories});

  final List<String> categories;

  @override
  ConsumerState<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<_ExpenseSheet> {
  static final _apiDate = DateFormat('yyyy-MM-dd');

  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _vendor = TextEditingController();
  final _description = TextEditingController();

  String _category = 'office';
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _vendor.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(accountingRepositoryProvider).createExpense({
        'category': _category,
        'amount': double.parse(_amount.text.replaceAll(',', '')),
        'date': _apiDate.format(_date),
        'vendor': _vendor.text.trim(),
        'description': _description.text.trim(),
      });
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
          AppDropdown<String>(
            label: 'Category',
            required: true,
            value: _category,
            items: [
              for (final c in widget.categories)
                DropdownMenuItem(
                  value: c,
                  child: Text(Formatters.titleCase(c)),
                ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _category = v);
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Amount',
            required: true,
            controller: _amount,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            prefixIcon: Icons.payments_outlined,
            validator: Validators.amount,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppDatePicker(
            label: 'Date',
            required: true,
            value: _date,
            lastDate: DateTime.now(),
            onChanged: (d) => setState(() => _date = d),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Vendor',
            controller: _vendor,
            prefixIcon: Icons.store_outlined,
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Description',
            required: true,
            controller: _description,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            validator: (v) => Validators.required(v, 'Description'),
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppPrimaryButton(
            label: 'Save expense',
            icon: Icons.save_outlined,
            loading: _saving,
            expand: true,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
