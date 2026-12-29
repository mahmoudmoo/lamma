import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/domain/deal_check.dart';
import 'package:lamma/features/match/domain/match_models.dart';

/// GAME_RULES §2.4, TARNEEB_RULES §2 — recomputes the revealed deal's code and says whether it matches the one sent
/// before the call; Details shows both.
class DealCheckCard extends StatelessWidget {
  const DealCheckCard({required this.reveal, required this.gameType, super.key});

  final DeckReveal reveal;

  /// Names what came after the code: the call, or the bidding.
  final GameType gameType;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ok = verifyDeal(reveal);
    final tarneeb = gameType == GameType.tarneeb;
    final tint = ok ? LammaColors.felt : const Color(0xFFA12A22);
    return Container(
      key: Key(ok ? 'deal-verified' : 'deal-failed'),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFE5F0EB) : const Color(0xFFF8E3E1),
        border: Border.all(color: ok ? const Color(0xFFB9D6CA) : const Color(0xFFE6B4AF)),
        borderRadius: BorderRadius.circular(LammaRadii.card),
      ),
      child: Row(
        children: [
          Icon(ok ? Icons.verified_user_outlined : Icons.gpp_bad_outlined, color: tint, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ok ? l10n.tableDealVerified : l10n.tableDealFailed,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tint),
                ),
                if (ok)
                  Text(
                    tarneeb ? l10n.tarneebDealVerifiedBody : l10n.tableDealVerifiedBody,
                    style: const TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF3F4743)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: const Key('deal-details'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              foregroundColor: tint,
              side: BorderSide(color: tint),
            ),
            onPressed:
                () => showDialog<void>(
                  context: context,
                  builder:
                      (context) => AlertDialog(
                        title: Text(ok ? l10n.tableDealVerified : l10n.tableDealFailed),
                        content: SelectableText.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${tarneeb ? l10n.tarneebDealCode : l10n.tableDealCode}\n',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(text: '${reveal.commitment}\n\n'),
                              TextSpan(
                                text: '${l10n.tableDealSalt}\n',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(text: reveal.salt),
                            ],
                          ),
                          key: const Key('deal-details-text'),
                          style: const TextStyle(fontSize: 12, fontFamily: 'Inter'),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
                          ),
                        ],
                      ),
                ),
            child: Text(
              l10n.tableDealDetails,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
