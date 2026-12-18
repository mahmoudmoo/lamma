import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Work that must finish before the first real screen: the splash shows until it completes.
///
/// Empty for now; LAM-49 restores the stored session here so the router can choose between
/// sign-in, onboarding and home without a flash of the wrong screen.
final appStartupProvider = FutureProvider<void>((ref) async {});
