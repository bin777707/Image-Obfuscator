# Flutter engine JNI entrypoints and callbacks. No deferred features are used.
-keep class io.flutter.embedding.engine.FlutterJNI { *; }
-keep class io.flutter.embedding.engine.FlutterJNI$* { *; }
-keep class io.flutter.view.FlutterCallbackInformation { *; }
-keep class io.flutter.embedding.engine.dart.DartMessenger { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-keep @androidx.annotation.Keep class * { *; }
-keepnames class org.offline.pixelshuffle.**
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.plugin.**
# These classes are found by name from the native Android engine as well.
-keep class io.flutter.embedding.engine.renderer.SurfaceTextureWrapper { *; }
-keep interface io.flutter.view.TextureRegistry$ImageConsumer { *; }
-keep class io.flutter.embedding.engine.mutatorsstack.FlutterMutatorsStack { *; }
-keep class io.flutter.embedding.engine.FlutterOverlaySurface { *; }
