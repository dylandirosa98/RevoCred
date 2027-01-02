/// What an error report may say: the error's type, without its message.
String clientErrorType(Object error) {
  final type = error.runtimeType.toString().replaceAll(
    RegExp(r'[^A-Za-z0-9_<>, ]'),
    '',
  );
  return type.length > 60 ? type.substring(0, 60) : type;
}

/// The first line of our own code in [stack], such as
/// `features/home/presentation/home_screen.dart:42`, or null when there is
/// none (release web builds have no Dart names).
String? clientErrorPlace(StackTrace? stack) {
  final match = RegExp(
    r'package:revocred_flutter/([a-z0-9_/]+\.dart:\d+)',
  ).firstMatch(stack?.toString() ?? '');
  return match?.group(1);
}
