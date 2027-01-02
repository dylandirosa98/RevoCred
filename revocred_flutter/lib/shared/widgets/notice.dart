import 'package:flutter/material.dart';

/// Tells the person something short. A bar at the bottom of the page would be
/// hidden behind an open sheet, so there it is a small dialog.
void showNotice(BuildContext context, String message) {
  if (ModalRoute.of(context) is! PopupRoute) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    return;
  }
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
