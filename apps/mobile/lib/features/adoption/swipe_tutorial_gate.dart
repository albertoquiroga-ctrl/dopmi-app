import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'swipe_tutorial.dart';
import 'swipe_tutorial_store.dart';

/// No live card, view, favorite or conversation is mounted during practice.
class SwipeTutorialGate extends ConsumerStatefulWidget {
  const SwipeTutorialGate({
    super.key,
    required this.actor,
    required this.eligible,
    this.ready = true,
    required this.child,
  });
  final String? actor;
  final bool eligible, ready;
  final Widget child;

  @override
  ConsumerState<SwipeTutorialGate> createState() => _SwipeTutorialGateState();
}

class _SwipeTutorialGateState extends ConsumerState<SwipeTutorialGate> {
  SwipeTutorialStore? _showing;

  @override
  void didUpdateWidget(SwipeTutorialGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.actor != oldWidget.actor || !widget.eligible) _showing = null;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.eligible || widget.actor == null) return widget.child;
    final store = ref.watch(swipeTutorialStoreProvider);
    if (store == null) return widget.child;
    if (_showing != store) {
      if (store.seen) return widget.child;
      if (!widget.ready) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      _showing = store;
      // A background kill or leaving midway still counts as a first view.
      unawaited(store.markSeen().catchError((Object _) {}));
    }
    return SwipeTutorial(
      key: ObjectKey(store),
      onDone: () {
        if (!mounted || _showing != store) return;
        setState(() => _showing = null);
        unawaited(store.setDone(true).catchError((Object _) {}));
      },
    );
  }
}
