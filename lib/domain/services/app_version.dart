/// A comparable `major.minor.patch` application version.
///
/// Release tags carry a `v` prefix while the installed `versionName` does not,
/// so both forms parse to the same value and compare equal. Leading zeros are
/// accepted and ignored.
///
/// Parsing is deliberately strict about the three numeric segments: a version
/// with a different shape (a missing or an extra segment, a pre-release or
/// build suffix, a non digit) yields null instead of a guess. Callers treat
/// null as "not an update", so an unexpected tag never turns into a wrong
/// upgrade offer.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
  });

  /// Parses `X.Y.Z` with an optional leading `v` or `V`.
  ///
  /// Returns null when [raw] is not a release version.
  static AppVersion? tryParse(String? raw) {
    if (raw == null) {
      return null;
    }
    final text = raw.trim();
    if (text.isEmpty) {
      return null;
    }
    final body = text.startsWith('v') || text.startsWith('V')
        ? text.substring(1)
        : text;
    final segments = body.split('.');
    if (segments.length != 3) {
      return null;
    }
    final values = <int>[];
    for (final segment in segments) {
      final value = _parseSegment(segment);
      if (value == null) {
        return null;
      }
      values.add(value);
    }
    return AppVersion(major: values[0], minor: values[1], patch: values[2]);
  }

  /// One numeric segment, rejecting signs, spaces and overflowing values.
  static int? _parseSegment(String segment) {
    // Nine digits keep the value inside a 32 bit int on every platform, so a
    // malicious tag cannot break the comparison with an overflow.
    if (segment.isEmpty || segment.length > 9) {
      return null;
    }
    for (var index = 0; index < segment.length; index++) {
      final code = segment.codeUnitAt(index);
      if (code < 0x30 || code > 0x39) {
        return null;
      }
    }
    return int.tryParse(segment);
  }

  final int major;
  final int minor;
  final int patch;

  bool operator >(AppVersion other) => compareTo(other) > 0;
  bool operator <(AppVersion other) => compareTo(other) < 0;
  bool operator >=(AppVersion other) => compareTo(other) >= 0;
  bool operator <=(AppVersion other) => compareTo(other) <= 0;

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) {
      return major.compareTo(other.major);
    }
    if (minor != other.minor) {
      return minor.compareTo(other.minor);
    }
    return patch.compareTo(other.patch);
  }

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}
