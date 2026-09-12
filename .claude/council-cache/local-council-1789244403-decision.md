# Local Council — Round 2: Constructing the game idea

Follow-up to [local-council-1789244403.md](local-council-1789244403.md), where the council rejected a full monkey-parkour movement system as the unique mechanic but affirmed trend-jacking itself. This round asked the same four members to each construct a concrete concept.

> **Local council** — same-model role-play, not cross-vendor. Treat agreement as a shared starting point to pressure-test, not corroboration.

## 🗳️ Devil's Advocate — "Vine Rush: Steal an Egg"

Vine-swing shortcut nodes (mechanically a boost pad) with a cosmetic monkey companion that auto-parkours alongside the player. No timing/aim skill, no new movement controller, no new server-authority surface — reuses existing trigger-and-launch tooling with better animation/VFX.

Monetization: companion skins, vine trail VFX, "Extra Swing Boost" gamepass (distance, not steal power), timed "Banana Egg" pet line.

Self-flagged risk: may read as "just a boost pad" once genre-savvy viewers notice there's no real skill layer under the costume.

Confidence: medium

## 🗳️ Simplicity Champion — "Alpha Troop"

The server's #1 currency holder is crowned "Alpha" — glowing, visible to all clients, earning a currency multiplier. Stealing from the Alpha instantly transfers the crown. Built entirely from an `IsAlpha` flag driven off currency totals the game already computes, plus a cosmetic crown/glow attachment — no new physics, no new animation rig, no new client-trusted state.

Grounded directly in this repo's existing modules: `src/server/Currency`, `src/server/Eggs`, `src/server/Inventory`, `src/server/Data/init.lua`, `src/client/Monetization`, and the `DailyRewardsController`-style UI-ping pattern.

Monetization: "Alpha Shield" gamepass (reduced steal chance while Alpha), "Crown Insurance" dev product, cosmetic crown skins, limited-time multiplier boost.

Confidence: high — every building block is a reskin of a system this repo already ships.

## 🗳️ Platform & Reputation Risk Auditor — "Egg Insurance Co."

Flips the loop: players insure pets against theft and run a claims desk; a stolen pet triggers a server-side probability-weighted payout roll instead of pure loss. Entirely a data-table + RemoteFunction layer on top of the existing steal event — no new client-trusted state.

Monetization: premium policies (higher payout tier/recovery odds, not guaranteed wins), cosmetic claims-desk skins, "Notary Pass" (faster processing), seasonal "Fraud Investigation" events.

Self-flagged risk: uncertain whether "insurance paperwork" reads as exciting enough in a 30-second trailer versus a niche tycoon skin on the original.

Confidence: medium

## 🗳️ Retention & Growth Architect — "Egg Farm Empire"

Unsold eggs can be placed in a Coop to incubate on a timer into pets that passively generate more eggs/currency; other players can raid your Coop's unhatched eggs before they mature. Same shape as the existing Daily Rewards timer + DataStore offline-progress pattern, repointed at a new target type.

Monetization: coop plot expansions, instant-hatch speed-ups, raid-shield ward, rare high-yield eggs, auto-collector gamepass.

Self-flagged risk: retention payoff depends on tuning the raid-vs-defend tension correctly; needs live tuning, not launch-day certainty.

Confidence: medium

## Council's decision

Scored against the criteria the council itself set in round one — fast to ship inside a trend window, no new client-trusted movement (this codebase's server authority is off), zero skill floor, a real thumbnail/trailer hook, and platform-risk safety:

**Ship "Alpha Troop" as the launch mechanic.** Cheapest and safest by a clear margin: every building block is a reskin of a system already in this repo (currency tracking, the steal remote, cosmetic attachment, UI-ping pattern), so it needs no new physics, animation rig, or server-authority work. It delivers a strong trailer beat (a server-wide dogpile on one glowing player) without inventing new engineering or exploit risk, and preserves the genre's near-zero skill floor.

**Treat "Egg Farm Empire" as the planned follow-up content update**, not the launch mechanic. It has the strongest long-term retention/franchise story of the four, but its scope (coop UI, plot expansion, raid/defend tuning) is a second sprint's worth of work — a natural "season 2" drop in the same pattern as this studio's existing Daily Rewards/Events cadence, rather than a launch blocker.

**Set aside "Vine Rush" and "Egg Insurance Co."** Vine Rush's own author couldn't rule out the concept reading as a thin reskin once players notice there's no actual skill mechanic under the parkour costume. Egg Insurance Co. is the safest on platform-risk grounds but weakest as a trend-jack pitch — it doesn't obviously read as exciting in a short trailer.
