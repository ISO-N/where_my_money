/// Stable bundled icon keys used as migration fallbacks and picker defaults.
///
/// These strings are stored in SQLite, so changing one would break existing
/// accounts, groups and categories. The user interface maps them to its icon
/// font in `ui/core/builtin_icons.dart`.
library;

/// Bundled folder icon key used by account groups without an explicit icon.
///
/// The account group list already rendered `Icons.folder` for a missing key,
/// so the version 4 migration stores this key to keep the same appearance while
/// the exactly-one icon constraint is introduced.
const String kFallbackAccountGroupIconKey = 'folder';

/// Bundled label icon key used by categories without an explicit icon.
///
/// The category views already rendered `Icons.label_outline` for a missing
/// key; version 4 stores this key instead.
const String kFallbackCategoryIconKey = 'label';

/// Bundled icon key used for an account whose type is unknown to this build.
const String kFallbackAccountIconKey = 'wallet';
