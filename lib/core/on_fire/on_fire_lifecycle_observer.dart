import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../features/on_fire/services/on_fire_service.dart';

/// Fires explicit foreground `POST /on-fire/visit` heartbeats on initial mount
/// and whenever the app resumes from background.
class OnFireLifecycleObserver extends StatefulWidget {
  const OnFireLifecycleObserver({
    required this.onFireService,
    required this.child,
    super.key,
  });

  final OnFireService onFireService;
  final Widget child;

  @override
  State<OnFireLifecycleObserver> createState() =>
      _OnFireLifecycleObserverState();
}

class _OnFireLifecycleObserverState extends State<OnFireLifecycleObserver>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(widget.onFireService.recordVisit());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.onFireService.recordVisit());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
