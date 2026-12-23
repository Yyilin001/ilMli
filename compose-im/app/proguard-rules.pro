# Keep Compose & Coroutines metadata as required by default Android R8 rules.

# Protobuf-javalite uses reflection on GeneratedMessageLite fields during wire encoding/decoding.
-keepclassmembers class * extends com.google.protobuf.GeneratedMessageLite {
    <fields>;
}
