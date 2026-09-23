// lib/widgets/companion/companion_route_observer.dart
//
// The overlay sits above the Navigator (via MaterialApp.builder), so it
// has no built-in way to know which screen is currently showing. This
// tiny NavigatorObserver publishes the current route name into a
// ValueNotifier the overlay can listen to, without needing any change
// to app_router.dart itself.

import 'package:flutter/material.dart';

class CompanionRouteObserver extends NavigatorObserver {
  static final ValueNotifier<String?> currentRouteName = ValueNotifier(null);

  void _update(Route<dynamic>? route) {
    currentRouteName.value = route?.settings.name;
  }

  @override
  void didPush(Route route, Route? previousRoute) => _update(route);

  @override
  void didPop(Route route, Route? previousRoute) => _update(previousRoute);

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) => _update(newRoute);

  @override
  void didRemove(Route route, Route? previousRoute) => _update(previousRoute);
}