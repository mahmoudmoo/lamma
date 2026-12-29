import { type Seat } from '../core/cards';
import { DEFAULT_TARNEEB_RULE_CONFIG, resolveTarneebRuleConfig } from './config';
import { scoreTarneebRound } from './scoring';

/** Scores of a round bought by seat 0's team, as [buying team, other team]. */
function score(tricks: number, taken: number, config = DEFAULT_TARNEEB_RULE_CONFIG) {
  return scoreTarneebRound(
    { buyer: 0, contract: { tricks, trump: 'hearts' }, teamTricks: [taken, 13 - taken] },
    config,
  );
}

describe('TARNEEB_RULES §6 — scoring', () => {
  it.each<[string, number, number, [number, number]]>([
    ['example: bid 8, took 10', 8, 10, [10, 0]],
    ['example: bid 9, took 7', 9, 7, [-9, 6]],
    ['made exactly', 7, 7, [7, 0]],
    ['missed by one', 7, 6, [-7, 7]],
    ['took nothing', 7, 0, [-7, 13]],
    ['all 13 on a lower bid: no bonus', 12, 13, [13, 0]],
    ['kaboot made', 13, 13, [26, 0]],
    ['kaboot missed by one', 13, 12, [-26, 1]],
    ['kaboot missed badly', 13, 5, [-26, 8]],
  ])('%s', (_, bid, taken, expected) => {
    expect(score(bid, taken)).toEqual(expected);
  });

  it.each<[Seat, [number, number]]>([
    [0, [10, 0]],
    [1, [-8, 10]],
    [2, [10, 0]],
    [3, [-8, 10]],
  ])('scores the team of the Buyer, whichever partner bought: seat %i', (buyer, expected) => {
    // Team 0 took 10 tricks, team 1 took 3; the bid is 8.
    const result = { buyer, contract: { tricks: 8, trump: 'clubs' }, teamTricks: [10, 3] } as const;
    const [team0, team1] = scoreTarneebRound(result, DEFAULT_TARNEEB_RULE_CONFIG);
    expect(buyer % 2 === 0 ? [team0, team1] : [team1, team0]).toEqual(expected);
  });

  it('reads the kaboot numbers from the house rules', () => {
    const config = resolveTarneebRuleConfig({ scoring: { kabootMade: 40, kabootMissed: 20 } });
    expect(score(13, 13, config)).toEqual([40, 0]);
    expect(score(13, 12, config)).toEqual([-20, 1]);
  });
});
