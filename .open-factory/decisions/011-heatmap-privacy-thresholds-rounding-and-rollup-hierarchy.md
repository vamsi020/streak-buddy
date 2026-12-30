---
id: 011-heatmap-privacy-thresholds-rounding-and-rollup-hierarchy
title: Heatmap Privacy Thresholds, Rounding, and Rollup Hierarchy
status: accepted
source: documented
date: 2026-12-29
---

## Context

The global topic × region × time heatmap publishes population-level signals derived from private writings. Without strict aggregation thresholds and IP handling rules, small regions or niche topics could allow re-identification or inference of an individual's writing timing/location, and repeated fine-grained queries could enable differencing attacks.

## Decision

1. **Coarse region only (D5):** Edge Function `get-pulse-heatmap` (and `classify-pulse-writing`) derives `country-subdivision` (ISO 3166-2, e.g., `IN-MH`, `US-CA`) from the request IP at the edge boundary. Raw IP addresses are discarded immediately and never stored or logged.
2. **Minimum cohort threshold (D6):** Every emitted aggregate cell (topic × region × period) must have **`k >= 20` distinct contributors** (not merely 20 writings — prevents a single prolific user from bypassing anonymity via repeated edits/weeks).
3. **Hierarchical rollup:** `sub-national region -> country -> omit`. If a sub-national cell has `k < 20`, its contributors roll up into the parent country cell. The country cell is emitted **only** if the country cell's distinct contributor count satisfies `k >= 20`; otherwise it is omitted entirely.
4. **Count rounding:** All displayed and returned counts are rounded to the **nearest 5** (e.g., 22 -> 20, 23 -> 25). Zero/suppressed cells return omission rather than exact `0` or `< 20`, with UI copy reading *"Not enough contributors yet in this region"*.
5. **Delete exclusion on refresh:** Soft-deleting a synced writing immediately refills the author's current-week quota and marks the row deleted; its aggregate contribution is excluded during the next aggregate refresh cycle (with `k >= 20` and rounding re-applied).
6. **Server-enforced everywhere:** Thresholds, rounding, and rollup are enforced in both the `security_barrier` aggregate view and `get-pulse-heatmap`. Drill-downs (topic trend over time, top regions) reuse the exact same thresholds so no secondary endpoint leaks sub-threshold cohorts.
7. **Approximate-location disclaimer:** Heatmap UI prominently discloses that region signals are IP-derived and approximate (VPNs/proxies may skew placement).

## Alternatives considered

- **Flat suppression (region -> omit, no country rollup)** — Stricter, but leaves smaller countries/states empty longer than necessary even when national volume is well above `k >= 20`; rejected in favor of region -> country -> omit.
- **Counting writings instead of distinct contributors** — Vulnerable to one user writing 3×/week over 7 weeks to cross `k = 20`; rejected.
- **Client-side suppression/rounding** — Trivially bypassed by inspecting raw API responses; rejected.
- **Immediate synchronous aggregate decrement on delete** — Increases write contention and risks differencing if an observer watches counts drop by 5 right after a delete; rejected in favor of next-refresh recomputation.

## Consequences

- **Easier:** Strong k-anonymity protection against small-cohort inference and differencing attacks, uniform privacy guarantees across heatmap and drill-down views, and meaningful national signal before every subdivision fills.
- **Harder / Constrained:** Early-stage deployments with few users will show suppressed empty states; aggregate refreshes are eventually consistent for deleted writings; approximate-location skew must be communicated clearly.
- **Revisit trigger:** If regional regulation or privacy audits demand a higher `k` floor (e.g., `k >= 50`) or formal differential-privacy Laplace/Gaussian noise added before Phase 5.
