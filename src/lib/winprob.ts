// The chance a chasing side wins, after each over of a limited-overs chase. The model is fitted by
// pipeline/fit_wp.py (src/data/wp-model.json); the features here must stay in step with it:
// x = ln(runs needed / (Z × D/L Standard Edition resources left)), u = share of the innings' balls left.
import SE from '../../public/data/dl-se.json'; // [balls left][wickets lost], percent of a 50-over innings
import MODEL from '../data/wp-model.json';

export type WpPoint = { over: number; p: number; runs: number; wkts: number; score: string };
const FAMILY: Record<string, 50 | 20> = { ODI: 50, 'One-day (other)': 50, T20I: 20, 'T20 league': 20 };

/** Points from before the first ball to the end, or null for a match the model wasn't fitted to. */
export function chaseWinProb(m: Record<string, any>, innings: Record<string, any>[]): WpPoint[] | null {
  const N = FAMILY[m.fmt], [first, chase] = innings;
  // Full-length, rain-free, decided matches with an unrevised target only, as in the fit.
  if (!N || innings.length !== 2 || m.overs !== N || (m.balls_per_over || 6) !== 6 || m.rain || m.method || !m.winner) return null;
  if (first.wkts < 10 && first.balls < N * 6) return null;
  if ((chase.target_runs ?? first.runs + 1) !== first.runs + 1 || (chase.target_overs ?? N) !== N) return null;
  const { Z, coef } = MODEL[N];
  const table = SE as number[][];
  const prob = (need: number, left: number, wkts: number) => {
    const x = Math.log(need / ((Z * table[left][wkts]) / table[N * 6][0])), u = left / (N * 6);
    return 1 / (1 + Math.exp(-(coef[0] + coef[1] * x + coef[2] * x * u + coef[3] * u)));
  };
  const overs: number[][] = JSON.parse(chase.overs_json || '[]'); // [over, runs, wkts, cum runs, cum wkts]
  if (!overs.length) return null;
  const target = first.runs + 1, won = m.winner === chase.team ? 1 : 0;
  const points: WpPoint[] = [{ over: 0, p: prob(target, N * 6, 0), runs: 0, wkts: 0, score: '0/0' }];
  for (const [over, runs, wkts, cum, cumW] of overs) {
    const need = target - cum, left = N * 6 - over * 6, last = over === overs[overs.length - 1][0];
    points.push({ over, runs, wkts, score: `${cum}/${cumW}`, p: last || need <= 0 || cumW >= 10 || left <= 0 ? won : prob(need, left, cumW) });
  }
  return points;
}

/** The overs that moved the chase most, biggest swing first; the last over is the result, not a swing. */
export const swings = (points: WpPoint[], n = 4, least = 0.08) =>
  points.slice(1, -1).map((pt, i) => ({ ...pt, before: points[i].p, change: pt.p - points[i].p }))
    .filter((s) => Math.abs(s.change) >= least).sort((a, b) => Math.abs(b.change) - Math.abs(a.change)).slice(0, n)
    .sort((a, b) => a.over - b.over);
