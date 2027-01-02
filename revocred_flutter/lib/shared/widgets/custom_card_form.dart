import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';
import 'content_layout.dart';

/// Opens the form. With [onSave] the card is saved while the form is still
/// open, so a rejected card or a lost connection never throws the answers away;
/// it returns what went wrong, or null.
Future<CustomCardDraft?> showCustomCardSheet(
  BuildContext context, {
  Future<String?> Function(CustomCardDraft card)? onSave,
}) {
  return showModalBottomSheet<CustomCardDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.product.canvas,
    builder: (context) => _CustomCardForm(onSave: onSave),
  );
}

class _CustomCardForm extends StatefulWidget {
  const _CustomCardForm({this.onSave});

  final Future<String?> Function(CustomCardDraft card)? onSave;

  @override
  State<_CustomCardForm> createState() => _CustomCardFormState();
}

class _CustomCardFormState extends State<_CustomCardForm> {
  final name = TextEditingController();
  final issuer = TextEditingController();
  final fee = TextEditingController(text: '0');
  final bestUse = TextEditingController();
  final rates = {
    'other': TextEditingController(text: '1'),
    'dining': TextEditingController(text: '1'),
    'groceries': TextEditingController(text: '1'),
    'gas': TextEditingController(text: '1'),
    'travel': TextEditingController(text: '1'),
    'flights': TextEditingController(text: '1'),
    'hotels': TextEditingController(text: '1'),
  };
  String network = 'Visa';
  bool transferable = false;
  // Errors appear after the first save attempt, not while typing.
  bool showErrors = false;
  bool saving = false;
  String? saveError;

  String? _required(TextEditingController field, String label) =>
      showErrors && field.text.trim().isEmpty ? 'Enter the $label.' : null;

  /// Matches the API's limit for a yearly fee.
  String? get _feeError =>
      showErrors && (int.tryParse(fee.text) ?? 0) > maxAnnualFee
      ? r'Enter a yearly fee up to $10,000.'
      : null;
  static const maxAnnualFee = 10000;

  /// Matches the API: each rate is 0–20x and the catch-all is at least 1x.
  String? _rateError(String key) {
    if (!showErrors) return null;
    final rate = double.tryParse(rates[key]!.text.trim());
    if (rate == null) return 'Enter a number, like 1 or 1.5.';
    if (rate < 0 || rate > 20) return 'Use a rate from 0 to 20.';
    if (key == 'other' && rate < 1) return 'The catch-all rate is at least 1.';
    return null;
  }

  @override
  void dispose() {
    name.dispose();
    issuer.dispose();
    fee.dispose();
    bestUse.dispose();
    for (final controller in rates.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * .9;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 640),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + padding),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        'Add a card you already have',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close custom card form',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Enter the terms you actually have. This is user-supplied, not issuer-verified.',
                  style: TextStyle(color: context.product.muted),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('custom-card-name'),
                  controller: name,
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => showErrors ? setState(() {}) : null,
                  decoration: InputDecoration(
                    labelText: 'Card name',
                    errorText: _required(name, 'card name'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: issuer,
                  inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => showErrors ? setState(() {}) : null,
                  decoration: InputDecoration(
                    labelText: 'Issuer',
                    errorText: _required(issuer, 'issuer, like Chase'),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: network,
                  decoration: const InputDecoration(labelText: 'Network'),
                  items: const [
                    DropdownMenuItem(value: 'Visa', child: Text('Visa')),
                    DropdownMenuItem(
                      value: 'Mastercard',
                      child: Text('Mastercard'),
                    ),
                    DropdownMenuItem(value: 'Amex', child: Text('Amex')),
                    DropdownMenuItem(
                      value: 'Discover',
                      child: Text('Discover'),
                    ),
                    DropdownMenuItem(value: 'Other', child: Text('Other')),
                  ],
                  onChanged: (value) =>
                      setState(() => network = value ?? 'Visa'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: fee,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(9),
                  ],
                  onChanged: (_) => showErrors ? setState(() {}) : null,
                  decoration: InputDecoration(
                    labelText: 'Annual fee (dollars)',
                    errorText: _feeError,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bestUse,
                  inputFormatters: [LengthLimitingTextInputFormatter(120)],
                  decoration: const InputDecoration(labelText: 'Best use'),
                ),
                const SizedBox(height: 16),
                const SectionLabel('Reward rates (x)'),
                const SizedBox(height: 8),
                for (final entry in rates.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: entry.value,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => showErrors ? setState(() {}) : null,
                      decoration: InputDecoration(
                        labelText: _rateLabel(entry.key),
                        errorText: _rateError(entry.key),
                      ),
                    ),
                  ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Transferable points'),
                    value: transferable,
                    onChanged: (value) => setState(() => transferable = value),
                  ),
                ),
                if (_hasErrors || saveError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        saveError ?? 'Check the fields marked in red above.',
                        key: const ValueKey('custom-card-error'),
                        style: TextStyle(color: context.product.danger),
                      ),
                    ),
                  ),
                FilledButton(
                  key: const ValueKey('custom-card-save'),
                  onPressed: saving ? null : _submit,
                  child: Text(saving ? 'Adding…' : 'Add to wallet'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _hasErrors =>
      showErrors &&
      (name.text.trim().isEmpty ||
          issuer.text.trim().isEmpty ||
          _feeError != null ||
          rates.keys.any((key) => _rateError(key) != null));

  Future<void> _submit() async {
    setState(() {
      showErrors = true;
      saveError = null;
    });
    if (_hasErrors) return;
    final card = CustomCardDraft(
      name: name.text.trim(),
      issuer: issuer.text.trim(),
      network: network,
      annualFeeDollars: int.tryParse(fee.text) ?? 0,
      rates: rates.map(
        (key, value) => MapEntry(key, double.parse(value.text.trim())),
      ),
      transferablePoints: transferable,
      bestUse: bestUse.text.trim(),
    );
    if (widget.onSave case final save?) {
      setState(() => saving = true);
      final error = await save(card);
      if (!mounted) return;
      if (error != null) {
        setState(() {
          saving = false;
          saveError = error;
        });
        return;
      }
    }
    Navigator.pop(context, card);
  }

  String _rateLabel(String key) => switch (key) {
    'other' => 'Catch-all / everything else',
    'dining' => 'Dining',
    'groceries' => 'Groceries',
    'gas' => 'Gas',
    'travel' => 'Travel',
    'flights' => 'Flights',
    'hotels' => 'Hotels',
    _ => key,
  };
}
