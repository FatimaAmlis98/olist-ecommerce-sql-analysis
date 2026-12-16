"""Draw the README charts from the query outputs in results/.

Usage, from the repository root, after sql/run_all.sql has written results/*.csv:
    pip install pandas matplotlib
    python scripts/make_charts.py
"""
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

RES = Path("results")
OUT = RES / "figures"
OUT.mkdir(parents=True, exist_ok=True)

BLUE, RED, GREY = "#2b6cb0", "#c53030", "#718096"
plt.rcParams.update({"figure.dpi": 150, "axes.spines.top": False, "axes.spines.right": False,
                     "font.size": 10})

# 1. Review score by delivery delay
d = pd.read_csv(RES / "04_review_by_delay.csv")
d["label"] = d["delay_bucket"].str.split(". ", n=1).str[1]
colors = [RED if "late" in s else BLUE for s in d["label"]]
fig, ax = plt.subplots(figsize=(8, 4))
bars = ax.bar(d["label"], d["avg_review"], color=colors)
ax.bar_label(bars, fmt="%.2f", padding=2)
ax.set_ylim(0, 5)
ax.set_ylabel("Average review (1-5 stars)")
ax.set_title("A late delivery almost halves the review score")
plt.xticks(rotation=30, ha="right")
fig.tight_layout()
fig.savefig(OUT / "01_review_by_delay.png")
plt.close(fig)

# 2. Monthly revenue and late rate
m = pd.read_csv(RES / "01_monthly_revenue.csv", parse_dates=["purchase_month"])
fig, ax = plt.subplots(figsize=(8, 4))
ax.bar(m["purchase_month"], m["revenue"] / 1e6, width=20, color=BLUE, label="Revenue (R$ M)")
ax.set_ylabel("Revenue (R$ million)")
ax2 = ax.twinx()
ax2.plot(m["purchase_month"], m["late_rate_pct"], color=RED, marker="o", label="Late rate (%)")
ax2.set_ylabel("Late deliveries (%)", color=RED)
ax2.spines["top"].set_visible(False)
ax.set_title("Late deliveries spike at peak periods (Nov-2017, Feb-Mar 2018)")
fig.autofmt_xdate()
fig.tight_layout()
fig.savefig(OUT / "02_monthly_revenue_late_rate.png")
plt.close(fig)

# 3. Late rate by customer state
s = pd.read_csv(RES / "03a_late_by_state.csv").sort_values("late_rate_pct")
fig, ax = plt.subplots(figsize=(8, 6))
ax.barh(s["customer_state"], s["late_rate_pct"],
        color=[RED if v >= 12 else GREY for v in s["late_rate_pct"]])
ax.set_xlabel("Late deliveries (% of delivered orders)")
ax.set_title("Late rate by customer state (Northeast in red: 12% or more)")
fig.tight_layout()
fig.savefig(OUT / "03_late_rate_by_state.png")
plt.close(fig)

# 4. Customer segments by revenue
r = pd.read_csv(RES / "05_rfm_segments.csv").sort_values("revenue")
fig, ax = plt.subplots(figsize=(8, 4))
bars = ax.barh(r["segment"], r["revenue"] / 1e6,
               color=[RED if "risk" in x else BLUE for x in r["segment"]])
ax.bar_label(bars, labels=[f"{c:,} customers" for c in r["customers"]], padding=3, fontsize=8)
ax.set_xlabel("Revenue (R$ million)")
ax.set_xlim(0, r["revenue"].max() / 1e6 * 1.35)
ax.set_title("RFM segments: 13,786 at-risk one-time buyers hold 27.5% of revenue")
fig.tight_layout()
fig.savefig(OUT / "04_rfm_segments.png")
plt.close(fig)

print("Wrote", ", ".join(sorted(p.name for p in OUT.glob("*.png"))))
