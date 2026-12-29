import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether this build shows the new look (M8, LAM-78 to LAM-84): `--dart-define=NEW_LOOK=true`,
/// off in every released build until the whole milestone is ready (LAM-84 removes this flag).
/// Off, the app looks and behaves exactly as it did before the milestone.
final newLookEnabledProvider = Provider<bool>((ref) => const bool.fromEnvironment('NEW_LOOK'));
