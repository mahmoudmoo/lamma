import { c } from '../../test-utils';
import { type TarneebPosition, tarneebPosition, trickFrom } from '../test-helpers';
import { chooseTarneebCard, shownVoids } from './play';

/** The card seat 0 plays (partner: seat 2, opponents: 1 and 3, trump: spades unless given). */
function cardIn(position: TarneebPosition): number {
  const { view, legal } = tarneebPosition(position);
  const cards = legal.flatMap((action) => (action.type === 'PLAY_CARD' ? [action.card] : []));
  return chooseTarneebCard(view, cards, view.contract?.trump ?? 'spades');
}

const [S, H, D, C] = (['spades', 'hearts', 'diamonds', 'clubs'] as const).map(
  (suit) => (rank: number) => c(suit, rank),
) as [
  (rank: number) => number,
  (rank: number) => number,
  (rank: number) => number,
  (rank: number) => number,
];

/** A finished heart trick in which seat 1 (or seat 3) showed it has no hearts. */
const SEAT_1_VOID_IN_HEARTS = trickFrom(0, H(3), C(2), H(4), H(5));
const SEAT_3_VOID_IN_HEARTS = trickFrom(0, H(3), H(4), H(5), C(2));

describe('TARNEEB_RULES §8 — winning cheaply', () => {
  it('plays the cheapest winner when it plays last', () => {
    const trick = trickFrom(1, H(9), H(3), H(4));
    expect(cardIn({ hand: [H(14), H(13), H(10), H(2)], trick })).toBe(H(10));
  });

  it('plays the lowest of touching cards that nobody can beat', () => {
    expect(cardIn({ hand: [H(14), H(13), H(2)], trick: trickFrom(3, H(9)) })).toBe(H(13));
  });

  it('plays low when it cannot win', () => {
    expect(cardIn({ hand: [H(8), H(5), H(2)], trick: trickFrom(1, H(9), H(3), H(4)) })).toBe(H(2));
  });

  it('second to play, leaves an unsure trick to its partner', () => {
    expect(cardIn({ hand: [H(13), H(2)], trick: trickFrom(3, H(9)) })).toBe(H(2));
  });

  it('third to play, tries its best card on an unsure trick, the cheapest of equals', () => {
    const trick = trickFrom(2, H(3), H(5));
    expect(cardIn({ hand: [H(13), H(12), H(2)], trick })).toBe(H(12));
  });
});

describe('TARNEEB_RULES §8 — the partner’s tricks', () => {
  it('does not beat its partner when nobody plays after it', () => {
    const trick = trickFrom(1, H(3), H(11), H(4));
    expect(cardIn({ hand: [H(14), H(13), H(2)], trick })).toBe(H(2));
  });

  it('does not beat, or trump, a partner’s card that no one can beat', () => {
    const trick = trickFrom(2, H(14), H(4));
    expect(cardIn({ hand: [H(13), H(2)], trick })).toBe(H(2));
    expect(cardIn({ hand: [S(14), S(2), D(3)], trick })).toBe(D(3));
  });

  it('counts the cards played: a queen is sure once the ace and king are gone', () => {
    const played = [trickFrom(1, H(14), H(3), H(13), H(6))];
    const trick = trickFrom(2, H(12), H(4));
    expect(cardIn({ hand: [S(5), D(3)], trick, played })).toBe(D(3));
    // Without them played, the last opponent may hold one: trump it.
    expect(cardIn({ hand: [S(5), D(3)], trick })).toBe(S(5));
  });

  it('helps when the last opponent is known to be able to trump the partner’s card', () => {
    const played = [SEAT_1_VOID_IN_HEARTS];
    // Seat 1 plays last here: seat 2 led and seat 3 followed.
    const trick = trickFrom(2, H(14), H(6));
    const hand = [S(14), S(4), D(3)];
    const { view } = tarneebPosition({ hand, trick, played });
    expect(chooseTarneebCard(view, hand, 'spades')).toBe(S(14));
  });

  it('does not waste a card that is no harder to beat than its partner’s', () => {
    const trick = trickFrom(2, H(11), H(4));
    expect(cardIn({ hand: [H(12), H(2)], trick })).toBe(H(2));
  });
});

describe('TARNEEB_RULES §5.2, §8 — trumping', () => {
  it('trumps with its lowest winning trump when it is out of the led suit', () => {
    const trick = trickFrom(1, H(14), H(3), H(4));
    expect(cardIn({ hand: [S(9), S(3), D(2)], trick })).toBe(S(3));
  });

  it('overtrumps an opponent as cheaply as it can', () => {
    const trick = trickFrom(1, H(14), H(3), S(5));
    expect(cardIn({ hand: [S(9), S(7), S(3), D(2)], trick })).toBe(S(7));
  });

  it('throws a low side card instead of a trump that cannot win', () => {
    const trick = trickFrom(1, H(14), H(3), S(10));
    expect(cardIn({ hand: [S(9), S(3), D(6), C(4)], trick })).toBe(C(4));
  });

  it('trumps high when an opponent after it is known to be out of the led suit too', () => {
    const trick = trickFrom(3, H(9));
    const played = [SEAT_1_VOID_IN_HEARTS];
    expect(cardIn({ hand: [S(14), S(3), D(2)], trick, played })).toBe(S(14));
    expect(cardIn({ hand: [S(14), S(3), D(2)], trick })).toBe(S(3));
  });
});

describe('TARNEEB_RULES §5.1, §8 — leading', () => {
  it('as the Buyer, draws trumps with its top trump', () => {
    expect(cardIn({ hand: [S(14), S(4), H(14), D(2)], buyer: 0 })).toBe(S(14));
  });

  it('as the Buyer, forces out one higher trump, and leads low against more', () => {
    expect(cardIn({ hand: [S(13), S(12), S(4), H(14)], buyer: 0 })).toBe(S(13));
    expect(cardIn({ hand: [S(12), S(7), S(4), H(14)], buyer: 0 })).toBe(S(4));
  });

  it('as the Buyer, stops drawing when it is short of trumps or the opponents have none', () => {
    expect(cardIn({ hand: [S(12), S(4), H(14), D(2)], buyer: 0 })).toBe(H(14));
    const played = [trickFrom(0, S(2), C(2), S(3), C(3))];
    expect(cardIn({ hand: [S(14), S(4), H(14), D(2)], buyer: 0, played })).toBe(H(14));
  });

  it('cashes a side card nobody can beat, unless an opponent is known to trump it', () => {
    const hand = [S(4), H(14), H(9), D(7), D(6)];
    expect(cardIn({ hand })).toBe(H(14));
    expect(cardIn({ hand, played: [SEAT_3_VOID_IN_HEARTS] })).toBe(D(6));
  });

  it('leads its last card of a side suit while it can trump the next one', () => {
    expect(cardIn({ hand: [S(4), H(9), D(3), D(2)] })).toBe(H(9));
    expect(cardIn({ hand: [H(9), D(3), D(2)] })).toBe(D(2));
  });
});

describe('TARNEEB_RULES §5.2 — reading who is out of a suit', () => {
  it('remembers who did not follow, in finished tricks and in the current one', () => {
    const { view } = tarneebPosition({
      hand: [H(2)],
      played: [SEAT_1_VOID_IN_HEARTS, trickFrom(3, D(3), D(4), S(2), D(5))],
      trick: trickFrom(1, C(4), D(6)),
    });
    expect(shownVoids(view)).toEqual(
      new Map([
        [1, new Set(['hearts', 'diamonds'])],
        [2, new Set(['clubs'])],
      ]),
    );
  });

  it('refuses to choose from no cards', () => {
    const { view } = tarneebPosition({ hand: [] });
    expect(() => chooseTarneebCard(view, [], 'spades')).toThrow('No card to choose from');
  });
});
