import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/data/api_app_repository.dart';
import 'core/data/auth_link.dart';
import 'core/data/auth_timeout_client.dart';
import 'core/data/app_repository.dart';
import 'core/data/mock_app_repository.dart';
import 'core/services/revenuecat_subscription_service.dart';
import 'core/services/subscriptions.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  const config = AppConfig.fromEnvironment();
  try {
    if (kReleaseMode && !kIsWeb && config.useMocks) {
      throw StateError('Native release builds require live configuration.');
    }
    config.validate();
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              'This build is missing valid service configuration. Please contact the deployment operator.',
            ),
          ),
        ),
      ),
    );
    return;
  }

  SupabaseClient? supabaseClient;
  final authLinks = AuthLinkInbox();
  if (!config.useMocks && config.hasSupabaseConfiguration) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabaseAnonKey,
      httpClient: AuthTimeoutClient(http.Client()),
      authOptions: FlutterAuthClientOptions(
        detectSessionInUriPredicate: authLinks.accepts,
      ),
    );
    supabaseClient = Supabase.instance.client;
  }

  final AppRepository repository = config.useMocks
      ? MockAppRepository()
      : ApiAppRepository(
          baseUrl: config.apiUrl,
          supabaseClient: supabaseClient,
          authRedirectUrl: resolveAuthRedirectUrl(config, isWeb: kIsWeb),
          authLinks: authLinks,
        );

  if (repository is ApiAppRepository) {
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      unawaited(
        repository.reportClientError(
          'flutter',
          error: details.exception,
          stack: details.stack,
        ),
      );
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(
        repository.reportClientError('platform', error: error, stack: stack),
      );
      return false;
    };
  }
  runApp(
    RevoCredBootstrap(
      config: config,
      repository: repository,
      preferences: preferences,
      subscriptions: _subscriptions(config, supabaseClient),
    ),
  );
}

/// RevenueCat runs only in the iOS app with a configured public SDK key and
/// real sign-in. Its user follows the Supabase account: identified on
/// sign-in, logged out on sign-out.
SubscriptionService _subscriptions(
  AppConfig config,
  SupabaseClient? supabaseClient,
) {
  if (kIsWeb ||
      defaultTargetPlatform != TargetPlatform.iOS ||
      config.revenueCatIosApiKey.isEmpty ||
      supabaseClient == null) {
    return const UnavailableSubscriptionService();
  }
  final service = RevenueCatSubscriptionService(
    apiKey: config.revenueCatIosApiKey,
    currentUserId: () => supabaseClient.auth.currentUser?.id,
  );
  unawaited(service.identify(supabaseClient.auth.currentUser?.id));
  supabaseClient.auth.onAuthStateChange.listen(
    (state) => unawaited(service.identify(state.session?.user.id)),
    onError: (_) {},
  );
  return service;
}
