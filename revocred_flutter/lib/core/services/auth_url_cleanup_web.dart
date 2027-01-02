import 'package:web/web.dart' as web;

/// Drops a dead sign-in link from the address bar, so a reload does not
/// explain it again and the router does not read it as a page address.
void clearAuthLinkFromUrl() => web.window.history.replaceState(
  web.window.history.state,
  '',
  web.window.location.pathname,
);
