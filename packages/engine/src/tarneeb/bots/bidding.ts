import { type Suit, SUITS } from '../../core/cards';
import { seatAfter } from '../../core/deal';
import { expectedTricks } from '../../core/hand-strength';
import { seatValue } from '../../core/seats';

import type { TarneebBid } from '../bidding';
import type { TarneebAction, TarneebSeatView } from '../round';

type BidAction = Extract<TarneebAction, { type: 'BID' }>;

/**
 * What a hand counts on from its partner: a little under a quarter of the 13 tricks. The partner's
 * hand is hidden, so this is the same number for every deal. Measured over seeded matches between
 * bots, it makes close to nine bids in ten.
 */
const PARTNER_TRICKS = 3;
/** Trump length and ruffs are worth less in a suit the partner chose: the partner holds more of it. */
const SUPPORT_RUFF_FACTOR = 0.8;
/** How many tricks better our own suit must be before we take the bid away from our partner. */
const RAISE_PARTNER_MARGIN = 2;

/** TARNEEB_RULES §4.1 — the suit this hand is strongest in as trump, and its own tricks there. */
export function bestTarneebTrump(view: TarneebSeatView): { trump: Suit; tricks: number } {
  let best: { trump: Suit; tricks: number } = { trump: 'clubs', tricks: 0 };
  for (const trump of SUITS) {
    const tricks = expectedTricks(view.hand, trump);
    // Suits go low → high, so of two equal suits this keeps the one that is easier to bid (§3.2).
    if (tricks >= best.tricks) best = { trump, tricks };
  }
  return best;
}

/**
 * The highest bids this hand is worth, the one to try first at the front; empty when it should leave
 * the bidding to its partner.
 */
function bidLimits(view: TarneebSeatView): TarneebBid[] {
  const own = bestTarneebTrump(view);
  const ownLimit = { trump: own.trump, tricks: Math.floor(own.tricks + PARTNER_TRICKS) };
  const partner = seatAfter(view.seat, 2);
  const partnerBid = seatValue(view.seats, partner).lastBid;
  if (partnerBid === null) return [ownLimit];
  const support = expectedTricks(view.hand, partnerBid.trump, SUPPORT_RUFF_FACTOR);
  if (view.highestBid?.seat === partner) {
    // §6 — every trick of a made bid counts, so raising our partner only adds risk. The one good
    // reason (§3.3) is a much better trump of our own.
    const muchBetter =
      own.trump !== partnerBid.trump && own.tricks - support >= RAISE_PARTNER_MARGIN;
    return muchBetter ? [ownLimit] : [];
  }
  // Our partner was outbid: what they promised in their suit, plus what we hold beyond the average.
  const supported = Math.floor(partnerBid.tricks + support - PARTNER_TRICKS);
  return [{ trump: partnerBid.trump, tricks: supported }, ownLimit];
}

/**
 * TARNEEB_RULES §3, §8 — bids from the bot's own hand and the public bids. It makes the cheapest bid
 * that is enough, up to what the hand is worth: a made bid scores every trick taken (§6), so a higher
 * number wins nothing and can only be missed. Otherwise it passes, also when all four then pass
 * (§3.6), and never bids beyond its limit to stay in (LAM-69).
 */
export function decideTarneebBid(
  view: TarneebSeatView,
  legal: readonly TarneebAction[],
): TarneebAction {
  const bids = legal.filter((action): action is BidAction => action.type === 'BID');
  for (const limit of bidLimits(view)) {
    // `legal` lists bids by number, lowest first, so the first match is the cheapest.
    const bid = bids.find(({ trump, tricks }) => trump === limit.trump && tricks <= limit.tricks);
    if (bid !== undefined) return bid;
  }
  return { type: 'PASS' };
}
