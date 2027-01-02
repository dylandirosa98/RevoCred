import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/logic/card_line.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';
import 'content_layout.dart';
import 'prefilled_field.dart';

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
  final scroll = ScrollController();

  String? _required(TextEditingController field, String label) =>
      showErrors && field.text.trim().isEmpty ? 'Enter the $label.' : null;

  String? get _feeError => showErrors ? annualFeeError(fee.text) : null;

  String? _rateError(String key) =>
      showErrors ? rewardRateError(key, rates[key]!.text) : null;

  @override
  void dispose() {
    scroll.dispose();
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
            controller: scroll,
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
                  'Enter what your card really earns. RevoCred cannot check these numbers with the bank.',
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
                    labelText: 'Bank',
                    errorText: _required(issuer, 'bank, like Chase'),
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
                  onTap: () => selectPrefilled(fee, '0'),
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
                  decoration: const InputDecoration(
                    labelText: 'Best use (optional)',
                  ),
                ),
                const SizedBox(height: 16),
                const SectionLabel('Points or % back per dollar'),
                const SizedBox(height: 8),
                for (final entry in rates.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: entry.value,
                      onTap: () => selectPrefilled(entry.value, '1'),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => showErrors ? setState(() {}) : null,
                      decoration: InputDecoration(
                        labelText: rewardRateLabel(entry.key),
                        errorText: _rateError(entry.key),
                      ),
                    ),
                  ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Points move to airlines or hotels'),
                    value: transferable,
                    onChanged: (value) => setState(() => transferable = value),
                  ),
                ),
                if (_hasErrors || saveError != null)
                  Padding(
                    key: _errorText,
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

  final _errorText = GlobalKey();

  void _showErrorText() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = _errorText.currentContext;
    if (!mounted || target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: .5,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  });

  Future<void> _submit() async {
    setState(() {
      showErrors = true;
      saveError = null;
    });
    if (_hasErrors) {
      // The first fields are out of sight from the button.
      if (name.text.trim().isEmpty ||
          issuer.text.trim().isEmpty ||
          _feeError != null) {
        scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      } else {
        _showErrorText();
      }
      return;
    }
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
      // Closing the form meanwhile must not close the page under it as well.
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      if (error != null) {
        setState(() {
          saving = false;
          saveError = error;
        });
        _showErrorText();
        return;
      }
    }
    Navigator.pop(context, card);
  }
}
