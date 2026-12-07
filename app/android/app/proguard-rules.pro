# R8 keep rules for release builds (picked up by the Flutter Gradle plugin).
#
# B1 (Dec 7): Google sign-in (google_sign_in 7.x) goes through Credential
# Manager and Play Services. Keep their classes whole so release builds
# behave like debug builds.
-keep class androidx.credentials.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }
-keep class com.google.android.gms.auth.api.identity.** { *; }
-keep class com.google.android.gms.auth.api.signin.** { *; }
-keep class com.google.android.gms.common.api.internal.** { *; }
-dontwarn androidx.credentials.**
-dontwarn com.google.android.libraries.identity.googleid.**
