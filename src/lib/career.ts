// Career aggregation for player pages: rows come from batting/bowling joined to matches.
import { FORMAT_ORDER } from './cricket';

export type BatRow = { match_id: string; fmt: string; gender: string; season: string; pos: number; runs: number; balls: number; fours: number; sixes: number; out: number };
export type BowlRow = { match_id: string; fmt: string; gender: string; season: string; balls: number; runs: number; wkts: number; maidens: number; bpo: number };

const byFormat = <T extends { fmt: string }>(rows: T[]) => {
  const g = new Map<string, T[]>();
  for (const r of rows) g.set(r.fmt, [...(g.get(r.fmt) ?? []), r]);
  return [...g.entries()].sort((a, b) => FORMAT_ORDER.indexOf(a[0]) - FORMAT_ORDER.indexOf(b[0]));
};

export function batting(rows: BatRow[]) {
  return byFormat(rows).map(([fmt, rs]) => {
    const best = rs.reduce((a, r) => (r.runs > a.runs || (r.runs === a.runs && !r.out) ? r : a), rs[0]);
    const runs = rs.reduce((s, r) => s + r.runs, 0);
    return {
      fmt, matches: new Set(rs.map((r) => r.match_id)).size, inns: rs.length,
      notOut: rs.filter((r) => !r.out).length, runs, balls: rs.reduce((s, r) => s + r.balls, 0),
      outs: rs.filter((r) => r.out).length, hs: `${best.runs}${best.out ? '' : '*'}`, hsMatch: best.match_id,
      hundreds: rs.filter((r) => r.runs >= 100).length, fifties: rs.filter((r) => r.runs >= 50 && r.runs < 100).length,
      fours: rs.reduce((s, r) => s + r.fours, 0), sixes: rs.reduce((s, r) => s + r.sixes, 0),
    };
  });
}

export function bowling(rows: BowlRow[]) {
  return byFormat(rows).map(([fmt, rs]) => {
    const best = rs.reduce((a, r) => (r.wkts > a.wkts || (r.wkts === a.wkts && r.runs < a.runs) ? r : a), rs[0]);
    return {
      fmt, inns: rs.length, balls: rs.reduce((s, r) => s + r.balls, 0), runs: rs.reduce((s, r) => s + r.runs, 0),
      wkts: rs.reduce((s, r) => s + r.wkts, 0), maidens: rs.reduce((s, r) => s + r.maidens, 0),
      best: `${best.wkts}/${best.runs}`, bestMatch: best.match_id, fiveFors: rs.filter((r) => r.wkts >= 5).length, bpo: rs[0].bpo || 6,
    };
  });
}

const sum = <T,>(rs: T[], f: (r: T) => number) => rs.reduce((s, r) => s + f(r), 0);
const at = (runs: number, outs: number) => (outs ? ` at ${(runs / outs).toFixed(1)}` : '');

/** Per format with three seasons or more: one bar a season, runs for a batter and wickets for a bowler. */
export function seasons(bat: BatRow[], bowl: BowlRow[]) {
  const fmts = byFormat<{ fmt: string; season: string }>([...bat, ...bowl]);
  return fmts.map(([fmt, rs]) => {
    const names = [...new Set(rs.map((r) => r.season))].filter(Boolean).sort();
    const b = bat.filter((r) => r.fmt === fmt), w = bowl.filter((r) => r.fmt === fmt);
    const bowler = sum(w, (r) => r.wkts) * 20 > sum(b, (r) => r.runs); // a wicket is worth about 20 runs
    const bars = names.map((season) => {
      const sb = b.filter((r) => r.season === season), sw = w.filter((r) => r.season === season);
      const runs = sum(sb, (r) => r.runs), wkts = sum(sw, (r) => r.wkts);
      const parts = [sb.length ? `${runs} runs${at(runs, sb.filter((r) => r.out).length)} in ${sb.length} innings` : '',
        wkts ? `${wkts} wicket${wkts === 1 ? '' : 's'}${at(sum(sw, (r) => r.runs), wkts)}` : ''].filter(Boolean);
      return { label: season.replace(/^\d\d(\d\d)\//, '$1/'), value: bowler ? wkts : runs, title: `${season}: ${parts.join(', ') || 'did not bat or bowl'}` };
    });
    return { fmt, what: bowler ? 'Wickets' : 'Runs', bars };
  }).filter((f) => f.bars.length >= 3);
}

/** Per format with ten innings or more: the batting average at each position in the order. */
export function positions(bat: BatRow[]) {
  return byFormat(bat).filter(([, rs]) => rs.length >= 10).map(([fmt, rs]) => {
    const top = Math.max(...rs.map((r) => r.pos));
    const bars = Array.from({ length: top }, (_, i) => {
      const ps = rs.filter((r) => r.pos === i + 1);
      const runs = sum(ps, (r) => r.runs), outs = ps.filter((r) => r.out).length, balls = sum(ps, (r) => r.balls);
      return { label: `${i + 1}`, value: outs ? Math.round((10 * runs) / outs) / 10 : runs, pale: ps.length < 5,
        title: ps.length ? `No. ${i + 1}: ${runs} runs${at(runs, outs)} in ${ps.length} innings${balls ? `, strike rate ${((100 * runs) / balls).toFixed(1)}` : ''}` : `No. ${i + 1}: never batted here` };
    });
    return { fmt, bars };
  });
}

export const cricinfoUrl = (name: string, key: string) =>
  `https://www.espncricinfo.com/cricketers/${name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')}-${key}`;
export const cricketArchiveUrl = (key: string) =>
  `https://cricketarchive.com/Archive/Players/${Math.floor(Number(key) / 1000)}/${key}/${key}.html`;
