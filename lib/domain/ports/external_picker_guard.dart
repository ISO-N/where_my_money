/// Marks the bounded interval while an in-app Android system picker runs.
abstract interface class ExternalPickerGuard {
  void beginExternalPicker();
  void endExternalPicker();
}
