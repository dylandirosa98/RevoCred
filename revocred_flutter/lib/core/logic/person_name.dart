import 'package:flutter/services.dart';

// Must match printableName in the API (internal/httpapi/validation.go), which
// refuses a whole form over one character it does not take.
const _allowed = r"\p{L}\p{M}\p{Nd} '’‘\-.,";

/// Lets a name field take only characters the server accepts in a name.
final personNameFormatter = FilteringTextInputFormatter.allow(
  RegExp('[$_allowed]', unicode: true),
);

/// [name] without characters the server refuses, such as emoji.
String cleanPersonName(String name) =>
    name.replaceAll(RegExp('[^$_allowed]', unicode: true), '').trim();
