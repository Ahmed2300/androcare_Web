/// Multi-platform video call navigation adapter.
/// Routes to AgoraVideoCallScreen on mobile / VM and WebVideoCallScreen on Web.
library;

export 'call_navigator_stub.dart'
    if (dart.library.js_interop) 'call_navigator_web.dart'
    show navigateToCallScreen;
