import { type Card, cardOf, type Seat, type Suit, SUITS } from '../core/cards';
import { type Hands } from '../core/deal';
import { EngineError } from '../core/errors';
import { seatValue } from '../core/seats';
import { expectEngineError, scriptTricks } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { DEFAULT_TARNEEB_RULE_CONFIG, resolveTarneebRuleConfig } from './config';
import {
  applyTarneebRound,
  createTarneebRound,
  legalTarneebRoundActions,
  type TarneebAction,
  type TarneebRoundState,
  type TarneebRoundStep,
  tarneebRoundViewFor,
} from './round';
import { otherTeam, teamOf } from './teams';
import { bid, expectRefused, legalStep, ONE_SUIT_EACH, PASS, play, SEATS } from './test-helpers';

const CONFIG = DEFAULT_TARNEEB_RULE_CONFIG;

/** A round dealt by seat 3, so seat 0 acts first. */
const open = (hands: Hands = ONE_SUIT_EACH): TarneebRoundState =>
  createTarneebRound(3, hands, CONFIG);

/** Plays `moves` in turn order from `state`; each must be legal. */
function run(state: TarneebRoundState, moves: readonly TarneebAction[]): TarneebRoundStep {
  let step: TarneebRoundStep = { state, events: [] };
  for (const move of moves) {
    step = legalStep(applyTarneebRound(step.state, step.state.turn ?? 0, move));
  }
  return step;
}

/** Seat 0 buys with `tricks` and `trump`, and is to lead. */
const bought = (hands: Hands, trump: Suit, tricks = 7): TarneebRoundState =>
  run(open(hands), [bid(tricks, trump), PASS, PASS, PASS]).state;

/** `bids` are accepted in turn, and `refused` is then answered with BID_NOT_HIGHER. */
function expectNotHigher(bids: readonly TarneebAction[], refused: TarneebAction): void {
  const { state } = run(open(), bids);
  expectRefused(applyTarneebRound(state, state.turn ?? 0, refused), 'BID_NOT_HIGHER');
}

describe('TARNEEB_RULES §1 — table and teams', () => {
  it('seats 0 and 2 play against seats 1 and 3', () => {
    expect(SEATS.map(teamOf)).toEqual([0, 1, 0, 1]);
    expect(otherTeam(0)).toBe(1);
    expect(otherTeam(1)).toBe(0);
  });

  it('the player after the dealer acts first, then clockwise', () => {
    for (const dealer of SEATS) {
      const first = ((dealer + 1) % 4) as Seat;
      const state = createTarneebRound(dealer, ONE_SUIT_EACH, CONFIG);
      expect(state.turn).toBe(first);
      expect(run(state, [PASS]).state.turn).toBe((first + 1) % 4);
    }
  });
});

describe('TARNEEB_RULES §2 — deal', () => {
  it('refuses to start from anything but 13 cards each of one full deck', () => {
    const [a, b, c, d] = ONE_SUIT_EACH;
    expectEngineError(() => open([a, b, c, d.slice(1)]), 'INVALID_DECK');
    expectEngineError(() => open([a, b, c, c]), 'INVALID_DECK');
    expectEngineError(() => createTarneebRound(4 as Seat, ONE_SUIT_EACH, CONFIG), 'INVALID_SEAT');
  });

  it('a player never sees another hand, their partner’s included', () => {
    const { state } = run(open(), [bid(7, 'clubs')]);
    const [own, left, partner, right] = state.hands;
    const view = tarneebRoundViewFor(state, 0);
    expect(view.hand).toEqual(own);
    expect(view).not.toHaveProperty('hands');
    // Swap what seat 0 must not know, the partner's cards included: its view does not change.
    const swapped: TarneebRoundState = { ...state, hands: [own, partner, right, left] };
    expect(tarneebRoundViewFor(swapped, 0)).toEqual(view);
    expect(tarneebRoundViewFor(swapped, 2)).not.toEqual(tarneebRoundViewFor(state, 2));
    expectEngineError(() => tarneebRoundViewFor(state, 4 as Seat), 'INVALID_SEAT');
  });
});

describe('TARNEEB_RULES §3 — bidding', () => {
  it('§3.1 a bid is a number from 7 to 13 and a trump suit', () => {
    const state = open();
    const refuse = (action: unknown, code: 'INVALID_ACTION' | 'BID_TOO_LOW'): void => {
      expectRefused(applyTarneebRound(state, 0, action as TarneebAction), code);
    };
    refuse(bid(6, 'spades'), 'BID_TOO_LOW');
    refuse(bid(-7, 'spades'), 'BID_TOO_LOW');
    refuse(bid(14, 'spades'), 'INVALID_ACTION');
    refuse(bid(7.5, 'spades'), 'INVALID_ACTION');
    refuse({ type: 'BID', tricks: 7 }, 'INVALID_ACTION');
    refuse({ type: 'BID', trump: 'spades' }, 'INVALID_ACTION');
    const step = legalStep(applyTarneebRound(state, 0, bid(7, 'clubs')));
    expect(step.state.highestBid).toEqual({ seat: 0, tricks: 7, trump: 'clubs' });
    expect(step.events).toEqual([
      { type: 'BID_MADE', seat: 0, tricks: 7, trump: 'clubs' },
      { type: 'TURN', seat: 1 },
    ]);
  });

  it('§3.1 the minimum is a house rule', () => {
    const state = createTarneebRound(3, ONE_SUIT_EACH, resolveTarneebRuleConfig({ minBid: 8 }));
    expectRefused(applyTarneebRound(state, 0, bid(7, 'spades')), 'BID_TOO_LOW');
    expect(legalTarneebRoundActions(state, 0)).toHaveLength(1 + 6 * 4);
  });

  it('§3.2 7 ♣ is beaten by 7 ♦, then 7 ♥, then 7 ♠, then any bid of 8', () => {
    const { state } = run(open(), [
      bid(7, 'clubs'),
      bid(7, 'diamonds'),
      bid(7, 'hearts'),
      bid(7, 'spades'),
      bid(8, 'clubs'),
    ]);
    expect(state.highestBid).toEqual({ seat: 0, tricks: 8, trump: 'clubs' });
  });

  it('§3.2 refuses 7 ♦ after 7 ♥, an equal bid, and a lower number with a higher suit', () => {
    expectNotHigher([bid(7, 'clubs'), bid(7, 'hearts')], bid(7, 'diamonds'));
    expectNotHigher([bid(7, 'hearts')], bid(7, 'hearts'));
    expectNotHigher([bid(8, 'clubs')], bid(7, 'spades'));
  });

  it('§3.3 a player may outbid their own partner', () => {
    const { state } = run(open(), [bid(7, 'clubs'), PASS, bid(7, 'diamonds')]);
    expect(state.highestBid?.seat).toBe(2);
    expect(state.turn).toBe(3);
  });

  it('§3.4 passing is final: a passed seat is skipped and cannot bid again', () => {
    const { state } = run(open(), [PASS, bid(7, 'clubs'), bid(8, 'clubs'), PASS]);
    expect(state.turn).toBe(1);
    expectRefused(applyTarneebRound(state, 0, bid(9, 'clubs')), 'ALREADY_PASSED');
    expect(legalTarneebRoundActions(state, 0)).toEqual([]);
  });

  it('§3.4 ends when three have passed after the last bid', () => {
    const { state, events } = run(open(), [bid(7, 'clubs'), bid(7, 'spades'), PASS, PASS, PASS]);
    expect(state).toMatchObject({ phase: 'PLAYING', buyer: 1, turn: 1 });
    expect(events).toEqual([
      { type: 'PASSED', seat: 0 },
      { type: 'BUYER_DECIDED', seat: 1, tricks: 7, trump: 'spades' },
      { type: 'PHASE_CHANGED', phase: 'PLAYING' },
      { type: 'TURN', seat: 1 },
    ]);
  });

  it('§3.4 the last seat left buys with its first bid', () => {
    const { state } = run(open(), [PASS, PASS, PASS, bid(7, 'clubs')]);
    expect(state).toMatchObject({ phase: 'PLAYING', buyer: 3 });
  });

  it('§3.4 ends at once on 13 ♠, and only on 13 ♠', () => {
    expect(run(open(), [bid(13, 'hearts')]).state.phase).toBe('BIDDING');
    expect(run(open(), [bid(12, 'spades')]).state.phase).toBe('BIDDING');
    const { state } = run(open(), [bid(7, 'clubs'), bid(13, 'spades')]);
    expect(state).toMatchObject({ phase: 'PLAYING', buyer: 1, turn: 1 });
  });

  it('§3.5 the highest bidder is the Buyer, not the last to speak', () => {
    const { state } = run(open(), [bid(7, 'clubs'), PASS, bid(9, 'hearts'), PASS, PASS]);
    expect(state.buyer).toBe(2);
    expect(state.contract).toEqual({ tricks: 9, trump: 'hearts' });
  });

  it('§3.6 all four pass: redeal by the next dealer', () => {
    const { state, events } = run(open(), [PASS, PASS, PASS, PASS]);
    expect(state).toMatchObject({ phase: 'REDEAL', turn: null, buyer: null, contract: null });
    expect(events).toEqual([
      { type: 'PASSED', seat: 3 },
      { type: 'REDEAL', nextDealer: 0 },
      { type: 'PHASE_CHANGED', phase: 'REDEAL' },
    ]);
    expectRefused(applyTarneebRound(state, 0, PASS), 'WRONG_PHASE');
  });

  it('refuses a bid out of turn, a card during bidding, a bad seat and unknown payloads', () => {
    const state = open();
    expectRefused(applyTarneebRound(state, 1, bid(7, 'clubs')), 'NOT_YOUR_TURN');
    expectRefused(applyTarneebRound(state, 0, play(0)), 'WRONG_PHASE');
    expectRefused(applyTarneebRound(state, 7 as Seat, PASS), 'INVALID_SEAT');
    for (const junk of [null, {}, { type: 'DASH_CALL' }, { type: 'PLAY_CARD', card: 52 }]) {
      expectRefused(applyTarneebRound(state, 0, junk as TarneebAction), 'INVALID_ACTION');
    }
  });
});

describe('TARNEEB_RULES §4 — trump', () => {
  it.each(SUITS)('§4.1 the suit of the winning bid is the trump: %s', (trump) => {
    expect(bought(ONE_SUIT_EACH, trump).contract).toEqual({ tricks: 7, trump });
  });

  it('§4.2 Sans is not a bid', () => {
    const sans = { type: 'BID', tricks: 9, trump: 'sans' } as unknown as TarneebAction;
    expectRefused(applyTarneebRound(open(), 0, sans), 'INVALID_ACTION');
    expect(legalTarneebRoundActions(open(), 0)).not.toContainEqual(sans);
  });
});

describe('TARNEEB_RULES §5 — play', () => {
  /** Every seat holds cards of several suits. */
  const mixed = scriptTricks([4, 3, 3, 3], 0, 'hearts').hands;

  it('§5.1 the Buyer leads the first trick with any card', () => {
    const state = bought(mixed, 'hearts');
    expect(state.turn).toBe(0);
    expect(legalTarneebRoundActions(state, 0)).toEqual(seatValue(mixed, 0).map(play));
  });

  it('§5.2 follows the led suit when possible', () => {
    const [own] = mixed;
    const lead = own.find((card) => card >= 26 && card < 39) ?? -1;
    const { state } = run(bought(mixed, 'spades'), [play(lead)]);
    const hand = seatValue(state.hands, 1);
    const hearts = hand.filter((card) => card >= 26 && card < 39);
    const other = hand.find((card) => !hearts.includes(card)) ?? -1;
    expect(hearts.length).toBeGreaterThan(0);
    expect(legalTarneebRoundActions(state, 1)).toEqual(hearts.map(play));
    expectRefused(applyTarneebRound(state, 1, play(other)), 'MUST_FOLLOW_SUIT');
  });

  it('§5.2 plays any card when void: no obligation to trump', () => {
    const { state } = run(bought(ONE_SUIT_EACH, 'diamonds'), [play(cardOf('clubs', 5))]);
    // Seat 1 holds only trumps; seat 2 has none and may throw any heart.
    const { state: next } = run(state, [play(cardOf('diamonds', 2))]);
    expect(legalTarneebRoundActions(next, 2)).toHaveLength(13);
  });

  it('§5.3 the highest trump wins the trick, else the highest card of the led suit', () => {
    const cards: Card[] = [
      cardOf('clubs', 14),
      cardOf('diamonds', 2),
      cardOf('hearts', 14),
      cardOf('spades', 14),
    ];
    const trumped = run(bought(ONE_SUIT_EACH, 'diamonds'), cards.map(play));
    expect(trumped.state.completedTricks[0]?.winner).toBe(1);
    expect(trumped.state.turn).toBe(1);
    // Clubs are led and are the trump: aces of the other suits never win.
    const led = run(bought(ONE_SUIT_EACH, 'clubs'), [
      play(cardOf('clubs', 2)),
      ...cards.slice(1).map(play),
    ]);
    expect(led.state.completedTricks[0]?.winner).toBe(0);
  });

  it('§5.4 a trick counts for the team of the player who won it', () => {
    const { state, events } = run(
      bought(ONE_SUIT_EACH, 'hearts'),
      [cardOf('clubs', 14), cardOf('diamonds', 14), cardOf('hearts', 2), cardOf('spades', 14)].map(
        play,
      ),
    );
    // Seat 2, the Buyer's partner, trumps it.
    expect(state.teamTricks).toEqual([1, 0]);
    expect(events).toContainEqual(
      expect.objectContaining({ type: 'TRICK_WON', seat: 2, team: 0, trick: 1 }),
    );
  });

  it('§5.5 plays all 13 tricks, even once the bid is made or lost', () => {
    // Partners add up: 4 + 5 for team 0, 1 + 3 for team 1.
    const { hands, plays } = scriptTricks([4, 1, 5, 3], 0, 'hearts');
    let state = bought(hands, 'hearts');
    for (const [seat, card] of plays) {
      expect(state.phase).toBe('PLAYING');
      state = legalStep(applyTarneebRound(state, seat, play(card))).state;
    }
    expect(state).toMatchObject({ phase: 'ENDED', turn: null, teamTricks: [9, 4] });
    expect(state.completedTricks).toHaveLength(13);
    expectRefused(applyTarneebRound(state, 0, play(0)), 'WRONG_PHASE');
  });

  it('refuses a bid during play, a card out of turn and a card of another hand', () => {
    const state = bought(ONE_SUIT_EACH, 'clubs');
    expectRefused(applyTarneebRound(state, 0, bid(8, 'clubs')), 'WRONG_PHASE');
    expectRefused(applyTarneebRound(state, 0, PASS), 'WRONG_PHASE');
    expectRefused(applyTarneebRound(state, 1, play(13)), 'NOT_YOUR_TURN');
    // The partner's card is refused like anyone else's.
    expectRefused(applyTarneebRound(state, 0, play(26)), 'CARD_NOT_IN_HAND');
  });
});

describe('legal actions agree with apply', () => {
  it('lists exactly the moves apply accepts, for every seat, through whole rounds', () => {
    const everyMove: TarneebAction[] = [
      PASS,
      ...Array.from({ length: 15 }, (_, n) => SUITS.map((trump) => bid(n, trump))).flat(),
      ...Array.from({ length: 53 }, (_, card) => play(card)),
    ];
    const rng = new SeededRng(5);
    for (const first of [bid(7, 'clubs'), PASS]) {
      let { state } = run(open(scriptTricks([4, 3, 3, 3], 0, 'hearts').hands), [first]);
      while (state.turn !== null) {
        for (const seat of SEATS) {
          const accepted = everyMove.filter(
            (move) => !(applyTarneebRound(state, seat, move) instanceof EngineError),
          );
          const legal = legalTarneebRoundActions(state, seat);
          expect(legal).toHaveLength(accepted.length);
          expect(new Set(legal.map((a) => JSON.stringify(a)))).toEqual(
            new Set(accepted.map((a) => JSON.stringify(a))),
          );
        }
        const legal = legalTarneebRoundActions(state, state.turn);
        state = run(state, [legal.at(rng.randomInt(legal.length)) ?? PASS]).state;
      }
    }
  });
});
