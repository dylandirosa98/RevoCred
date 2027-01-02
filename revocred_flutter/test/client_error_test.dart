import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/client_error.dart';

void main() {
  test('an error report names the type and place, never the message', () {
    expect(clientErrorType(StateError('my card 4111')), 'StateError');
    final stack = StackTrace.fromString(
      '#0      State.setState (package:flutter/src/widgets/framework.dart:1200)\n'
      '#1      _HomeState._load (package:revocred_flutter/features/home/presentation/home_screen.dart:42:7)\n'
      '#2      main (package:revocred_flutter/main.dart:10:3)\n',
    );
    expect(
      clientErrorPlace(stack),
      'features/home/presentation/home_screen.dart:42',
    );
    expect(clientErrorPlace(StackTrace.fromString('main.dart.js:1:2')), isNull);
    expect(clientErrorPlace(null), isNull);
  });
}
