import 'package:flutter/widgets.dart';

/// Selects a field's filled-in number when it is tapped, so typing replaces it
/// instead of turning 1 into 13. Anything the person typed stays as it is.
void selectPrefilled(TextEditingController field, String prefilled) {
  if (field.text == prefilled) {
    field.selection = TextSelection(
      baseOffset: 0,
      extentOffset: field.text.length,
    );
  }
}
