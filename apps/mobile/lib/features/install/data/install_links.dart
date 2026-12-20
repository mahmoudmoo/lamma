import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where the install page sends people (LAM-66).
abstract final class InstallLinks {
  /// The newest APK: deploy.yml uploads `lamma.apk` to the rolling GitHub Release `latest` on every
  /// green build of `main`. A tag's asset URL keeps working while the file is replaced.
  static final Uri apk = Uri.parse(
    'https://github.com/mahmoudmoo/lamma/releases/download/latest/lamma.apk',
  );
}

/// Opens a link outside the app (the browser downloads the APK). Overridden in tests.
typedef LinkOpener = Future<bool> Function(Uri uri);

final linkOpenerProvider = Provider<LinkOpener>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);
