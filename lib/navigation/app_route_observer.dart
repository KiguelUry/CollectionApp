import 'package:flutter/material.dart';

/// Observer global (salutation hub, PopScope root, analytics légers, etc.).
///
/// Important : `PageRoute<dynamic>` (pas `ModalRoute<void>`) — sinon
/// `didPush` / `didPushNext` ne matchent pas les routes Material (`dynamic`)
/// et le PopScope root reste bloqué sous Accueil / Ma collection.
final appRouteObserver = RouteObserver<PageRoute<dynamic>>();
