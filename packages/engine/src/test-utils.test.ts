import { ESTIMATION_PUBLIC_LISTS, numberListsIn } from './test-utils';

describe('numberListsIn', () => {
  const listed = (view: object): number[] => numberListsIn(view, ESTIMATION_PUBLIC_LISTS).flat();

  it('skips only the named lists of the view itself', () => {
    expect(listed({ estimationOrder: [1, 3], handSizes: [2, 2], tricksWon: [4, 1] })).toEqual([]);
    expect(listed({ hand: [7], other: { estimationOrder: [1, 3] } })).toEqual([7, 1, 3]);
  });

  it('finds cards in any other field, at any depth and mixed with other values', () => {
    expect(listed({ peek: [1, 3] })).toEqual([1, 3]);
    expect(listed({ seats: [{ cards: [5] }, null, 'x'], extra: [[9], [null, 11]] })).toEqual([
      5, 9, 11,
    ]);
  });
});
