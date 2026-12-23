"""Fit the win-probability model for match pages: the chance a chasing side wins, after each over. Run by hand.

    python pipeline/fit_wp.py           # fit on chases to 2021, compare the variants on 2022-23
    python pipeline/fit_wp.py --final   # also score the chosen variant once on 2024 onwards, write src/data/wp-model.json

A logistic model per format family (50-over, 20-over) on rain-free chases with an unrevised target (data/overs.pkl
and data/lo_matches.pkl, from extract_overs.py). The one idea: x = ln(runs needed / runs the side can expect),
where the expected runs are the average first-innings total times the D/L Standard Edition resources left.
src/lib/winprob.ts computes the same features from D1's overs_json; keep the two in step.
"""
import json
import os
import sys

import numpy as np
import pandas as pd
from scipy.optimize import minimize

from rain_rules import SE

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FORMATS = {50: ["ODI", "One-day (other)"], 20: ["T20I", "T20 league"]}
VARIANTS = {  # features of (x, u): u is the share of the innings' balls still to come
    "A": lambda x, u: [np.ones_like(x), x],
    "B": lambda x, u: [np.ones_like(x), x, x * u, u],
    "C": lambda x, u: [np.ones_like(x), x, x * u, u, x * x],
}
CHOSEN = "B"


def states(M, O, N):
    """One row per completed over of each chase still alive, and the state before the first ball."""
    ok = M[M.fmt.isin(FORMATS[N]) & (M.sched_overs == N) & (M.rain == "") & (M.result == "") & (M.method == "")
           & (M.winner != "") & ((M.wkts1 >= 10) | (M.balls1 >= N * 6))
           & (M.target_runs == M.runs1 + 1) & (M.target_overs == N)]
    o2 = O[(O.inn == 2) & O.match_id.isin(ok.match_id)][["match_id", "runs", "wkts", "balls"]]
    start = pd.DataFrame({"match_id": ok.match_id, "runs": 0, "wkts": 0, "balls": 0})
    s = pd.concat([start, o2]).merge(ok[["match_id", "date", "runs1", "team2", "winner"]], on="match_id")
    s["need"], s["left"] = s.runs1 + 1 - s.runs, N * 6 - s.balls
    s = s[(s.need > 0) & (s.left > 0) & (s.wkts < 10)]
    s["won"] = (s.winner == s.team2).astype(float)
    return s, float(ok[ok.date < "2022"].runs1.mean())


def xu(s, N, Z):
    res = SE[s.left.to_numpy(), s.wkts.to_numpy()] / SE[N * 6, 0]
    return np.log(s.need.to_numpy() / (Z * res)), s.left.to_numpy() / (N * 6)


def fit(X, y):
    loss = lambda b: np.mean(np.logaddexp(0, X @ b) - y * (X @ b))
    return minimize(loss, np.zeros(X.shape[1]), method="BFGS").x


def score(X, y, b):
    p = 1 / (1 + np.exp(-(X @ b)))
    bins = pd.cut(p, np.linspace(0, 1, 11), include_lowest=True)
    cal = pd.DataFrame({"p": p, "y": y}).groupby(bins, observed=True).agg(said=("p", "mean"), won=("y", "mean"), n=("y", "size"))
    return float(np.mean((p - y) ** 2)), float(np.mean(np.logaddexp(0, X @ b) - y * (X @ b))), cal


def main():
    M = pd.read_pickle(os.path.join(ROOT, "data", "lo_matches.pkl"))
    O = pd.read_pickle(os.path.join(ROOT, "data", "overs.pkl"))
    final, model = "--final" in sys.argv, {}
    for N in FORMATS:
        s, Z = states(M, O, N)
        train, val, test = s[s.date < "2022"], s[(s.date >= "2022") & (s.date < "2024")], s[s.date >= "2024"]
        print(f"\n{N}-over: Z = {Z:.1f}; states train {len(train)}, validation {len(val)}, held out {len(test)}")
        print(f"  baseline (always the chasers' win rate): Brier {float(np.mean((train.won.mean() - val.won) ** 2)):.4f}")
        for name, feats in VARIANTS.items():
            b = fit(np.column_stack(feats(*xu(train, N, Z))), train.won.to_numpy())
            brier, ll, _ = score(np.column_stack(feats(*xu(val, N, Z))), val.won.to_numpy(), b)
            print(f"  variant {name}: validation Brier {brier:.4f}, log loss {ll:.4f}")
        if final:
            feats = VARIANTS[CHOSEN]
            both = pd.concat([train, val])
            b = fit(np.column_stack(feats(*xu(both, N, Z))), both.won.to_numpy())
            brier, ll, cal = score(np.column_stack(feats(*xu(test, N, Z))), test.won.to_numpy(), b)
            print(f"  variant {CHOSEN} refitted to 2023, held out 2024 on: Brier {brier:.4f}, log loss {ll:.4f}")
            print(cal.round(3).to_string())
            model[str(N)] = {"Z": round(Z, 1), "coef": [round(float(v), 4) for v in b]}
    if final:
        path = os.path.join(ROOT, "src", "data", "wp-model.json")
        with open(path, "w") as f:
            json.dump({"features": "1, x, x*u, u; x = ln(need / (Z * resources left)), u = share of balls left", **model}, f, indent=1)
        print(f"-> {path}")


if __name__ == "__main__":
    main()
