import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Read by the loading screen in web/index.html (`window.bouslaStage`).
void reportStartupStage(String stage) {
  try {
    globalContext.setProperty('bouslaStage'.toJS, stage.toJS);
  } catch (_) {}
}

void reloadPage() => web.window.location.reload();
