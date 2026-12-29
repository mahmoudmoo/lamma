import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/brand_mark.dart';
import 'package:lamma/core/widgets/google_logo.dart';
import 'package:lamma/core/widgets/language_switch.dart';
import 'package:lamma/features/auth/application/sign_in_controller.dart';
import 'package:lamma/features/auth/data/google_auth_client.dart';
import 'package:lamma/features/auth/presentation/auth_validators.dart';
import 'package:lamma/features/auth/presentation/failure_text.dart';
import 'package:lamma/features/auth/presentation/labeled_field.dart';

/// Sign-in and sign-up on one screen (prototype `m-signin`): email + password with a mode
/// toggle, and "Continue with Google" (LAM-48): the app's own button on Android, Google's button
/// on the web, and a visibly disabled button with the reason when the build has no client id.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;
  bool _validateLive = false;
  StreamSubscription<String>? _googleTokens;

  @override
  void initState() {
    super.initState();
    // On the web Google draws its own button; the ID token arrives on this stream instead of
    // from a tap handler of ours.
    final google = ref.read(googleAuthClientProvider);
    if (google.isEnabled && !google.supportsButtonTap) {
      final controller = ref.read(signInControllerProvider.notifier);
      _googleTokens = google.idTokens.listen(
        controller.exchangeGoogleToken,
        onError: controller.showGoogleFailure,
      );
    }
  }

  @override
  void dispose() {
    unawaited(_googleTokens?.cancel());
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _validateLive = true);
    if (!_formKey.currentState!.validate()) return;
    await ref
        .read(signInControllerProvider.notifier)
        .submit(email: _email.text.trim(), password: _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(signInControllerProvider);
    final controller = ref.read(signInControllerProvider.notifier);
    final signUp = state.mode == AuthMode.signUp;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(alignment: AlignmentDirectional.centerEnd, child: LanguageSwitch()),
                    const SizedBox(height: 16),
                    Center(child: BrandMark(wordmark: l10n.brandWordmark)),
                    const SizedBox(height: 8),
                    Center(child: BrandWordmark(l10n.brandWordmark)),
                    const SizedBox(height: 6),
                    Text(
                      appTagline(l10n, tarneeb: ref.watch(tarneebEnabledProvider)),
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyLarge?.copyWith(color: muted, height: 1.6),
                    ),
                    const SizedBox(height: 32),
                    _GoogleSignIn(submitting: state.submitting),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
                          child: Text(l10n.authOr, style: TextStyle(color: muted, fontSize: 13)),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Form(
                      key: _formKey,
                      autovalidateMode:
                          _validateLive
                              ? AutovalidateMode.onUserInteraction
                              : AutovalidateMode.disabled,
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LabeledField(
                              label: l10n.authEmailLabel,
                              child: TextFormField(
                                key: const Key('email-field'),
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.email],
                                // An email is Latin text: keep it left-to-right in Arabic too.
                                textDirection: TextDirection.ltr,
                                textAlign: isRtl ? TextAlign.right : TextAlign.left,
                                decoration: InputDecoration(hintText: l10n.authEmailHint),
                                validator: (value) => AuthValidators.email(l10n, value),
                                onChanged: (_) => controller.clearError(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            LabeledField(
                              label: l10n.authPasswordLabel,
                              child: TextFormField(
                                key: const Key('password-field'),
                                controller: _password,
                                obscureText: !_showPassword,
                                textInputAction: TextInputAction.done,
                                autofillHints: [
                                  if (signUp) AutofillHints.newPassword else AutofillHints.password,
                                ],
                                decoration: InputDecoration(
                                  hintText: l10n.authPasswordHint,
                                  suffixIcon: IconButton(
                                    tooltip:
                                        _showPassword
                                            ? l10n.authHidePassword
                                            : l10n.authShowPassword,
                                    icon: Icon(
                                      _showPassword ? Icons.visibility_off : Icons.visibility,
                                    ),
                                    onPressed: () => setState(() => _showPassword = !_showPassword),
                                  ),
                                ),
                                validator: (value) => AuthValidators.password(l10n, value),
                                onChanged: (_) => controller.clearError(),
                                onFieldSubmitted: (_) => _submit(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (state.error != null) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          authFailureText(l10n, state.error!),
                          key: const Key('auth-error'),
                          style: const TextStyle(
                            color: LammaColors.redSuit,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('submit-button'),
                      onPressed: state.submitting ? null : _submit,
                      child:
                          state.submitting
                              ? SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                  semanticsLabel: l10n.loadingLabel,
                                ),
                              )
                              : Text(signUp ? l10n.authSignUpAction : l10n.authSignInAction),
                    ),
                    const Spacer(),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          signUp ? l10n.authHaveAccount : l10n.authNoAccount,
                          style: TextStyle(color: muted, fontSize: 14),
                        ),
                        TextButton(
                          key: const Key('auth-mode-toggle'),
                          onPressed: () {
                            controller.setMode(signUp ? AuthMode.signIn : AuthMode.signUp);
                            setState(() => _validateLive = false);
                          },
                          child: Text(
                            signUp ? l10n.authSignInLink : l10n.authCreateAccountLink,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Continue with Google" in the shape this build supports.
class _GoogleSignIn extends ConsumerWidget {
  const _GoogleSignIn({required this.submitting});

  final bool submitting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final google = ref.watch(googleAuthClientProvider);

    if (google.isEnabled && !google.supportsButtonTap) {
      // Web: Google's own (GIS) button, localized like the app.
      return Center(
        key: const Key('google-web-button'),
        child: google.webButton(locale: Localizations.localeOf(context).languageCode),
      );
    }

    final button = OutlinedButton.icon(
      key: const Key('google-button'),
      onPressed:
          google.isEnabled && !submitting
              ? ref.read(signInControllerProvider.notifier).continueWithGoogle
              : null,
      icon: Opacity(opacity: google.isEnabled ? 1 : 0.4, child: const GoogleLogo()),
      label: Text(l10n.authContinueWithGoogle),
    );
    if (google.isEnabled) return button;

    // No client id in this build: say why instead of a button that silently does nothing.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        button,
        const SizedBox(height: 6),
        Text(
          l10n.authGoogleNotConfigured,
          key: const Key('google-unavailable'),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
        ),
      ],
    );
  }
}
