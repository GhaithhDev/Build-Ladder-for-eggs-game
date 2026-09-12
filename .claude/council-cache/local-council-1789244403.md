# Local Council — Trend-jacking game idea (monkey-parkour + Steal an Egg)

> **Local council** — these perspectives all come from Claude playing different roles, not from different AI vendors. Treat agreement as a shared starting point to pressure-test, not as independent confirmation. Two of the four roles (Security Auditor, Scalability Architect) were reframed from their default code-review definitions into "Platform & Reputation Risk Auditor" and "Retention & Growth Architect" to fit a game-business question.

## Question

We are Untitled Studios, a Roblox game studio. We have a "Steal an Egg" game template currently trending at 2M+ CCU. Idea: build a new game that reuses some Steal an Egg elements plus one unique mechanic, following the pattern where trend-jacking works (e.g. "Keyboard Escape" → "+1 Money Escape" clone with a twist). Proposed unique mechanic: replace default Roblox movement with a "monkey movement" parkour system (wall-run, vault, climb, swing).

Questions asked: (1) define what makes a mechanic "unique" and effective, and evaluate monkey-parkour against that; (2) is trend-jacking a good strategy for this studio; (3) if so, construct a concrete game concept.

## 🗳️ Devil's Advocate

### Position
Trend-jacking is a coin-flip you're entering late with a mechanic that inverts the exact reason trend-jacking clones normally succeed; the plan as stated is more likely to burn dev time than to catch the wave.

### Key points
- The "+1 Money Escape" precedent doesn't transfer — that twist was a one-line rule change on the same core loop/controls, near-zero implementation risk. Monkey-parkour is a full custom character controller (wall-run raycasting, vault detection, climb state machine, swing physics, animation blending, network replication) — weeks, not days.
- Custom movement fights the genre's core tension: Steal an Egg's tension comes from proximity/timing under a known, predictable movement model. Wall-run/vault/climb/swing adds per-player skill variance that can make chase/catch balancing unsolvable without a full rebalance.
- Hidden cost: mobile. This genre's CCU skews mobile/tablet; wall-run/vault need auto-detection or extra touch controls crammed onto an already-cramped HUD.
- Server Authority is already off in this codebase (tried, reverted — client equip and animation relay work again). A parkour controller is far more exploit-prone (speed hacks, climb-state spoofing, infinite swing chains) and ships onto a stack that's explicitly not hardened for it.
- Opportunity cost is invisible until too late — every week tuning wall-run raycasts is a week the trend curve moves without you.

### Risks & blind spots
Never validated the audience wants a skill-based movement layer at all. No fallback/kill-switch plan if parkour tests badly. A content/environment twist could deliver the same differentiation with a fraction of the risk.

### Confidence
medium

## 🗳️ Simplicity Champion

### Position
The monkey-parkour system is over-scoped for a trend-jack: bespoke rigging/animation/replication that can blow the launch window past the trend's relevance, for a marginal effect on the core steal-and-defend loop.

### Key points
- Animation cost: 4-8+ custom states/blend trees replace a free, solved system (stock Humanoid movement).
- Network replication of parkour state is a harder version of work this same repo already attempted and reverted (Server Authority off).
- Onboarding tax contradicts the genre — a new player should be productive in 5 seconds; parkour requires learning context-sensitive inputs first.
- Debugging surface scales with movement complexity — wall clipping, exploiters, edge cases eat playtesting time a trend window doesn't afford.
- The "unique mechanic" bar is lower than assumed — the cited precedent needed one new decision point, not new physics.

### Simpler alternatives
Double-jump + dash on a cooldown; a single fixed-path grapple/bounce-pad gadget; a mechanic on the egg/steal side instead of movement (pets that fight back, stealth/noise meter); or ship one parkour move (wall-run only) instead of four.

### Risks & blind spots
Other lenses may evaluate strategic fit without pricing the actual build-hour cost against this studio's own demonstrated velocity (this repo already hit friction on a much smaller client/server authority change).

### Confidence
high

## 🗳️ Platform & Reputation Risk Auditor

### Position
Reusing your own IP is low legal risk, but the plan carries real platform-enforcement and exploit risk the trend-jacking framing glosses over.

### Key points
- Roblox has tightened anti-clone-spam enforcement against lookalike icons/names/UI in the "steal a X" wave, even for a studio cloning itself — can throttle both games' discoverability.
- Server-authority gap is the single biggest concrete risk: wall-run/vault/climb/swing need server-side validation; without it this is a ready-made noclip/speed-exploit surface that breaks the steal/guard economy.
- Exploit fallout has outsized reputational cost in this genre — viral clips of glitching spread fast because the audience already compares clones.
- If parkour speed/range becomes purchasable rather than cosmetic, that's pay-to-win exposure distinct from normal pet/gacha monetization.
- "Just another clone" perception risk is asymmetric — outside players don't know/care that the studio owns both games.

### Risks & blind spots
Other lenses may treat "we own both games" as making this safe — it changes the DMCA calculus but not the separate anti-clone-spam mechanism.

### Confidence
medium

## 🗳️ Retention & Growth Architect

### Position
As the core differentiator, parkour movement is a retention liability: it conflicts with the near-zero skill floor and cheap live-ops cadence that make this genre durable, and it doesn't franchise the way "Steal an Egg" itself did.

### Key points
- This studio's own live-ops cadence (Daily Rewards, Events/UFOEvent, a new area with new animals) is cheap — numbers, pets, drop tables. Parkour content is a slower discipline that can't iterate at trend-window pace.
- Skill-mechanics are exactly what gets speed-hacked first on a client-trusted movement stack, breaking fairness once CCU scales.
- Gating theft/escape behind parkour skill narrows the top-of-funnel conversion the genre's virality depends on.
- A bespoke controller is a non-portable sunk cost that doesn't reskin into a sequel the way a new pet/egg set does.
- Parkour's engagement pattern (short-session skill mastery, closer to Tower of Hell) is a shallower, different monetization ceiling than the asynchronous trading/rebirth economy this genre runs on.

### Risks & blind spots
Exploit-patch and movement-bug maintenance cost doesn't shrink with revenue — worsens long-tail unit economics even after CCU drops.

### Confidence
medium

## Synthesis

**Shared starting point (stress-test, don't credit as confirmation):** all four independently converged that (1) monkey-parkour is a heavyweight custom system, not a lightweight "rule twist" like its cited precedent, and (2) this codebase's client-authoritative movement (Server Authority tried and reverted) makes a skill-based movement mechanic unusually exploit-prone right now. Since all four are Claude, this could be a coherent-sounding shared blind spot rather than a validated one — the real check is a timeboxed wall-run prototype to see how long server-side validation actually takes on this stack.

**Genuine tension:** Devil's Advocate and Simplicity Champion frame this as an execution-cost problem (too slow to build for a trend window); Platform Risk and Retention/Growth frame it as a fit problem (wrong mechanic for this genre's economy, independent of build time).

**Blind spots no member covered:** whether the thumbnail/trailer value of parkour could be captured with a cosmetic-only version (flashy jump/dash animation, no real wall-run/vault/climb state machine) — marketing hook without engineering or exploit cost. Also uncontested: nobody validated that "Keyboard Escape → +1 Money Escape" is a reliable, repeatable pattern versus a single data point being generalized.

**Suggested direction:** Trend-jacking itself isn't rejected — the objection is unanimous only on this specific mechanic as the vehicle. All four converge on keeping the Steal an Egg core loop and default movement untouched, and putting the "unique mechanic" on the steal/economy side (pets that fight back, stealth/noise meter, new area/gadget) or a minimal movement add-on (double-jump/dash, single fixed-path grapple), rather than a full parkour controller. If parkour is kept for its visual hook, scope it to one cosmetically-driven move and prototype server-side validation cost first.
