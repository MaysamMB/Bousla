// Reports how far the app got while starting, for the loading screen in
// web/index.html: if startup stalls, that screen shows the last stage and the
// first error instead of loading forever (seen on iPhone, Dec 2026).
export 'startup_stage_stub.dart'
    if (dart.library.js_interop) 'startup_stage_web.dart';
