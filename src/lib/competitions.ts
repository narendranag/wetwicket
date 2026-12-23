// Points rules and knockout rounds for competition pages. Only rules we are sure of are listed, and
// a season outside from/until falls back to wins, then net run rate, with no points column.
export type Rule = { win: number; tie: number; nr: number; from?: string; until?: string } | { cannot: string; from?: string; until?: string };

const TWO: Rule = { win: 2, tie: 1, nr: 1 };
const FOUR: Rule = { win: 4, tie: 2, nr: 2 };
const BONUS = 'The real table adds batting and bowling bonus points, which depend on scores during the innings that Cricsheet\'s scorecards can\'t supply';
const RULES: Record<string, Rule[]> = {
  'indian-premier-league': [TWO], 'women-s-premier-league': [TWO], 'women-s-big-bash-league': [TWO],
  'big-bash-league': [
    { cannot: 'These two seasons gave three points for a win and a fourth, the Bash Boost, for being ahead at the ten-over mark of the chase, which the scorecards here can\'t supply', from: '2020/21', until: '2021/22' },
    TWO,
  ],
  'pakistan-super-league': [TWO], 'caribbean-premier-league': [TWO], 'bangladesh-premier-league': [TWO], 'lanka-premier-league': [TWO],
  'the-hundred-men-s-competition': [TWO], 'the-hundred-women-s-competition': [TWO],
  'natwest-t20-blast': [TWO], 'vitality-blast': [{ ...TWO, until: '2023' }], 'royal-london-one-day-cup': [TWO],
  'syed-mushtaq-ali-trophy': [FOUR], 'vijay-hazare-trophy': [FOUR],
  'icc-world-cup': [TWO], 'icc-cricket-world-cup': [TWO], 'world-cup': [TWO], 'icc-women-s-world-cup': [TWO], 'icc-champions-trophy': [TWO],
  'icc-world-twenty20': [TWO], 'world-t20': [TWO], 'women-s-world-t20': [TWO], 'icc-men-s-t20-world-cup': [TWO], 'icc-women-s-t20-world-cup': [TWO],
  'icc-men-s-cricket-world-cup-league-2': [TWO], 'asia-cup': [TWO], 'women-s-asia-cup': [TWO],
  'county-championship': [{ cannot: BONUS }], 'specsavers-county-championship': [{ cannot: BONUS }], 'lv-county-championship': [{ cannot: BONUS }],
  'sheffield-shield': [{ cannot: BONUS }], 'plunket-shield': [{ cannot: BONUS }],
  'icc-world-test-championship': [{ cannot: 'The real table ranks sides on the percentage of points won, after over-rate penalties, which aren\'t in the scorecards' }],
};

export function ruleFor(id: string, season: string): Rule | null {
  const y = (s: string) => +s.slice(0, 4);
  return RULES[id]?.find((r) => (!r.from || y(season) >= y(r.from)) && (!r.until || y(season) <= y(r.until))) ?? null;
}

const ROUNDS: [RegExp, number][] = [
  [/pre.?quarter|round of 16/i, 0], [/quarter/i, 1], [/place play-?off|plate|bowl|shield final/i, 5], [/semi/i, 2],
  [/qualifier 2|challenger|preliminary final|knockout/i, 3], [/qualifier|eliminator|play-?off/i, 2], [/^(grand )?final/i, 4],
];
/** The knockout round a match's event_detail names (0 earliest, 4 the final, 5 placing games), or null for a league game. */
export const knockoutRound = (detail: string | null) => {
  if (!detail || /group|league|super (six|eight|12|10)/i.test(detail)) return null;
  return ROUNDS.find(([re]) => re.test(detail))?.[1] ?? null;
};
/** The stage or group a league match belongs to: "Group A, match 12" is "Group A"; "match 3" and "3rd ODI" are ''. */
export const groupOf = (detail: string | null) =>
  (detail ?? '').replace(/,?\s*(match \d+|\d+(st|nd|rd|th) (Test|ODI|T20I?))$/i, '').trim();
