import Android

/// A line in logcat under the tag `RexAnywhere`; `print` goes nowhere on Android.
func logLine(_ message: String) {
    _ = __android_log_write(4 /* ANDROID_LOG_INFO */, "RexAnywhere", message)
}
