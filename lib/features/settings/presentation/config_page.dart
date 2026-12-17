import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/settings/data/settings_repository.dart';

/// One editable field inside a module configuration section.
class ConfigField {
  const ConfigField({
    required this.key,
    required this.label,
    this.hint,
    this.isNumeric = false,
    this.options,
  });

  final String key;
  final String label;
  final String? hint;
  final bool isNumeric;

  /// When non-null the field renders as a dropdown of these values
  /// instead of a free-text input.
  final List<String>? options;
}

/// ConfigPage — generic configuration editor. Loads the section map
/// from GET /settings/config/{section}, prefills one field per
/// [ConfigField] and saves via PUT on confirm.
class ConfigPage extends ConsumerStatefulWidget {
  const ConfigPage({
    super.key,
    required this.section,
    required this.title,
    required this.fields,
  });

  final String section;
  final String title;
  final List<ConfigField> fields;

  @override
  ConsumerState<ConfigPage> createState() => _ConfigPageState();
}

class _ConfigPageState extends ConsumerState<ConfigPage> {
  late final Map<String, TextEditingController> _controllers = {
    for (final field in widget.fields) field.key: TextEditingController(),
  };

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final config = await ref
          .read(settingsRepositoryProvider)
          .configuration(widget.section);
      for (final field in widget.fields) {
        final value = config[field.key];
        _controllers[field.key]!.text = value == null ? '' : '$value';
      }
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Save ${widget.title}?',
      message:
          'This updates ${widget.title.toLowerCase()} for the whole workspace.',
      confirmLabel: 'Save',
    );
    if (!confirmed) return;

    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        for (final field in widget.fields)
          field.key: field.isNumeric
              ? num.tryParse(_controllers[field.key]!.text.trim()) ??
                  _controllers[field.key]!.text.trim()
              : _controllers[field.key]!.text.trim(),
      };
      await ref
          .read(settingsRepositoryProvider)
          .saveConfiguration(widget.section, body);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${widget.title} saved')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: widget.title,
      maxWidth: AppDimensions.formMaxWidth,
      child: _loading
          ? const AppLoadingState(height: 300)
          : _error != null
              ? AppErrorState(
                  message: _error,
                  height: 300,
                  onRetry: _load,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final field in widget.fields) ...[
                      if (field.options != null)
                        _ConfigDropdown(
                          field: field,
                          controller: _controllers[field.key]!,
                        )
                      else
                        AppTextField(
                          label: field.label,
                          hint: field.hint,
                          controller: _controllers[field.key],
                          keyboardType: field.isNumeric
                              ? const TextInputType.numberWithOptions(
                                  decimal: true)
                              : null,
                        ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    AppPrimaryButton(
                      label: 'Save',
                      icon: Icons.save_outlined,
                      loading: _saving,
                      expand: true,
                      onPressed: _saving ? null : _save,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
    );
  }
}

/// Dropdown editor for a [ConfigField] with fixed options. Keeps the
/// backing controller in sync so the generic save path stays unchanged.
class _ConfigDropdown extends StatefulWidget {
  const _ConfigDropdown({required this.field, required this.controller});

  final ConfigField field;
  final TextEditingController controller;

  @override
  State<_ConfigDropdown> createState() => _ConfigDropdownState();
}

class _ConfigDropdownState extends State<_ConfigDropdown> {
  @override
  void initState() {
    super.initState();
    // The controller is prefilled asynchronously by _load — rebuild
    // when its text changes so the selected value reflects the server.
    widget.controller.addListener(_onText);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    super.dispose();
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.controller.text.trim();
    final value = widget.field.options!.contains(current) ? current : null;
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: widget.field.label,
        hintText: widget.field.hint,
      ),
      items: [
        for (final option in widget.field.options!)
          DropdownMenuItem(value: option, child: Text(option)),
      ],
      onChanged: (selected) {
        if (selected != null) widget.controller.text = selected;
      },
    );
  }
}

/// Loan module configuration (section: loan).
class LoanConfigurationPage extends ConfigPage {
  const LoanConfigurationPage({super.key})
      : super(
          section: 'loan',
          title: 'Loan configuration',
          fields: const [
            ConfigField(
              key: 'default_term_months',
              label: 'Default term (months)',
              hint: 'e.g. 6',
              isNumeric: true,
            ),
            ConfigField(
              key: 'max_principal',
              label: 'Maximum principal',
              hint: 'e.g. 500000',
              isNumeric: true,
            ),
            ConfigField(
              key: 'min_principal',
              label: 'Minimum principal',
              hint: 'e.g. 5000',
              isNumeric: true,
            ),
          ],
        );
}

/// Interest module configuration (section: interest).
class InterestConfigurationPage extends ConfigPage {
  const InterestConfigurationPage({super.key})
      : super(
          section: 'interest',
          title: 'Interest configuration',
          fields: const [
            ConfigField(
              key: 'default_rate',
              label: 'Default rate (%)',
              hint: 'e.g. 3.5',
              isNumeric: true,
            ),
            ConfigField(
              key: 'computation_method',
              label: 'Computation method',
              options: ['flat', 'diminishing', 'compound'],
            ),
          ],
        );
}

/// Penalty module configuration (section: penalty).
class PenaltyConfigurationPage extends ConfigPage {
  const PenaltyConfigurationPage({super.key})
      : super(
          section: 'penalty',
          title: 'Penalty configuration',
          fields: const [
            ConfigField(
              key: 'daily_rate',
              label: 'Daily penalty rate (%)',
              hint: 'e.g. 0.1',
              isNumeric: true,
            ),
            ConfigField(
              key: 'grace_days',
              label: 'Grace period (days)',
              hint: 'e.g. 3',
              isNumeric: true,
            ),
            ConfigField(
              key: 'cap_percent',
              label: 'Penalty cap (% of principal)',
              hint: 'e.g. 25; use 0 for no cap',
              isNumeric: true,
            ),
            ConfigField(
              key: 'basis',
              label: 'Penalty basis',
              hint: 'What the daily rate applies to',
              options: ['installment', 'balance'],
            ),
          ],
        );
}

/// Discount module configuration (section: discount).
class DiscountConfigurationPage extends ConfigPage {
  const DiscountConfigurationPage({super.key})
      : super(
          section: 'discount',
          title: 'Discount configuration',
          fields: const [
            ConfigField(
              key: 'early_settlement_percent',
              label: 'Early settlement discount (%)',
              hint: 'e.g. 5',
              isNumeric: true,
            ),
            ConfigField(
              key: 'max_discount',
              label: 'Maximum discount amount',
              hint: 'e.g. 10000',
              isNumeric: true,
            ),
          ],
        );
}
