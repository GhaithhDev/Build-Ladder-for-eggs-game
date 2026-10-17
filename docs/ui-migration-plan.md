# Build Ladder UI migration plan: reuse Steal an Egg's new UI

Goal: Build Ladder uses the exact UIs from Steal an Egg (SAE). Nothing gets rebuilt.
You copy and paste the SAE UIs between the two Studio windows. Claude then does
everything else inside Build Ladder: deletes the old pieces, moves positions, clones
SAE parts into the Build-Ladder-only frames, and updates the code.

Why the code has to change too: SAE's restyle (commit `d5310ca`) moved every label and
button inside a `Main` frame. Two-state buttons now switch `ReadyColor`/`NotReadyColor`
gradients and `ReadyShade`/`NotReadyShade` frames instead of setting `BackgroundColor3`.
The HUD also moved to new paths (`HUD.LeftIcons.Index`, `HUD.Stats.Money.Amount`,
`HUD.X2Speed`). Build Ladder's controllers still expect the old flat layout.

---

## Step 0: Backup (Claude)

Copy Build Ladder's current `StarterGui.Main` and `StarterGui.HUD` into
`ServerStorage._OldUI_2026-10-17`, so the old frames can still be looked at and
nothing is lost.

## Step 1: Paste from SAE into Build Ladder (you)

In SAE's Explorer, select an item and press Ctrl+C. In Build Ladder's Explorer, select
the target parent and press Ctrl+V. If Build Ladder already has an item with the same
name, delete Build Ladder's copy first, or leave both and Claude deletes the old one.

### 1a. Popup frames: `StarterGui.Main.Frames` → `StarterGui.Main.Frames`

| Paste from SAE | Replaces BL's | Notes |
|---|---|---|
| Settings | Settings | |
| DailyRewards | DailyRewards | |
| PlaytimeRewards | PlaytimeRewards | |
| Shop | Shop | |
| AnimalIndex | AnimalIndex | Adds the CosmicLands and CherryBlossom biome buttons, which BL's config already has but its old UI was missing |
| EquipAnimals | EquipAnimals | |
| GrowingEggs | GrowingEggs | |
| Aura/Trail | Aura/Trail | |
| GroupReward | GroupReward | |
| LeaveReward, LeaveRewardBackdrop, LeaveRewardAttention | same three | |
| AcceptGift, ConfirmGift | same | |
| DropEgg | DropEgg | |
| X2Treadmill | X2Treadmill | |
| AdminPanel | AdminPanel | |

**Do not copy** these SAE frames: Rebirth, Fuse, FreeGifts, GiftSpin, OfflineEarnings.
They belong to features Build Ladder doesn't have.

### 1b. HUD pieces: `StarterGui.HUD` → `StarterGui.HUD`

| Paste from SAE | Replaces BL's |
|---|---|
| LeftIcons (Frame: Pets/Index/Eggs/Rebirth/Playtime/Store tiles) | LeftIcons folder + RightIcons folder |
| Stats (Frame: Money/Speed/Rebirth rows) | Currency + SpeedBackground |
| X2Speed | LeftIcons.LeftIconsFrame.x2Speed |

**Do not copy** these SAE HUD pieces: Spin, RideButton (SAE-only features).
ActiveBoosts, ActiveEvents, Night/Morning, PurchaseSpeedPopup, SessionTime and
Monetization.FreezeGuards are already identical in both games, so they stay.

### 1c. Small extras: `StarterGui.Main` → `StarterGui.Main`

- `AreasGradient.CosmicLands` and `AreasGradient.CherryBlossom` → BL's `Main.AreasGradient`
  (BL has both areas but is missing their gradients).

When pasting is done, tell Claude. Everything below is Claude's.

## Step 2: Fit the pasted UI to Build Ladder (Claude, in Studio)

Claude only deletes, renames, moves and clones existing SAE parts here. It draws nothing new.

- **AnimalIndex**: delete the `Enchanted Mushroom Forest` biome button (BL has no such area).
- **LeftIcons**: delete the `Rebirth` tile (BL has no rebirth). Point
  `Shop/AnimalIndex/EquipAnimals/GrowingEggs.ToggleButton` at the new tiles.
- **Stats**: delete the `Rebirth` row.
- **Old HUD**: delete the old LeftIcons/RightIcons folders, Currency and SpeedBackground.
- **Frames**: carry over any game-specific text or images from the backed-up BL frames,
  such as Shop pack images or gamepass titles, if they differ from SAE's.
- **HUD layout**: arrange the pasted pieces around BL's own ones (Teleport bar top-centre,
  Wood above the hotbar, FriendBoost under Stats).

### Build-Ladder-only UIs, assembled from SAE parts

None of these exist in SAE, so each one is built from clones of the SAE parts pasted in Step 1:

| BL UI | Built from (cloned in place) |
|---|---|
| **AxesFrame** shell | SAE `Aura/Trail` frame style: raised `Header` (Main/Icon/Title/X), `Body`, base frame. Title → "Axes" |
| Axes card `Equip` | Aura/Trail card `Equip.TextButton` (two-state: Ready = Equip, NotReady = Equipped/locked) |
| Axes card `Cash` / `Robux` | Aura/Trail card `BuywithCash` / `BuywithRobux` buttons |
| **UpgradesShop** shell | Same raised Header + Body. Title → "Upgrades" |
| Upgrades `+1Cash` / `+10Cash` / `Robux` | Aura/Trail `BuywithCash` / `BuywithRobux` buttons (the `Amount` label moves into `Main`) |
| **HUD.Teleport** Trees / Home / Shops | AcceptGift `Yes` (green) ×2 and `No` (red) raised buttons, relabelled |
| **HUD AutoSwing** | Settings `Toggle` (Ready/NotReady = ON/OFF), sized like X2Speed; `[R]` shortcut label in its `FreePos` |
| **HUD Wood** | Clone of `Stats.Money` row with the wood icon, kept standalone so WoodAnchor can keep it above the hotbar |
| FriendBoost, Monetization.WoodProduct | Kept as they are (WoodProduct already matches FreezeGuards' style) |

## Step 3: Code (Claude, in `src/`)

Port the UI half of SAE commit `d5310ca` and repath the HUD. The free-gifts, rebirth,
fuse and mount parts of that commit are left out.

| File | Change |
|---|---|
| `UI/HoverButtonController.luau` | `Hovered` folder support + un-hover when the ScreenGui is disabled |
| `UI/PopupController.luau` | Skip extra hover on `HoverButton`-tagged icons |
| `Settings/RegisterSettingsFrame.luau`, `Settings/ToggleButton.luau` | X inside `Header.Main`; toggle drives Ready/NotReady |
| `UI/DailyRewardsController.luau`, `UI/PlaytimeRewardsController.luau` | Header.Main timer/X; raised claim buttons; Playtime icon → `HUD.LeftIcons.Playtime` (label counts down / CLAIM!) |
| `UI/AnimalIndexController.luau` | `PetsPanel.ClaimAll` ready look; `Main.TextLabel` labels; notice → `HUD.LeftIcons.Index.Main.Notice` |
| `UI/EquipAnimalsController.luau`, `UI/GrowingEggsController.luau` | Header.Main; raised button labels |
| `UI/TrailsAndAurasController.luau`, `Monetization/ShopController.luau` | `buttonLabel()` helper, Tabs lookup, spacer-based scroll gap |
| `UI/LeaveRewardController.luau`, `Gifting/GiftController.luau` | Raised button / header label lookups |
| `UI/CashDisplayController.luau`, `UI/SpeedDisplayController.luau`, `UIEffects/SpeedCollect.luau` | → `HUD.Stats.Money/Speed` |
| `Monetization/SpeedPassController.luau` | → `HUD.X2Speed` (Main.TextLabel, Main.Notice, FreePos.PriceLabel) |
| `UI/AxesController.luau`, `UI/UpgradesShopController.luau` | Swap the Configuration/gradient state code for Ready/NotReady + `Main.TextLabel` |
| `UI/AutoSwingController.luau` | New path; ON/OFF via Ready/NotReady |
| `UI/TeleportController.luau` | Path unchanged; nothing else needed (labels are static) |
| `UI/WoodDisplayController.luau`, `UI/WoodAnchorController.luau`, `UIEffects/WoodCollect.luau`, `UI/UIRef.luau` | New Wood path |
| `shared/Configs/UIEffects/HUDSlide.luau` | Slide entries for the new HUD names (LeftIcons, Stats, X2Speed, Wood) |
| `UIEffects/IconRain.luau` + `shared/Configs/UIEffects/IconRain.luau` + `Tags` entry | Copy from SAE, since the pasted frames carry the `IconRain` tag |
| `UI/TutorialController.luau`, `UI/AffordNoticeController.luau` | Re-point any highlights/paths that named old HUD/frame children |

## Step 4: Verify (Claude) and save (you)

- Play-test every frame: open/close, claim, buy prompts (via the ShowPurchaseLoading
  remote), equip axe, upgrade, Auto Swing toggle + R key, teleports, Wood counter
  above the hotbar, the tutorial run-through, and HUD sliding out when a panel opens.
- Screenshots of each frame and the HUD for your sign-off.
- You save the place (File → Save) once you're happy, since StarterGui isn't in Rojo.
- Commit the code.
