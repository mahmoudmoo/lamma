import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/language_switch.dart';
import 'package:lamma/features/auth/application/onboarding_controller.dart';
import 'package:lamma/features/auth/domain/username_rules.dart';
import 'package:lamma/features/auth/presentation/failure_text.dart';
import 'package:lamma/features/auth/presentation/labeled_field.dart';

/// Username + display name (prototype `m-onboarding`), with the live availability check.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final TextEditingController _username;
  late final TextEditingController _displayName;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(onboardingControllerProvider);
    _username = TextEditingController(text: initial.username);
    _displayName = TextEditingController(text: initial.displayName);
  }

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(onboardingControllerProvider);
    final controller = ref.read(onboardingControllerProvider.notifier);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final (statusText, statusColor) = usernameStatusLine(l10n, state.status, muted);
    final suggestions = controller.suggestions.where((s) => s != state.username).toList();

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(alignment: AlignmentDirectional.centerEnd, child: LanguageSwitch()),
                    const _StepBar(filled: 2, total: 3),
                    const SizedBox(height: 10),
                    Text(l10n.onboardingStep, style: TextStyle(fontSize: 13, color: muted)),
                    const SizedBox(height: 24),
                    Text(
                      l10n.onboardingTitle,
                      style: const TextStyle(
                        fontSize: 28,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.onboardingSubtitle,
                      style: TextStyle(fontSize: 15, height: 1.6, color: muted),
                    ),
                    const SizedBox(height: 28),
                    LabeledField(
                      label: l10n.usernameLabel,
                      child: Directionality(
                        // The box is Latin text: @ on the left and the check mark on the right in both
                        // languages (the prototype draws it dir=ltr).
                        textDirection: TextDirection.ltr,
                        child: TextField(
                          key: const Key('username-field'),
                          controller: _username,
                          autocorrect: false,
                          enableSuggestions: false,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          style: const TextStyle(fontSize: 16),
                          maxLength: UsernameRules.maxLength + 10,
                          buildCounter:
                              (_, {required currentLength, required isFocused, maxLength}) => null,
                          decoration: InputDecoration(
                            prefixText: '@',
                            prefixStyle: TextStyle(fontSize: 16, color: muted),
                            suffixIcon: usernameStatusIcon(l10n, state.status),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: usernameBorderColor(state.status),
                                width: state.status == UsernameStatus.available ? 2 : 1,
                              ),
                            ),
                          ),
                          onChanged: controller.setUsername,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (statusText != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          statusText,
                          key: const Key('username-status'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: statusColor,
                          ),
                        ),
                      ),
                    if (suggestions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            l10n.usernameSuggestions,
                            style: TextStyle(fontSize: 13, color: muted),
                          ),
                          for (final suggestion in suggestions)
                            ActionChip(
                              key: Key('suggestion-$suggestion'),
                              label: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text('@$suggestion'),
                              ),
                              backgroundColor: LammaColors.surface,
                              side: const BorderSide(color: LammaColors.line),
                              onPressed: () {
                                _username.text = suggestion;
                                controller.setUsername(suggestion);
                              },
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    LabeledField(
                      label: l10n.displayNameLabel,
                      child: TextField(
                        key: const Key('display-name-field'),
                        controller: _displayName,
                        maxLength: UsernameRules.displayNameMaxLength,
                        buildCounter:
                            (_, {required currentLength, required isFocused, maxLength}) => null,
                        textInputAction: TextInputAction.done,
                        style: const TextStyle(fontSize: 16),
                        decoration: InputDecoration(
                          errorText:
                              _displayName.text.trim().isEmpty ? l10n.displayNameRequired : null,
                        ),
                        onChanged: controller.setDisplayName,
                        onSubmitted: (_) => controller.submit(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAE4D6),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Text(
                          l10n.usernameRules,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.7,
                            color: Color(0xFF3F4743),
                          ),
                        ),
                      ),
                    ),
                    if (state.error != null) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          authFailureText(l10n, state.error!),
                          key: const Key('onboarding-error'),
                          style: const TextStyle(
                            color: LammaColors.redSuit,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('onboarding-continue'),
                      onPressed: state.canSubmit ? controller.submit : null,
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
                              : Text(l10n.onboardingContinue),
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

/// The status line under a username field, shared with the profile's username sheet.
(String?, Color) usernameStatusLine(AppLocalizations l10n, UsernameStatus status, Color muted) =>
    switch (status) {
      UsernameStatus.idle => (null, muted),
      UsernameStatus.checking => (l10n.usernameChecking, muted),
      UsernameStatus.available => (l10n.usernameAvailable, LammaColors.success),
      UsernameStatus.taken => (l10n.usernameTaken, LammaColors.redSuit),
      UsernameStatus.reserved => (l10n.usernameReserved, LammaColors.redSuit),
      UsernameStatus.invalid => (l10n.usernameInvalid, LammaColors.redSuit),
      UsernameStatus.failed => (l10n.usernameCheckFailed, LammaColors.redSuit),
    };

/// The username field's border for [status].
Color usernameBorderColor(UsernameStatus status) => switch (status) {
  UsernameStatus.available => LammaColors.felt,
  UsernameStatus.taken ||
  UsernameStatus.reserved ||
  UsernameStatus.invalid ||
  UsernameStatus.failed => LammaColors.redSuit,
  _ => LammaColors.line,
};

/// The check mark or spinner at the end of a username field.
Widget? usernameStatusIcon(AppLocalizations l10n, UsernameStatus status) => switch (status) {
  UsernameStatus.available => Icon(
    Icons.check,
    color: LammaColors.success,
    semanticLabel: l10n.usernameAvailable,
  ),
  UsernameStatus.checking => const Padding(
    padding: EdgeInsets.all(14),
    child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
  ),
  _ => null,
};

/// The three-segment progress bar of the sign-up flow (account → name → first match).
class _StepBar extends StatelessWidget {
  const _StepBar({required this.filled, required this.total});

  final int filled;
  final int total;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < total; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: i < filled ? LammaColors.felt : const Color(0xFFDDD6C8),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
