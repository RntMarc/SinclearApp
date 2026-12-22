import 'dart:async';
import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:home_widget/home_widget.dart';

/// Verarbeitet Taps auf die Widgets: `home_widget` liefert die Click-URI
/// (`beyond://app/…`) über [`HomeWidget.widgetClicked`] bzw.
/// [`HomeWidget.initiallyLaunchedFromHomeWidget`] — hier wird der Pfad auf
/// die passende go_router-Route abgebildet.
///
/// Die native Seite baut die URI als `beyond://app<route>` (z. B.
/// `beyond://app/kalender/123`); wir übernehmen schlicht den Pfad (+ Query).
class WidgetLaunchHandler {
  StreamSubscription<Uri?>? _sub;
  GoRouter? _router;

  void init(GoRouter router) {
    _router = router;

    HomeWidget.initiallyLaunchedFromHomeWidget().then(_handle).catchError((
      Object e,
      StackTrace st,
    ) {
      developer.log(
        'Failed to read initial widget launch URI',
        error: e,
        stackTrace: st,
        name: 'widget_launch',
      );
    });
    _sub = HomeWidget.widgetClicked.listen(
      _handle,
      onError: (Object e, StackTrace st) {
        developer.log(
          'Widget click stream error',
          error: e,
          stackTrace: st,
          name: 'widget_launch',
        );
      },
    );
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }

  void _handle(Uri? uri) {
    if (uri == null || uri.scheme != 'beyond') return;
    var location = uri.path;
    if (location.isEmpty) {
      location = '/';
    } else if (!location.startsWith('/')) {
      location = '/$location';
    }
    if (uri.hasQuery) location = '$location?${uri.query}';
    _router?.go(location);
  }
}
