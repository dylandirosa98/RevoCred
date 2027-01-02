import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What one accessibility update says about one node.
typedef _Node = ({List<int> traversal, List<int> hitTest, String label});

/// Records what Flutter sends to the phone's accessibility service.
class _RecordingBuilder extends Fake implements ui.SemanticsUpdateBuilder {
  _RecordingBuilder(this._builder, this._nodes);

  final ui.SemanticsUpdateBuilder _builder;
  final Map<int, _Node> _nodes;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final values = invocation.namedArguments;
    if (invocation.memberName == #updateNode) {
      _nodes[values[#id] as int] = (
        traversal: [...values[#childrenInTraversalOrder] as Iterable<int>],
        hitTest: [...values[#childrenInHitTestOrder] as Iterable<int>],
        label: '${values[#label]} ${values[#value]}'.trim(),
      );
      return Function.apply(_builder.updateNode, const [], values);
    }
    if (invocation.memberName == #updateCustomAction) {
      return Function.apply(_builder.updateCustomAction, const [], values);
    }
    return super.noSuchMethod(invocation);
  }

  @override
  ui.SemanticsUpdate build() => _builder.build();
}

class _RecordingBinding extends AutomatedTestWidgetsFlutterBinding {
  final updates = <Map<int, _Node>>[];

  @override
  ui.SemanticsUpdateBuilder createSemanticsUpdateBuilder() {
    final nodes = <int, _Node>{};
    updates.add(nodes);
    return _RecordingBuilder(super.createSemanticsUpdateBuilder(), nodes);
  }

  /// Applies the updates the way Flutter's iOS accessibility bridge does
  /// (accessibility_bridge.mm) and returns every child it could not find. One
  /// such child empties the whole tree, so VoiceOver has nothing to read.
  List<String> missingChildren() {
    final missing = <String>[];
    final known = <int, _Node>{};
    for (final (index, update) in updates.indexed) {
      for (final MapEntry(key: id, value: node) in update.entries) {
        for (final child in [...node.traversal, ...node.hitTest]) {
          if (!known.containsKey(child) && !update.containsKey(child)) {
            missing.add('update $index: $id "${node.label}" has no $child');
          }
        }
      }
      known.addAll(update);
      final reachable = <int>{};
      void visit(int id) {
        if (reachable.add(id)) known[id]?.traversal.forEach(visit);
      }

      visit(0);
      known.removeWhere((id, _) => !reachable.contains(id));
    }
    return missing;
  }
}

void main() {
  final binding = _RecordingBinding();

  Future<void> openApp(WidgetTester tester) async {
    binding.updates.clear();
    SharedPreferences.setMockInitialValues({});
    appRouter.go('/home');
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: await SharedPreferences.getInstance(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'VoiceOver can read every main screen',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      final semantics = tester.ensureSemantics();
      await openApp(tester);
      for (final screen in [
        '/home',
        '/cards',
        '/strategy',
        '/revo',
        '/profile',
        '/explore-rewards',
        '/strategy-report',
        '/cheat-sheet',
        '/home',
      ]) {
        // Tabs replace each other; the rest opens on top, as in the app.
        if (screen.contains('-')) {
          appRouter.push<void>(screen);
        } else {
          appRouter.go(screen);
        }
        await tester.pumpAndSettle();
        for (final distance in [-600.0, -600.0, 900.0]) {
          final list = find.byType(Scrollable).hitTestable();
          if (list.evaluate().isEmpty) break;
          await tester.drag(list.first, Offset(0, distance));
          await tester.pumpAndSettle();
        }
        expect(binding.missingChildren(), isEmpty, reason: screen);
      }
      semantics.dispose();
    },
  );

  testWidgets(
    'VoiceOver can read every questionnaire step',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      final semantics = tester.ensureSemantics();
      await openApp(tester);
      appRouter.push<void>('/questionnaire');
      await tester.pumpAndSettle();

      Future<void> next() async {
        await tester.tap(find.byKey(const ValueKey('questionnaire-next')));
        await tester.pumpAndSettle();
      }

      await tester.enterText(
        find.byKey(const ValueKey('onboarding-first-name')),
        'Jordan',
      );
      await tester.tap(find.text('Adult and building a foundation'));
      await tester.pumpAndSettle();
      await next();
      await next();
      await tester.tap(find.text('Good credit'));
      await tester.pump();
      await next();
      expect(find.text('Estimate your monthly spending'), findsOneWidget);
      await tester.drag(
        find.text('Estimate your monthly spending'),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, 500),
      );
      await tester.pumpAndSettle();
      await next();
      expect(binding.missingChildren(), isEmpty);
      semantics.dispose();
    },
  );
}
