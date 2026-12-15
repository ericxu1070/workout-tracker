"""Fit the Recovery view's model to published jump-height recovery after sets to failure and sets stopped short (ADR 60).

Usage: uv run --with numpy --with scipy python -I tools/recovery-fit.py

Model: deficit(t) = c_study * sets * (k for sets to failure, else 1) * exp(-t / tau), fitted by weighted least squares
(weights from each mean's SD / sqrt(n)) to countermovement jump deficits (100 - % of pre) at 6, 24 and 48 h:
- GB2016: Gonzalez-Badillo JJ et al., Int J Sports Med 2016;37(4):295-304, Table 2. 3x8(8) is to failure, 3x4(8) is half.
- PB2019: Pareja-Blanco F et al., Sports 2019;7(3):59, Table 3. Sets stopped at 20% or 40% velocity loss.
PB2019's 40% sets are "to, or very close to, muscle failure" in the authors' words, so they are fitted three ways.
"""

import numpy as np
from scipy.optimize import least_squares
from scipy.stats import chi2

HOURS = [6, 24, 48]
GB2016 = [
    ("GB2016 3x4(8)", 0, [0.7, 0.5, -1.9], [3.4, 3.9, 4.0], 9),
    ("GB2016 3x8(8)", 1, [8.5, 6.1, 4.4], [5.3, 5.9, 6.1], 9),
]
PB2019 = [
    ("PB2019 60-20", 0, [7.8, 6.9, 4.8], [1.6, 2.1, 2.1], 17),
    ("PB2019 60-40", None, [8.1, 7.1, 6.6], [2.3, 2.0, 2.1], 17),
    ("PB2019 80-20", 0, [4.5, 4.5, -0.6], [1.9, 1.5, 1.1], 17),
    ("PB2019 80-40", None, [3.5, 3.6, 0.1], [1.4, 1.7, 1.8], 17),
]
SETS = 3


def rows(forty):
    out = list(GB2016)
    for label, failure, deficits, sds, n in PB2019:
        if failure is None:
            if forty == "dropped":
                continue
            failure = 1 if forty == "failure" else 0
        out.append((label, failure, deficits, sds, n))
    return out


def residuals(p, data, tau=None, k=None):
    c_gb, c_pb, k_fit, tau_fit = p
    k = k_fit if k is None else k
    tau = tau_fit if tau is None else tau
    out = []
    for label, failure, deficits, sds, n in data:
        c = c_gb if label.startswith("GB") else c_pb
        for t, d, sd in zip(HOURS, deficits, sds):
            out.append((c * SETS * (k if failure else 1) * np.exp(-t / tau) - d) / (sd / np.sqrt(n)))
    return np.array(out)


def fit(data, **fixed):
    r = least_squares(residuals, [1, 1, 2, 50], args=(data,), kwargs=fixed, bounds=([0, 0, 0.1, 1], [50, 50, 100, 2000]))
    return r.x, float((r.fun ** 2).sum()), len(r.fun)


def main():
    print("PB2019 40% sets   points  k      tau h  chi2/dof  tau=24 h p  tau=18 h p  k=3 p")
    for forty in ("failure", "short", "dropped"):
        data = rows(forty)
        x, best, n = fit(data)
        scale = best / (n - 4)

        def p(**fixed):
            return chi2.sf((fit(data, **fixed)[1] - best) / scale, 1)

        print(f"{forty:17s} {n:6d}  {x[2]:5.2f}  {x[3]:5.1f}  {scale:8.1f}  {p(tau=24):10.2f}  {p(tau=18):10.2f}  {p(k=3.0):5.2f}")


if __name__ == "__main__":
    main()
